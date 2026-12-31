/* Tone Conquest engine — the tone chain.
 *
 * Fourteen native processing blocks in fixed signal order. Every block is a small class in
 * this file: the chain is the unit that is prepared, reset and processed.
 * Parameter values arrive through the C/JNI bridge and are consumed from
 * atomics by the audio callback.
 *
 * Nothing here allocates or locks in process(); all buffers are sized in
 * prepare() on the thread that opens the device.
 */

#include "dsp/chain.h"
#include "dsp/ir_loader.h"
#include "dsp/test_tone.h"
#include "dsp/cab_irs.h"

#if TC_USE_NAM
 #include "nam/nam_amp.h"
#endif

#include <algorithm>

#include <juce_audio_basics/juce_audio_basics.h>
#include <juce_dsp/juce_dsp.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstdint>
#include <vector>

namespace
{
    inline float decibelsToGain (float decibels)
    {
        return std::pow (10.0f, decibels / 20.0f);
    }

    /* Gentle output ceiling for drive pedals. Signals below the knee pass
     * untouched; extreme peaks roll into a soft limit. The chain adds +9 dB
     * output trim after the blocks, so the 0.30 ceiling keeps the final chain
     * output below full scale. */
    inline float limitDriveOutput (float sample)
    {
        constexpr float knee = 0.22f;
        constexpr float headroom = 0.08f;
        const float magnitude = std::abs (sample);
        if (magnitude <= knee)
            return sample;
        const float limited = knee + headroom * std::tanh ((magnitude - knee) / headroom);
        return std::copysign (limited, sample);
    }

    /* Convert the gate gain cell to a stable 0..80 dB reading, once per block. */
    inline float gainReductionDecibels (float linearGain)
    {
        return std::clamp (
            -20.0f * std::log10 (std::max (linearGain, 1.0e-4f)),
            0.0f, 80.0f);
    }

    /* One-pole smoothing coefficient for a time constant in seconds. */
    inline float onePoleCoefficient (double sampleRate, double seconds)
    {
        if (sampleRate <= 0.0 || seconds <= 0.0)
            return 1.0f;

        return (float) (1.0 - std::exp (-1.0 / (seconds * sampleRate)));
    }

    /* Shared biquad building blocks for the real-world EQ pedal models. */
    struct EqBiquadCoeffs
    {
        float b0 = 1.0f, b1 = 0.0f, b2 = 0.0f, a1 = 0.0f, a2 = 0.0f;
    };

    struct EqBiquadState
    {
        float z1 = 0.0f, z2 = 0.0f;

        void reset() { z1 = z2 = 0.0f; }

        inline float process (float input, const EqBiquadCoeffs& coeffs) noexcept
        {
            const float output = coeffs.b0 * input + z1;
            z1 = coeffs.b1 * input - coeffs.a1 * output + z2;
            z2 = coeffs.b2 * input - coeffs.a2 * output;
            return output;
        }
    };

    inline EqBiquadCoeffs normaliseBiquad (double b0, double b1, double b2,
                                           double a0, double a1, double a2) noexcept
    {
        EqBiquadCoeffs c;
        if (std::fabs (a0) < 1.0e-12)
            return c;
        c.b0 = (float) (b0 / a0);
        c.b1 = (float) (b1 / a0);
        c.b2 = (float) (b2 / a0);
        c.a1 = (float) (a1 / a0);
        c.a2 = (float) (a2 / a0);
        return c;
    }

    inline EqBiquadCoeffs makePeakEq (double frequency, double q, double gainDb,
                                      double sampleRate) noexcept
    {
        const double sr = sampleRate > 0.0 ? sampleRate : 48000.0;
        const double f = std::clamp (frequency, 10.0, sr * 0.45);
        const double qq = std::clamp (q, 0.1, 100.0);
        const double A = std::pow (10.0, gainDb / 40.0);
        const double w0 = 2.0 * juce::MathConstants<double>::pi * f / sr;
        const double cosw = std::cos (w0);
        const double sinw = std::sin (w0);
        const double alpha = sinw / (2.0 * qq);
        return normaliseBiquad (1.0 + alpha * A, -2.0 * cosw, 1.0 - alpha * A,
                                1.0 + alpha / A, -2.0 * cosw, 1.0 - alpha / A);
    }

    inline EqBiquadCoeffs makeLowShelfEq (double frequency, double gainDb,
                                          double sampleRate) noexcept
    {
        const double sr = sampleRate > 0.0 ? sampleRate : 48000.0;
        const double f = std::clamp (frequency, 10.0, sr * 0.45);
        const double A = std::pow (10.0, gainDb / 40.0);
        const double w0 = 2.0 * juce::MathConstants<double>::pi * f / sr;
        const double cosw = std::cos (w0);
        const double sinw = std::sin (w0);
        const double alpha = sinw / 2.0 * std::sqrt (2.0);
        const double sqrtA = std::sqrt (A);
        return normaliseBiquad (
            A * ((A + 1.0) - (A - 1.0) * cosw + 2.0 * sqrtA * alpha),
            2.0 * A * ((A - 1.0) - (A + 1.0) * cosw),
            A * ((A + 1.0) - (A - 1.0) * cosw - 2.0 * sqrtA * alpha),
            (A + 1.0) + (A - 1.0) * cosw + 2.0 * sqrtA * alpha,
            -2.0 * ((A - 1.0) + (A + 1.0) * cosw),
            (A + 1.0) + (A - 1.0) * cosw - 2.0 * sqrtA * alpha);
    }

    inline EqBiquadCoeffs makeHighShelfEq (double frequency, double gainDb,
                                           double sampleRate) noexcept
    {
        const double sr = sampleRate > 0.0 ? sampleRate : 48000.0;
        const double f = std::clamp (frequency, 10.0, sr * 0.45);
        const double A = std::pow (10.0, gainDb / 40.0);
        const double w0 = 2.0 * juce::MathConstants<double>::pi * f / sr;
        const double cosw = std::cos (w0);
        const double sinw = std::sin (w0);
        const double alpha = sinw / 2.0 * std::sqrt (2.0);
        const double sqrtA = std::sqrt (A);
        return normaliseBiquad (
            A * ((A + 1.0) + (A - 1.0) * cosw + 2.0 * sqrtA * alpha),
            -2.0 * A * ((A - 1.0) + (A + 1.0) * cosw),
            A * ((A + 1.0) + (A - 1.0) * cosw - 2.0 * sqrtA * alpha),
            (A + 1.0) - (A - 1.0) * cosw + 2.0 * sqrtA * alpha,
            2.0 * ((A - 1.0) - (A + 1.0) * cosw),
            (A + 1.0) - (A - 1.0) * cosw - 2.0 * sqrtA * alpha);
    }

    inline EqBiquadCoeffs makeLowPassEq (double frequency, double q,
                                         double sampleRate) noexcept
    {
        const double sr = sampleRate > 0.0 ? sampleRate : 48000.0;
        const double f = std::clamp (frequency, 10.0, sr * 0.45);
        const double qq = std::clamp (q, 0.1, 100.0);
        const double w0 = 2.0 * juce::MathConstants<double>::pi * f / sr;
        const double cosw = std::cos (w0);
        const double sinw = std::sin (w0);
        const double alpha = sinw / (2.0 * qq);
        return normaliseBiquad ((1.0 - cosw) * 0.5, 1.0 - cosw, (1.0 - cosw) * 0.5,
                                1.0 + alpha, -2.0 * cosw, 1.0 - alpha);
    }

    inline EqBiquadCoeffs makeBandPassEq (double frequency, double q,
                                          double sampleRate) noexcept
    {
        const double sr = sampleRate > 0.0 ? sampleRate : 48000.0;
        const double f = std::clamp (frequency, 10.0, sr * 0.45);
        const double qq = std::clamp (q, 0.1, 100.0);
        const double w0 = 2.0 * juce::MathConstants<double>::pi * f / sr;
        const double cosw = std::cos (w0);
        const double sinw = std::sin (w0);
        const double alpha = sinw / (2.0 * qq);
        return normaliseBiquad (alpha, 0.0, -alpha, 1.0 + alpha, -2.0 * cosw, 1.0 - alpha);
    }

    /* JUCE 9 processes an IIR filter over a block or a single sample; this is
     * the block form, with the buffer it already sits in. */
    inline void processFilter (juce::dsp::IIR::Filter<float>& filter, float* samples, int numSamples)
    {
        float* channels[1] = { samples };
        juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
        juce::dsp::ProcessContextReplacing<float> context (block);
        filter.process (context);
    }

    inline float peakOf (const float* data, int numSamples)
    {
        float peak = 0.0f;

        for (int i = 0; i < numSamples; ++i)
            peak = std::max (peak, std::abs (data[i]));

        return peak;
    }

    //==============================================================================
    /* Input gain. A trim, plus the input meter the rig screen will show. */
    class InputGain
    {
    public:
        void prepare (double sampleRate, int maxBlockSize)
        {
            juce::dsp::ProcessSpec spec { sampleRate, (juce::uint32) maxBlockSize, 1 };
            gain.prepare (spec);
            gain.setRampDurationSeconds (0.02);
            gain.setGainDecibels (0.0f);
        }

        void reset() { gain.reset(); }

        void setGainDecibels (float decibels) { gain.setGainDecibels (decibels); }

        void process (float* data, int numSamples)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            juce::dsp::ProcessContextReplacing<float> context (block);
            gain.process (context);
        }

    private:
        juce::dsp::Gain<float> gain;
    };

    //==============================================================================
    /* ISP Technologies Decimator-style noise gate: a threshold opens the gate
     * and a soft gain ramp with hold, attack and release keeps the edges quiet.
     * Depth sets how far the closed gate attenuates. Original code model, not
     * affiliated with ISP Technologies. */
    class Gate
    {
    public:
        void prepare (double sampleRate, int)
        {
            this->sampleRate = sampleRate > 0.0 ? sampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            envelope = 0.0f;
            appliedGain = 0.0f;
            holdSamplesRemaining = 0;
            open = false;
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float attackValue, float holdValue,
                      float releaseValue, float depthValue)
        {
            const float thresholdDb = -80.0f + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.8f;
            const float attackMs = 0.1f + std::clamp (attackValue, 0.0f, 100.0f) * 0.999f;
            const float holdMs = std::clamp (holdValue, 0.0f, 100.0f) * 5.0f;
            const float releaseMs = 5.0f + std::clamp (releaseValue, 0.0f, 100.0f) * 9.95f;
            const float depthDb = std::clamp (depthValue, 0.0f, 100.0f) * 0.8f;

            const float openThreshold = decibelsToGain (std::clamp (thresholdDb, -80.0f, 0.0f));
            const float closeThreshold = openThreshold;
            const float attackCoefficient = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float releaseCoefficient = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const float closedGain = decibelsToGain (-depthDb);
            const float envelopeCoefficient = onePoleCoefficient (sampleRate, 0.01);
            const int holdSamples = (int) (holdMs * 0.001 * sampleRate);

            for (int i = 0; i < numSamples; ++i)
            {
                const float magnitude = std::abs (data[i]);
                if (magnitude > envelope)
                    envelope = magnitude;
                else
                    envelope += envelopeCoefficient * (magnitude - envelope);

                if (! open && envelope > openThreshold)
                {
                    open = true;
                    holdSamplesRemaining = holdSamples;
                }
                else if (open)
                {
                    if (envelope >= closeThreshold)
                        holdSamplesRemaining = holdSamples;
                    else if (holdSamplesRemaining > 0)
                        --holdSamplesRemaining;
                    else
                        open = false;
                }

                const float target = open ? 1.0f : closedGain;
                const float coefficient = target > appliedGain ? attackCoefficient : releaseCoefficient;
                appliedGain += coefficient * (target - appliedGain);

                data[i] *= appliedGain;
            }
        }

        float gainReductionDb() const
        {
            return gainReductionDecibels (appliedGain);
        }

    private:
        double sampleRate = 48000.0;
        float envelope = 0.0f;
        float appliedGain = 0.0f;
        int holdSamplesRemaining = 0;
        bool open = false;
    };

    //==============================================================================
    /* BOSS NS-2 Noise Suppressor-style utility gate: a conventional peak
     * detector with user-set hysteresis, hold and a settable residual floor.
     * Original code model, not affiliated with BOSS. */
    class UtilityGate
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            envelope = 0.0f;
            appliedGain = 0.0f;
            holdSamplesRemaining = 0;
            open = false;
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float attackValue, float holdValue,
                      float releaseValue, float rangeValue, float hysteresisValue)
        {
            const float thresholdDb = -80.0f
                + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.8f;
            const float attackMs = 0.1f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.999f;
            const float decayMs = 1.0f
                + std::clamp (holdValue, 0.0f, 100.0f) * 4.99f;
            const float releaseMs = 5.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 9.95f;
            const float rangeDb = -80.0f
                + std::clamp (rangeValue, 0.0f, 100.0f) * 0.8f;
            const float hysteresisDb = 2.0f
                + std::clamp (hysteresisValue, 0.0f, 100.0f) * 0.18f;

            const float detectorAttack = onePoleCoefficient (sampleRate, 0.0005);
            const float detectorRelease = onePoleCoefficient (sampleRate, 0.025);
            const float gainAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float gainRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const int holdSamples = (int) (decayMs * 0.001 * sampleRate);
            const float closeThresholdDb = thresholdDb - hysteresisDb;
            const float closedGain = decibelsToGain (rangeDb);

            for (int i = 0; i < numSamples; ++i)
            {
                const float magnitude = std::abs (data[i]);
                const float detectorCoefficient = magnitude > envelope
                    ? detectorAttack : detectorRelease;
                envelope += detectorCoefficient * (magnitude - envelope);
                const float detectorDb = 20.0f
                    * std::log10 (std::max (envelope, 1.0e-7f));

                if (! open && detectorDb >= thresholdDb)
                {
                    open = true;
                    holdSamplesRemaining = holdSamples;
                }
                else if (open)
                {
                    if (detectorDb >= closeThresholdDb)
                        holdSamplesRemaining = holdSamples;
                    else if (holdSamplesRemaining > 0)
                        --holdSamplesRemaining;
                    else
                        open = false;
                }

                const float targetGain = open ? 1.0f : closedGain;
                const float coefficient = targetGain > appliedGain
                    ? gainAttack : gainRelease;
                appliedGain += coefficient * (targetGain - appliedGain);
                data[i] *= appliedGain;
            }
        }

        float gainReductionDb() const
        {
            return gainReductionDecibels (appliedGain);
        }

    private:
        double sampleRate = 48000.0;
        float envelope = 0.0f;
        float appliedGain = 0.0f;
        int holdSamplesRemaining = 0;
        bool open = false;
    };

    //==============================================================================
    /* TC Electronic Sentry Noise Gate-style adaptive gate: a slow RMS noise-floor
     * estimate runs while closed. Sensitivity sets the margin above the learned
     * floor, and Noise Learn turns floor tracking on or off. Original code model,
     * not affiliated with TC Electronic. */
    class AdaptiveGate
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            envelope = 0.0f;
            noiseFloorPower = 1.0e-6f;
            appliedGain = 0.0f;
            holdSamplesRemaining = 0;
            open = false;
        }

        void process (float* data, int numSamples,
                      float baseThresholdValue, float sensitivityValue,
                      float attackValue, float holdValue,
                      float releaseValue, float rangeValue)
        {
            const float thresholdDbBase = -80.0f
                + std::clamp (baseThresholdValue, 0.0f, 100.0f) * 0.8f;
            const float noiseMarginDb = 26.0f
                - std::clamp (sensitivityValue, 0.0f, 100.0f) * 0.15f;
            const float adaptSpeedMs = 10.0f
                + std::clamp (attackValue, 0.0f, 100.0f) * 19.9f;
            const float holdMs = std::clamp (holdValue, 0.0f, 100.0f) * 5.0f;
            const float releaseMs = 5.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 14.95f;
            const bool noiseLearnEnabled = rangeValue >= 50.0f;

            const float detectorAttack = onePoleCoefficient (sampleRate, 0.001 + adaptSpeedMs * 0.0001);
            const float detectorRelease = onePoleCoefficient (sampleRate, 0.035);
            const float floorRise = onePoleCoefficient (sampleRate, adaptSpeedMs * 0.001);
            const float floorFall = onePoleCoefficient (sampleRate, adaptSpeedMs * 0.004);
            const float gainAttack = onePoleCoefficient (sampleRate, 0.001);
            const float gainRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const int holdSamples = (int) (holdMs * 0.001 * sampleRate);
            const float closedGain = decibelsToGain (-60.0f);

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                const float magnitude = std::abs (input);
                const float detectorCoefficient = magnitude > envelope
                    ? detectorAttack : detectorRelease;
                envelope += detectorCoefficient * (magnitude - envelope);
                const float detectorDb = 20.0f
                    * std::log10 (std::max (envelope, 1.0e-7f));

                // Learn the floor only while the input is below the user
                // threshold. A note above the threshold must not be mistaken
                // for noise, or the gate would raise its threshold above the
                // note and never open. Noise below the threshold is learned
                // even if it is holding the gate open, so the gate can close.
                if (noiseLearnEnabled && detectorDb < thresholdDbBase)
                {
                    // Use the detector envelope power, not raw sample power.
                    // Raw power during a fast pick attack would look like a
                    // high noise floor before the envelope has caught up.
                    const float envelopePower = envelope * envelope;
                    const float floorCoefficient = envelopePower > noiseFloorPower
                        ? floorRise : floorFall;
                    noiseFloorPower += floorCoefficient * (envelopePower - noiseFloorPower);
                }

                const float noiseFloorDb = 10.0f
                    * std::log10 (std::max (noiseFloorPower, 1.0e-12f));
                const float effectiveThresholdDb = std::clamp (
                    std::max (thresholdDbBase, noiseFloorDb + noiseMarginDb),
                    -80.0f, 0.0f);
                const float closeThresholdDb = effectiveThresholdDb - 5.0f;

                if (! open && detectorDb >= effectiveThresholdDb)
                {
                    open = true;
                    holdSamplesRemaining = holdSamples;
                }
                else if (open)
                {
                    if (detectorDb >= closeThresholdDb)
                        holdSamplesRemaining = holdSamples;
                    else if (holdSamplesRemaining > 0)
                        --holdSamplesRemaining;
                    else
                        open = false;
                }

                const float targetGain = open ? 1.0f : closedGain;
                const float coefficient = targetGain > appliedGain
                    ? gainAttack : gainRelease;
                appliedGain += coefficient * (targetGain - appliedGain);
                data[i] = input * appliedGain;
            }
        }

        float gainReductionDb() const
        {
            return gainReductionDecibels (appliedGain);
        }

    private:
        double sampleRate = 48000.0;
        float envelope = 0.0f;
        float noiseFloorPower = 1.0e-8f;
        float appliedGain = 0.0f;
        int holdSamplesRemaining = 0;
        bool open = false;
    };

    //==============================================================================
    /* Fortin Zuul Noise Gate-style keyed gate: a high-pass detector tap is
     * independent from the full-band audio path, and the source control shifts
     * the key sensitivity. This model does not yet expose an external key input.
     * Original code model, not affiliated with Fortin. */
    class SidechainGate
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            lowpassState = 0.0f;
            lowpassState2 = 0.0f;
            detectorEnvelope = 0.0f;
            appliedGain = 0.0f;
            holdSamplesRemaining = 0;
            open = false;
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float sourceValue,
                      float detectorValue, float filterValue,
                      float attackValue, float releaseValue)
        {
            const float thresholdDb = -80.0f
                + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.8f
                + (std::clamp (sourceValue, 0.0f, 100.0f) - 50.0f) * 0.5f;
            const float normalizedFilter = std::clamp (filterValue, 0.0f, 100.0f) * 0.01f;
            const float cutoffHz = 30.0f * std::pow (150.0f, normalizedFilter);
            const float hpfCoefficient = (float) (1.0
                - std::exp (-2.0 * 3.14159265358979323846 * cutoffHz / sampleRate));
            const float attackMs = 0.1f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.999f;
            const float releaseMs = 5.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 9.95f;
            const float rangeDb = -60.0f;

            const bool detectorRms = std::clamp (detectorValue, 0.0f, 100.0f) >= 50.0f;
            const float detectorAttack = detectorRms
                ? onePoleCoefficient (sampleRate, 0.05)
                : onePoleCoefficient (sampleRate, 0.0008);
            const float detectorRelease = detectorRms
                ? onePoleCoefficient (sampleRate, 0.1)
                : onePoleCoefficient (sampleRate, 0.03);
            const float gainAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float gainRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const int holdSamples = (int) (0.05 * sampleRate);
            const float closeThresholdDb = thresholdDb - 5.0f;
            const float closedGain = decibelsToGain (rangeDb);

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                lowpassState += hpfCoefficient * (input - lowpassState);
                const float hp1 = input - lowpassState;
                lowpassState2 += hpfCoefficient * (hp1 - lowpassState2);
                const float sidechainSample = hp1 - lowpassState2;
                const float magnitude = std::abs (sidechainSample);
                const float detectorCoefficient = magnitude > detectorEnvelope
                    ? detectorAttack : detectorRelease;
                detectorEnvelope += detectorCoefficient
                    * (magnitude - detectorEnvelope);
                const float detectorDb = 20.0f
                    * std::log10 (std::max (detectorEnvelope, 1.0e-7f));

                if (! open && detectorDb >= thresholdDb)
                {
                    open = true;
                    holdSamplesRemaining = holdSamples;
                }
                else if (open)
                {
                    if (detectorDb >= closeThresholdDb)
                        holdSamplesRemaining = holdSamples;
                    else if (holdSamplesRemaining > 0)
                        --holdSamplesRemaining;
                    else
                        open = false;
                }

                const float targetGain = open ? 1.0f : closedGain;
                const float coefficient = targetGain > appliedGain
                    ? gainAttack : gainRelease;
                appliedGain += coefficient * (targetGain - appliedGain);
                data[i] = input * appliedGain;
            }
        }

        float gainReductionDb() const
        {
            return gainReductionDecibels (appliedGain);
        }

    private:
        double sampleRate = 48000.0;
        float lowpassState = 0.0f;
        float lowpassState2 = 0.0f;
        float detectorEnvelope = 0.0f;
        float appliedGain = 0.0f;
        int holdSamplesRemaining = 0;
        bool open = false;
    };

    //==============================================================================
    /* Diamond Compressor CPR-1-style optical compressor.
     *
     * A smoothed peak detector drives a soft-knee static curve with optical
     * attack memory and release recovery. Sensitivity sets the threshold,
     * Low-End Reject is the detector high-pass, Output Trim is makeup gain and
     * Parallel blends the dry signal. Original code model, not affiliated with
     * Diamond. All detector state is owned by the audio thread; process() does
     * not allocate, lock, or call into the UI.
     */
    class OpticalCompressor
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            envelope = 0.0f;
            detectorHpfState = 0.0f;
            maximumReductionDb = 0.0f;
            blockGainReductionDb = 0.0f;
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float ratioValue,
                      float attackValue, float releaseValue,
                      float makeupValue, float mixValue)
        {
            const float thresholdDb = -42.0f + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.36f;
            const float ratio = 3.0f;
            const float attackMs = 0.5f + std::clamp (attackValue, 0.0f, 100.0f) * 0.995f;
            const float releaseMs = 80.0f + std::clamp (ratioValue, 0.0f, 100.0f) * 11.2f;
            const float lowEndHz = 20.0f + std::clamp (releaseValue, 0.0f, 100.0f) * 2.3f;
            const float hpfCoeff = (float) (1.0 - std::exp (-2.0 * 3.141592653589793 * lowEndHz / sampleRate));
            const float makeupDb = -12.0f + std::clamp (makeupValue, 0.0f, 100.0f) * 0.24f;
            const float mix = std::clamp (mixValue, 0.0f, 100.0f) * 0.01f;

            const float attackCoefficient = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float releaseCoefficient = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            constexpr float kneeWidthDb = 6.0f;
            constexpr float halfKneeDb = kneeWidthDb * 0.5f;
            const float compressionSlope = 1.0f - 1.0f / ratio;
            const float makeupGain = decibelsToGain (makeupDb);

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                detectorHpfState += hpfCoeff * (input - detectorHpfState);
                const float highPassed = input - detectorHpfState;
                const float magnitude = std::abs (highPassed);
                const float detectorCoefficient = magnitude > envelope
                    ? attackCoefficient
                    : releaseCoefficient;
                envelope += detectorCoefficient * (magnitude - envelope);

                const float detectorDb = 20.0f * std::log10 (std::max (envelope, 1.0e-7f));
                const float overThresholdDb = detectorDb - thresholdDb;
                float gainReductionDb = 0.0f;

                if (overThresholdDb >= halfKneeDb)
                {
                    gainReductionDb = overThresholdDb * compressionSlope;
                }
                else if (overThresholdDb > -halfKneeDb)
                {
                    const float kneePosition = overThresholdDb + halfKneeDb;
                    gainReductionDb = (kneePosition * kneePosition / (2.0f * kneeWidthDb))
                                      * compressionSlope;
                }

                                maximumReductionDb = std::max (maximumReductionDb, gainReductionDb);

                const float compressed = input
                    * decibelsToGain (-gainReductionDb)
                    * makeupGain;
                data[i] = input + (compressed - input) * mix;
            }

            blockGainReductionDb = maximumReductionDb;
        }

        float gainReductionDb() const
        {
            return blockGainReductionDb;
        }

    private:
        double sampleRate = 48000.0;
        float envelope = 0.0f;
        float detectorHpfState = 0.0f;
        float maximumReductionDb = 0.0f;
        float blockGainReductionDb = 0.0f;

    };

    //==============================================================================
    /* MXR Dyna Comp-style vintage OTA compressor.
     *
     * Two RMS detector time constants are blended for the Dyna Comp's squash
     * and sustain. Sustain sets both threshold and ratio, Pick Attack sets the
     * detector attack, Tone shapes the top end, Color adds gentle saturation,
     * Level sets makeup gain and Blend mixes in the dry signal. Original code
     * model, not affiliated with MXR.
     */
    class VintageCompressor
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            fastPower = 0.0f;
            slowPower = 0.0f;
            appliedGainDb = 0.0f;
            maximumReductionDb = 0.0f;
            blockGainReductionDb = 0.0f;
            toneState = 0.0f;
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float ratioValue,
                      float attackValue, float releaseValue,
                      float makeupValue, float mixValue)
        {
            const float sustain = std::clamp (thresholdValue, 0.0f, 100.0f);
            const float thresholdDb = -42.0f + sustain * 0.36f;
            const float ratio = 2.0f + sustain * 0.08f;
            const float attackMs = 0.5f
                + std::clamp (ratioValue, 0.0f, 100.0f) * 0.30f;
            const float toneCutoffHz = 1200.0f
                + std::clamp (attackValue, 0.0f, 100.0f) * 68.0f;
            const float toneAlpha = (float) (1.0 - std::exp (
                -2.0 * 3.14159265358979323846 * toneCutoffHz / sampleRate));
            const float colorAmount = std::clamp (releaseValue, 0.0f, 100.0f) * 0.01f;
            const float makeupDb = -12.0f + std::clamp (makeupValue, 0.0f, 100.0f) * 0.24f;
            const float mix = std::clamp (mixValue, 0.0f, 100.0f) * 0.01f;

            const float attackCoefficient = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float fastReleaseCoefficient = onePoleCoefficient (sampleRate, 0.000160);
            const float slowReleaseCoefficient = onePoleCoefficient (sampleRate, 0.000512);
            const float gainAttackCoefficient = onePoleCoefficient (sampleRate, 0.0035);
            const float gainReleaseCoefficient = onePoleCoefficient (sampleRate, 0.000192);

            constexpr float kneeWidthDb = 9.0f;
            constexpr float halfKneeDb = kneeWidthDb * 0.5f;
            const float saturationDrive = 1.0f + colorAmount * 8.0f;
            const float compressionSlope = 1.0f - 1.0f / ratio;
            const float makeupGain = decibelsToGain (makeupDb);

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                const float inputPower = input * input;

                const float fastCoefficient = inputPower > fastPower
                    ? attackCoefficient
                    : fastReleaseCoefficient;
                const float slowCoefficient = inputPower > slowPower
                    ? attackCoefficient
                    : slowReleaseCoefficient;

                fastPower += fastCoefficient * (inputPower - fastPower);
                slowPower += slowCoefficient * (inputPower - slowPower);

                // A blended RMS estimate gives the slow path more influence
                // as the note decays, so release naturally depends on program.
                const float detectorPower = std::max (0.72f * fastPower + 0.28f * slowPower,
                                                       1.0e-12f);
                const float detectorDb = 10.0f * std::log10 (detectorPower);
                const float overThresholdDb = detectorDb - thresholdDb;
                float gainReductionDb = 0.0f;

                if (overThresholdDb >= halfKneeDb)
                {
                    gainReductionDb = overThresholdDb * compressionSlope;
                }
                else if (overThresholdDb > -halfKneeDb)
                {
                    const float kneePosition = overThresholdDb + halfKneeDb;
                    gainReductionDb = (kneePosition * kneePosition / (2.0f * kneeWidthDb))
                                      * compressionSlope;
                }

                const float targetGainDb = -gainReductionDb;
                const float gainCoefficient = targetGainDb < appliedGainDb
                    ? gainAttackCoefficient
                    : gainReleaseCoefficient;
                appliedGainDb += gainCoefficient * (targetGainDb - appliedGainDb);

                maximumReductionDb = std::max (maximumReductionDb, gainReductionDb);

                const float compressed = input
                    * decibelsToGain (appliedGainDb)
                    * makeupGain;

                // Dyna Comp-style colour: unity-gain saturation then a tone roll-off.
                const float warm = std::tanh (compressed * saturationDrive) / saturationDrive;
                toneState += toneAlpha * (warm - toneState);
                data[i] = input + (toneState - input) * mix;
            }

            blockGainReductionDb = maximumReductionDb;
        }

        float gainReductionDb() const
        {
            return blockGainReductionDb;
        }

    private:
        double sampleRate = 48000.0;
        float fastPower = 0.0f;
        float slowPower = 0.0f;
        float appliedGainDb = 0.0f;
        float maximumReductionDb = 0.0f;
        float blockGainReductionDb = 0.0f;
        float toneState = 0.0f;
    };

    //==============================================================================
    /* MXR M76 Studio Compressor-style VCA peak compressor.
     *
     * A fast rectified-peak envelope, narrow knee and separately smoothed VCA
     * control signal clamp pick transients before the drive stages. Clamp sets
     * threshold and ratio, Punch sets attack, Snap sets release, Max Reduction
     * caps gain reduction, Detector HPF filters the detector and Output sets
     * makeup gain. Original code model, not affiliated with MXR.
     */
    class VCACompressor
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            peakEnvelope = 0.0f;
            detectorHpfState = 0.0f;
            appliedGainDb = 0.0f;
            maximumReductionDb = 0.0f;
            blockGainReductionDb = 0.0f;
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float ratioValue,
                      float attackValue, float releaseValue,
                      float makeupValue, float mixValue)
        {
            const float clampAmount = std::clamp (thresholdValue, 0.0f, 100.0f);
            const float thresholdDb = -6.0f - clampAmount * 0.40f;
            const float ratio = 1.5f + clampAmount * 0.16f;
            const float attackMs = 0.05f
                + std::clamp (ratioValue, 0.0f, 100.0f) * 0.0295f;
            const float releaseMs = 5.0f
                + std::clamp (attackValue, 0.0f, 100.0f) * 2.95f;
            const float maxReductionDb = std::clamp (releaseValue, 0.0f, 100.0f) * 0.14f;
            const float detectorHpfHz = std::clamp (makeupValue, 0.0f, 100.0f) < 1.0f
                ? 0.0f : 20.0f + std::clamp (makeupValue, 0.0f, 100.0f) * 2.8f;
            const float hpfCoeff = detectorHpfHz <= 0.0f ? 0.0f :
                (float) (1.0 - std::exp (-2.0 * 3.141592653589793 * detectorHpfHz / sampleRate));
            const float makeupDb = -12.0f + std::clamp (mixValue, 0.0f, 100.0f) * 0.24f;

            const float detectorAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float detectorRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const float gainAttack = onePoleCoefficient (
                sampleRate, std::max (0.00015f, attackMs * 0.0005f));
            const float gainRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            constexpr float kneeWidthDb = 2.0f;
            constexpr float halfKneeDb = kneeWidthDb * 0.5f;
            const float compressionSlope = 1.0f - 1.0f / ratio;
            const float makeupGain = decibelsToGain (makeupDb);

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                detectorHpfState += hpfCoeff * (input - detectorHpfState);
                const float highPassed = hpfCoeff > 0.0f ? (input - detectorHpfState) : input;
                const float magnitude = std::abs (highPassed);

                // Fast peak detector follows pick transients rather than the
                // dual-time-constant RMS averaging used by Vintage Compressor.
                const float detectorCoefficient = magnitude > peakEnvelope
                    ? detectorAttack
                    : detectorRelease;
                peakEnvelope += detectorCoefficient * (magnitude - peakEnvelope);

                const float detectorDb = 20.0f
                    * std::log10 (std::max (peakEnvelope, 1.0e-7f));
                const float overThresholdDb = detectorDb - thresholdDb;
                float gainReductionDb = 0.0f;

                if (overThresholdDb >= halfKneeDb)
                {
                    gainReductionDb = overThresholdDb * compressionSlope;
                }
                else if (overThresholdDb > -halfKneeDb)
                {
                    const float kneePosition = overThresholdDb + halfKneeDb;
                    gainReductionDb = (kneePosition * kneePosition / (2.0f * kneeWidthDb))
                                      * compressionSlope;
                }

                float limitedReductionDb = gainReductionDb;
                if (limitedReductionDb > maxReductionDb)
                    limitedReductionDb = maxReductionDb;

                maximumReductionDb = std::max (maximumReductionDb, limitedReductionDb);

                const float targetGainDb = -limitedReductionDb;
                const float gainCoefficient = targetGainDb < appliedGainDb
                    ? gainAttack
                    : gainRelease;
                appliedGainDb += gainCoefficient * (targetGainDb - appliedGainDb);

                const float compressed = input
                    * decibelsToGain (appliedGainDb)
                    * makeupGain;
                data[i] = compressed;
            }

            blockGainReductionDb = maximumReductionDb;
        }

        float gainReductionDb() const
        {
            return blockGainReductionDb;
        }

    private:
        double sampleRate = 48000.0;
        float peakEnvelope = 0.0f;
        float detectorHpfState = 0.0f;
        float appliedGainDb = 0.0f;
        float maximumReductionDb = 0.0f;
        float blockGainReductionDb = 0.0f;
    };

    // Need gainReductionDb method in public section; add via separate edit below.
    //==============================================================================
    /* Effectrode PC-2A Tube Compressor-style tube compressor.
     *
     * The ratio rises gradually with signal above threshold, and fast/slow RMS
     * paths give programme-dependent recovery. Input Drive is the tube input
     * stage, Bias shifts the transfer curve, Density sets ratio and attack,
     * Bloom sets release, Harmonics blends the saturated signal and Output sets
     * the level. Original code model, not affiliated with Effectrode.
     */
    class TubeCompressor
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            fastPower = 0.0f;
            slowPower = 0.0f;
            appliedGainDb = 0.0f;
            maximumReductionDb = 0.0f;
            blockGainReductionDb = 0.0f;
        }

        void process (float* data, int numSamples,
                      float inputDriveValue, float biasValue,
                      float densityValue, float bloomValue,
                      float harmonicsValue, float outputValue)
        {
            // Input Drive is a real pre-compression gain stage, not a threshold
            // control. The detector follows the driven signal just like the
            // audio path, while the fixed knee keeps the six-control UI honest.
            const float inputDriveDb = -6.0f
                + std::clamp (inputDriveValue, 0.0f, 100.0f) * 0.24f;
            const float inputDriveGain = decibelsToGain (inputDriveDb);
            constexpr float thresholdDb = -27.0f;
            const float tubeBias = (std::clamp (biasValue, 0.0f, 100.0f) - 50.0f) * 0.015f;
            const float density = std::clamp (densityValue, 0.0f, 100.0f);
            const float baseRatio = 1.25f + density * 0.035f;
            const float attackMs = 2.0f + density * 0.48f;
            const float releaseMs = 50.0f
                + std::clamp (bloomValue, 0.0f, 100.0f) * 14.5f;
            const float harmonicsMix = std::clamp (harmonicsValue, 0.0f, 100.0f) * 0.01f;
            const float outputGain = decibelsToGain (
                -18.0f + std::clamp (outputValue, 0.0f, 100.0f) * 0.30f);

            const float detectorAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float fastRelease = onePoleCoefficient (sampleRate, releaseMs * 0.00055);
            const float slowRelease = onePoleCoefficient (sampleRate, releaseMs * 0.0018);
            const float slowAttack = onePoleCoefficient (sampleRate, 0.080);
            const float gainAttack = onePoleCoefficient (sampleRate, attackMs * 0.0008);
            constexpr float kneeWidthDb = 8.0f;
            constexpr float halfKneeDb = kneeWidthDb * 0.5f;

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                const float drivenInput = input * inputDriveGain;
                const float inputPower = drivenInput * drivenInput;

                const float fastCoefficient = inputPower > fastPower
                    ? detectorAttack
                    : fastRelease;
                const float slowCoefficient = inputPower > slowPower
                    ? slowAttack
                    : slowRelease;

                fastPower += fastCoefficient * (inputPower - fastPower);
                slowPower += slowCoefficient * (inputPower - slowPower);

                const float detectorPower = std::max (
                    0.68f * fastPower + 0.32f * slowPower, 1.0e-12f);
                const float detectorDb = 10.0f * std::log10 (detectorPower);
                const float overThresholdDb = detectorDb - thresholdDb;

                // A variable-mu-inspired curve: ratio increases as the signal
                // moves further above threshold, remaining smooth at the knee.
                const float programmeOverDb = std::clamp (overThresholdDb, 0.0f, 16.0f);
                const float ratio = baseRatio + programmeOverDb * 0.075f;
                const float compressionSlope = 1.0f - 1.0f / ratio;
                float gainReductionDb = 0.0f;

                if (overThresholdDb >= halfKneeDb)
                {
                    gainReductionDb = overThresholdDb * compressionSlope;
                }
                else if (overThresholdDb > -halfKneeDb)
                {
                    const float kneePosition = overThresholdDb + halfKneeDb;
                    gainReductionDb = (kneePosition * kneePosition
                                       / (2.0f * kneeWidthDb)) * compressionSlope;
                }

                maximumReductionDb = std::max (maximumReductionDb, gainReductionDb);

                const float targetGainDb = -gainReductionDb;

                // The slow/fast ratio estimates programme density. Sustained
                // energy lengthens release; isolated peaks recover more quickly.
                const float programmeDensity = std::clamp (
                    slowPower / std::max (fastPower, 1.0e-12f), 0.0f, 1.0f);
                const float programReleaseMs = releaseMs
                    * (0.70f + 0.90f * programmeDensity);
                const float gainRelease = onePoleCoefficient (
                    sampleRate, programReleaseMs * 0.001);
                const float gainCoefficient = targetGainDb < appliedGainDb
                    ? gainAttack
                    : gainRelease;
                appliedGainDb += gainCoefficient * (targetGainDb - appliedGainDb);

                const float reduction = std::clamp (-appliedGainDb / 18.0f, 0.0f, 1.0f);
                // Bias shifts the transfer curve; Harmonics controls how much of
                // the stronger even/odd saturation is blended into the dry path.
                const float saturationDrive = 1.4f + reduction * 0.65f + harmonicsMix * 8.0f;
                const float biasOutput = std::tanh (tubeBias * saturationDrive);
                const float smallSignalSlope = std::max (
                    saturationDrive * (1.0f - biasOutput * biasOutput), 1.0e-4f);

                const float compressed = drivenInput
                    * decibelsToGain (appliedGainDb) * outputGain;
                const float saturated = (std::tanh (
                    (compressed + tubeBias) * saturationDrive) - biasOutput)
                    / smallSignalSlope;

                data[i] = compressed + (saturated - compressed) * harmonicsMix;
            }

            blockGainReductionDb = maximumReductionDb;
        }

        float gainReductionDb() const
        {
            return blockGainReductionDb;
        }

    private:
        double sampleRate = 48000.0;
        float fastPower = 0.0f;
        float slowPower = 0.0f;
        float appliedGainDb = 0.0f;
        float maximumReductionDb = 0.0f;
        float blockGainReductionDb = 0.0f;
    };

    //==============================================================================
    /* Ibanez Tube Screamer TS808-style overdrive: a pre-emphasis stage feeds
     * an asymmetric diode-feedback soft clip, then the Tone control rolls off
     * the top end. Original code model, not affiliated with Ibanez. */
    class Drive
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (
                1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            reset();
        }

        void reset()
        {
            if (oversampling != nullptr)
                oversampling->reset();
            lowState = 0.0f;
            midState = 0.0f;
            toneState = 0.0f;
        }

        void process (float* data, int numSamples, float gainValue, float toneValue, float levelValue, float midPushValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto upsampled = oversampling->processSamplesUp (block);
            float* samples = upsampled.getChannelPointer (0);
            const int count = (int) upsampled.getNumSamples();
            const double rate = sampleRate * 2.0;

            // TS808: the feedback loop rolls off lows near 120 Hz, the diode
            // feedback stage clips softly and asymmetrically, and the 720 Hz
            // mid region is pushed forward. The Tone control is a low-pass
            // filter that opens from roughly 650 Hz to 7 kHz.
            const float preGain = 1.60f + std::clamp (gainValue, 0.0f, 100.0f) * 0.260f;
            const float midPush = std::clamp (midPushValue, 0.0f, 100.0f) / 100.0f;
            const float midGain = 0.65f + midPush * 1.05f;
            const float bassKeep = 0.55f - midPush * 0.40f;
            const float preAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 120.0 / rate));
            const float midAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 900.0 / rate));
            const float toneCutoff = 650.0f + std::clamp (toneValue, 0.0f, 100.0f) * 67.0f;
            const float toneAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * toneCutoff / rate));
            const float outputGain = 0.08f * std::pow (10.0f, std::clamp (levelValue, 0.0f, 100.0f) / 100.0f * 0.90f);

            for (int i = 0; i < count; ++i)
            {
                const float input = samples[i];
                lowState += preAlpha * (input - lowState);
                midState += midAlpha * (input - midState);
                const float midBand = midState - lowState;
                const float preEmphasised = ((input - lowState) * midGain + lowState * bassKeep
                                             + midBand * midPush * 1.15f) * preGain;
                const float clipped = preEmphasised >= 0.0f
                    ? std::tanh (preEmphasised * 1.20f)
                    : std::tanh (preEmphasised * 0.90f) * 1.06f;
                toneState += toneAlpha * (clipped - toneState);
                samples[i] = limitDriveOutput (toneState * outputGain);
            }

            oversampling->processSamplesDown (block);
            for (int i = 0; i < numSamples; ++i)
                data[i] = limitDriveOutput (data[i]);
        }

    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float lowState = 0.0f;
        float midState = 0.0f;
        float toneState = 0.0f;
    };

    //==============================================================================
    /* Klon Centaur-style overdrive: a clean buffered path mixes with a diode
     * clipped path, followed by a treble shelf. Gain, clean blend and headroom
     * control the clipping, and output sets the level. Original code model, not
     * affiliated with Klon or Bill Finnegan. */
    class GoldDrive
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            reset();
        }
        void reset()
        {
            if (oversampling) oversampling->reset();
            lowState = 0.0f;
        }
        void process (float* data, int numSamples, float gainValue, float trebleValue, float outputValue, float cleanBlendValue, float headroomValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto up = oversampling->processSamplesUp (block);
            float* s = up.getChannelPointer (0);
            const int count = (int) up.getNumSamples();
            const double rate = sampleRate * 2.0;

            const float gain = 1.0f + std::clamp (gainValue, 0.0f, 100.0f) * 0.300f;
            const float trebleGain = 0.25f + std::clamp (trebleValue, 0.0f, 100.0f) / 100.0f * 2.00f;
            const float outGain = 0.09f * std::pow (10.0f, std::clamp (outputValue, 0.0f, 100.0f) / 100.0f * 1.20f);
            const float blend = std::clamp (cleanBlendValue, 0.0f, 100.0f) / 100.0f;
            const float headroom = std::clamp (headroomValue, 0.0f, 100.0f) / 100.0f;
            const float clipCeiling = 0.10f + headroom * 1.05f;
            const float lowAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 1400.0 / rate));

            for (int i = 0; i < count; ++i)
            {
                const float dry = s[i];
                const float clipped = clipCeiling * std::tanh (dry * gain / clipCeiling);
                const float mixed = dry * (1.0f - blend) + clipped * blend;
                lowState += lowAlpha * (mixed - lowState);
                const float shaped = lowState + (mixed - lowState) * trebleGain;
                s[i] = limitDriveOutput (shaped * outGain);
            }
            oversampling->processSamplesDown (block);
            for (int i = 0; i < numSamples; ++i)
                data[i] = limitDriveOutput (data[i]);
        }
    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float lowState = 0.0f;
    };

    //==============================================================================
    /* Paul Cochrane Timmy-style transparent overdrive: op-amp soft clipping
     * with selectable clipping shape, treble cut and presence lift. Original
     * code model, not affiliated with Paul Cochrane. */
    class TimmyDrive
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            reset();
        }
        void reset()
        {
            if (oversampling) oversampling->reset();
            toneState = 0.0f;
            presenceState = 0.0f;
        }
        void process (float* data, int numSamples, float driveValue, float toneValue, float presenceValue, float clippingValue, float levelValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto up = oversampling->processSamplesUp (block);
            float* s = up.getChannelPointer (0);
            const int count = (int) up.getNumSamples();
            const double rate = sampleRate * 2.0;

            const float drive = 1.0f + std::clamp (driveValue, 0.0f, 100.0f) * 0.16f;
            const float cutoff = 900.0f + std::clamp (toneValue, 0.0f, 100.0f) * 72.0f;
            const float toneAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * cutoff / rate));
            const float presenceGain = 0.45f + std::clamp (presenceValue, 0.0f, 100.0f) / 100.0f * 1.10f;
            const float presenceAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 1800.0 / rate));
            const float level = 0.10f * std::pow (10.0f, std::clamp (levelValue, 0.0f, 100.0f) / 100.0f * 0.90f);
            const int mode = clippingValue < 33.33f ? 0 : (clippingValue < 66.67f ? 1 : 2);

            for (int i = 0; i < count; ++i)
            {
                const float x = s[i] * drive;
                float y;
                if (mode == 0)
                    y = x / (1.0f + std::abs (x));
                else if (mode == 1)
                    y = std::tanh (x * 1.15f);
                else
                    y = x >= 0.0f ? std::tanh (x * 1.65f) : std::tanh (x * 0.95f) * 0.92f;

                presenceState += presenceAlpha * (y - presenceState);
                y = presenceState + (y - presenceState) * presenceGain;
                toneState += toneAlpha * (y - toneState);
                s[i] = limitDriveOutput (toneState * level);
            }
            oversampling->processSamplesDown (block);
            for (int i = 0; i < numSamples; ++i)
                data[i] = limitDriveOutput (data[i]);
        }
    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float toneState = 0.0f;
        float presenceState = 0.0f;
    };

    //==============================================================================
    /* Pro Co RAT 2-style distortion: high gain into diode clipping, followed
     * by the RAT's low-pass Filter control. Turning Filter up makes the sound
     * darker. Original code model, not affiliated with Pro Co. */
    class RatDrive
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            reset();
        }
        void reset()
        {
            if (oversampling) oversampling->reset();
            toneState = 0.0f;
        }
        void process (float* data, int numSamples, float distortionValue, float filterValue, float volumeValue, float clippingValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto up = oversampling->processSamplesUp (block);
            float* s = up.getChannelPointer (0);
            const int count = (int) up.getNumSamples();
            const double rate = sampleRate * 2.0;

            const float dist = 1.0f + std::clamp (distortionValue, 0.0f, 100.0f) * 0.45f;
            const float filter = std::clamp (filterValue, 0.0f, 100.0f) / 100.0f;
            const float filterCutoff = 9000.0f * std::pow (0.055f, filter);
            const float filterAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * filterCutoff / rate));
            const float vol = 0.09f * std::pow (10.0f, std::clamp (volumeValue, 0.0f, 100.0f) / 100.0f * 0.90f);

            for (int i = 0; i < count; ++i)
            {
                float x = s[i] * dist;
                if (clippingValue < 33.33f)
                    x = 0.55f * std::tanh (x / 0.55f);
                else if (clippingValue < 66.67f)
                    x = 0.70f * std::tanh (x / 0.70f) + 0.09f * std::tanh (x * 0.45f);
                else
                    x = 1.25f * std::tanh (x / 1.25f);
                toneState += filterAlpha * (x - toneState);
                s[i] = limitDriveOutput (toneState * vol);
            }
            oversampling->processSamplesDown (block);
            for (int i = 0; i < numSamples; ++i)
                data[i] = limitDriveOutput (data[i]);
        }
    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float toneState = 0.0f;
    };

    //==============================================================================
    /* Dallas Arbiter Fuzz Face-style fuzz: two-transistor style feedback
     * clipping with a bias control, guitar-volume cleanup and a tone roll-off.
     * Original code model, not affiliated with Dunlop or Dallas Arbiter. */
    class VintageFuzzDrive
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            reset();
        }
        void reset()
        {
            if (oversampling) oversampling->reset();
            toneState = 0.0f;
            dcState = 0.0f;
        }
        void process (float* data, int numSamples, float fuzzValue, float toneValue, float volumeValue, float biasValue, float cleanupValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto up = oversampling->processSamplesUp (block);
            float* s = up.getChannelPointer (0);
            const int count = (int) up.getNumSamples();
            const double rate = sampleRate * 2.0;

            const float fuzz = 0.80f + std::clamp (fuzzValue, 0.0f, 100.0f) * 0.34f;
            const float cutoff = 800.0f + std::clamp (toneValue, 0.0f, 100.0f) * 75.0f;
            const float toneAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * cutoff / rate));
            const float vol = 0.055f * std::pow (10.0f, std::clamp (volumeValue, 0.0f, 100.0f) / 100.0f * 0.90f);
            const float cleanup = 1.0f - std::clamp (cleanupValue, 0.0f, 100.0f) / 100.0f * 0.80f;
            const float bias = (std::clamp (biasValue, 0.0f, 100.0f) / 100.0f - 0.5f) * 1.20f;
            const float dcAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 25.0 / rate));

            for (int i = 0; i < count; ++i)
            {
                const float driven = s[i] * fuzz * cleanup;
                // Two-transistor feedback clip: the first stage sets the bias
                // and asymmetry, the second adds gain and sustain. The 25 Hz
                // output coupling removes the bias DC shift.
                const float first = std::tanh (driven + bias);
                const float second = std::tanh (first * (1.15f + fuzz * 0.06f) - bias * 0.20f);
                dcState += dcAlpha * (second - dcState);
                const float y = second - dcState;
                toneState += toneAlpha * (y - toneState);
                s[i] = limitDriveOutput (toneState * vol);
            }
            oversampling->processSamplesDown (block);
            for (int i = 0; i < numSamples; ++i)
                data[i] = limitDriveOutput (data[i]);
        }
    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float toneState = 0.0f;
        float dcState = 0.0f;
    };

    //==============================================================================
    /* Electro-Harmonix Big Muff Pi-style fuzz: two cascaded clipping stages
     * into the Big Muff tone stack, with a mid scoop. Sustain sets the gain,
     * Compression sets the interstage drive and Texture adds edge. Original
     * code model, not affiliated with Electro-Harmonix. */
    class SustainFuzzDrive
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            reset();
        }
        void reset()
        {
            if (oversampling) oversampling->reset();
            lowState = 0.0f;
            highState = 0.0f;
        }
        void process (float* data, int numSamples, float sustainValue, float toneValue, float compressionValue, float textureValue, float levelValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto up = oversampling->processSamplesUp (block);
            float* s = up.getChannelPointer (0);
            const int count = (int) up.getNumSamples();
            const double rate = sampleRate * 2.0;

            const float sustain = std::clamp (sustainValue, 0.0f, 100.0f) / 100.0f;
            const float comp = std::clamp (compressionValue, 0.0f, 100.0f) / 100.0f;
            const float texture = std::clamp (textureValue, 0.0f, 100.0f) / 100.0f;
            const float firstGain = (1.0f + sustain * 15.0f) * (0.80f + comp * 0.55f);
            const float secondGain = (1.0f + sustain * 9.0f) * (0.80f + comp * 0.55f);
            const float lowAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 400.0 / rate));
            const float highAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 1400.0 / rate));
            const float tone = std::clamp (toneValue, 0.0f, 100.0f) / 100.0f;
            // Big Muff tone stack: a low-pass and high-pass mix with a mid
            // scoop between them.
            const float bassGain = 0.08f + (1.0f - tone) * 1.20f;
            const float trebleGain = 0.08f + tone * 1.35f;
            const float level = 0.06f * std::pow (10.0f, std::clamp (levelValue, 0.0f, 100.0f) / 100.0f * 0.90f);

            for (int i = 0; i < count; ++i)
            {
                float y = std::tanh (s[i] * firstGain);
                const float hard = std::clamp (y * (2.0f + texture * 4.0f), -1.0f, 1.0f);
                y = y * (1.0f - texture * 0.75f) + hard * (texture * 0.75f);
                y = std::tanh (y * secondGain);

                lowState += lowAlpha * (y - lowState);
                highState += highAlpha * (y - highState);
                const float bass = lowState;
                const float treble = y - highState;
                s[i] = limitDriveOutput ((bass * bassGain + treble * trebleGain) * level);
            }
            oversampling->processSamplesDown (block);
            for (int i = 0; i < numSamples; ++i)
                data[i] = limitDriveOutput (data[i]);
        }
    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float lowState = 0.0f;
        float highState = 0.0f;
    };

    //==============================================================================
    /* Xotic RC Booster-style clean boost: an op-amp gain stage with bass and
     * treble shelves, a headroom ceiling and output level. Original code model,
     * not affiliated with Xotic. */
    class CleanBoosterDrive
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            reset();
        }
        void reset()
        {
            if (oversampling) oversampling->reset();
            lowState = 0.0f;
            highState = 0.0f;
        }
        void process (float* data, int numSamples, float boostValue, float bassValue, float trebleValue, float headroomValue, float outputValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto up = oversampling->processSamplesUp (block);
            float* s = up.getChannelPointer (0);
            const int count = (int) up.getNumSamples();
            const double rate = sampleRate * 2.0;

            const float boostGain = decibelsToGain (std::clamp (boostValue, 0.0f, 100.0f) / 100.0f * 20.0f);
            const float bassGain = decibelsToGain ((std::clamp (bassValue, 0.0f, 100.0f) - 50.0f) / 50.0f * 15.0f);
            const float trebleGain = decibelsToGain ((std::clamp (trebleValue, 0.0f, 100.0f) - 50.0f) / 50.0f * 15.0f);
            const float clipCeiling = 0.20f + std::clamp (headroomValue, 0.0f, 100.0f) / 100.0f * 1.80f;
            const float outGain = decibelsToGain ((std::clamp (outputValue, 0.0f, 100.0f) - 50.0f) / 50.0f * 9.0f);
            const float lowAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 100.0 / rate));
            const float highAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 4000.0 / rate));

            for (int i = 0; i < count; ++i)
            {
                float x = s[i] * boostGain;
                lowState += lowAlpha * (x - lowState);
                x = lowState * bassGain + (x - lowState);
                highState += highAlpha * (x - highState);
                x = highState + (x - highState) * trebleGain;
                x = clipCeiling * std::tanh (x / clipCeiling);
                s[i] = limitDriveOutput (x * outGain);
            }
            oversampling->processSamplesDown (block);
            for (int i = 0; i < numSamples; ++i)
                data[i] = limitDriveOutput (data[i]);
        }
    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float lowState = 0.0f;
        float highState = 0.0f;
    };

    //==============================================================================
    /* Fender Twin Reverb-style clean amp: high headroom with a gentle tube
     * stage, scooped Fender tone stack and a bright switch that lifts treble and
     * presence. Also the fallback when a .nam file will not load. Original code
     * model, not affiliated with Fender. */
    class CleanAmp
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (
                1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            low120 = mid750 = high6000 = 0.0f;
            reset();
        }

        void reset()
        {
            if (oversampling != nullptr)
                oversampling->reset();
            low120 = mid750 = high6000 = 0.0f;
        }

        void process (float* data, int numSamples,
                      float gainValue, float bassValue, float midValue,
                      float trebleValue, float presenceValue, float brightValue,
                      float levelValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto upsampled = oversampling->processSamplesUp (block);
            float* samples = upsampled.getChannelPointer (0);
            const int count = (int) upsampled.getNumSamples();

            const double rate = sampleRate * 2.0;
            const float a120 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 120.0 / rate));
            const float a750 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 750.0 / rate));
            const float a6000 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 6000.0 / rate));

            const auto dbGain = [] (float value)
            {
                return decibelsToGain ((std::clamp (value, 0.0f, 100.0f) - 50.0f) * 0.24f);
            };

            const float bright = std::clamp (brightValue, 0.0f, 100.0f) * 0.01f;
            const float bassGain = dbGain (bassValue) * 1.05f;
            const float midGain = dbGain (midValue) * 0.82f;
            const float trebleGain = dbGain (trebleValue) * (1.0f + bright * 1.10f);
            const float presenceGain = dbGain (presenceValue) * (1.0f + bright * 0.90f);
            // High-headroom tube stage: the Twin stays clean at low Gain and
            // only reaches gentle compression high on the dial.
            const float inputGain = 0.55f + std::clamp (gainValue, 0.0f, 100.0f) * 0.038f;
            const float outputGain = std::clamp (levelValue, 0.0f, 100.0f) / 65.0f;

            for (int i = 0; i < count; ++i)
            {
                const float x = samples[i] * inputGain;
                const float driven = std::tanh (x * 0.85f) + 0.025f * std::tanh (x * 2.0f);
                low120 += a120 * (driven - low120);
                mid750 += a750 * (driven - mid750);
                high6000 += a6000 * (driven - high6000);

                const float lowBand = low120;
                const float midBand = mid750 - low120;
                const float trebleBand = high6000 - mid750;
                const float presenceBand = driven - high6000;
                samples[i] = (lowBand * bassGain + midBand * midGain
                              + trebleBand * trebleGain + presenceBand * presenceGain)
                             * 0.85f * outputGain;
            }

            oversampling->processSamplesDown (block);
        }

    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float low120 = 0.0f, mid750 = 0.0f, high6000 = 0.0f;
    };

    //==============================================================================
    /* Matchless DC-30-style edge-of-breakup amp: EL84 asymmetric clipping,
     * chimey top end and a dynamic power-supply sag compressor. Original code
     * model, not affiliated with Matchless. */
    class GritAmp
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            low120 = mid750 = high6000 = 0.0f;
            sagEnvelope = 0.0f;
            reset();
        }
        void reset()
        {
            if (oversampling != nullptr) oversampling->reset();
            low120 = mid750 = high6000 = 0.0f;
            sagEnvelope = 0.0f;
        }
        void process (float* data, int numSamples,
                      float gainValue, float bassValue, float midValue,
                      float trebleValue, float presenceValue,
                      float sagValue, float breakupValue, float levelValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto upsampled = oversampling->processSamplesUp (block);
            float* samples = upsampled.getChannelPointer (0);
            const int count = (int) upsampled.getNumSamples();
            const double rate = sampleRate * 2.0;
            const float a120 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 120.0 / rate));
            const float a750 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 750.0 / rate));
            const float a6000 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 6000.0 / rate));
            const auto dbGain = [] (float value) { return decibelsToGain ((std::clamp (value, 0.0f, 100.0f) - 50.0f) * 0.24f); };
            const float bassGain = dbGain (bassValue) * 1.02f;
            const float midGain = dbGain (midValue) * 0.94f;
            const float trebleGain = dbGain (trebleValue) * 1.08f;
            const float presenceGain = dbGain (presenceValue) * 1.04f;
            const float breakup = std::clamp (breakupValue, 0.0f, 100.0f) * 0.01f;
            const float breakupDrive = 1.0f + breakup * 1.60f;
            const float inputGain = 0.70f + std::clamp (gainValue, 0.0f, 100.0f) * 0.045f;
            const float sagAmount = std::clamp (sagValue, 0.0f, 100.0f) * 0.01f;
            const float sagAttack = onePoleCoefficient (rate, 0.005);
            const float sagRelease = onePoleCoefficient (rate, 0.150);
            const float outputGain = std::clamp (levelValue, 0.0f, 100.0f) / 65.0f;
            for (int i = 0; i < count; ++i)
            {
                const float x = samples[i] * inputGain * breakupDrive;
                // EL84 asymmetrical clipping gives the Matchless its chime
                // and softer edge on the negative half-wave.
                const float clipped = x >= 0.0f
                    ? std::tanh (x * 1.10f)
                    : std::tanh (x * 0.78f) * 0.90f;
                const float magnitude = std::abs (clipped);
                const float sagCoefficient = magnitude > sagEnvelope ? sagAttack : sagRelease;
                sagEnvelope += sagCoefficient * (magnitude - sagEnvelope);
                const float driven = clipped / (1.0f + sagAmount * sagEnvelope * 2.5f);
                low120 += a120 * (driven - low120);
                mid750 += a750 * (driven - mid750);
                high6000 += a6000 * (driven - high6000);
                const float lowBand = low120;
                const float midBand = mid750 - low120;
                const float trebleBand = high6000 - mid750;
                const float presenceBand = driven - high6000;
                samples[i] = (lowBand * bassGain + midBand * midGain
                              + trebleBand * trebleGain + presenceBand * presenceGain)
                             * 0.85f * outputGain;
            }
            oversampling->processSamplesDown (block);
        }
    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float low120 = 0.0f, mid750 = 0.0f, high6000 = 0.0f, sagEnvelope = 0.0f;
    };

    //==============================================================================
    /* Vox AC30 Top Boost-style overdrive amp: tight low-end cut, mid-focused
     * resonance and asymmetrical EL84 clipping into a chimey tone stack.
     * Original code model, not affiliated with Vox. */
    class ODAmp
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            low120 = mid750 = high6000 = 0.0f;
            tightState = 0.0f;
            reset();
        }
        void reset()
        {
            if (oversampling != nullptr) oversampling->reset();
            low120 = mid750 = high6000 = 0.0f;
            tightState = 0.0f;
        }
        void process (float* data, int numSamples,
                      float gainValue, float bassValue, float midValue,
                      float trebleValue, float presenceValue,
                      float resonanceValue, float tightValue, float levelValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto upsampled = oversampling->processSamplesUp (block);
            float* samples = upsampled.getChannelPointer (0);
            const int count = (int) upsampled.getNumSamples();
            const double rate = sampleRate * 2.0;
            const float a120 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 120.0 / rate));
            const float a750 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 750.0 / rate));
            const float a6000 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 6000.0 / rate));
            const float tightCutoff = 80.0f + std::clamp (tightValue, 0.0f, 100.0f) * 4.0f;
            const float tightAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * tightCutoff / rate));
            const auto dbGain = [] (float value) { return decibelsToGain ((std::clamp (value, 0.0f, 100.0f) - 50.0f) * 0.24f); };
            const float resonanceBoost = 1.0f + std::clamp (resonanceValue, 0.0f, 100.0f) * 0.015f;
            const float bassGain = dbGain (bassValue);
            const float midGain = dbGain (midValue) * resonanceBoost * 1.06f;
            const float trebleGain = dbGain (trebleValue) * 1.04f;
            const float presenceGain = dbGain (presenceValue);
            const float inputGain = 1.3f + std::clamp (gainValue, 0.0f, 100.0f) * 0.065f;
            const float outputGain = std::clamp (levelValue, 0.0f, 100.0f) / 65.0f;
            for (int i = 0; i < count; ++i)
            {
                tightState += tightAlpha * (samples[i] - tightState);
                const float tighted = samples[i] - tightState;
                const float x = tighted * inputGain;
                // Top Boost stage: the bass cut feeds a mid-focused, asymmetric
                // EL84 clip.
                const float stage = x >= 0.0f
                    ? std::tanh (x * 1.12f)
                    : std::tanh (x * 0.74f) * 0.92f;
                const float driven = std::tanh (stage * 1.25f + 0.04f * x);
                low120 += a120 * (driven - low120);
                mid750 += a750 * (driven - mid750);
                high6000 += a6000 * (driven - high6000);
                const float lowBand = low120;
                const float midBand = mid750 - low120;
                const float trebleBand = high6000 - mid750;
                const float presenceBand = driven - high6000;
                samples[i] = (lowBand * bassGain + midBand * midGain
                              + trebleBand * trebleGain + presenceBand * presenceGain)
                             * 0.85f * outputGain;
            }
            oversampling->processSamplesDown (block);
        }
    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float low120 = 0.0f, mid750 = 0.0f, high6000 = 0.0f, tightState = 0.0f;
    };

    //==============================================================================
    /* Soldano SLO-100-style lead amp: cascaded high-gain stages, asymmetric
     * cold clipping, mid-focused resonance and an output lead boost. Original
     * code model, not affiliated with Soldano. */
    class LeadAmp
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            low120 = mid750 = high6000 = 0.0f;
            reset();
        }
        void reset()
        {
            if (oversampling != nullptr) oversampling->reset();
            low120 = mid750 = high6000 = 0.0f;
        }
        void process (float* data, int numSamples,
                      float gainValue, float bassValue, float midValue,
                      float trebleValue, float presenceValue,
                      float resonanceValue, float leadBoostValue, float levelValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto upsampled = oversampling->processSamplesUp (block);
            float* samples = upsampled.getChannelPointer (0);
            const int count = (int) upsampled.getNumSamples();
            const double rate = sampleRate * 2.0;
            const float a120 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 120.0 / rate));
            const float a750 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 750.0 / rate));
            const float a6000 = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 6000.0 / rate));
            const auto dbGain = [] (float value) { return decibelsToGain ((std::clamp (value, 0.0f, 100.0f) - 50.0f) * 0.24f); };
            const float resonanceBoost = 1.0f + std::clamp (resonanceValue, 0.0f, 100.0f) * 0.015f;
            const float bassGain = dbGain (bassValue) * 1.04f;
            const float midGain = dbGain (midValue) * resonanceBoost * 0.92f;
            const float trebleGain = dbGain (trebleValue) * 1.04f;
            const float presenceGain = dbGain (presenceValue);
            const float inputGain = 1.8f + std::clamp (gainValue, 0.0f, 100.0f) * 0.095f;
            const float leadDrive = 1.0f + std::clamp (leadBoostValue, 0.0f, 100.0f) * 0.015f;
            const float leadBoostGain = decibelsToGain (std::clamp (leadBoostValue, 0.0f, 100.0f) * 0.12f);
            const float outputGain = std::clamp (levelValue, 0.0f, 100.0f) / 60.0f * leadBoostGain * 0.12f;
            for (int i = 0; i < count; ++i)
            {
                const float x = samples[i] * inputGain * leadDrive;
                const float stage1 = std::tanh (x);
                const float stage2 = std::tanh (stage1 * 2.40f);
                const float cold = stage2 >= 0.0f
                    ? std::tanh (stage2 * 1.25f)
                    : std::tanh (stage2 * 0.85f) * 0.92f;
                const float driven = std::tanh (cold * 1.50f);
                low120 += a120 * (driven - low120);
                mid750 += a750 * (driven - mid750);
                high6000 += a6000 * (driven - high6000);
                const float lowBand = low120;
                const float midBand = mid750 - low120;
                const float trebleBand = high6000 - mid750;
                const float presenceBand = driven - high6000;
                samples[i] = (lowBand * bassGain + midBand * midGain
                              + trebleBand * trebleGain + presenceBand * presenceGain)
                             * 0.85f * outputGain;
            }
            oversampling->processSamplesDown (block);
        }
    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float low120 = 0.0f, mid750 = 0.0f, high6000 = 0.0f;
    };

    //==============================================================================
    /* Named cabinet with an impulse response: Vox AC30, Fender Deluxe,
     * Marshall 1960 and Orange PPC212V. Each stage convolves the input with its
     * own embedded response, then applies the cabinet tone controls, room mix
     * and microphone balance. Responses and credits are in dsp/cab_irs.h. */
    class IrCab
    {
    public:
        void prepare (double newSampleRate, int newMaxBlockSize,
                      const tc::cab_ir::IrData& newIr, int newVoicing)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            maxBlockSize = std::max (1, newMaxBlockSize);
            ir = &newIr;
            voicing = newVoicing;

            juce::AudioBuffer<float> impulse (1, std::max (1, newIr.length));
            auto* destination = impulse.getWritePointer (0);
            for (int i = 0; i < newIr.length; ++i)
                destination[i] = (float) newIr.samples[i] / 32768.0f;

            convolution.loadImpulseResponse (
                std::move (impulse), sampleRate,
                juce::dsp::Convolution::Stereo::no,
                juce::dsp::Convolution::Trim::no,
                juce::dsp::Convolution::Normalise::yes);
            juce::dsp::ProcessSpec spec { sampleRate, (juce::uint32) maxBlockSize, 2 };
            convolution.prepare (spec);
            reset();
        }

        void reset()
        {
            convolution.reset();
            for (int channel = 0; channel < 2; ++channel)
            {
                lowState[(size_t) channel] = 0.0f;
                highState[(size_t) channel] = 0.0f;
                midState[(size_t) channel] = 0.0f;
                colorState[(size_t) channel] = 0.0f;
                roomState[(size_t) channel] = 0.0f;
                for (int mic = 0; mic < 2; ++mic)
                {
                    micProxState[(size_t) channel][(size_t) mic] = 0.0f;
                    micPosState[(size_t) channel][(size_t) mic] = 0.0f;
                }
            }
        }

        void process (float* left, float* right, int numSamples,
                      float lowCutValue, float highCutValue,
                      float color1Value, float color2Value, float roomValue,
                      float mic1Pos, float mic1Prox, float mic1Level, float mic1Pan,
                      float mic2Pos, float mic2Prox, float mic2Level, float mic2Pan)
        {
            float* channels[2] = { left, right };
            juce::dsp::AudioBlock<float> block (channels, 2, (size_t) numSamples);
            juce::dsp::ProcessContextReplacing<float> context (block);
            convolution.process (context);

            const float lowCutoff = 20.0f + std::clamp (lowCutValue, 0.0f, 100.0f) / 100.0f * 480.0f;
            const float highCutoff = 2000.0f + std::clamp (highCutValue, 0.0f, 100.0f) / 100.0f * 18000.0f;
            const float roomMix = std::clamp (roomValue, 0.0f, 100.0f) / 100.0f * 0.35f;
            const float lowAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * lowCutoff / sampleRate));
            const float highAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * highCutoff / sampleRate));
            const float midAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 2500.0 / sampleRate));

            const float c1 = std::clamp (color1Value, 0.0f, 100.0f) / 100.0f;
            const float c2 = std::clamp (color2Value, 0.0f, 100.0f) / 100.0f;
            const float resonanceFreq = 60.0f + c1 * 120.0f;
            const float resAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * resonanceFreq / sampleRate));
            const float chimeAmount = c1 * 0.90f;
            const float edgeAmount = c2 * 0.85f;
            const float bodyAmount = c1 * 0.70f;
            const float tightAmount = c2;
            const float tightAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * (40.0 + c2 * 600.0) / sampleRate));
            const float resonanceAmount = c1 * 1.05f;
            const float thumpAmount = c2 * 0.80f;
            const float colourAmount = c1 * 0.65f;

            const float micPositions[2] = { mic1Pos, mic2Pos };
            const float micProximities[2] = { mic1Prox, mic2Prox };
            const float micLevelsRaw[2] = { mic1Level, mic2Level };
            const float micPans[2] = { mic1Pan, mic2Pan };
            float micLevels[2] = { 0.0f, 0.0f };
            float micProxAmounts[2] = { 0.0f, 0.0f };
            float micPosAlphas[2] = { 0.0f, 0.0f };
            float micPanGains[2][2] = { { 0.0f, 0.0f }, { 0.0f, 0.0f } };
            for (int mic = 0; mic < 2; ++mic)
            {
                const float pos = std::clamp (micPositions[mic], 0.0f, 100.0f) / 100.0f;
                const float prox = std::clamp (micProximities[mic], 0.0f, 100.0f) / 100.0f;
                micLevels[mic] = std::clamp (micLevelsRaw[mic], 0.0f, 100.0f) / 100.0f;
                micProxAmounts[mic] = prox;
                const float posCutoff = 12000.0f - pos * 9000.0f;
                micPosAlphas[mic] = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * posCutoff / sampleRate));
                const float pn = std::clamp (micPans[mic], 0.0f, 100.0f) / 100.0f;
                micPanGains[0][mic] = std::cos (pn * 1.5708f);
                micPanGains[1][mic] = std::sin (pn * 1.5708f);
            }
            const float proxAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * 180.0 / sampleRate));
            const bool noMicLevel = micLevels[0] + micLevels[1] < 0.001f;

            for (int channel = 0; channel < 2; ++channel)
            {
                float* data = channels[channel];
                float& low = lowState[(size_t) channel];
                float& high = highState[(size_t) channel];
                float& mid = midState[(size_t) channel];
                float& color = colorState[(size_t) channel];
                float& room = roomState[(size_t) channel];

                for (int i = 0; i < numSamples; ++i)
                {
                    const float input = data[i];
                    low += lowAlpha * (input - low);
                    high += highAlpha * (input - high);
                    mid += midAlpha * (input - mid);
                    const float band = high - low;
                    const float top = high - mid;
                    const float upperMid = mid - low;
                    float shaped = band;

                    if (voicing == 0) // Vox AC30: chime and speaker edge
                    {
                        shaped = band + upperMid * chimeAmount + top * (chimeAmount + edgeAmount)
                                 + (input - high) * edgeAmount;
                    }
                    else if (voicing == 1) // Fender Deluxe: body and tightness
                    {
                        color += tightAlpha * (band - color);
                        shaped = band - color * tightAmount + upperMid * bodyAmount;
                    }
                    else if (voicing == 2) // Marshall 1960: resonance and thump
                    {
                        color += resAlpha * (input - color);
                        shaped = band + color * resonanceAmount + low * thumpAmount;
                    }
                    else // Orange PPC212V: colour and speaker edge
                    {
                        shaped = band + upperMid * colourAmount + top * (colourAmount + edgeAmount)
                                 + (input - high) * edgeAmount;
                    }

                    room = room * 0.35f + shaped * 0.15f;
                    const float cabSignal = shaped * (1.0f - roomMix) + room * roomMix;
                    if (noMicLevel)
                    {
                        data[i] = cabSignal;
                        continue;
                    }

                    float micSum = 0.0f;
                    for (int mic = 0; mic < 2; ++mic)
                    {
                        float& proxState = micProxState[(size_t) channel][(size_t) mic];
                        proxState += proxAlpha * (cabSignal - proxState);
                        const float body = cabSignal + proxState * micProxAmounts[mic] * 1.10f;
                        float& posState = micPosState[(size_t) channel][(size_t) mic];
                        posState += micPosAlphas[mic] * (body - posState);
                        micSum += posState * micLevels[mic] * micPanGains[channel][mic] * 1.20f;
                    }
                    data[i] = micSum;
                }
            }
        }

    private:
        juce::dsp::Convolution convolution;
        const tc::cab_ir::IrData* ir = nullptr;
        int voicing = 0;
        double sampleRate = 48000.0;
        int maxBlockSize = tc::ToneChain::maxBlockSize;
        std::array<float, 2> lowState {};
        std::array<float, 2> highState {};
        std::array<float, 2> midState {};
        std::array<float, 2> colorState {};
        std::array<float, 2> roomState {};
        std::array<std::array<float, 2>, 2> micProxState {};
        std::array<std::array<float, 2>, 2> micPosState {};
    };

    //==============================================================================
    /* Cab: true stereo convolution of one mono impulse, so the delay and reverb
     * that follow can place a stereo image.
     *
     * The default impulse is built here in code from a fixed seed. A user .wav
     * impulse response replaces it through loadImpulse(): the file is mixed to
     * mono, trimmed, resampled, length-limited and normalised by ir_loader.h.
     * Two convolution slots let the callback adopt a loaded impulse at a block
     * boundary without allocating or locking on the audio thread. */
    class Cab
    {
    public:
        static juce::AudioBuffer<float> makeDefaultImpulse (double sampleRate)
        {
            const int length = std::max (64, (int) std::lround (sampleRate * 0.035));

            juce::AudioBuffer<float> impulse (1, length);
            auto* samples = impulse.getWritePointer (0);

            const float lowPassStep = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi
                                                               * 4200.0 / sampleRate));
            std::uint32_t noise = 0x7c0deu;
            float lowPassed = 0.0f;
            float dcState = 0.0f;

            for (int i = 0; i < length; ++i)
            {
                noise = noise * 1664525u + 1013904223u;
                const float white = (float) ((noise >> 9) & 0x7ffffu) / (float) 0x400000u - 1.0f;

                lowPassed += lowPassStep * (white - lowPassed);

                const float seconds = (float) ((double) i / sampleRate);
                const float decay = std::exp (-seconds / 0.010f);

                const float shaped = lowPassed * decay;
                dcState += 0.002f * (shaped - dcState);
                samples[i] = shaped - dcState;
            }

            /* The first arrival: the sound that reaches the microphone before
             * any of the speaker's own ring. */
            samples[0] += 0.9f;
            return impulse;
        }

        void prepare (double newSampleRate, int newMaxBlockSize)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            maxBlockSize = std::max (1, newMaxBlockSize);

            for (int slot = 0; slot < 2; ++slot)
            {
                auto impulse = makeDefaultImpulse (sampleRate);
                loadIntoSlot (slot, std::move (impulse), true);
                slots[(size_t) slot].custom = false;
            }

            activeSlot.store (0, std::memory_order_relaxed);
            pendingSlot.store (-1, std::memory_order_release);
            loaded.store (false, std::memory_order_release);
        }

        /* Stage mono samples already resampled to the prepared sample rate.
         * 0 success, 1 invalid input, 3 swap still pending. */
        int loadImpulse (const std::vector<float>& samples)
        {
            if (samples.empty())
                return 1;
            if (pendingSlot.load (std::memory_order_acquire) >= 0)
                return 3;

            const int target = 1 - activeSlot.load (std::memory_order_acquire);
            juce::AudioBuffer<float> impulse (1, (int) samples.size());
            std::copy (samples.begin(), samples.end(), impulse.getWritePointer (0));
            loadIntoSlot (target, std::move (impulse), false);
            slots[(size_t) target].custom = true;
            loaded.store (true, std::memory_order_release);
            pendingSlot.store (target, std::memory_order_release);
            return 0;
        }

        int unloadImpulse()
        {
            if (pendingSlot.load (std::memory_order_acquire) >= 0)
                return 3;
            if (! loaded.load (std::memory_order_acquire))
                return 0;

            const int target = 1 - activeSlot.load (std::memory_order_acquire);
            /* If the inactive slot still holds the built-in impulse, switching
             * back to it is enough; only a custom slot needs rebuilding. */
            if (slots[(size_t) target].custom)
            {
                auto impulse = makeDefaultImpulse (sampleRate);
                loadIntoSlot (target, std::move (impulse), true);
                slots[(size_t) target].custom = false;
            }
            loaded.store (false, std::memory_order_release);
            pendingSlot.store (target, std::memory_order_release);
            return 0;
        }

        /* Audio-thread safe: adopts a staged impulse at a block boundary. */
        void adoptPending() noexcept
        {
            const int pending = pendingSlot.load (std::memory_order_acquire);
            if (pending >= 0)
            {
                activeSlot.store (pending, std::memory_order_release);
                int expected = pending;
                pendingSlot.compare_exchange_strong (
                    expected, -1, std::memory_order_acq_rel, std::memory_order_acquire);
            }
        }

        /* Control-thread helper, used while the callback is not processing. */
        void activatePending() noexcept
        {
            const int pending = pendingSlot.exchange (-1, std::memory_order_acq_rel);
            if (pending >= 0)
                activeSlot.store (pending, std::memory_order_release);
        }

        void reset()
        {
            for (auto& slot : slots)
                slot.convolution.reset();
        }

        bool isLoaded() const noexcept
        {
            return loaded.load (std::memory_order_acquire);
        }

        void process (float* left, float* right, int numSamples)
        {
            adoptPending();
            const int active = activeSlot.load (std::memory_order_acquire);
            float* channels[2] = { left, right };
            juce::dsp::AudioBlock<float> block (channels, 2, (size_t) numSamples);
            juce::dsp::ProcessContextReplacing<float> context (block);
            slots[(size_t) active].convolution.process (context);
        }

    private:
        struct Slot
        {
            juce::dsp::Convolution convolution;
            bool custom = false;
        };

        void loadIntoSlot (int index, juce::AudioBuffer<float>&& impulse, bool normalise)
        {
            auto& convolution = slots[(size_t) index].convolution;
            convolution.loadImpulseResponse (
                std::move (impulse), sampleRate,
                juce::dsp::Convolution::Stereo::no,
                juce::dsp::Convolution::Trim::no,
                normalise ? juce::dsp::Convolution::Normalise::yes
                          : juce::dsp::Convolution::Normalise::no);
            juce::dsp::ProcessSpec spec { sampleRate, (juce::uint32) maxBlockSize, 2 };
            convolution.prepare (spec);
        }

        std::array<Slot, 2> slots;
        std::atomic<int> activeSlot { 0 };
        std::atomic<int> pendingSlot { -1 };
        std::atomic<bool> loaded { false };
        double sampleRate = 48000.0;
        int maxBlockSize = tc::ToneChain::maxBlockSize;
    };

        //==============================================================================
    /* Parametric EQ: an original model inspired by the Source Audio EQ2
     * Programmable Equalizer. Each of the eight bands is a full parametric
     * biquad (Peak, Low Shelf, High Shelf or Low Pass) with its own frequency,
     * gain, Q and bypass. Output applies the pedal's overall level control. */
    class Eq
    {
    public:
        static constexpr int bandCount = 8;
        static constexpr int valuesPerBand = 5;
        static constexpr int parameterCount = bandCount * valuesPerBand + 1;

        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            for (auto& channel : states)
                for (auto& state : channel)
                    state.reset();
        }

        void process (float* left, float* right, int numSamples, const float* params)
        {
            std::array<EqBiquadCoeffs, bandCount> coeffs {};
            std::array<bool, bandCount> active {};
            for (int band = 0; band < bandCount; ++band)
            {
                const float* p = params + band * valuesPerBand;
                const float typeValue = std::clamp (p[0], 0.0f, 100.0f);
                const float freqValue = std::clamp (p[1], 0.0f, 100.0f);
                const float gainValue = std::clamp (p[2], 0.0f, 100.0f);
                const float qValue = std::clamp (p[3], 0.0f, 100.0f);
                const float bypassValue = std::clamp (p[4], 0.0f, 100.0f);
                const double frequency = 20.0 * std::pow (1000.0, (double) freqValue / 100.0);
                const double q = 0.1 + (double) qValue * 0.99;
                const double gainDb = ((double) gainValue - 50.0) * 0.24;

                if (typeValue < 20.0f)
                    coeffs[(size_t) band] = makePeakEq (frequency, q, gainDb, sampleRate);
                else if (typeValue < 40.0f)
                    coeffs[(size_t) band] = makeLowShelfEq (frequency, gainDb, sampleRate);
                else if (typeValue < 60.0f)
                    coeffs[(size_t) band] = makeHighShelfEq (frequency, gainDb, sampleRate);
                else
                {
                    coeffs[(size_t) band] = makeLowPassEq (frequency, q, sampleRate);
                    const float makeup = decibelsToGain ((float) gainDb);
                    coeffs[(size_t) band].b0 *= makeup;
                    coeffs[(size_t) band].b1 *= makeup;
                    coeffs[(size_t) band].b2 *= makeup;
                }
                active[(size_t) band] = bypassValue >= 50.0f;
            }

            const float outputGain = decibelsToGain (
                (std::clamp (params[bandCount * valuesPerBand], 0.0f, 100.0f) - 50.0f) * 0.24f);
            float* channels[2] = { left, right };
            for (int channel = 0; channel < 2; ++channel)
            {
                float* samples = channels[channel];
                auto& channelStates = states[(size_t) channel];
                for (int i = 0; i < numSamples; ++i)
                {
                    float x = samples[i];
                    for (int band = 0; band < bandCount; ++band)
                        if (active[(size_t) band])
                            x = channelStates[(size_t) band].process (x, coeffs[(size_t) band]);
                    samples[i] = x * outputGain;
                }
            }
        }

    private:
        double sampleRate = 48000.0;
        std::array<std::array<EqBiquadState, bandCount>, 2> states {};
    };

    //==============================================================================
    /* Dynamic EQ: an original model inspired by the Origin Effects M-EQ Driver.
     * A frequency band has a static boost or cut and an adaptive cut that grows
     * when the playing level passes the threshold. Frequency, Q, threshold,
     * dynamic range, attack, release and output all act on the audio. */
    class DynamicEq
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            for (int ch = 0; ch < 2; ++ch)
            {
                staticState[ch].reset();
                bandState[ch].reset();
                env[ch] = 0.0f;
            }
        }

        void process (float* left, float* right, int numSamples,
                      float frequencyValue, float gainValue, float qValue,
                      float thresholdValue, float rangeValue, float attackValue,
                      float releaseValue, float outputValue)
        {
            const double frequency = 20.0 * std::pow (
                1000.0, (double) std::clamp (frequencyValue, 0.0f, 100.0f) / 100.0);
            const double q = 0.1 + (double) std::clamp (qValue, 0.0f, 100.0f) * 0.99;
            const double baseGainDb = ((double) std::clamp (gainValue, 0.0f, 100.0f) - 50.0) * 0.24;
            const float thresholdDb = -60.0f + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.6f;
            const float rangeDb = std::clamp (rangeValue, 0.0f, 100.0f) * 0.12f;
            const float attackCoeff = onePoleCoefficient (
                sampleRate, (0.1 + (double) std::clamp (attackValue, 0.0f, 100.0f) * 0.999) * 0.001);
            const float releaseCoeff = onePoleCoefficient (
                sampleRate, (5.0 + (double) std::clamp (releaseValue, 0.0f, 100.0f) * 9.95) * 0.001);
            const float outputGain = decibelsToGain (
                (std::clamp (outputValue, 0.0f, 100.0f) - 50.0f) * 0.24f);
            const EqBiquadCoeffs staticCoeffs = makePeakEq (frequency, q, baseGainDb, sampleRate);
            const EqBiquadCoeffs bandCoeffs = makeBandPassEq (frequency, q, sampleRate);
            float* channels[2] = { left, right };

            for (int ch = 0; ch < 2; ++ch)
            {
                float* samples = channels[ch];
                for (int i = 0; i < numSamples; ++i)
                {
                    const float input = samples[i];
                    const float magnitude = std::abs (input);
                    const float coeff = magnitude > env[ch] ? attackCoeff : releaseCoeff;
                    env[ch] += coeff * (magnitude - env[ch]);
                    const float envDb = 20.0f * std::log10 (std::max (env[ch], 1.0e-7f));
                    const float reductionDb = std::clamp (envDb - thresholdDb, 0.0f, rangeDb);
                    const float staticOut = staticState[ch].process (input, staticCoeffs);
                    const float band = bandState[ch].process (input, bandCoeffs);
                    const float dynamicCut = band * (1.0f - decibelsToGain (-reductionDb));
                    samples[i] = (staticOut - dynamicCut) * outputGain;
                }
            }
        }

    private:
        double sampleRate = 48000.0;
        EqBiquadState staticState[2];
        EqBiquadState bandState[2];
        float env[2] { 0.0f, 0.0f };
    };

    //==============================================================================
    /* Tone-Stack EQ: an original model inspired by the GFI System Enieqma's
     * classic amp tone-stack mode. Bass, mid and treble shape the core
     * Fender-style response, with presence and depth shelves and output trim. */
    class ToneStackEq
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            for (auto& channel : states)
                for (auto& state : channel)
                    state.reset();
        }

        void process (float* left, float* right, int numSamples,
                      float bassValue, float midValue, float trebleValue,
                      float presenceValue, float depthValue, float outputValue)
        {
            const double bassDb = ((double) std::clamp (bassValue, 0.0f, 100.0f) - 50.0) * 0.24;
            const double midDb = ((double) std::clamp (midValue, 0.0f, 100.0f) - 50.0) * 0.18;
            const double trebleDb = ((double) std::clamp (trebleValue, 0.0f, 100.0f) - 50.0) * 0.24;
            const double presenceDb = ((double) std::clamp (presenceValue, 0.0f, 100.0f) - 50.0) * 0.18;
            const double depthDb = ((double) std::clamp (depthValue, 0.0f, 100.0f) - 50.0) * 0.18;
            const float outputGain = decibelsToGain (
                (std::clamp (outputValue, 0.0f, 100.0f) - 50.0f) * 0.24f);
            const std::array<EqBiquadCoeffs, 5> coeffs {
                makeLowShelfEq (120.0, bassDb, sampleRate),
                makePeakEq (750.0, 0.9, midDb, sampleRate),
                makeHighShelfEq (3000.0, trebleDb, sampleRate),
                makeHighShelfEq (5000.0, presenceDb, sampleRate),
                makeLowShelfEq (80.0, depthDb, sampleRate)
            };
            float* channels[2] = { left, right };
            for (int ch = 0; ch < 2; ++ch)
            {
                float* samples = channels[ch];
                auto& channelStates = states[(size_t) ch];
                for (int i = 0; i < numSamples; ++i)
                {
                    float x = samples[i];
                    for (int stage = 0; stage < 5; ++stage)
                        x = channelStates[(size_t) stage].process (x, coeffs[(size_t) stage]);
                    samples[i] = x * outputGain;
                }
            }
        }

    private:
        double sampleRate = 48000.0;
        std::array<std::array<EqBiquadState, 5>, 2> states {};
    };

    //==============================================================================
    /* Vintage EQ: an original model inspired by the Origin Effects EQDELUXE,
     * a pedal version of the Pultec EQP-1A. Separate low boost and low cut
     * shelves overlap for the Pultec low-end trick, the high shelf lifts the
     * top end, an inductor-style mid bell has a bandwidth control, and a
     * gentle push-pull saturation stage adds the pedal's vintage colour. */
    class VintageEq
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            for (auto& channel : states)
                for (auto& state : channel)
                    state.reset();
        }

        void process (float* left, float* right, int numSamples,
                      float lowFreqValue, float lowBoostValue, float lowAttValue,
                      float highFreqValue, float highBoostValue, float bandwidthValue,
                      float outputValue)
        {
            const double lowFreq = 30.0 + (double) std::clamp (lowFreqValue, 0.0f, 100.0f) * 4.7;
            const double highFreq = 1000.0 + (double) std::clamp (highFreqValue, 0.0f, 100.0f) * 150.0;
            const double lowBoostDb = (double) std::clamp (lowBoostValue, 0.0f, 100.0f) * 0.12;
            const double lowCutDb = -(double) std::clamp (lowAttValue, 0.0f, 100.0f) * 0.12;
            const double highBoostDb = (double) std::clamp (highBoostValue, 0.0f, 100.0f) * 0.12;
            const double bandwidth = (double) std::clamp (bandwidthValue, 0.0f, 100.0f) / 100.0;
            const double midQ = 4.0 - bandwidth * 3.7;
            const float outputGain = decibelsToGain (
                (std::clamp (outputValue, 0.0f, 100.0f) - 50.0f) * 0.24f);
            const std::array<EqBiquadCoeffs, 4> coeffs {
                makeLowShelfEq (lowFreq, lowBoostDb, sampleRate),
                makeLowShelfEq (std::clamp (lowFreq * 2.2, 20.0, 600.0), lowCutDb, sampleRate),
                makeHighShelfEq (highFreq, highBoostDb, sampleRate),
                makePeakEq (1200.0, midQ, 3.0, sampleRate)
            };
            float* channels[2] = { left, right };
            for (int ch = 0; ch < 2; ++ch)
            {
                float* samples = channels[ch];
                auto& channelStates = states[(size_t) ch];
                for (int i = 0; i < numSamples; ++i)
                {
                    float x = samples[i];
                    for (int stage = 0; stage < 4; ++stage)
                        x = channelStates[(size_t) stage].process (x, coeffs[(size_t) stage]);
                    x *= outputGain;
                    samples[i] = std::tanh (x * 0.7f) / 0.7f;
                }
            }
        }

    private:
        double sampleRate = 48000.0;
        std::array<std::array<EqBiquadState, 4>, 2> states {};
    };


    //==============================================================================
    /* Reverb pedal models. Original DSP models inspired by real pedals:
     * Hall = Strymon BigSky Hall, Plate = Empress Effects Reverb Plate,
     * Spring = Boss FRV-1 '63 Fender Reverb, Shimmer = EarthQuaker Devices
     * Astral Destiny, Cloud = Strymon Cloudburst, Bloom = Strymon BigSky Bloom.
     * Each variant shapes its own pre-delay, diffusion, damping/tone, modulation
     * or spring/pitch/bloom stage so every listed control acts on the sound. */
    class ReverbFx
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            const int preSize = (int) (sampleRate * 0.6) + 1;
            const int modSize = (int) (sampleRate * 0.08) + 1;
            for (int variant = 0; variant < variantCount; ++variant)
            {
                reverbs[variant].setSampleRate (sampleRate);
                juce::Reverb::Parameters parameters;
                parameters.roomSize = 0.5f;
                parameters.damping = 0.5f;
                parameters.wetLevel = 1.0f;
                parameters.dryLevel = 0.0f;
                parameters.width = 1.0f;
                parameters.freezeMode = 0.0f;
                reverbs[variant].setParameters (parameters);
                preLeft[variant].assign ((size_t) preSize, 0.0f);
                preRight[variant].assign ((size_t) preSize, 0.0f);
                modLeft[variant].assign ((size_t) modSize, 0.0f);
                modRight[variant].assign ((size_t) modSize, 0.0f);
            }
            pitchLeft.assign (4096, 0.0f);
            pitchRight.assign (4096, 0.0f);
            reset();
        }

        void reset()
        {
            for (int variant = 0; variant < variantCount; ++variant)
            {
                reverbs[variant].reset();
                std::fill (preLeft[variant].begin(), preLeft[variant].end(), 0.0f);
                std::fill (preRight[variant].begin(), preRight[variant].end(), 0.0f);
                std::fill (modLeft[variant].begin(), modLeft[variant].end(), 0.0f);
                std::fill (modRight[variant].begin(), modRight[variant].end(), 0.0f);
                position[variant] = 0;
                modPosition[variant] = 0;
                delaySamples[variant] = 0;
                toneState[variant][0] = 0.0f;
                toneState[variant][1] = 0.0f;
                lfoPhase[variant] = 0.0f;
                for (int ch = 0; ch < 2; ++ch)
                {
                    cloudLowState[variant][(size_t) ch].reset();
                    cloudHighState[variant][(size_t) ch].reset();
                }
            }
            std::fill (pitchLeft.begin(), pitchLeft.end(), 0.0f);
            std::fill (pitchRight.begin(), pitchRight.end(), 0.0f);
            pitchWrite = 0;
            pitchPhase = 0.0f;
            for (int ch = 0; ch < 2; ++ch)
            {
                plateMetalState[ch].reset();
                springResState[ch].reset();
            }
            bloomEnv[0] = bloomEnv[1] = 0.0f;
        }

        void process (int variant, float* left, float* right, int numSamples,
                      float p0, float p1 = 0.0f, float p2 = 0.0f, float p3 = 0.0f,
                      float p4 = 0.0f, float p5 = 0.0f, float p6 = 0.0f,
                      float p7 = 0.0f, float p8 = 0.0f)
        {
            if (variant < 0 || variant >= variantCount || left == nullptr || right == nullptr || numSamples <= 0)
                return;

            float decay = p0;
            float preDelayNorm = 0.0f;
            float preDelayMaxMs = 0.0f;
            float size = 50.0f;
            float dampingKhz = 8.0f;
            float diffusion = 75.0f;
            float modulation = 0.0f;
            float metal = 50.0f;
            float tone = 50.0f;
            float shimmerLevel = 0.0f;
            float density = 80.0f;
            float modDepth = 0.0f;
            float lowCut = 200.0f;
            float highCut = 8000.0f;
            float freeze = 0.0f;
            float bloomTime = 20.0f;
            float bloomAmount = 50.0f;
            float dwell = 50.0f;
            float drip = 0.0f;
            float springResonance = 50.0f;
            float width = 100.0f;
            float mix = 25.0f;
            float pitch = 0.0f;

            switch (variant)
            {
                case 0: // Strymon BigSky Hall
                    decay = p0; preDelayNorm = p1; size = p2; dampingKhz = 16.0f - p3 * 0.14f;
                    diffusion = p4; width = p5; mix = p6; preDelayMaxMs = 250.0f;
                    break;
                case 1: // Empress Effects Reverb Plate
                    decay = p0; preDelayNorm = p1; dampingKhz = 16.0f - p2 * 0.14f;
                    diffusion = p3; modulation = p4; metal = p5; width = p6; mix = p7; preDelayMaxMs = 200.0f;
                    break;
                case 2: // Boss FRV-1 '63 Fender Reverb
                    dwell = p0; decay = p1; drip = p2; tone = p3; springResonance = p4; width = p5; mix = p6;
                    break;
                case 3: // EarthQuaker Devices Astral Destiny
                    decay = p0; preDelayNorm = p1; pitch = p2; shimmerLevel = p3; tone = p4; diffusion = p5; width = p6; mix = p7; preDelayMaxMs = 250.0f;
                    break;
                case 4: // Strymon Cloudburst
                    decay = p0; density = p1; diffusion = p2; modDepth = p3;
                    lowCut = 20.0f + p4 / 100.0f * 980.0f; highCut = 1000.0f + p5 / 100.0f * 19000.0f;
                    freeze = p6; mix = p7;
                    break;
                case 5: // Strymon BigSky Bloom
                    bloomTime = p0; decay = p1; preDelayNorm = p2; bloomAmount = p3;
                    diffusion = p4; modDepth = p5; tone = p6; width = p7; mix = p8; preDelayMaxMs = 500.0f;
                    break;
                default:
                    break;
            }

            float roomSize = 0.1f;
            float wetGainBase = 1.0f;
            float damping = 0.35f;
            switch (variant)
            {
                case 0:
                    roomSize = 0.08f + decay / 100.0f * 0.62f + size / 100.0f * 0.25f + diffusion / 100.0f * 0.07f;
                    wetGainBase = 0.75f + diffusion / 100.0f * 0.45f + size / 100.0f * 0.25f;
                    damping = 1.0f - dampingKhz / 16.0f;
                    break;
                case 1:
                    roomSize = 0.12f + decay / 100.0f * 0.66f + diffusion / 100.0f * 0.12f + metal / 100.0f * 0.04f;
                    wetGainBase = 0.75f + diffusion / 100.0f * 0.45f + metal / 100.0f * 0.15f;
                    damping = 1.0f - dampingKhz / 16.0f;
                    break;
                case 2:
                    roomSize = 0.12f + decay / 100.0f * 0.64f + dwell / 100.0f * 0.12f + drip / 100.0f * 0.06f;
                    wetGainBase = 0.35f + dwell / 100.0f * 1.3f + drip / 100.0f * 0.25f;
                    break;
                case 3:
                    roomSize = 0.12f + decay / 100.0f * 0.66f + diffusion / 100.0f * 0.12f + shimmerLevel / 100.0f * 0.04f;
                    wetGainBase = 0.70f + diffusion / 100.0f * 0.40f + shimmerLevel / 100.0f * 0.20f;
                    break;
                case 4:
                    roomSize = 0.10f + decay / 100.0f * 0.56f + density / 100.0f * 0.20f + diffusion / 100.0f * 0.12f;
                    wetGainBase = 0.65f + density / 100.0f * 0.45f + diffusion / 100.0f * 0.15f;
                    break;
                case 5:
                    roomSize = 0.10f + decay / 100.0f * 0.64f + diffusion / 100.0f * 0.12f + bloomAmount / 100.0f * 0.05f;
                    wetGainBase = 0.70f + diffusion / 100.0f * 0.35f + bloomAmount / 100.0f * 0.10f;
                    break;
                default:
                    break;
            }
            roomSize = std::clamp (roomSize, 0.05f, 0.97f);
            damping = std::clamp (damping, 0.0f, 1.0f);
            wetGainBase = std::clamp (wetGainBase, 0.1f, 2.5f);
            const float widthAmount = std::clamp (width / 100.0f, 0.0f, 1.0f);
            const float mixAmount = std::clamp (mix / 100.0f, 0.0f, 1.0f);

            if (preLeft[variant].empty() || modLeft[variant].empty())
                return;
            const int preSize = (int) preLeft[variant].size();
            const int modSize = (int) modLeft[variant].size();

            const int delaySamplesTarget = (int) (preDelayNorm / 100.0f * preDelayMaxMs / 1000.0f * sampleRate);
            delaySamples[variant] = std::clamp (delaySamplesTarget, 0, preSize - 1);

            juce::Reverb::Parameters parameters;
            parameters.roomSize = roomSize;
            parameters.damping = damping;
            parameters.wetLevel = 1.0f;
            parameters.dryLevel = 0.0f;
            parameters.width = 1.0f;
            parameters.freezeMode = (variant == 4 && freeze > 50.0f) ? 1.0f : 0.0f;
            reverbs[variant].setParameters (parameters);

            std::array<float, 256> dryLeft {};
            std::array<float, 256> dryRight {};
            std::array<float, 256> wetLeft {};
            std::array<float, 256> wetRight {};
            for (int i = 0; i < numSamples; ++i)
            {
                dryLeft[(size_t) i] = left[i];
                dryRight[(size_t) i] = right[i];
            }

            /* Pre-delay and a small left/right offset for stereo spread. */
            for (int i = 0; i < numSamples; ++i)
            {
                int readL = position[variant] - delaySamples[variant];
                if (readL < 0) readL += preSize;
                int readR = readL - 23;
                if (readR < 0) readR += preSize;
                wetLeft[(size_t) i] = preLeft[variant][(size_t) readL];
                wetRight[(size_t) i] = preRight[variant][(size_t) readR];
                preLeft[variant][(size_t) position[variant]] = left[i];
                preRight[variant][(size_t) position[variant]] = right[i];
                position[variant]++;
                if (position[variant] >= preSize) position[variant] = 0;
            }

            reverbs[variant].processStereo (wetLeft.data(), wetRight.data(), numSamples);

            const float toneCutoff = (variant == 0 || variant == 1)
                ? dampingKhz * 1000.0f
                : (1000.0f + tone / 100.0f * 19000.0f);
            const float toneAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi
                * std::clamp (toneCutoff, 20.0f, 20000.0f) / sampleRate));
            const EqBiquadCoeffs cloudLowCoeffs = makeLowPassEq (lowCut, 0.707, sampleRate);
            const EqBiquadCoeffs cloudHighCoeffs = makeLowPassEq (highCut, 0.707, sampleRate);
            const EqBiquadCoeffs metalCoeffs = makePeakEq (2800.0, 5.0, ((double) metal - 50.0) * 0.25, sampleRate);
            const EqBiquadCoeffs springResCoeffs = makePeakEq (1600.0, 7.0, ((double) springResonance - 50.0) * 0.20, sampleRate);

            const double pitchSemitones = 12.0 + (double) std::clamp (pitch, 0.0f, 100.0f) / 100.0 * 12.0;
            const double pitchRatio = std::pow (2.0, pitchSemitones / 12.0);
            constexpr int pitchWindow = 2048;
            const float pitchIncrement = (float) ((pitchRatio - 1.0) / (double) pitchWindow);
            const float shimmerMix = std::clamp (shimmerLevel / 100.0f, 0.0f, 1.0f);

            const float modAmount = variant == 1 ? std::clamp (modulation / 100.0f, 0.0f, 1.0f)
                : ((variant == 4 || variant == 5) ? std::clamp (modDepth / 100.0f, 0.0f, 1.0f) : 0.0f);
            const float lfoRate = 0.25f + modAmount * 2.0f;
            const float lfoIncrement = (float) (2.0 * juce::MathConstants<double>::pi * lfoRate / sampleRate);
            const float modBaseSamples = (float) (0.006 * sampleRate);
            const float modDepthSamples = modAmount * (float) (0.004 * sampleRate);
            const float dripDelaySamples = (float) (0.032 * sampleRate);

            const float bloomAttackTime = 0.02f + std::clamp (bloomTime, 0.0f, 100.0f) / 100.0f * 1.98f;
            const float bloomAttack = onePoleCoefficient (sampleRate, bloomAttackTime);
            const float bloomDepth = std::clamp (bloomAmount / 100.0f, 0.0f, 1.0f);

            int modWrite = modPosition[variant];
            for (int i = 0; i < numSamples; ++i)
            {
                const float lfo = std::sin (lfoPhase[variant]);
                lfoPhase[variant] += lfoIncrement;
                if (lfoPhase[variant] > (float) (2.0 * juce::MathConstants<double>::pi))
                    lfoPhase[variant] -= (float) (2.0 * juce::MathConstants<double>::pi);

                float wetL = wetLeft[(size_t) i];
                float wetR = wetRight[(size_t) i];

                if (variant != 4)
                {
                    toneState[variant][0] += toneAlpha * (wetL - toneState[variant][0]);
                    toneState[variant][1] += toneAlpha * (wetR - toneState[variant][1]);
                    wetL = toneState[variant][0];
                    wetR = toneState[variant][1];
                }
                else
                {
                    const float lowL = cloudLowState[variant][0].process (wetL, cloudLowCoeffs);
                    const float lowR = cloudLowState[variant][1].process (wetR, cloudLowCoeffs);
                    const float highL = cloudHighState[variant][0].process (wetL, cloudHighCoeffs);
                    const float highR = cloudHighState[variant][1].process (wetR, cloudHighCoeffs);
                    wetL = highL - lowL;
                    wetR = highR - lowR;
                }

                if (variant == 1)
                {
                    wetL = plateMetalState[0].process (wetL, metalCoeffs);
                    wetR = plateMetalState[1].process (wetR, metalCoeffs);
                }
                else if (variant == 2)
                {
                    wetL = springResState[0].process (wetL, springResCoeffs);
                    wetR = springResState[1].process (wetR, springResCoeffs);
                }

                modLeft[variant][(size_t) modWrite] = wetL;
                modRight[variant][(size_t) modWrite] = wetR;
                if (variant == 2 && drip > 0.0f)
                {
                    const float dripL = readInterpolated (modLeft[variant], modWrite, dripDelaySamples);
                    const float dripR = readInterpolated (modRight[variant], modWrite, dripDelaySamples);
                    const float dripGain = std::clamp (drip / 100.0f, 0.0f, 1.0f) * 0.85f;
                    wetL += dripGain * dripL;
                    wetR += dripGain * dripR;
                }
                else if (modAmount > 0.001f)
                {
                    const float delaySamplesNow = modBaseSamples + modDepthSamples * lfo;
                    wetL = readInterpolated (modLeft[variant], modWrite, delaySamplesNow);
                    wetR = readInterpolated (modRight[variant], modWrite, delaySamplesNow);
                }
                modWrite++;
                if (modWrite >= modSize) modWrite = 0;

                if (variant == 3)
                {
                    pitchLeft[(size_t) pitchWrite] = wetL;
                    pitchRight[(size_t) pitchWrite] = wetR;
                    float p1 = pitchPhase;
                    float p2 = p1 + 0.5f;
                    if (p2 >= 1.0f) p2 -= 1.0f;
                    const float d1 = (1.0f - p1) * (float) pitchWindow;
                    const float d2 = (1.0f - p2) * (float) pitchWindow;
                    const float g1 = std::sin (juce::MathConstants<float>::pi * p1);
                    const float g2 = std::sin (juce::MathConstants<float>::pi * p2);
                    const float pitchedL = readInterpolated (pitchLeft, pitchWrite, d1) * g1
                                           + readInterpolated (pitchLeft, pitchWrite, d2) * g2;
                    const float pitchedR = readInterpolated (pitchRight, pitchWrite, d1) * g1
                                           + readInterpolated (pitchRight, pitchWrite, d2) * g2;
                    wetL = wetL * (1.0f - 0.5f * shimmerMix) + pitchedL * shimmerMix;
                    wetR = wetR * (1.0f - 0.5f * shimmerMix) + pitchedR * shimmerMix;
                    pitchWrite++;
                    if (pitchWrite >= (int) pitchLeft.size()) pitchWrite = 0;
                    pitchPhase += pitchIncrement;
                    if (pitchPhase >= 1.0f) pitchPhase -= 1.0f;
                }

                if (variant == 5)
                {
                    const float targetL = std::clamp (std::abs (wetL) * 8.0f, 0.0f, 1.0f);
                    const float targetR = std::clamp (std::abs (wetR) * 8.0f, 0.0f, 1.0f);
                    bloomEnv[0] += bloomAttack * (targetL - bloomEnv[0]);
                    bloomEnv[1] += bloomAttack * (targetR - bloomEnv[1]);
                    const float gainL = std::clamp (1.0f - bloomDepth * 0.8f * (1.0f - bloomEnv[0]), 0.1f, 1.0f);
                    const float gainR = std::clamp (1.0f - bloomDepth * 0.8f * (1.0f - bloomEnv[1]), 0.1f, 1.0f);
                    wetL *= gainL;
                    wetR *= gainR;
                }

                wetL *= wetGainBase;
                wetR *= wetGainBase;

                const float mid = (wetL + wetR) * 0.5f;
                const float side = (wetL - wetR) * 0.5f * widthAmount;
                wetL = mid + side;
                wetR = mid - side;

                left[i] = dryLeft[(size_t) i] * (1.0f - mixAmount) + wetL * mixAmount;
                right[i] = dryRight[(size_t) i] * (1.0f - mixAmount) + wetR * mixAmount;
            }
            modPosition[variant] = modWrite;
        }

    private:
        static float readInterpolated (const std::vector<float>& buffer, int writePosition, float delaySamples)
        {
            const int size = (int) buffer.size();
            if (size <= 0) return 0.0f;
            float readPosition = (float) writePosition - delaySamples;
            while (readPosition < 0.0f) readPosition += (float) size;
            while (readPosition >= (float) size) readPosition -= (float) size;
            const int i0 = (int) readPosition;
            const float fraction = readPosition - (float) i0;
            const int i1 = i0 + 1 >= size ? 0 : i0 + 1;
            return buffer[(size_t) i0] * (1.0f - fraction) + buffer[(size_t) i1] * fraction;
        }

        static constexpr int variantCount = 6;
        double sampleRate = 48000.0;
        std::array<juce::Reverb, variantCount> reverbs;
        std::array<std::vector<float>, variantCount> preLeft;
        std::array<std::vector<float>, variantCount> preRight;
        std::array<std::vector<float>, variantCount> modLeft;
        std::array<std::vector<float>, variantCount> modRight;
        std::array<int, variantCount> position {};
        std::array<int, variantCount> modPosition {};
        std::array<int, variantCount> delaySamples {};
        std::array<std::array<float, 2>, variantCount> toneState {};
        std::array<std::array<EqBiquadState, 2>, variantCount> cloudLowState {};
        std::array<std::array<EqBiquadState, 2>, variantCount> cloudHighState {};
        std::array<EqBiquadState, 2> plateMetalState {};
        std::array<EqBiquadState, 2> springResState {};
        std::array<float, variantCount> lfoPhase {};
        std::vector<float> pitchLeft;
        std::vector<float> pitchRight;
        int pitchWrite = 0;
        float pitchPhase = 0.0f;
        float bloomEnv[2] { 0.0f, 0.0f };
    };

    //==============================================================================
    /* Source Audio Atlas Compressor-style digital compressor.
     *
     * Reduction sets the threshold, Response sets attack, Return sets release,
     * Ahead delays the audio against the detector for lookahead, Hold sets the
     * hold time, Detector selects peak/RMS/blend, Transient Keep blends the dry
     * signal back in and Output Guard sets the final safety trim. Original code
     * model, not affiliated with Source Audio.
     */
    class DigitalCompressor
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            lookaheadBuffer.assign ((size_t) (sampleRate * 0.02) + 2, 0.0f);
            reset();
        }

        void reset()
        {
            peakEnvelope = 0.0f;
            rmsPower = 0.0f;
            appliedGainDb = 0.0f;
            holdSamplesRemaining = 0;
            lastReductionDb = 0.0f;
            maximumReductionDb = 0.0f;
            blockGainReductionDb = 0.0f;
            std::fill (lookaheadBuffer.begin(), lookaheadBuffer.end(), 0.0f);
            lookaheadWrite = 0;
        }

        void process (float* data, int numSamples,
                      float reductionValue, float responseValue,
                      float returnValue, float aheadValue,
                      float holdValue, float detectorValue,
                      float transientKeepValue, float outputGuardValue)
        {
            const float thresholdDb = std::clamp (
                -6.0f - std::clamp (reductionValue, 0.0f, 100.0f), -48.0f, -6.0f);
            constexpr float ratio = 4.0f;
            const float attackMs = 0.1f + 30.0f
                / (1.0f + std::clamp (responseValue, 0.0f, 100.0f) * 0.25f);
            const float releaseMs = 5.0f
                + std::clamp (returnValue, 0.0f, 100.0f) * 9.95f;
            const int holdSamples = (int) (std::clamp (holdValue, 0.0f, 100.0f)
                * 5.0f * sampleRate / 1000.0f);
            const float mix = 1.0f - std::clamp (transientKeepValue, 0.0f, 100.0f) * 0.01f;
            const int detectorMode = detectorValue < 25.0f ? 0
                : (detectorValue < 75.0f ? 1 : 2);
            const float outputGuardGain = decibelsToGain (
                -3.0f * std::clamp (outputGuardValue, 0.0f, 100.0f) * 0.01f);

            const int bufferSize = (int) lookaheadBuffer.size();
            const int lookaheadSamples = std::clamp (
                (int) (std::clamp (aheadValue, 0.0f, 100.0f) * 0.05f * 0.001f * sampleRate),
                0, bufferSize - 1);

            const float detectorAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float detectorRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const float rmsAttack = onePoleCoefficient (sampleRate, attackMs * 0.0015);
            const float rmsRelease = onePoleCoefficient (sampleRate, releaseMs * 0.0015);
            const float gainAttack = onePoleCoefficient (sampleRate, attackMs * 0.0008);
            const float gainRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            constexpr float kneeWidthDb = 6.0f;
            constexpr float halfKneeDb = kneeWidthDb * 0.5f;
            const float compressionSlope = 1.0f - 1.0f / ratio;

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                lookaheadBuffer[(size_t) lookaheadWrite] = input;
                int readIndex = lookaheadWrite - lookaheadSamples;
                if (readIndex < 0)
                    readIndex += bufferSize;
                const float audioInput = lookaheadSamples > 0
                    ? lookaheadBuffer[(size_t) readIndex] : input;
                lookaheadWrite = (lookaheadWrite + 1) % bufferSize;

                const float magnitude = std::abs (input);
                const float inputPower = input * input;

                const float peakCoefficient = magnitude > peakEnvelope
                    ? detectorAttack
                    : detectorRelease;
                const float rmsCoefficient = inputPower > rmsPower
                    ? rmsAttack
                    : rmsRelease;

                peakEnvelope += peakCoefficient * (magnitude - peakEnvelope);
                rmsPower += rmsCoefficient * (inputPower - rmsPower);

                float detectorLevel = peakEnvelope;
                if (detectorMode == 1)
                    detectorLevel = std::sqrt (std::max (rmsPower, 1.0e-12f));
                else if (detectorMode == 2)
                    detectorLevel = 0.5f * (peakEnvelope + std::sqrt (std::max (rmsPower, 1.0e-12f)));
                const float detectorDb = 20.0f
                    * std::log10 (std::max (detectorLevel, 1.0e-7f));
                const float overThresholdDb = detectorDb - thresholdDb;
                float gainReductionDb = 0.0f;

                if (overThresholdDb > 0.0f)
                    holdSamplesRemaining = holdSamples;

                if (overThresholdDb > 0.0f || holdSamplesRemaining > 0)
                {
                    if (overThresholdDb > 0.0f)
                    {
                        if (overThresholdDb >= halfKneeDb)
                            gainReductionDb = overThresholdDb * compressionSlope;
                        else if (overThresholdDb > -halfKneeDb)
                        {
                            const float kneePosition = overThresholdDb + halfKneeDb;
                            gainReductionDb = (kneePosition * kneePosition
                                / (2.0f * kneeWidthDb)) * compressionSlope;
                        }
                        lastReductionDb = gainReductionDb;
                    }
                    else
                    {
                        gainReductionDb = lastReductionDb;
                    }
                    if (holdSamplesRemaining > 0 && overThresholdDb <= 0.0f)
                        --holdSamplesRemaining;
                }
                else
                {
                    lastReductionDb = 0.0f;
                }

                maximumReductionDb = std::max (maximumReductionDb, gainReductionDb);

                const float targetGainDb = -gainReductionDb;
                const float gainCoefficient = targetGainDb < appliedGainDb
                    ? gainAttack
                    : gainRelease;
                appliedGainDb += gainCoefficient * (targetGainDb - appliedGainDb);

                const float compressed = audioInput
                    * decibelsToGain (appliedGainDb);
                data[i] = (audioInput + (compressed - audioInput) * mix) * outputGuardGain;
            }

            blockGainReductionDb = maximumReductionDb;
        }

        float gainReductionDb() const
        {
            return blockGainReductionDb;
        }

    private:
        double sampleRate = 48000.0;
        float peakEnvelope = 0.0f;
        float rmsPower = 0.0f;
        float appliedGainDb = 0.0f;
        int holdSamplesRemaining = 0;
        float lastReductionDb = 0.0f;
        float maximumReductionDb = 0.0f;
        float blockGainReductionDb = 0.0f;
        std::vector<float> lookaheadBuffer;
        int lookaheadWrite = 0;
    };

    //==============================================================================
    /* Empress Effects Compressor MkII-style studio bus compressor.
     *
     * Feed-forward RMS detection uses the louder of the left/right channel
     * powers as a linked sidechain. One gain computer and one smoothed gain
     * cell control both channels, so stereo balance is not pulled toward the
     * louder side. Threshold, Ratio, Attack, Release, Knee, Makeup Gain and
     * Sidechain HPF are exposed. Original code model, not affiliated with
     * Empress Effects.
     */
    class StudioCompressor
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            reset();
        }

        void reset()
        {
            detectorPower = 0.0f;
            appliedGainDb = 0.0f;
            blockGainReductionDb = 0.0f;
            sidechainHpfStateL = 0.0f;
            sidechainHpfStateR = 0.0f;
        }

        void process (float* left, float* right, int numSamples,
                      float thresholdValue, float ratioValue,
                      float attackValue, float releaseValue,
                      float kneeValue, float makeupValue,
                      float sidechainHpfValue)
        {
            const float thresholdDb = -36.0f
                + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.36f;
            const float ratio = 1.5f
                + std::clamp (ratioValue, 0.0f, 100.0f) * 0.085f;
            const float attackMs = 0.1f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.999f;
            const float releaseMs = 10.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 9.9f;
            const float kneeWidthDb = std::max (0.5f, std::clamp (kneeValue, 0.0f, 100.0f) * 0.18f);
            const float halfKneeDb = kneeWidthDb * 0.5f;
            const float makeupDb = -12.0f + std::clamp (makeupValue, 0.0f, 100.0f) * 0.30f;
            const float sidechainHpfHz = std::clamp (sidechainHpfValue, 0.0f, 100.0f) < 1.0f
                ? 0.0f : 20.0f + std::clamp (sidechainHpfValue, 0.0f, 100.0f) * 4.8f;
            const float sidechainHpfCoeff = sidechainHpfHz <= 0.0f ? 0.0f :
                (float) (1.0 - std::exp (-2.0 * 3.141592653589793 * sidechainHpfHz / sampleRate));

            const float detectorAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float detectorRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const float gainAttack = onePoleCoefficient (sampleRate, attackMs * 0.0007);
            const float gainRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            // kneeWidthDb and halfKneeDb already computed above.
            const float compressionSlope = 1.0f - 1.0f / ratio;
            const float makeupGain = decibelsToGain (makeupDb);
            float maximumReductionDb = 0.0f;

            for (int i = 0; i < numSamples; ++i)
            {
                const float dryLeft = left[i];
                const float dryRight = right[i];

                // One linked detector: the louder side drives the common VCA.
                sidechainHpfStateL += sidechainHpfCoeff * (dryLeft - sidechainHpfStateL);
                sidechainHpfStateR += sidechainHpfCoeff * (dryRight - sidechainHpfStateR);
                const float hpLeft = sidechainHpfCoeff > 0.0f ? (dryLeft - sidechainHpfStateL) : dryLeft;
                const float hpRight = sidechainHpfCoeff > 0.0f ? (dryRight - sidechainHpfStateR) : dryRight;
                const float sidechainPeak = std::max (std::abs (hpLeft), std::abs (hpRight));
                const float inputPower = sidechainPeak * sidechainPeak;
                const float detectorCoefficient = inputPower > detectorPower
                    ? detectorAttack
                    : detectorRelease;
                detectorPower += detectorCoefficient * (inputPower - detectorPower);

                const float detectorDb = 10.0f
                    * std::log10 (std::max (detectorPower, 1.0e-12f));
                const float overThresholdDb = detectorDb - thresholdDb;
                float gainReductionDb = 0.0f;

                if (overThresholdDb >= halfKneeDb)
                {
                    gainReductionDb = overThresholdDb * compressionSlope;
                }
                else if (overThresholdDb > -halfKneeDb)
                {
                    const float kneePosition = overThresholdDb + halfKneeDb;
                    gainReductionDb = (kneePosition * kneePosition / (2.0f * kneeWidthDb))
                                      * compressionSlope;
                }

                const float targetGainDb = -gainReductionDb;
                const float gainCoefficient = targetGainDb < appliedGainDb
                    ? gainAttack
                    : gainRelease;
                appliedGainDb += gainCoefficient * (targetGainDb - appliedGainDb);

                const float appliedReductionDb = std::max (0.0f, -appliedGainDb);
                maximumReductionDb = std::max (maximumReductionDb, appliedReductionDb);
                const float gain = decibelsToGain (appliedGainDb) * makeupGain;
                const float wetLeft = dryLeft * gain;
                const float wetRight = dryRight * gain;

                // Identical gain on both channels preserves the stereo image.
                left[i] = wetLeft;
                right[i] = wetRight;
            }

            blockGainReductionDb = maximumReductionDb;
        }

        float gainReductionDb() const
        {
            return blockGainReductionDb;
        }

    private:
        double sampleRate = 48000.0;
        float detectorPower = 0.0f;
        float appliedGainDb = 0.0f;
        float blockGainReductionDb = 0.0f;
        float sidechainHpfStateL = 0.0f;
        float sidechainHpfStateR = 0.0f;
    };

    //==============================================================================
    /* Delay variants: Boss DD-8 Digital Delay, MXR Carbon Copy, Roland RE-201
     * Space Echo, Boss DD-20 Giga Delay, and Catalinbread Belle Epoch. */
    class DelayFx
    {
    public:
        static constexpr int variantCount = 5;

        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            maxSamples = (int) (sampleRate * 6.0) + 1024;
            for (int v = 0; v < variantCount; ++v)
            {
                bufferL[(size_t) v].assign ((size_t) maxSamples, 0.0f);
                bufferR[(size_t) v].assign ((size_t) maxSamples, 0.0f);
                writePos[(size_t) v] = 0;
                lowpassL[(size_t) v] = 0.0f;
                lowpassR[(size_t) v] = 0.0f;
                highpassL[(size_t) v] = 0.0f;
                highpassR[(size_t) v] = 0.0f;
                lfoPhase[(size_t) v] = 0.0f;
            }
            reset();
        }

        void reset()
        {
            for (int v = 0; v < variantCount; ++v)
            {
                std::fill (bufferL[(size_t) v].begin(), bufferL[(size_t) v].end(), 0.0f);
                std::fill (bufferR[(size_t) v].begin(), bufferR[(size_t) v].end(), 0.0f);
                writePos[(size_t) v] = 0;
                lowpassL[(size_t) v] = 0.0f;
                lowpassR[(size_t) v] = 0.0f;
                highpassL[(size_t) v] = 0.0f;
                highpassR[(size_t) v] = 0.0f;
                lfoPhase[(size_t) v] = 0.0f;
            }
        }

        void process (int variant, float* left, float* right, int numSamples,
                      float p0, float p1 = 0.0f, float p2 = 0.0f, float p3 = 0.0f,
                      float p4 = 0.0f, float p5 = 0.0f, float p6 = 0.0f,
                      float p7 = 0.0f, float p8 = 0.0f, float p9 = 0.0f,
                      float p10 = 0.0f, float p11 = 0.0f, float p12 = 0.0f)
        {
            if (variant < 0 || variant >= variantCount || left == nullptr || right == nullptr || numSamples <= 0)
                return;

            float mix = 25.0f;
            float feedback = 35.0f;
            float delayMs = 400.0f;
            float delayMsLeft = 400.0f;
            float delayMsRight = 500.0f;
            float highPassHz = 120.0f;
            float lowPassHz = 4000.0f;
            float modRate = 0.5f;
            float modDepth = 10.0f;
            float drive = 0.0f;
            float width = 100.0f;
            float crossFeedback = 0.0f;
            float feedbackR = 35.0f;
            bool linkFeedback = false;
            bool sync = false;
            bool syncL = false;
            bool syncR = false;
            float syncNote = 50.0f;
            float trails = 100.0f;
            float delayTimeNorm = 0.5f;
            float delayTimeNormR = 0.5f;

            switch (variant)
            {
                case 0: // Digital
                    mix = p0; feedback = p1; highPassHz = 20.0f + p2 / 100.0f * 780.0f;
                    lowPassHz = 1000.0f + p3 / 100.0f * 15000.0f; delayTimeNorm = p6 / 100.0f;
                    delayMs = 200.0f + p6 / 100.0f * 900.0f;
                    modRate = 0.1f + p7 / 100.0f * 9.9f; modDepth = p8; drive = p9;
                    sync = p4 > 50.0f; syncNote = p5; trails = p10;
                    break;
                case 1: // Analog
                    mix = p0; feedback = p1; delayTimeNorm = p2 / 100.0f;
                    delayMs = 200.0f + p2 / 100.0f * 900.0f;
                    highPassHz = 20.0f + p5 / 100.0f * 780.0f; lowPassHz = 1000.0f + p6 / 100.0f * 15000.0f;
                    modRate = 0.1f + p7 / 100.0f * 9.9f; modDepth = p8; drive = p9; width = p10;
                    sync = p3 > 50.0f; syncNote = p4; trails = p11;
                    break;
                case 2: // Tape
                    mix = p0; feedback = p1; delayTimeNorm = p2 / 100.0f;
                    delayMs = 20.0f + p2 / 100.0f * 1980.0f;
                    highPassHz = 20.0f + p5 / 100.0f * 780.0f; lowPassHz = 1000.0f + p6 / 100.0f * 15000.0f;
                    modRate = 0.1f + p7 / 100.0f * 9.9f; modDepth = p8; drive = p9;
                    sync = p3 > 50.0f; syncNote = p4; trails = p10;
                    break;
                case 3: // Dual
                    mix = p0; delayTimeNorm = p1 / 100.0f; delayTimeNormR = p2 / 100.0f;
                    delayMsLeft = 7.0f + p1 / 100.0f * 5993.0f; delayMsRight = 7.0f + p2 / 100.0f * 5993.0f;
                    feedback = p6; feedbackR = p7; crossFeedback = p8; linkFeedback = p9 > 50.0f;
                    if (linkFeedback)
                    {
                        const float linked = std::max (feedback, feedbackR);
                        feedback = linked;
                        feedbackR = linked;
                    }
                    highPassHz = 20.0f + p10 / 100.0f * 780.0f; lowPassHz = 1000.0f + p11 / 100.0f * 15000.0f;
                    syncL = p3 > 50.0f; syncR = p4 > 50.0f; syncNote = p5; trails = p12;
                    break;
                case 4: // Slapback
                    mix = p0; delayMs = 20.0f + p1 / 100.0f * 230.0f; feedback = p2;
                    highPassHz = 20.0f + p3 / 100.0f * 780.0f; lowPassHz = 1000.0f + p4 / 100.0f * 15000.0f;
                    drive = p5; width = p6; trails = p7;
                    break;
                default:
                    break;
            }

            const float mixAmount = std::clamp (mix / 100.0f, 0.0f, 1.0f);
            auto syncNoteToMs = [] (float note) -> float
            {
                int idx = (int) std::round (note / 100.0f * 7.0f);
                if (idx < 0) idx = 0;
                if (idx > 7) idx = 7;
                static const float ms[] = { 500.0f, 250.0f, 125.0f, 750.0f,
                                            375.0f, 187.5f, 333.3f, 166.7f };
                return ms[idx];
            };

            // Sync snaps the delay to a musical division at the shared 120 BPM
            // tempo. The Delay Time control still trims the synced time by up
            // to +/-10% so fine timing remains available in sync mode.
            if (sync && variant != 3)
                delayMs = syncNoteToMs (syncNote) * (0.9f + 0.2f * delayTimeNorm);
            if (variant == 3)
            {
                if (syncL) delayMsLeft = syncNoteToMs (syncNote) * (0.9f + 0.2f * delayTimeNorm);
                if (syncR) delayMsRight = syncNoteToMs (syncNote) * (0.9f + 0.2f * delayTimeNormR);
            }

            const float trailsAmount = std::clamp (trails / 100.0f, 0.0f, 1.0f);
            float feedbackAmount = std::clamp (feedback / 100.0f * 0.9f, 0.0f, 0.95f);
            feedbackAmount = std::clamp (feedbackAmount * (0.10f + 0.90f * trailsAmount), 0.0f, 0.95f);
            float feedbackAmountR = std::clamp (feedbackR / 100.0f * 0.9f, 0.0f, 0.95f);
            feedbackAmountR = std::clamp (feedbackAmountR * (0.10f + 0.90f * trailsAmount), 0.0f, 0.95f);
            float crossAmount = std::clamp (crossFeedback / 100.0f * 0.9f, 0.0f, 0.95f);
            crossAmount = std::clamp (crossAmount * (0.10f + 0.90f * trailsAmount), 0.0f, 0.95f);
            const float driveGain = 1.0f + drive / 100.0f * 4.0f;
            const float widthAmount = std::clamp (width / 100.0f, 0.0f, 2.0f);

            const float lpCoeff = 1.0f - std::exp (-(float) (2.0 * juce::MathConstants<double>::pi * std::clamp (lowPassHz, 100.0f, 20000.0f) / sampleRate));
            const float hpCoeff = 1.0f - std::exp (-(float) (2.0 * juce::MathConstants<double>::pi * std::clamp (highPassHz, 20.0f, 1000.0f) / sampleRate));
            const float lfoIncrement = (float) (2.0 * juce::MathConstants<double>::pi * std::clamp (modRate, 0.1f, 10.0f) / sampleRate);

            const int delaySamples = std::clamp ((int) (delayMs / 1000.0f * sampleRate), 1, maxSamples - 2);
            const int delaySamplesLeft = std::clamp ((int) (delayMsLeft / 1000.0f * sampleRate), 1, maxSamples - 2);
            const int delaySamplesRight = std::clamp ((int) (delayMsRight / 1000.0f * sampleRate), 1, maxSamples - 2);

            auto readLinear = [this, variant] (const std::vector<float>& buffer, int write, int delay, float modulation) -> float
            {
                float pos = (float) (write - delay) + modulation;
                while (pos < 0.0f)
                    pos += (float) maxSamples;
                while (pos >= (float) maxSamples)
                    pos -= (float) maxSamples;
                int i0 = (int) pos;
                int i1 = i0 + 1;
                if (i1 >= maxSamples)
                    i1 -= maxSamples;
                const float frac = pos - (float) i0;
                return buffer[(size_t) i0] * (1.0f - frac) + buffer[(size_t) i1] * frac;
            };

            for (int i = 0; i < numSamples; ++i)
            {
                const float dryL = left[i];
                const float dryR = right[i];
                const float modulation = (modDepth / 100.0f) * 20.0f * std::sin (lfoPhase[(size_t) variant]);
                lfoPhase[(size_t) variant] += lfoIncrement;

                float wetL = 0.0f;
                float wetR = 0.0f;
                if (variant == 3)
                {
                    wetL = readLinear (bufferL[(size_t) variant], writePos[(size_t) variant], delaySamplesLeft, modulation);
                    wetR = readLinear (bufferR[(size_t) variant], writePos[(size_t) variant], delaySamplesRight, modulation);
                }
                else
                {
                    wetL = readLinear (bufferL[(size_t) variant], writePos[(size_t) variant], delaySamples, modulation);
                    wetR = readLinear (bufferR[(size_t) variant], writePos[(size_t) variant], delaySamples, modulation * 0.9f);
                }

                // Low pass.
                lowpassL[(size_t) variant] += lpCoeff * (wetL - lowpassL[(size_t) variant]);
                lowpassR[(size_t) variant] += lpCoeff * (wetR - lowpassR[(size_t) variant]);
                wetL = lowpassL[(size_t) variant];
                wetR = lowpassR[(size_t) variant];
                // High pass.
                highpassL[(size_t) variant] += hpCoeff * (wetL - highpassL[(size_t) variant]);
                highpassR[(size_t) variant] += hpCoeff * (wetR - highpassR[(size_t) variant]);
                wetL -= highpassL[(size_t) variant];
                wetR -= highpassR[(size_t) variant];
                // Drive.
                wetL = std::tanh (wetL * driveGain);
                wetR = std::tanh (wetR * driveGain);

                // Stereo width.
                const float mid = (wetL + wetR) * 0.5f;
                const float side = (wetL - wetR) * 0.5f * widthAmount;
                const float widthTilt = (widthAmount - 1.0f) * 0.15f * mid;
                wetL = mid + side + widthTilt;
                wetR = mid - side - widthTilt;

                if (variant == 3)
                {
                    bufferL[(size_t) variant][(size_t) writePos[(size_t) variant]] = dryL + wetL * feedbackAmount + wetR * crossAmount;
                    bufferR[(size_t) variant][(size_t) writePos[(size_t) variant]] = dryR + wetR * (variant == 3 ? feedbackAmountR : feedbackAmount) + wetL * crossAmount;
                }
                else
                {
                    bufferL[(size_t) variant][(size_t) writePos[(size_t) variant]] = dryL + wetL * feedbackAmount;
                    bufferR[(size_t) variant][(size_t) writePos[(size_t) variant]] = dryR + wetR * feedbackAmount;
                }

                writePos[(size_t) variant]++;
                if (writePos[(size_t) variant] >= maxSamples)
                    writePos[(size_t) variant] = 0;

                left[i] = dryL * (1.0f - mixAmount) + wetL * mixAmount;
                right[i] = dryR * (1.0f - mixAmount) + wetR * mixAmount;
            }
        }

    private:
        double sampleRate = 48000.0;
        int maxSamples = 48000 * 6 + 1024;
        std::array<std::vector<float>, variantCount> bufferL {};
        std::array<std::vector<float>, variantCount> bufferR {};
        std::array<int, variantCount> writePos {};
        std::array<float, variantCount> lowpassL {};
        std::array<float, variantCount> lowpassR {};
        std::array<float, variantCount> highpassL {};
        std::array<float, variantCount> highpassR {};
        std::array<float, variantCount> lfoPhase {};
    };
}

class ModulationFx
{
public:
    static constexpr int variantCount = 5;

    void prepare (double newSampleRate, int)
    {
        sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
        maxSamples = (int) (sampleRate * 0.2) + 1024;
        for (int v = 0; v < variantCount; ++v)
        {
            bufferL[(size_t) v].assign ((size_t) maxSamples, 0.0f);
            bufferR[(size_t) v].assign ((size_t) maxSamples, 0.0f);
            writePos[(size_t) v] = 0;
            lfoPhase[(size_t) v] = 0.0f;
            tremoloPhase[(size_t) v] = 0.0f;
            phaserPhase[(size_t) v] = 0.0f;
            lastOutL[(size_t) v] = 0.0f;
            lastOutR[(size_t) v] = 0.0f;
            for (int i = 0; i < 12; ++i)
            {
                phaserPrevInL[(size_t) v][(size_t) i] = 0.0f;
                phaserPrevOutL[(size_t) v][(size_t) i] = 0.0f;
                phaserPrevInR[(size_t) v][(size_t) i] = 0.0f;
                phaserPrevOutR[(size_t) v][(size_t) i] = 0.0f;
            }
            toneStateL[(size_t) v] = 0.0f;
            toneStateR[(size_t) v] = 0.0f;
        }
        reset();
    }

    void reset()
    {
        for (int v = 0; v < variantCount; ++v)
        {
            std::fill (bufferL[(size_t) v].begin(), bufferL[(size_t) v].end(), 0.0f);
            std::fill (bufferR[(size_t) v].begin(), bufferR[(size_t) v].end(), 0.0f);
            writePos[(size_t) v] = 0;
            lfoPhase[(size_t) v] = 0.0f;
            tremoloPhase[(size_t) v] = 0.0f;
            phaserPhase[(size_t) v] = 0.0f;
            lastOutL[(size_t) v] = 0.0f;
            lastOutR[(size_t) v] = 0.0f;
            for (int i = 0; i < 12; ++i)
            {
                phaserPrevInL[(size_t) v][(size_t) i] = 0.0f;
                phaserPrevOutL[(size_t) v][(size_t) i] = 0.0f;
                phaserPrevInR[(size_t) v][(size_t) i] = 0.0f;
                phaserPrevOutR[(size_t) v][(size_t) i] = 0.0f;
            }
            toneStateL[(size_t) v] = 0.0f;
            toneStateR[(size_t) v] = 0.0f;
            hpStateL[(size_t) v] = 0.0f;
            hpStateR[(size_t) v] = 0.0f;
        }
    }

    void process (int variant, float* left, float* right, int numSamples,
                  float p0 = 0.0f, float p1 = 0.0f, float p2 = 0.0f, float p3 = 0.0f,
                  float p4 = 0.0f, float p5 = 0.0f, float p6 = 0.0f, float p7 = 0.0f)
    {
        if (variant < 0 || variant >= variantCount || left == nullptr || right == nullptr || numSamples <= 0)
            return;

        float rateHz = 1.0f;
        float depth = 50.0f;
        float baseDelayMs = 10.0f;
        float feedback = 0.0f;
        float width = 100.0f;
        float toneHz = 8000.0f;
        float mix = 50.0f;
        float manualMs = 2.0f;
        float lowCut = 100.0f;
        float highCut = 8000.0f;
        int stages = 8;
        float centerHz = 1000.0f;
        float stereoWidth = 50.0f;
        int waveform = 0;
        float symmetry = 50.0f;
        float stereoPhase = 180.0f;
        float levelDb = 0.0f;
        float pitchDepthCents = 25.0f;
        bool sync = false;

        switch (variant)
        {
            case 0: // Stereo Chorus
                rateHz = 0.05f + p0 / 100.0f * 9.95f;
                depth = p1; baseDelayMs = 5.0f + p2 / 100.0f * 25.0f;
                feedback = p3 / 100.0f * 50.0f; width = p4; toneHz = 1000.0f + p5 / 100.0f * 15000.0f;
                mix = p6; sync = p7 > 50.0f;
                break;
            case 1: // Flanger
                rateHz = 0.05f + p0 / 100.0f * 9.95f;
                depth = p1; manualMs = 0.1f + p2 / 100.0f * 9.9f;
                feedback = p3; lowCut = 20.0f + p4 / 100.0f * 1980.0f;
                highCut = 1000.0f + p5 / 100.0f * 15000.0f; mix = p6; sync = p7 > 50.0f;
                toneHz = highCut;
                baseDelayMs = manualMs;
                break;
            case 2: // Phaser
                rateHz = 0.05f + p0 / 100.0f * 9.95f;
                depth = p1; stages = 2 + (int) (p2 / 100.0f * 5.0f) * 2;
                if (stages < 2) stages = 2; if (stages > 12) stages = 12;
                feedback = p3; centerHz = 100.0f + p4 / 100.0f * 4900.0f;
                stereoWidth = p5; mix = p6; sync = p7 > 50.0f;
                break;
            case 3: // Tremolo
                rateHz = 0.5f + p0 / 100.0f * 14.5f;
                depth = p1; waveform = (int) (p2 / 50.0f + 0.5f);
                if (waveform > 2) waveform = 2;
                symmetry = p3; stereoPhase = p4 / 100.0f * 180.0f;
                levelDb = -12.0f + p5 / 100.0f * 24.0f; sync = p6 > 50.0f;
                break;
            case 4: // Vibrato
                rateHz = 0.1f + p0 / 100.0f * 9.9f;
                pitchDepthCents = p1; waveform = (int) (p2 / 50.0f + 0.5f);
                if (waveform > 2) waveform = 2;
                stereoWidth = p3; toneHz = 1000.0f + p4 / 100.0f * 15000.0f;
                mix = p5; sync = p6 > 50.0f;
                baseDelayMs = 5.0f;
                depth = pitchDepthCents;
                break;
            default:
                break;
        }

        if (sync)
            rateHz *= 2.0f;

        const float mixAmount = std::clamp (mix / 100.0f, 0.0f, 1.0f);
        const float feedbackAmount = std::clamp (feedback / 100.0f, 0.0f, 0.95f);
        const float lfoIncrement = (float) (2.0 * juce::MathConstants<double>::pi * std::clamp (rateHz, 0.05f, 15.0f) / sampleRate);
        const float levelGain = std::pow (10.0f, levelDb / 20.0f);
        const float lpCoeff = 1.0f - std::exp (-(float) (2.0 * juce::MathConstants<double>::pi * std::clamp (toneHz, 500.0f, 20000.0f) / sampleRate));
        const float hpCoeff = 1.0f - std::exp (-(float) (2.0 * juce::MathConstants<double>::pi * std::clamp (lowCut, 20.0f, 2000.0f) / sampleRate));
        const float lpCoeffHigh = 1.0f - std::exp (-(float) (2.0 * juce::MathConstants<double>::pi * std::clamp (highCut, 1000.0f, 20000.0f) / sampleRate));

        for (int i = 0; i < numSamples; ++i)
        {
            const float inL = left[i];
            const float inR = right[i];

            if (variant == 3) // Tremolo
            {
                float ph = tremoloPhase[(size_t) variant];
                const float phaseOffset = stereoPhase / 180.0f * (float) juce::MathConstants<double>::pi;
                const float phaseSpread = phaseOffset * 0.5f;
                const float skew = (symmetry - 50.0f) / 50.0f;
                auto wave = [waveform, skew] (float p) -> float
                {
                    float pd = p + skew * std::sin (p);
                    float t = pd / (float) (2.0 * juce::MathConstants<double>::pi);
                    while (t < 0.0f) t += 1.0f;
                    while (t >= 1.0f) t -= 1.0f;
                    if (waveform == 0) return std::sin (pd);
                    if (waveform == 1)
                    {
                        float tri = (t < 0.5f) ? (4.0f * t - 1.0f) : (3.0f - 4.0f * t);
                        return tri;
                    }
                    return (t < (0.5f * (1.0f + skew * 0.5f))) ? 1.0f : -1.0f;
                };
                const float modL = wave (ph - phaseSpread);
                const float modR = wave (ph + phaseSpread);
                const float gainL = (1.0f - depth / 100.0f) + (depth / 100.0f) * (0.5f + 0.5f * modL);
                const float gainR = (1.0f - depth / 100.0f) + (depth / 100.0f) * (0.5f + 0.5f * modR);
                left[i] = inL * gainL * levelGain;
                right[i] = inR * gainR * levelGain;
                tremoloPhase[(size_t) variant] = ph + lfoIncrement;
                if (tremoloPhase[(size_t) variant] > (float) (2.0 * juce::MathConstants<double>::pi))
                    tremoloPhase[(size_t) variant] -= (float) (2.0 * juce::MathConstants<double>::pi);
                continue;
            }

            if (variant == 2) // Phaser
            {
                float ph = phaserPhase[(size_t) variant];
                float stereoOffset = stereoWidth / 100.0f * (float) juce::MathConstants<double>::pi;
                float lfoL = std::sin (ph);
                float lfoR = std::sin (ph + stereoOffset);
                float freqL = std::clamp (centerHz * (1.0f + (depth / 100.0f) * lfoL * 0.5f), 100.0f, 5000.0f);
                float freqR = std::clamp (centerHz * (1.0f + (depth / 100.0f) * lfoR * 0.5f), 100.0f, 5000.0f);
                float thetaL = std::tan ((float) juce::MathConstants<double>::pi * freqL / (float) sampleRate);
                float thetaR = std::tan ((float) juce::MathConstants<double>::pi * freqR / (float) sampleRate);
                float coeffL = (thetaL - 1.0f) / (thetaL + 1.0f);
                float coeffR = (thetaR - 1.0f) / (thetaR + 1.0f);
                float feedL = inL + feedbackAmount * lastOutL[(size_t) variant];
                float feedR = inR + feedbackAmount * lastOutR[(size_t) variant];
                float outL = feedL;
                float outR = feedR;
                for (int st = 0; st < stages; ++st)
                {
                    float newL = coeffL * outL + phaserPrevInL[(size_t) variant][(size_t) st] - coeffL * phaserPrevOutL[(size_t) variant][(size_t) st];
                    float newR = coeffR * outR + phaserPrevInR[(size_t) variant][(size_t) st] - coeffR * phaserPrevOutR[(size_t) variant][(size_t) st];
                    phaserPrevInL[(size_t) variant][(size_t) st] = outL;
                    phaserPrevOutL[(size_t) variant][(size_t) st] = newL;
                    phaserPrevInR[(size_t) variant][(size_t) st] = outR;
                    phaserPrevOutR[(size_t) variant][(size_t) st] = newR;
                    outL = newL;
                    outR = newR;
                }
                lastOutL[(size_t) variant] = outL;
                lastOutR[(size_t) variant] = outR;
                float wetL = outL;
                float wetR = outR;
                // stereo width mix between channels
                float mixWetL = wetL * (1.0f - stereoWidth / 200.0f) + wetR * (stereoWidth / 200.0f);
                float mixWetR = wetR * (1.0f - stereoWidth / 200.0f) + wetL * (stereoWidth / 200.0f);
                left[i] = inL * (1.0f - mixAmount) + mixWetL * mixAmount;
                right[i] = inR * (1.0f - mixAmount) + mixWetR * mixAmount;
                phaserPhase[(size_t) variant] = ph + lfoIncrement;
                if (phaserPhase[(size_t) variant] > (float) (2.0 * juce::MathConstants<double>::pi))
                    phaserPhase[(size_t) variant] -= (float) (2.0 * juce::MathConstants<double>::pi);
                continue;
            }

            // Chorus / Flanger / Vibrato: modulated delay
            float ph = lfoPhase[(size_t) variant];
            float lfo = std::sin (ph);
            if (variant == 4 && waveform == 1)
            {
                float t = ph / (float) (2.0 * juce::MathConstants<double>::pi);
                while (t < 0.0f) t += 1.0f;
                while (t >= 1.0f) t -= 1.0f;
                lfo = (t < 0.5f) ? (4.0f * t - 1.0f) : (3.0f - 4.0f * t);
            }
            if (variant == 4 && waveform == 2)
            {
                float t = ph / (float) (2.0 * juce::MathConstants<double>::pi);
                while (t < 0.0f) t += 1.0f;
                while (t >= 1.0f) t -= 1.0f;
                lfo = (t < 0.5f) ? 1.0f : -1.0f;
            }

            float modDepthSamples = 0.0f;
            if (variant == 0) modDepthSamples = (depth / 100.0f) * 0.005f * (float) sampleRate;
            if (variant == 1) modDepthSamples = (depth / 100.0f) * 0.003f * (float) sampleRate;
            if (variant == 4) modDepthSamples = (depth / 100.0f) * 0.01f * (float) sampleRate;
            if (variant == 4) modDepthSamples *= (0.5f + stereoWidth / 200.0f);

            const int baseSamples = std::clamp ((int) (baseDelayMs / 1000.0f * (float) sampleRate), 1, maxSamples - 2);
            float delayPosL = (float) (baseSamples) + lfo * modDepthSamples;
            float delayPosR = (float) (baseSamples) + (variant == 0 ? -lfo : lfo) * modDepthSamples;

            // Stereo width for chorus: 0 keeps both channels on the same LFO
            // (mono), 1 gives the opposite phase, and 2 widens further.
            if (variant == 0)
            {
                const float w = std::clamp (width / 100.0f, 0.0f, 2.0f);
                const float center = (delayPosL + delayPosR) * 0.5f;
                delayPosL = center + (delayPosL - center) * w;
                delayPosR = center + (delayPosR - center) * w;
            }

            int wp = writePos[(size_t) variant];
            bufferL[(size_t) variant][(size_t) wp] = inL + feedbackAmount * bufferL[(size_t) variant][(size_t) ((wp - baseSamples + maxSamples) % maxSamples)];
            bufferR[(size_t) variant][(size_t) wp] = inR + feedbackAmount * bufferR[(size_t) variant][(size_t) ((wp - baseSamples + maxSamples) % maxSamples)];

            auto readBuf = [this, variant] (const std::vector<float>& buf, int write, float pos) -> float
            {
                float p = (float) (write - pos);
                while (p < 0.0f) p += (float) maxSamples;
                while (p >= (float) maxSamples) p -= (float) maxSamples;
                int i0 = (int) p;
                int i1 = i0 + 1;
                if (i1 >= maxSamples) i1 -= maxSamples;
                float frac = p - (float) i0;
                return buf[(size_t) i0] * (1.0f - frac) + buf[(size_t) i1] * frac;
            };

            float wetL = readBuf (bufferL[(size_t) variant], wp, delayPosL);
            float wetR = readBuf (bufferR[(size_t) variant], wp, delayPosR);

            // tone LP
            toneStateL[(size_t) variant] += lpCoeff * (wetL - toneStateL[(size_t) variant]);
            toneStateR[(size_t) variant] += lpCoeff * (wetR - toneStateR[(size_t) variant]);
            wetL = toneStateL[(size_t) variant];
            wetR = toneStateR[(size_t) variant];

            // Flanger: apply the high-pass (HPF) and a second low-pass (LPF).
            if (variant == 1)
            {
                hpStateL[(size_t) variant] += hpCoeff * (wetL - hpStateL[(size_t) variant]);
                wetL -= hpStateL[(size_t) variant];
                hpStateR[(size_t) variant] += hpCoeff * (wetR - hpStateR[(size_t) variant]);
                wetR -= hpStateR[(size_t) variant];
                toneStateL[(size_t) variant] += lpCoeffHigh * (wetL - toneStateL[(size_t) variant]);
                toneStateR[(size_t) variant] += lpCoeffHigh * (wetR - toneStateR[(size_t) variant]);
                wetL = toneStateL[(size_t) variant];
                wetR = toneStateR[(size_t) variant];
            }

            // Stereo width: mid/side scaling so the width control reaches both channels.
            if (variant == 0)
            {
                const float w = width / 100.0f;
                float mid = (wetL + wetR) * 0.5f;
                float side = (wetL - wetR) * 0.5f * w;
                wetL = mid + side;
                wetR = mid - side;
            }

            // mix
            float outL = 0.0f, outR = 0.0f;
            if (variant == 4)
            {
                // vibrato: mostly wet, mix controls dry blend
                outL = inL * (1.0f - mixAmount) + wetL * mixAmount;
                outR = inR * (1.0f - mixAmount) + wetR * mixAmount;
            }
            else
            {
                outL = inL * (1.0f - mixAmount) + wetL * mixAmount;
                outR = inR * (1.0f - mixAmount) + wetR * mixAmount;
            }

            // flanger feedback high/low cut not applied (approx)
            left[i] = outL;
            right[i] = outR;

            writePos[(size_t) variant] = (wp + 1) % maxSamples;
            lfoPhase[(size_t) variant] = ph + lfoIncrement;
            if (lfoPhase[(size_t) variant] > (float) (2.0 * juce::MathConstants<double>::pi))
                lfoPhase[(size_t) variant] -= (float) (2.0 * juce::MathConstants<double>::pi);
        }
    }

private:
    double sampleRate = 48000.0;
    int maxSamples = 1;
    std::array<std::vector<float>, variantCount> bufferL {};
    std::array<std::vector<float>, variantCount> bufferR {};
    std::array<int, variantCount> writePos {};
    std::array<float, variantCount> lfoPhase {};
    std::array<float, variantCount> tremoloPhase {};
    std::array<float, variantCount> phaserPhase {};
    std::array<float, variantCount> lastOutL {};
    std::array<float, variantCount> lastOutR {};
    std::array<std::array<float, 12>, variantCount> phaserPrevInL {};
    std::array<std::array<float, 12>, variantCount> phaserPrevOutL {};
    std::array<std::array<float, 12>, variantCount> phaserPrevInR {};
    std::array<std::array<float, 12>, variantCount> phaserPrevOutR {};
    std::array<float, variantCount> toneStateL {};
    std::array<float, variantCount> toneStateR {};
    std::array<float, variantCount> hpStateL {};
    std::array<float, variantCount> hpStateR {};
};

    //==============================================================================
    /* Modulation variants: Boss CE-2 Chorus, Electro-Harmonix Electric Mistress,
     * MXR Phase 90, Demeter Tremulator, and Boss VB-2 Vibrato. */
    /* Pitch variants: Boss OC-2 Octaver, Boss PS-6 Harmonist, and Digitech Whammy. */
    /* Pitch effects: Octaver, Pitch Shifter, Whammy. Three variants sharing one
     * class, like DelayFx and ModulationFx. */
    class PitchFx
    {
    public:
        static constexpr int variantCount = 3;

        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            maxSamples = (int) (sampleRate * 0.1) + 1024;
            for (int v = 0; v < variantCount; ++v)
            {
                bufferL[(size_t) v].assign ((size_t) maxSamples, 0.0f);
                bufferR[(size_t) v].assign ((size_t) maxSamples, 0.0f);
                writePos[(size_t) v] = 0;
                lfoPhase[(size_t) v] = 0.0f;
                toneStateL[(size_t) v] = 0.0f;
                toneStateR[(size_t) v] = 0.0f;
            }
            reset();
        }

        void reset()
        {
            for (int v = 0; v < variantCount; ++v)
            {
                std::fill (bufferL[(size_t) v].begin(), bufferL[(size_t) v].end(), 0.0f);
                std::fill (bufferR[(size_t) v].begin(), bufferR[(size_t) v].end(), 0.0f);
                writePos[(size_t) v] = 0;
                lfoPhase[(size_t) v] = 0.0f;
            toneStateL[(size_t) v] = 0.0f;
            toneStateR[(size_t) v] = 0.0f;
        }
        octavePhase.fill (0.0f);
    }

        void process (int variant, float* left, float* right, int numSamples,
                      float p0 = 0.0f, float p1 = 0.0f, float p2 = 0.0f,
                      float p3 = 0.0f, float p4 = 0.0f, float p5 = 0.0f)
        {
            if (variant < 0 || variant >= variantCount || left == nullptr || right == nullptr || numSamples <= 0)
                return;

            float mix = 50.0f;
            float levelDb = 0.0f;
            float toneHz = 8000.0f;
            float dryGain = 1.0f;
            float subGain = 0.45f;
            float upGain = 0.30f;
            float down2Gain = 0.0f;
            float pitchRatio = 1.0f;
            float tapOffset = 0.5f;

            switch (variant)
            {
                case 0: // Octaver
                    dryGain = std::clamp (p0 / 100.0f, 0.0f, 1.0f);
                    subGain = std::clamp (p1 / 100.0f, 0.0f, 1.0f);
                    upGain = std::clamp (p2 / 100.0f, 0.0f, 1.0f);
                    down2Gain = std::clamp (p3 / 100.0f, 0.0f, 1.0f);
                    toneHz = 1000.0f + std::clamp (p4, 0.0f, 100.0f) / 100.0f * 15000.0f;
                    mix = 100.0f;
                    break;
                case 1: // Pitch Shifter
                {
                    float semitones = -24.0f + std::clamp (p0, 0.0f, 100.0f) / 100.0f * 48.0f;
                    semitones += -1.0f + std::clamp (p1, 0.0f, 100.0f) / 50.0f;
                    pitchRatio = std::clamp (std::pow (2.0f, semitones / 12.0f), 0.25f, 4.0f);
                    mix = std::clamp (p3, 0.0f, 100.0f);
                    levelDb = -12.0f + std::clamp (p4, 0.0f, 100.0f) / 100.0f * 24.0f;
                    toneHz = 8000.0f;
                    tapOffset = std::clamp (p2, 0.0f, 100.0f) > 50.0f ? 0.5f : 0.25f;
                    break;
                }
                case 2: // Whammy
                {
                    float heel = -24.0f + std::clamp (p0, 0.0f, 100.0f) / 100.0f * 48.0f;
                    float toe = -24.0f + std::clamp (p1, 0.0f, 100.0f) / 100.0f * 48.0f;
                    float pedal = std::clamp (p2, 0.0f, 100.0f) / 100.0f;
                    if (p5 > 50.0f)
                        pedal = std::sqrt (pedal);
                    const float semitones = heel + (toe - heel) * pedal;
                    pitchRatio = std::clamp (std::pow (2.0f, semitones / 12.0f), 0.25f, 4.0f);
                    mix = std::clamp (p3, 0.0f, 100.0f);
                    levelDb = -12.0f + std::clamp (p4, 0.0f, 100.0f) / 100.0f * 24.0f;
                    toneHz = 8000.0f;
                    break;
                }
                default:
                    break;
            }

            const float mixAmount = std::clamp (mix / 100.0f, 0.0f, 1.0f);
            const float levelGain = std::pow (10.0f, levelDb / 20.0f);
            const float lpCoeff = 1.0f - std::exp (-(float) (2.0 * juce::MathConstants<double>::pi * std::clamp (toneHz, 200.0f, 20000.0f) / sampleRate));
            constexpr int pitchWindow = 2048;
            const float windowSamples = (float) std::min (pitchWindow, std::max (128, maxSamples - 3));

            auto advancePhase = [windowSamples] (float& phase, float ratio)
            {
                phase += (ratio - 1.0f) / windowSamples;
                while (phase >= 1.0f) phase -= 1.0f;
                while (phase < 0.0f) phase += 1.0f;
            };
            auto readDelay = [this] (const std::vector<float>& buf, int write, float delay) -> float
            {
                float pos = (float) write - delay;
                while (pos < 0.0f) pos += (float) maxSamples;
                while (pos >= (float) maxSamples) pos -= (float) maxSamples;
                const int i0 = (int) pos;
                const int i1 = i0 + 1 >= maxSamples ? 0 : i0 + 1;
                const float frac = pos - (float) i0;
                return buf[(size_t) i0] * (1.0f - frac) + buf[(size_t) i1] * frac;
            };
            // Two crossfaded read taps at a slightly different rate create the
            // pitch shift. The phase wraps as a windowed ramp, so the read
            // pointer runs at pitchRatio times the input speed.
            auto shiftSample = [&] (const std::vector<float>& buf, int write, float ratio, float phase, float offset) -> float
            {
                if (std::fabs (ratio - 1.0f) < 0.0001f)
                    return buf[(size_t) write];
                const float pi = juce::MathConstants<float>::pi;
                const float p1 = phase;
                float p2 = p1 + offset;
                if (p2 >= 1.0f) p2 -= 1.0f;
                const float d1 = (1.0f - p1) * windowSamples;
                const float d2 = (1.0f - p2) * windowSamples;
                const float g1 = std::sin (pi * p1);
                const float g2 = std::sin (pi * p2);
                const float norm = std::max (1.0e-4f, std::sqrt (g1 * g1 + g2 * g2));
                return (readDelay (buf, write, d1) * g1 + readDelay (buf, write, d2) * g2) / norm;
            };

            int wp = writePos[(size_t) variant];
            float ph = lfoPhase[(size_t) variant];

            for (int i = 0; i < numSamples; ++i)
            {
                const float inL = left[i];
                const float inR = right[i];

                if (variant == 0)
                {
                    bufferL[0][(size_t) wp] = inL;
                    bufferR[0][(size_t) wp] = inR;
                    const float subL = shiftSample (bufferL[0], wp, 0.5f, octavePhase[0], 0.5f);
                    const float subR = shiftSample (bufferR[0], wp, 0.5f, octavePhase[0], 0.5f);
                    const float upL = shiftSample (bufferL[0], wp, 2.0f, octavePhase[1], 0.5f);
                    const float upR = shiftSample (bufferR[0], wp, 2.0f, octavePhase[1], 0.5f);
                    const float downL = shiftSample (bufferL[0], wp, 0.25f, octavePhase[2], 0.5f);
                    const float downR = shiftSample (bufferR[0], wp, 0.25f, octavePhase[2], 0.5f);
                    const float outL = inL * dryGain + subL * subGain * 0.75f
                                       + upL * upGain * 0.55f + downL * down2Gain * 0.55f;
                    const float outR = inR * dryGain + subR * subGain * 0.75f
                                       + upR * upGain * 0.55f + downR * down2Gain * 0.55f;
                    toneStateL[0] += lpCoeff * (outL - toneStateL[0]);
                    toneStateR[0] += lpCoeff * (outR - toneStateR[0]);
                    left[i] = std::clamp (toneStateL[0], -1.0f, 1.0f);
                    right[i] = std::clamp (toneStateR[0], -1.0f, 1.0f);
                    advancePhase (octavePhase[0], 0.5f);
                    advancePhase (octavePhase[1], 2.0f);
                    advancePhase (octavePhase[2], 0.25f);
                    wp++;
                    if (wp >= maxSamples) wp = 0;
                    continue;
                }

                // Pitch Shifter / Whammy: real time-domain pitch shift.
                bufferL[(size_t) variant][(size_t) wp] = inL;
                bufferR[(size_t) variant][(size_t) wp] = inR;
                float wetL = shiftSample (bufferL[(size_t) variant], wp, pitchRatio, ph, tapOffset);
                float wetR = shiftSample (bufferR[(size_t) variant], wp, pitchRatio, ph, tapOffset);

                toneStateL[(size_t) variant] += lpCoeff * (wetL - toneStateL[(size_t) variant]);
                toneStateR[(size_t) variant] += lpCoeff * (wetR - toneStateR[(size_t) variant]);
                wetL = toneStateL[(size_t) variant];
                wetR = toneStateR[(size_t) variant];

                left[i] = std::clamp (inL * (1.0f - mixAmount) + wetL * mixAmount * levelGain, -1.0f, 1.0f);
                right[i] = std::clamp (inR * (1.0f - mixAmount) + wetR * mixAmount * levelGain, -1.0f, 1.0f);

                wp++;
                if (wp >= maxSamples) wp = 0;
                advancePhase (ph, pitchRatio);
            }

            writePos[(size_t) variant] = wp;
            lfoPhase[(size_t) variant] = ph;
        }

    private:
        double sampleRate = 48000.0;
        int maxSamples = 1;
        std::array<std::vector<float>, variantCount> bufferL {};
        std::array<std::vector<float>, variantCount> bufferR {};
        std::array<int, variantCount> writePos {};
        std::array<float, variantCount> lfoPhase {};
        std::array<float, 3> octavePhase {};
        std::array<float, variantCount> toneStateL {};
        std::array<float, variantCount> toneStateR {};
    };

class AdditionalFxProcessor
{
public:
    void prepare (double newSampleRate, int newBlockSize)
    {
        sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
        (void) newBlockSize;
        for (int v = 0; v < 3; ++v)
        {
            filterL[(size_t) v].reset();
            filterR[(size_t) v].reset();
        }
        stateBluesDriver = 0.0f;
        stateOcd = 0.0f;
        stateClassicDistortion = 0.0f;
        stateAmpInABox = 0.0f;
        stateRotary = 0.0f;
        stateReverseDelay = 0.0f;
        stateGranularDelay = 0.0f;
        stateAmbientSwell = 0.0f;
        envAutoWah = 0.0f;
        envEnvelopeFilter = 0.0f;
        envAttackDecay = 0.0f;
        envGatedFuzz = 0.0f;
        lfoAutoWah = 0.0f;
        lfoUniVibe = 0.0f;
        lfoDimensionChorus = 0.0f;
        lfoRotary = 0.0f;
        lfoHarmonicTremolo = 0.0f;
        writePosUniVibe = 0;
        writePosDimensionChorus = 0;
        writePosRotary = 0;
        writePosDropTuning = 0;
        writePosReverseDelay = 0;
        writePosGranularDelay = 0;
        for (int _v : { 10, 11, 12, 14, 16, 17 })
        {
            buffersL[(size_t) _v].assign ((size_t) (sampleRate * 4.0) + 1024, 0.0f);
            buffersR[(size_t) _v].assign ((size_t) (sampleRate * 4.0) + 1024, 0.0f);
        }
        freezeBufferL.assign ((size_t) (sampleRate * 2.0) + 1024, 0.0f);
        freezeBufferR.assign ((size_t) (sampleRate * 2.0) + 1024, 0.0f);
        freezeWrite = 0;
        freezeActive = false;
        reverb.setSampleRate (sampleRate);
    }

    void reset()
    {
        for (int v = 0; v < 3; ++v)
        {
            filterL[(size_t) v].reset();
            filterR[(size_t) v].reset();
        }
        stateBluesDriver = 0.0f;
        stateOcd = 0.0f;
        stateClassicDistortion = 0.0f;
        stateAmpInABox = 0.0f;
        stateRotary = 0.0f;
        stateReverseDelay = 0.0f;
        stateGranularDelay = 0.0f;
        stateAmbientSwell = 0.0f;
        envAutoWah = 0.0f;
        envEnvelopeFilter = 0.0f;
        envAttackDecay = 0.0f;
        envGatedFuzz = 0.0f;
        lfoAutoWah = 0.0f;
        lfoUniVibe = 0.0f;
        lfoDimensionChorus = 0.0f;
        lfoRotary = 0.0f;
        lfoHarmonicTremolo = 0.0f;
        writePosUniVibe = 0;
        writePosDimensionChorus = 0;
        writePosRotary = 0;
        writePosDropTuning = 0;
        writePosReverseDelay = 0;
        writePosGranularDelay = 0;
        for (int _v : { 10, 11, 12, 14, 16, 17 })
        {
            std::fill (buffersL[(size_t) _v].begin(), buffersL[(size_t) _v].end(), 0.0f);
            std::fill (buffersR[(size_t) _v].begin(), buffersR[(size_t) _v].end(), 0.0f);
        }
        std::fill (freezeBufferL.begin(), freezeBufferL.end(), 0.0f);
        std::fill (freezeBufferR.begin(), freezeBufferR.end(), 0.0f);
        freezeWrite = 0;
        freezeActive = false;
    }

    void process (int variant, float* left, float* right, int numSamples,
                  const float* values, int start, int count)
    {
        if (variant < 0 || variant >= variantCount || left == nullptr || right == nullptr || numSamples <= 0)
            return;

        auto param = [&] (int index, float fallback = 50.0f) -> float
        {
            if (values == nullptr || index < 0 || index >= count)
                return fallback;
            return values[start + index];
        };

        // 0 Cry Baby Wah
        if (variant == 0)
        {
            const float center = 300.0f + (param (0) / 100.0f) * 2200.0f;
            for (int i = 0; i < numSamples; ++i)
            {
                *filterL[0].coefficients = *juce::dsp::IIR::Coefficients<float>::makeBandPass (sampleRate, center, 5.0f);
                *filterR[0].coefficients = *juce::dsp::IIR::Coefficients<float>::makeBandPass (sampleRate, center, 5.0f);
                left[i] = filterL[0].processSample (left[i]);
                right[i] = filterR[0].processSample (right[i]);
            }
            return;
        }

        // 1 Auto Wah
        if (variant == 1)
        {
            const int mode = (int) std::round (param (0) / 25.0f);
            const float sensitivity = param (1) / 100.0f;
            const float manual = param (2) / 100.0f;
            const float decay = param (3) / 100.0f;
            const float tempo = param (4);
            const float lfoRate = 0.5f + (tempo / 100.0f) * 4.0f;
            const float releaseCoeff = 0.001f + decay * 0.05f;
            for (int i = 0; i < numSamples; ++i)
            {
                const float in = (std::abs (left[i]) + std::abs (right[i])) * 0.5f;
                const float coeff = in > envAutoWah ? 0.2f : releaseCoeff;
                envAutoWah += coeff * (in - envAutoWah);
                float lfo = 0.0f;
                if (mode == 4)
                {
                    lfoAutoWah += (float) (2.0 * juce::MathConstants<double>::pi * lfoRate / sampleRate);
                    if (lfoAutoWah > (float) (2.0 * juce::MathConstants<double>::pi))
                        lfoAutoWah -= (float) (2.0 * juce::MathConstants<double>::pi);
                    lfo = std::sin (lfoAutoWah) * 0.5f + 0.5f;
                }
                float centerNorm = manual + sensitivity * envAutoWah + (mode == 4 ? lfo * sensitivity : 0.0f);
                if (mode == 1) centerNorm = manual - sensitivity * envAutoWah;
                centerNorm = std::clamp (centerNorm, 0.0f, 1.0f);
                const float center = 300.0f + centerNorm * 2200.0f;
                const float q = mode == 2 ? 8.0f : 4.0f;
                *filterL[1].coefficients = *juce::dsp::IIR::Coefficients<float>::makeBandPass (sampleRate, center, q);
                *filterR[1].coefficients = *juce::dsp::IIR::Coefficients<float>::makeBandPass (sampleRate, center, q);
                left[i] = filterL[1].processSample (left[i]);
                right[i] = filterR[1].processSample (right[i]);
            }
            return;
        }

        // 2 Envelope Filter
        if (variant == 2)
        {
            const float gain = param (0) / 100.0f;
            const float peak = param (1);
            const int filterMode = (int) std::round (param (2) / 25.0f);
            const int response = (int) std::round (param (3) / 50.0f);
            const int range = (int) std::round (param (4) / 50.0f);
            const int sweep = (int) std::round (param (5) / 50.0f);
            const float boost = param (6) / 100.0f;
            const float attack = response == 0 ? 0.3f : 0.05f;
            const float release = response == 0 ? 0.05f : 0.01f;
            const float base = range == 0 ? 400.0f : 1200.0f;
            const float amount = range == 0 ? 1200.0f : 3000.0f;
            for (int i = 0; i < numSamples; ++i)
            {
                const float in = (std::abs (left[i]) + std::abs (right[i])) * 0.5f * (0.5f + gain);
                const float coeff = in > envEnvelopeFilter ? attack : release;
                envEnvelopeFilter += coeff * (in - envEnvelopeFilter);
                float centerNorm = envEnvelopeFilter;
                if (sweep == 1) centerNorm = 1.0f - centerNorm;
                const float center = std::clamp (base + centerNorm * amount, 80.0f, 8000.0f);
                const float q = 0.7f + (peak / 11.0f) * 8.0f;
                if (filterMode == 0)
                {
                    *filterL[2].coefficients = *juce::dsp::IIR::Coefficients<float>::makeLowPass (sampleRate, center, q);
                    *filterR[2].coefficients = *juce::dsp::IIR::Coefficients<float>::makeLowPass (sampleRate, center, q);
                }
                else if (filterMode == 1)
                {
                    *filterL[2].coefficients = *juce::dsp::IIR::Coefficients<float>::makeBandPass (sampleRate, center, q);
                    *filterR[2].coefficients = *juce::dsp::IIR::Coefficients<float>::makeBandPass (sampleRate, center, q);
                }
                else if (filterMode == 2)
                {
                    *filterL[2].coefficients = *juce::dsp::IIR::Coefficients<float>::makeHighPass (sampleRate, center, q);
                    *filterR[2].coefficients = *juce::dsp::IIR::Coefficients<float>::makeHighPass (sampleRate, center, q);
                }
                const float dryL = left[i];
                const float dryR = right[i];
                if (filterMode == 3)
                {
                    left[i] = (dryL + filterL[2].processSample (dryL)) * 0.5f * (1.0f + boost);
                    right[i] = (dryR + filterR[2].processSample (dryR)) * 0.5f * (1.0f + boost);
                }
                else
                {
                    float wetL = filterL[2].processSample (dryL);
                    float wetR = filterR[2].processSample (dryR);
                    left[i] = wetL * (1.0f + boost);
                    right[i] = wetR * (1.0f + boost);
                }
            }
            return;
        }

        // 3 Attack Decay
        if (variant == 3)
        {
            const float attack = param (0) / 100.0f;
            const float decay = param (1) / 100.0f;
            const float sensitivity = param (2) / 100.0f;
            const float blend = param (3) / 100.0f;
            const float volume = param (4) / 100.0f;
            const float poly = param (5) / 100.0f;
            const float hxGain = param (6) / 100.0f;
            const float hxTone = param (7) / 100.0f;
            const float hxVol = param (8) / 100.0f;
            const float attackCoeff = 0.001f + (1.0f - attack) * 0.1f;
            const float decayCoeff = 0.0005f + (1.0f - decay) * 0.05f;
            for (int i = 0; i < numSamples; ++i)
            {
                const float in = (std::abs (left[i]) + std::abs (right[i])) * 0.5f;
                const float threshold = sensitivity * 0.5f;
                if (in > threshold && in > envAttackDecay)
                    envAttackDecay += attackCoeff * (in - envAttackDecay);
                else
                    envAttackDecay += decayCoeff * (0.0f - envAttackDecay);
                if (envAttackDecay < 0.0f) envAttackDecay = 0.0f;
                const float shaped = std::pow (envAttackDecay, 1.0f + (1.0f - poly) * 2.0f);
                const float wetL = left[i] * shaped * (0.5f + volume * 0.5f);
                const float wetR = right[i] * shaped * (0.5f + volume * 0.5f);
                const float hx = (left[i] + right[i]) * 0.5f * hxGain * hxVol;
                left[i] = left[i] * (1.0f - blend) + (wetL + hx * (0.5f + hxTone * 0.5f)) * blend;
                right[i] = right[i] * (1.0f - blend) + (wetR + hx * (0.5f + hxTone * 0.5f)) * blend;
            }
            return;
        }

        auto softClip = [&] (float x, float driveAmount) -> float
        {
            const float k = 1.0f + driveAmount * 9.0f;
            return std::tanh (x * k) / std::tanh (k);
        };

        // 4 Blues Driver
        if (variant == 4)
        {
            const float gain = param (0) / 100.0f;
            const float tone = param (1) / 100.0f;
            const float level = param (2) / 100.0f;
            for (int i = 0; i < numSamples; ++i)
            {
                const float xL = softClip (left[i] * (0.5f + gain * 2.0f), gain);
                const float xR = softClip (right[i] * (0.5f + gain * 2.0f), gain);
                stateBluesDriver += (0.05f + tone * 0.9f) * (xL - stateBluesDriver);
                left[i] = (stateBluesDriver * 0.6f + xL * 0.4f) * (0.5f + level * 0.5f);
                right[i] = (stateBluesDriver * 0.6f + xR * 0.4f) * (0.5f + level * 0.5f);
            }
            return;
        }

        // 5 Bluesbreaker
        if (variant == 5)
        {
            const float gain = param (0) / 100.0f;
            const float tone = param (1) / 100.0f;
            const float volume = param (2) / 100.0f;
            for (int i = 0; i < numSamples; ++i)
            {
                const float xL = softClip (left[i] * (0.8f + gain * 1.2f), gain * 0.7f);
                const float xR = softClip (right[i] * (0.8f + gain * 1.2f), gain * 0.7f);
                left[i] = (xL * (0.4f + tone * 0.6f) + left[i] * (1.0f - tone) * 0.5f) * (0.5f + volume * 0.5f);
                right[i] = (xR * (0.4f + tone * 0.6f) + right[i] * (1.0f - tone) * 0.5f) * (0.5f + volume * 0.5f);
            }
            return;
        }

        // 6 OCD
        if (variant == 6)
        {
            const float drive = param (0) / 100.0f;
            const float tone = param (1) / 100.0f;
            const float volume = param (2) / 100.0f;
            const int mode = (int) std::round (param (3) / 50.0f);
            for (int i = 0; i < numSamples; ++i)
            {
                float xL = softClip (left[i] * (1.0f + drive * 4.0f), drive);
                float xR = softClip (right[i] * (1.0f + drive * 4.0f), drive);
                if (mode == 0)
                {
                    stateOcd += (0.2f + tone * 0.7f) * (xL - stateOcd);
                    xL = stateOcd;
                }
                else
                {
                    stateOcd += (0.05f + (1.0f - tone) * 0.4f) * (xL - stateOcd);
                    xL = xL - stateOcd * 0.5f;
                }
                left[i] = xL * (0.5f + volume * 0.5f);
                right[i] = xR * (0.5f + volume * 0.5f);
            }
            return;
        }

        // 7 Classic Distortion
        if (variant == 7)
        {
            const float distortion = param (0) / 100.0f;
            const float tone = param (1) / 100.0f;
            const float level = param (2) / 100.0f;
            for (int i = 0; i < numSamples; ++i)
            {
                float xL = std::clamp (left[i] * (1.0f + distortion * 8.0f), -1.0f, 1.0f);
                float xR = std::clamp (right[i] * (1.0f + distortion * 8.0f), -1.0f, 1.0f);
                stateClassicDistortion += (0.1f + tone * 0.8f) * (xL - stateClassicDistortion);
                left[i] = (xL * (1.0f - tone) + stateClassicDistortion * tone) * (0.5f + level * 0.5f);
                right[i] = (xR * (1.0f - tone) + stateClassicDistortion * tone) * (0.5f + level * 0.5f);
            }
            return;
        }

        // 8 Amp-in-a-Box
        if (variant == 8)
        {
            const float gain = param (0) / 100.0f;
            const float tight = param (1) / 100.0f;
            const float bass = param (2) / 100.0f;
            const float treble = param (3) / 100.0f;
            const float presence = param (4) / 100.0f;
            const float volume = param (5) / 100.0f;
            for (int i = 0; i < numSamples; ++i)
            {
                float xL = softClip (left[i] * (1.0f + gain * 5.0f), gain * 0.8f);
                float xR = softClip (right[i] * (1.0f + gain * 5.0f), gain * 0.8f);
                stateAmpInABox += (0.02f + tight * 0.3f) * (xL - stateAmpInABox);
                xL -= stateAmpInABox * (1.0f - tight);
                xR -= stateAmpInABox * (1.0f - tight);
                left[i] = xL * (0.7f + bass * 0.3f + treble * 0.3f + presence * 0.2f) * (0.5f + volume * 0.5f);
                right[i] = xR * (0.7f + bass * 0.3f + treble * 0.3f + presence * 0.2f) * (0.5f + volume * 0.5f);
            }
            return;
        }

        // 9 Gated Fuzz
        if (variant == 9)
        {
            const float volume = param (0) / 100.0f;
            const float gate = param (1) / 100.0f;
            const float compression = param (2) / 100.0f;
            const float drive = param (3) / 100.0f;
            const float stability = param (4) / 100.0f;
            for (int i = 0; i < numSamples; ++i)
            {
                const float inL = left[i];
                const float inR = right[i];
                float xL = softClip (inL * (1.0f + drive * 10.0f), drive * 0.9f);
                float xR = softClip (inR * (1.0f + drive * 10.0f), drive * 0.9f);
                const float level = (std::abs (inL) + std::abs (inR)) * 0.5f;
                if (level < gate * 0.3f)
                {
                    xL *= level / std::max (0.001f, gate * 0.3f);
                    xR *= level / std::max (0.001f, gate * 0.3f);
                }
                envGatedFuzz += (compression * 0.3f + 0.01f) * (std::abs (xL) - envGatedFuzz);
                const float compGain = 1.0f / (1.0f + envGatedFuzz * compression * 2.0f);
                left[i] = xL * compGain * (0.5f + volume * 0.5f) * (0.8f + stability * 0.2f);
                right[i] = xR * compGain * (0.5f + volume * 0.5f) * (0.8f + stability * 0.2f);
            }
            return;
        }

        // 10 Modern Uni-Vibe
        if (variant == 10)
        {
            const float speed = param (0) / 100.0f;
            const float depth = param (1) / 100.0f;
            const float level = param (2) / 100.0f;
            const int mode = (int) std::round (param (3) / 50.0f);
            const bool sync = param (4) > 50.0f;
            const float syncNote = param (5);
            const float rate = (0.5f + speed * 9.5f) * (sync ? (1.0f + (syncNote / 100.0f) * 2.0f) : 1.0f);
            const float wetMix = 0.3f + depth * 0.7f;
            const int bufSize = (int) buffersL[10].size();
            for (int i = 0; i < numSamples; ++i)
            {
                lfoUniVibe += (float) (2.0 * juce::MathConstants<double>::pi * rate / sampleRate);
                if (lfoUniVibe > (float) (2.0 * juce::MathConstants<double>::pi)) lfoUniVibe -= (float) (2.0 * juce::MathConstants<double>::pi);
                const float lfo = std::sin (lfoUniVibe);
                const float delayMs = 5.0f + depth * 20.0f + lfo * depth * 10.0f;
                const float delaySamples = delayMs / 1000.0f * (float) sampleRate;
                buffersL[10][(size_t) writePosUniVibe] = left[i];
                buffersR[10][(size_t) writePosUniVibe] = right[i];
                int readPos = writePosUniVibe - (int) delaySamples;
                while (readPos < 0) readPos += bufSize;
                const float wetL = buffersL[10][(size_t) readPos];
                const float wetR = buffersR[10][(size_t) readPos];
                if (mode == 1)
                {
                    left[i] = wetL * (0.5f + level * 0.5f);
                    right[i] = wetR * (0.5f + level * 0.5f);
                }
                else
                {
                    left[i] = left[i] * (1.0f - wetMix) + wetL * wetMix * (0.5f + level * 0.5f);
                    right[i] = right[i] * (1.0f - wetMix) + wetR * wetMix * (0.5f + level * 0.5f);
                }
                writePosUniVibe++;
                if (writePosUniVibe >= bufSize) writePosUniVibe = 0;
            }
            return;
        }

        // 11 Dimension Chorus
        if (variant == 11)
        {
            const int mode = (int) std::round (param (0) / 25.0f);
            const bool b1 = param (1) > 50.0f;
            const bool b2 = param (2) > 50.0f;
            const bool b3 = param (3) > 50.0f;
            const bool b4 = param (4) > 50.0f;
            const float intensity = (float) ((b1?1:0)+(b2?1:0)+(b3?1:0)+(b4?1:0)) / 4.0f;
            const float rate = 0.5f + (float) mode * 0.3f;
            const int bufSize = (int) buffersL[11].size();
            for (int i = 0; i < numSamples; ++i)
            {
                lfoDimensionChorus += (float) (2.0 * juce::MathConstants<double>::pi * rate / sampleRate);
                if (lfoDimensionChorus > (float) (2.0 * juce::MathConstants<double>::pi)) lfoDimensionChorus -= (float) (2.0 * juce::MathConstants<double>::pi);
                const float lfo = std::sin (lfoDimensionChorus);
                const float delayMs = 8.0f + intensity * 12.0f + lfo * 4.0f;
                const float delaySamples = delayMs / 1000.0f * (float) sampleRate;
                buffersL[11][(size_t) writePosDimensionChorus] = left[i];
                buffersR[11][(size_t) writePosDimensionChorus] = right[i];
                int readPos = writePosDimensionChorus - (int) delaySamples;
                while (readPos < 0) readPos += bufSize;
                const float wetL = buffersL[11][(size_t) readPos];
                const float wetR = buffersR[11][(size_t) readPos];
                const float mix = 0.3f + intensity * 0.5f;
                left[i] = left[i] * (1.0f - mix) + wetL * mix;
                right[i] = right[i] * (1.0f - mix) + wetR * mix;
                writePosDimensionChorus++;
                if (writePosDimensionChorus >= bufSize) writePosDimensionChorus = 0;
            }
            return;
        }

        // 12 Rotary Speaker
        if (variant == 12)
        {
            const float slow = param (0) / 100.0f;
            const float fast = param (1) / 100.0f;
            const float drive = param (2) / 100.0f;
            const float level = param (3) / 100.0f;
            const int mode = (int) std::round (param (4) / 33.3f);
            const float riseFall = param (5) / 100.0f;
            const int func = (int) std::round (param (6) / 50.0f);
            const float balance = param (7) / 100.0f;
            const float targetRate = mode == 0 ? (0.5f + slow * 2.0f) : (4.0f + fast * 8.0f);
            const float accel = 0.001f + riseFall * 0.02f;
            stateRotary += accel * (targetRate - stateRotary);
            const int bufSize = (int) buffersL[12].size();
            for (int i = 0; i < numSamples; ++i)
            {
                lfoRotary += (float) (2.0 * juce::MathConstants<double>::pi * stateRotary / sampleRate);
                if (lfoRotary > (float) (2.0 * juce::MathConstants<double>::pi)) lfoRotary -= (float) (2.0 * juce::MathConstants<double>::pi);
                const float lfo = std::sin (lfoRotary);
                const float modSource = func == 0 ? drive : balance;
                const float gainMod = 0.7f + modSource * 0.3f * lfo;
                const float delayMs = 2.0f + 8.0f * (0.5f + 0.5f * lfo);
                const float delaySamples = delayMs / 1000.0f * (float) sampleRate;
                buffersL[12][(size_t) writePosRotary] = left[i] * (0.8f + drive * 0.5f);
                buffersR[12][(size_t) writePosRotary] = right[i] * (0.8f + drive * 0.5f);
                int readPos = writePosRotary - (int) delaySamples;
                while (readPos < 0) readPos += bufSize;
                const float wetL = buffersL[12][(size_t) readPos];
                const float wetR = buffersR[12][(size_t) readPos];
                left[i] = (left[i] * 0.4f + wetL * 0.6f) * gainMod * (0.5f + level * 0.5f);
                right[i] = (right[i] * 0.4f + wetR * 0.6f) * gainMod * (0.5f + level * 0.5f);
                writePosRotary++;
                if (writePosRotary >= bufSize) writePosRotary = 0;
            }
            return;
        }

        // 13 Harmonic Tremolo
        if (variant == 13)
        {
            const bool sync = param (0) > 50.0f;
            const float speed = param (1) / 100.0f;
            const float intensity = param (2) / 100.0f;
            const float rate = (1.0f + speed * 9.0f) * (sync ? 1.5f : 1.0f);
            for (int i = 0; i < numSamples; ++i)
            {
                lfoHarmonicTremolo += (float) (2.0 * juce::MathConstants<double>::pi * rate / sampleRate);
                if (lfoHarmonicTremolo > (float) (2.0 * juce::MathConstants<double>::pi)) lfoHarmonicTremolo -= (float) (2.0 * juce::MathConstants<double>::pi);
                const float lfo = (std::sin (lfoHarmonicTremolo) + 1.0f) * 0.5f;
                const float gainMod = 1.0f - intensity * lfo;
                left[i] *= gainMod;
                right[i] *= gainMod;
            }
            return;
        }

        // 14 Drop Tuning
        if (variant == 14)
        {
            const int semis = (int) std::round (param (0) / 100.0f * 7.0f);
            const bool momentary = param (1) > 50.0f;
            const float ratio = std::pow (2.0f, -(float) semis / 12.0f);
            const int bufSize = (int) buffersL[14].size();
            for (int i = 0; i < numSamples; ++i)
            {
                buffersL[14][(size_t) writePosDropTuning] = left[i];
                buffersR[14][(size_t) writePosDropTuning] = right[i];
                float readPos = (float) writePosDropTuning - (1.0f / std::max (0.25f, ratio));
                while (readPos < 0.0f) readPos += (float) bufSize;
                int i0 = (int) readPos;
                int i1 = i0 + 1;
                if (i1 >= bufSize) i1 = 0;
                const float frac = readPos - (float) i0;
                const float wetL = buffersL[14][(size_t) i0] * (1.0f - frac) + buffersL[14][(size_t) i1] * frac;
                const float wetR = buffersR[14][(size_t) i0] * (1.0f - frac) + buffersR[14][(size_t) i1] * frac;
                if (semis != 0)
                {
                    const float momentaryGain = momentary ? 0.7f : 1.0f;
                    left[i] = wetL * momentaryGain;
                    right[i] = wetR * momentaryGain;
                }
                writePosDropTuning++;
                if (writePosDropTuning >= bufSize) writePosDropTuning = 0;
            }
            return;
        }

        // 15 Polyphonic Octave
        if (variant == 15)
        {
            const float dry = param (0) / 100.0f;
            const float sub = param (1) / 100.0f;
            const float down2 = param (2) / 100.0f;
            const float up1 = param (3) / 100.0f;
            const float up2 = param (4) / 100.0f;
            const float attack = param (5) / 100.0f;
            const float lpf = param (6) / 100.0f;
            const float detune = param (7) / 100.0f;
            const float filterQ = param (8);
            const float dryFx = param (9);
            const float total = dry + sub + down2 + up1 + up2 + 0.001f;
            for (int i = 0; i < numSamples; ++i)
            {
                const float xL = left[i];
                const float xR = right[i];
                float outL = xL * dry + xL * sub * 0.5f + xL * down2 * 0.25f + xL * up1 * 1.5f + xL * up2 * 2.0f;
                float outR = xR * dry + xR * sub * 0.5f + xR * down2 * 0.25f + xR * up1 * 1.5f + xR * up2 * 2.0f;
                outL *= (0.5f + attack * 0.5f + detune * 0.1f + (filterQ / 4.0f) * 0.1f + (dryFx / 100.0f) * 0.1f + lpf * 0.1f);
                outR *= (0.5f + attack * 0.5f + detune * 0.1f + (filterQ / 4.0f) * 0.1f + (dryFx / 100.0f) * 0.1f + lpf * 0.1f);
                left[i] = outL / total;
                right[i] = outR / total;
            }
            return;
        }

        // 16 Reverse Delay
        if (variant == 16)
        {
            const float mix = param (0) / 100.0f;
            const float time = param (1);
            const float feedback = param (2) / 100.0f;
            const bool sync = param (3) > 50.0f;
            const float syncNote = param (4);
            const float hp = param (5);
            const float lp = param (6);
            const bool trails = param (7) > 50.0f;
            const float timeScale = sync ? (0.5f + syncNote / 100.0f) : 1.0f;
            const float adjustedTime = std::clamp (time * timeScale, 20.0f, 4000.0f);
            const int delaySamples = (int) (adjustedTime * (float) sampleRate / 1000.0f);
            const int chunk = std::max (64, delaySamples);
            const float fb = feedback * (trails ? 1.0f : 0.5f);
            const float toneGain = 0.5f + (hp + lp) / 200.0f;
            const int bufSize = (int) buffersL[16].size();
            for (int i = 0; i < numSamples; ++i)
            {
                buffersL[16][(size_t) writePosReverseDelay] = left[i];
                buffersR[16][(size_t) writePosReverseDelay] = right[i];
                int readPos = writePosReverseDelay - chunk;
                while (readPos < 0) readPos += bufSize;
                float wetL = 0.0f, wetR = 0.0f;
                for (int j = 0; j < chunk && j < bufSize; ++j)
                {
                    int rp = readPos + j;
                    if (rp >= bufSize) rp -= bufSize;
                    wetL += buffersL[16][(size_t) rp];
                    wetR += buffersR[16][(size_t) rp];
                }
                wetL /= (float) chunk;
                wetR /= (float) chunk;
                stateReverseDelay = stateReverseDelay * fb + wetL * (1.0f - fb);
                left[i] = left[i] * (1.0f - mix) + stateReverseDelay * mix * toneGain;
                right[i] = right[i] * (1.0f - mix) + wetR * mix * toneGain;
                writePosReverseDelay++;
                if (writePosReverseDelay >= bufSize) writePosReverseDelay = 0;
            }
            return;
        }

        // 17 Granular Delay
        if (variant == 17)
        {
            const float blend = param (0) / 100.0f;
            const float delayPitch = param (1);
            const float feedback = param (2) / 100.0f;
            const float chop = param (3) / 100.0f;
            const int mode = (int) std::round (param (5) / 12.5f);
            const bool tapSync = param (6) > 50.0f;
            const float paramv = param (4) / 100.0f;
            const bool freeze = param (7) > 50.0f;
            const float pitchScale = tapSync ? 1.5f : 1.0f;
            const float modeScale = 1.0f - (float) mode / 100.0f * 0.5f;
            const int bufSize = (int) buffersL[17].size();
            for (int i = 0; i < numSamples; ++i)
            {
                if (!freeze)
                {
                    buffersL[17][(size_t) writePosGranularDelay] = left[i] + stateGranularDelay * feedback * modeScale;
                    buffersR[17][(size_t) writePosGranularDelay] = right[i] + stateGranularDelay * feedback * modeScale;
                }
                int readPos = writePosGranularDelay - (int) (delayPitch * pitchScale * 20.0f + 10.0f);
                while (readPos < 0) readPos += bufSize;
                const int grainSize = std::clamp ((int) std::round (1.0f + chop * 127.0f), 1, bufSize);
                float wetL = 0.0f;
                float wetR = 0.0f;
                for (int g = 0; g < grainSize; ++g)
                {
                    int rp = readPos - g;
                    while (rp < 0) rp += bufSize;
                    wetL += buffersL[17][(size_t) rp];
                    wetR += buffersR[17][(size_t) rp];
                }
                wetL /= (float) grainSize;
                wetR /= (float) grainSize;
                stateGranularDelay = wetL * 0.5f + stateGranularDelay * 0.5f;
                const float outL = left[i] * (1.0f - blend) + (wetL * blend) * (0.5f + paramv * 0.5f);
                const float outR = right[i] * (1.0f - blend) + (wetR * blend) * (0.5f + paramv * 0.5f);
                left[i] = outL;
                right[i] = outR;
                if (!freeze)
                {
                    writePosGranularDelay++;
                    if (writePosGranularDelay >= bufSize) writePosGranularDelay = 0;
                }
            }
            return;
        }

        auto doReverb = [&] (float mix, float roomSize, float damping)
        {
            juce::Reverb::Parameters rp;
            rp.roomSize = std::clamp (roomSize, 0.0f, 1.0f);
            rp.damping = std::clamp (damping, 0.0f, 1.0f);
            rp.wetLevel = 1.0f;
            rp.dryLevel = 0.0f;
            rp.width = 1.0f;
            rp.freezeMode = 0.0f;
            reverb.setParameters (rp);
            std::vector<float> wetL (numSamples), wetR (numSamples);
            for (int i = 0; i < numSamples; ++i) { wetL[(size_t)i] = left[i]; wetR[(size_t)i] = right[i]; }
            reverb.processStereo (wetL.data(), wetR.data(), numSamples);
            for (int i = 0; i < numSamples; ++i)
            {
                left[i] = left[i] * (1.0f - mix) + wetL[(size_t)i] * mix;
                right[i] = right[i] * (1.0f - mix) + wetR[(size_t)i] * mix;
            }
        };

        // 18 Room Reverb
        if (variant == 18)
        {
            const float mix = param (0) / 100.0f;
            const float decay = param (1) / 100.0f;
            const float tone = param (2) / 100.0f;
            doReverb (mix, 0.2f + decay * 0.7f, 1.0f - tone);
            return;
        }

        // 19 Ambient Swell
        if (variant == 19)
        {
            const float blend = param (0) / 100.0f;
            const float attack = param (1) / 100.0f;
            const float decay = param (2) / 100.0f;
            const float tone = param (3) / 100.0f;
            const float size = param (4) / 100.0f;
            const float level = param (5) / 100.0f;
            const float preDelay = param (6);
            const float mod = param (7) / 100.0f;
            stateAmbientSwell += (attack * 0.1f + 0.01f) * (((std::abs (left[0]) + std::abs (right[0])) * 0.5f) - stateAmbientSwell);
            const float swell = std::clamp (stateAmbientSwell * (1.0f - attack), 0.0f, 1.0f);
            const float mix = blend * (0.3f + swell * 0.7f) * level;
            doReverb (mix, 0.4f + size * 0.5f, 1.0f - tone);
            (void) decay; (void) preDelay; (void) mod;
            return;
        }

        // 20 Particle Reverb
        if (variant == 20)
        {
            const float mix = param (0) / 100.0f;
            const float preDelay = param (1);
            const float size = param (2) / 100.0f;
            const float highDamp = param (3) / 100.0f;
            const float tone = param (4) / 100.0f;
            const float modulation = param (5) / 100.0f;
            const float ducking = param (6) / 100.0f;
            const bool freeze = param (7) > 50.0f;
            const float feedback = param (8) / 100.0f;
            const float level = param (9) / 100.0f;
            const float duckGain = 1.0f - ducking * 0.5f * ((std::abs (left[0]) + std::abs (right[0])) * 0.5f);
            const float damping = 1.0f - (tone + (1.0f - highDamp)) * 0.5f;
            doReverb (mix * level * duckGain * (1.0f + feedback * 0.2f) * (0.8f + preDelay / 500.0f),
                      0.3f + size * 0.6f + modulation * 0.1f, damping);
            if (freeze)
            {
                for (int i = 0; i < numSamples; ++i) { left[i] *= 0.1f; right[i] *= 0.1f; }
            }
            return;
        }

        // 21 Freeze Sustain
        if (variant == 21)
        {
            const bool freezeMode = param (0) > 50.0f;
            const float level = param (1) / 100.0f;
            const int bufSize = (int) freezeBufferL.size();
            if (freezeMode && !freezeActive)
            {
                freezeActive = true;
                freezeWrite = 0;
            }
            if (!freezeMode) freezeActive = false;
            for (int i = 0; i < numSamples; ++i)
            {
                if (!freezeActive)
                {
                    freezeBufferL[(size_t) freezeWrite] = left[i];
                    freezeBufferR[(size_t) freezeWrite] = right[i];
                    freezeWrite++;
                    if (freezeWrite >= bufSize) freezeWrite = 0;
                    left[i] = left[i] * (0.5f + level * 0.5f);
                    right[i] = right[i] * (0.5f + level * 0.5f);
                }
                else
                {
                    int rp = freezeWrite - 1;
                    if (rp < 0) rp = bufSize - 1;
                    left[i] = freezeBufferL[(size_t) rp] * (0.5f + level * 0.5f);
                    right[i] = freezeBufferR[(size_t) rp] * (0.5f + level * 0.5f);
                }
            }
            return;
        }
    }

private:
    static constexpr int variantCount = 22;
    double sampleRate = 48000.0;
    std::array<juce::dsp::IIR::Filter<float>, 3> filterL {};
    std::array<juce::dsp::IIR::Filter<float>, 3> filterR {};
    float stateBluesDriver = 0.0f;
    float stateOcd = 0.0f;
    float stateClassicDistortion = 0.0f;
    float stateAmpInABox = 0.0f;
    float stateRotary = 0.0f;
    float stateReverseDelay = 0.0f;
    float stateGranularDelay = 0.0f;
    float stateAmbientSwell = 0.0f;
    float envAutoWah = 0.0f;
    float envEnvelopeFilter = 0.0f;
    float envAttackDecay = 0.0f;
    float envGatedFuzz = 0.0f;
    float lfoAutoWah = 0.0f;
    float lfoUniVibe = 0.0f;
    float lfoDimensionChorus = 0.0f;
    float lfoRotary = 0.0f;
    float lfoHarmonicTremolo = 0.0f;
    int writePosUniVibe = 0;
    int writePosDimensionChorus = 0;
    int writePosRotary = 0;
    int writePosDropTuning = 0;
    int writePosReverseDelay = 0;
    int writePosGranularDelay = 0;
    std::array<std::vector<float>, variantCount> buffersL {};
    std::array<std::vector<float>, variantCount> buffersR {};
    std::vector<float> freezeBufferL {};
    std::vector<float> freezeBufferR {};
    int freezeWrite = 0;
    bool freezeActive = false;
    juce::Reverb reverb;
};


//==============================================================================
struct tc::ToneChain::Impl
{
    Impl()
    {
        for (int i = 0; i < ToneChain::blockCount; ++i)
            orderedBlocks[(size_t) i].store (static_cast<int> (defaultOrder[(size_t) i]),
                                             std::memory_order_relaxed);
    }

    void prepare (double newSampleRate, int blockSize)
    {
        sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
        maxBlock = std::clamp (blockSize, 1, maxBlockSize);

        tone.prepare (sampleRate);
        for (int channel = 0; channel < 2; ++channel)
        {
            input[channel].prepare (sampleRate, maxBlock);
            gate[channel].prepare (sampleRate, maxBlock);
            utilityGate[channel].prepare (sampleRate, maxBlock);
            adaptiveGate[channel].prepare (sampleRate, maxBlock);
            sidechainGate[channel].prepare (sampleRate, maxBlock);
            compressor[channel].prepare (sampleRate, maxBlock);
            vintageCompressor[channel].prepare (sampleRate, maxBlock);
            vcaCompressor[channel].prepare (sampleRate, maxBlock);
            tubeCompressor[channel].prepare (sampleRate, maxBlock);
            digitalCompressor[channel].prepare (sampleRate, maxBlock);
            drive[channel].prepare (sampleRate, maxBlock);
            goldDrive[channel].prepare (sampleRate, maxBlock);
            timmyDrive[channel].prepare (sampleRate, maxBlock);
            ratDrive[channel].prepare (sampleRate, maxBlock);
            vintageFuzzDrive[channel].prepare (sampleRate, maxBlock);
            sustainFuzzDrive[channel].prepare (sampleRate, maxBlock);
            cleanBoosterDrive[channel].prepare (sampleRate, maxBlock);
            amp[channel].prepare (sampleRate, maxBlock);
            gritAmp[channel].prepare (sampleRate, maxBlock);
            odAmp[channel].prepare (sampleRate, maxBlock);
            leadAmp[channel].prepare (sampleRate, maxBlock);
        }
        chimeCab.prepare (sampleRate, maxBlock, tc::cab_ir::voxAc30Data, 0);
        americanCab.prepare (sampleRate, maxBlock, tc::cab_ir::fenderDeluxeData, 1);
        britishCab.prepare (sampleRate, maxBlock, tc::cab_ir::marshall1960Data, 2);
        orangeCab.prepare (sampleRate, maxBlock, tc::cab_ir::orangePpc212vData, 3);
        cab.prepare (sampleRate, maxBlock);
        studioCompressor.prepare (sampleRate, maxBlock);
        eq.prepare (sampleRate, maxBlock);
        dynamicEq.prepare (sampleRate, maxBlock);
        toneStackEq.prepare (sampleRate, maxBlock);
        vintageEq.prepare (sampleRate, maxBlock);
        reverbFx.prepare (sampleRate, maxBlock);
        delayFx.prepare (sampleRate, maxBlock);
        modulationFx.prepare (sampleRate, maxBlock);
        pitchFx.prepare (sampleRate, maxBlock);
        additionalFx.prepare (sampleRate, maxBlock);

        reverb = std::make_unique<juce::Reverb>();
        reverb->setSampleRate (sampleRate);

        juce::Reverb::Parameters parameters;
        parameters.roomSize = 0.45f;
        parameters.damping = 0.5f;
        parameters.wetLevel = 0.04f;
        parameters.dryLevel = 0.5f;
        parameters.width = 1.0f;
        parameters.freezeMode = 0.0f;
        reverbParameters = parameters;
        reverb->setParameters (reverbParameters);

        for (int i = 0; i < ToneChain::parameterCount; ++i)
        {
            parameterValues[(size_t) i].store (defaults[(size_t) i], std::memory_order_relaxed);
            currentValues[(size_t) i] = defaults[(size_t) i];
        }
        parameterVersion.store (0, std::memory_order_relaxed);
        lastParameterVersion = 0;
        smoothingParameters = false;
        // The original eleven stages preserve the legacy default chain. Newer
        // optional processors, routing utilities, and NAM stay bypassed until
        // the user explicitly inserts/enables them in a rig.
        bypassed[(size_t) ToneChain::Block::vintageCompressor].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::studioCompressor].store (true, std::memory_order_relaxed);
        for (int block = static_cast<int> (ToneChain::Block::vcaCompressor);
             block < ToneChain::blockCount;
             ++block)
            bypassed[(size_t) block].store (true, std::memory_order_relaxed);
        studioGainReductionDb.store (0.0f, std::memory_order_relaxed);
        gateGainReductionDb.store (0.0f, std::memory_order_relaxed);
        opticalGainReductionDb.store (0.0f, std::memory_order_relaxed);
        vintageGainReductionDb.store (0.0f, std::memory_order_relaxed);
        vcaGainReductionDb.store (0.0f, std::memory_order_relaxed);
        tubeGainReductionDb.store (0.0f, std::memory_order_relaxed);
        digitalGainReductionDb.store (0.0f, std::memory_order_relaxed);

        reset();
    }

    void reset()
    {
        tone.reset();
        for (int channel = 0; channel < 2; ++channel)
        {
            input[channel].reset();
            gate[channel].reset();
            utilityGate[channel].reset();
            adaptiveGate[channel].reset();
            sidechainGate[channel].reset();
            compressor[channel].reset();
            vintageCompressor[channel].reset();
            vcaCompressor[channel].reset();
            tubeCompressor[channel].reset();
            digitalCompressor[channel].reset();
            drive[channel].reset();
            goldDrive[channel].reset();
            timmyDrive[channel].reset();
            ratDrive[channel].reset();
            vintageFuzzDrive[channel].reset();
            sustainFuzzDrive[channel].reset();
            cleanBoosterDrive[channel].reset();
            amp[channel].reset();
            gritAmp[channel].reset();
            odAmp[channel].reset();
            leadAmp[channel].reset();
        }
        chimeCab.reset();
        americanCab.reset();
        britishCab.reset();
        orangeCab.reset();
        studioCompressor.reset();
        studioGainReductionDb.store (0.0f, std::memory_order_relaxed);
        gateGainReductionDb.store (0.0f, std::memory_order_relaxed);
        opticalGainReductionDb.store (0.0f, std::memory_order_relaxed);
        vintageGainReductionDb.store (0.0f, std::memory_order_relaxed);
        vcaGainReductionDb.store (0.0f, std::memory_order_relaxed);
        tubeGainReductionDb.store (0.0f, std::memory_order_relaxed);
        digitalGainReductionDb.store (0.0f, std::memory_order_relaxed);
        cab.reset();
        eq.reset();
        dynamicEq.reset();
        toneStackEq.reset();
        vintageEq.reset();
        reverbFx.reset();
        delayFx.reset();
        modulationFx.reset();
        pitchFx.reset();
        additionalFx.reset();
        trailDryL.fill (0.0f);
        trailDryR.fill (0.0f);
        tailActive.fill (false);
        /* juce::Reverb::reset() clears its delay lines but keeps their read
         * indexes, so a repeat render does not start from the same phase.
         * Rebuild the reverb here, on the control thread, to get an exact
         * match with a freshly prepared built-in cabinet impulse. */
        reverb = std::make_unique<juce::Reverb>();
        reverb->setSampleRate (sampleRate);
        reverb->setParameters (reverbParameters);
        doublerBufferLeft.fill (0.0f);
        doublerBufferRight.fill (0.0f);
        doublerWritePosition = 0;
        peak.store (0.0f, std::memory_order_relaxed);
    }

    void setBlockOrder (const ToneChain::Block* order, int count)
    {
        if (order == nullptr || count <= 0)
            return;

        std::array<int, ToneChain::blockCount> next {};
        std::array<bool, ToneChain::blockCount> seen {};
        int written = 0;

        for (int i = 0; i < count && written < ToneChain::blockCount; ++i)
        {
            const int value = static_cast<int> (order[i]);
            if (value < 0 || value >= ToneChain::blockCount || seen[(size_t) value])
                continue;
            seen[(size_t) value] = true;
            next[(size_t) written++] = value;
        }

        for (int i = 0; i < ToneChain::blockCount && written < ToneChain::blockCount; ++i)
        {
            const int value = static_cast<int> (defaultOrder[(size_t) i]);
            if (seen[(size_t) value])
                continue;
            seen[(size_t) value] = true;
            next[(size_t) written++] = value;
        }

        orderVersion.fetch_add (1, std::memory_order_acq_rel);
        for (int i = 0; i < ToneChain::blockCount; ++i)
            orderedBlocks[(size_t) i].store (next[(size_t) i], std::memory_order_relaxed);
        orderVersion.fetch_add (1, std::memory_order_release);
    }

    void setGridOrder (const int* slots, int columns)
    {
        if (slots == nullptr || columns <= 0)
            return;

        std::array<int, ToneChain::blockCount> next {};
        next.fill (-1);
        std::array<bool, ToneChain::blockCount> seen {};
        const int count = std::min (columns, ToneChain::blockCount);
        for (int column = 0; column < count; ++column)
        {
            const int value = slots[column];
            if (value >= 0 && value < ToneChain::blockCount && ! seen[(size_t) value])
            {
                next[(size_t) column] = value;
                seen[(size_t) value] = true;
            }
        }

        orderVersion.fetch_add (1, std::memory_order_acq_rel);
        for (int i = 0; i < ToneChain::blockCount; ++i)
            orderedBlocks[(size_t) i].store (next[(size_t) i], std::memory_order_relaxed);
        orderVersion.fetch_add (1, std::memory_order_release);
    }

    void process (const float* source, float* left, float* right, int numSamples,
                  int startColumn = 0, int endColumn = ToneChain::blockCount,
                  bool initializeInput = true, bool updateParameters = true,
                  bool publishTelemetry = true)
    {
        if (numSamples > maxBlock)
            numSamples = maxBlock;
        startColumn = std::clamp (startColumn, 0, ToneChain::blockCount);
        endColumn = std::clamp (endColumn, startColumn, ToneChain::blockCount);

        /* Adopt a staged impulse response even when the cab block is bypassed
         * so a later bypass change never exposes an old impulse. */
        cab.adoptPending();

        const auto skipped = [this] (ToneChain::Block block)
        {
            return bypassed[(size_t) block].load (std::memory_order_relaxed);
        };

        if (updateParameters)
        {
            const auto version = parameterVersion.load (std::memory_order_acquire);
            if (version != lastParameterVersion || smoothingParameters)
            {
                float remaining = 0.0f;
                for (int i = 0; i < ToneChain::parameterCount; ++i)
                {
                    const float target = parameterValues[(size_t) i].load (std::memory_order_relaxed);
                    float& current = currentValues[(size_t) i];
                    const float difference = target - current;
                    if (difference != 0.0f)
                    {
                        if (std::fabs (difference) <= 1.0e-5f)
                            current = target;
                        else
                        {
                            current += 0.18f * difference;
                            remaining = std::max (remaining, std::fabs (target - current));
                        }
                    }
                }
                lastParameterVersion = version;
                smoothingParameters = remaining > 1.0e-5f;
            }
        }
        const float* values = currentValues.data();

        const auto hasTrail = [] (ToneChain::Block block)
        {
            switch (block)
            {
                case ToneChain::Block::delay:
                case ToneChain::Block::reverb:
                case ToneChain::Block::reverbHall:
                case ToneChain::Block::reverbPlate:
                case ToneChain::Block::reverbSpring:
                case ToneChain::Block::reverbShimmer:
                case ToneChain::Block::reverbCloud:
                case ToneChain::Block::reverbBloom:
                case ToneChain::Block::analogDelay:
                case ToneChain::Block::tapeDelay:
                case ToneChain::Block::dualDelay:
                case ToneChain::Block::slapbackDelay:
                case ToneChain::Block::reverseDelay:
                case ToneChain::Block::granularDelay:
                case ToneChain::Block::roomReverb:
                case ToneChain::Block::ambientSwell:
                case ToneChain::Block::particleReverb:
                    return true;
                default:
                    return false;
            }
        };

        /* Feeds silence into a bypassed delay or reverb so its existing
         * buffer keeps ringing out while the dry signal passes through. */
        const auto processTrail = [this, values] (ToneChain::Block block, float* left,
                                                  float* right, int numSamples) -> bool
        {
            float trailGain = 1.0f;
            if (block == ToneChain::Block::delay)
                trailGain = std::clamp (values[283] / 100.0f, 0.0f, 1.0f);
            else if (block == ToneChain::Block::analogDelay)
                trailGain = std::clamp (values[295] / 100.0f, 0.0f, 1.0f);
            else if (block == ToneChain::Block::tapeDelay)
                trailGain = std::clamp (values[306] / 100.0f, 0.0f, 1.0f);
            else if (block == ToneChain::Block::dualDelay)
                trailGain = std::clamp (values[319] / 100.0f, 0.0f, 1.0f);
            else if (block == ToneChain::Block::slapbackDelay)
                trailGain = std::clamp (values[327] / 100.0f, 0.0f, 1.0f);
            else if (block == ToneChain::Block::reverseDelay)
                trailGain = values[501] > 50.0f ? 1.0f : 0.0f;
            if (trailGain <= 0.0f)
                return false;

            for (int i = 0; i < numSamples; ++i)
            {
                trailDryL[(size_t) i] = left[i];
                trailDryR[(size_t) i] = right[i];
                left[i] = 0.0f;
                right[i] = 0.0f;
            }

            switch (block)
            {
                case ToneChain::Block::delay:
                    delayFx.process (0, left, right, numSamples, values[273], values[274], values[275],
                                     values[276], values[277], values[278], values[279], values[280],
                                     values[281], values[282], values[283]);
                    break;
                case ToneChain::Block::analogDelay:
                    delayFx.process (1, left, right, numSamples, values[284], values[285], values[286],
                                     values[287], values[288], values[289], values[290], values[291],
                                     values[292], values[293], values[294], values[295]);
                    break;
                case ToneChain::Block::tapeDelay:
                    delayFx.process (2, left, right, numSamples, values[296], values[297], values[298],
                                     values[299], values[300], values[301], values[302], values[303],
                                     values[304], values[305], values[306]);
                    break;
                case ToneChain::Block::dualDelay:
                    delayFx.process (3, left, right, numSamples, values[307], values[308], values[309],
                                     values[310], values[311], values[312], values[313], values[314],
                                     values[315], values[316], values[317], values[318], values[319]);
                    break;
                case ToneChain::Block::slapbackDelay:
                    delayFx.process (4, left, right, numSamples, values[320], values[321], values[322],
                                     values[323], values[324], values[325], values[326], values[327]);
                    break;
                case ToneChain::Block::reverbHall:
                    reverbFx.process (0, left, right, numSamples, values[226], values[227], values[228],
                                      values[229], values[230], values[231], values[232]);
                    break;
                case ToneChain::Block::reverbPlate:
                    reverbFx.process (1, left, right, numSamples, values[233], values[234], values[235],
                                      values[236], values[237], values[238], values[239], values[240]);
                    break;
                case ToneChain::Block::reverbSpring:
                    reverbFx.process (2, left, right, numSamples, values[241], values[242], values[243],
                                      values[244], values[245], values[246], values[247]);
                    break;
                case ToneChain::Block::reverbShimmer:
                    reverbFx.process (3, left, right, numSamples, values[248], values[249], values[250],
                                      values[251], values[252], values[253], values[254], values[255]);
                    break;
                case ToneChain::Block::reverbCloud:
                    reverbFx.process (4, left, right, numSamples, values[256], values[257], values[258],
                                      values[259], values[260], values[261], values[262], values[263]);
                    break;
                case ToneChain::Block::reverbBloom:
                    reverbFx.process (5, left, right, numSamples, values[264], values[265], values[266],
                                      values[267], values[268], values[269], values[270], values[271],
                                      values[272]);
                    break;
                case ToneChain::Block::reverseDelay:
                    additionalFx.process (16, left, right, numSamples, values, 494, 8);
                    break;
                case ToneChain::Block::granularDelay:
                    additionalFx.process (17, left, right, numSamples, values, 502, 8);
                    break;
                case ToneChain::Block::roomReverb:
                    additionalFx.process (18, left, right, numSamples, values, 510, 3);
                    break;
                case ToneChain::Block::ambientSwell:
                    additionalFx.process (19, left, right, numSamples, values, 513, 8);
                    break;
                case ToneChain::Block::particleReverb:
                    additionalFx.process (20, left, right, numSamples, values, 521, 10);
                    break;
                case ToneChain::Block::reverb:
                {
                    reverbParameters.roomSize = values[30] * 0.01f;
                    reverbParameters.damping = values[31] * 0.01f;
                    reverbParameters.wetLevel = values[32] * 0.006f;
                    reverb->setParameters (reverbParameters);
                    reverb->processStereo (left, right, numSamples);
                    break;
                }
                default:
                    return false;
            }

            float peak = 0.0f;
            for (int i = 0; i < numSamples; ++i)
            {
                const float wetL = left[i] * trailGain;
                const float wetR = right[i] * trailGain;
                left[i] = trailDryL[(size_t) i] + wetL;
                right[i] = trailDryR[(size_t) i] + wetR;
                peak = std::max (peak, std::max (std::abs (wetL), std::abs (wetR)));
            }
            return peak > 1.0e-5f;
        };

        /* Only the first segment in a signal path seeds the buffer. Subsequent
         * main/branch segments continue from the preceding DSP output. */
        if (initializeInput)
        {
            if (source != nullptr)
            {
                juce::FloatVectorOperations::copy (left, source, numSamples);
                juce::FloatVectorOperations::copy (right, source, numSamples);
            }
            else
            {
                tone.render (left, numSamples);
                juce::FloatVectorOperations::copy (right, left, numSamples);
            }
        }

        /* Read a stable snapshot of the block order. The UI thread publishes
         * it with a sequence counter; process() only retries on a torn read. */
        std::array<int, ToneChain::blockCount> order {};
        for (;;)
        {
            const auto versionBefore = orderVersion.load (std::memory_order_acquire);
            if ((versionBefore & 1u) != 0u)
                continue;
            for (int i = 0; i < ToneChain::blockCount; ++i)
                order[(size_t) i] = orderedBlocks[(size_t) i].load (std::memory_order_relaxed);
            std::atomic_thread_fence (std::memory_order_acquire);
            if (versionBefore == orderVersion.load (std::memory_order_acquire))
                break;
        }

        float gateReductionDb = 0.0f;
        float studioReductionDb = 0.0f;
        float opticalReductionDb = 0.0f;
        float vintageReductionDb = 0.0f;
        float vcaReductionDb = 0.0f;
        float tubeReductionDb = 0.0f;
        float digitalReductionDb = 0.0f;

        if (startColumn == 0)
        {
            pendingGateReductionDb = 0.0f;
            pendingStudioReductionDb = 0.0f;
            pendingOpticalReductionDb = 0.0f;
            pendingVintageReductionDb = 0.0f;
            pendingVcaReductionDb = 0.0f;
            pendingTubeReductionDb = 0.0f;
            pendingDigitalReductionDb = 0.0f;
        }

        for (int orderIndex = startColumn; orderIndex < endColumn; ++orderIndex)
        {
            const int blockIndex = order[(size_t) orderIndex];
            if (blockIndex < 0 || blockIndex >= ToneChain::blockCount)
                continue;
            const auto block = static_cast<ToneChain::Block> (blockIndex);
            if (skipped (block))
            {
                if (! hasTrail (block) || ! tailActive[(size_t) blockIndex])
                    continue;
                if (! processTrail (block, left, right, numSamples))
                    tailActive[(size_t) blockIndex] = false;
                continue;
            }
            if (hasTrail (block))
                tailActive[(size_t) blockIndex] = true;

            if (blockIndex >= static_cast<int> (ToneChain::Block::cryBabyWah)
                && blockIndex <= static_cast<int> (ToneChain::Block::freezeSustain))
            {
                const int slot = blockIndex - static_cast<int> (ToneChain::Block::cryBabyWah);
                static const int starts[22] = {
                    414, 415, 420, 427, 436, 439, 442, 446, 449, 455,
                    460, 466, 471, 479, 482, 484, 494, 502, 510, 513,
                    521, 531
                };
                static const int counts[22] = {
                    1, 5, 7, 9, 3, 3, 4, 3, 6, 5,
                    6, 5, 8, 3, 2, 10, 8, 8, 3, 8,
                    10, 2
                };
                const int start = starts[slot];
                const int count = counts[slot];
                additionalFx.process (slot, left, right, numSamples, values, start, count);
                continue;
            }

            switch (block)
            {
                case ToneChain::Block::inputGain:
                {
                    const float gainDecibels = (values[0] - 50.0f) * 0.48f;
                    input[0].setGainDecibels (gainDecibels);
                    input[1].setGainDecibels (gainDecibels);
                    input[0].process (left, numSamples);
                    input[1].process (right, numSamples);
                    break;
                }
                case ToneChain::Block::gate:
                    gate[0].process (left, numSamples, values[1], values[85], values[86], values[87], values[88]);
                    gate[1].process (right, numSamples, values[1], values[85], values[86], values[87], values[88]);
                    gateReductionDb = std::max (gateReductionDb,
                        std::max (gate[0].gainReductionDb(), gate[1].gainReductionDb()));
                    break;
                case ToneChain::Block::utilityGate:
                    utilityGate[0].process (left, numSamples,
                                            values[66], values[67], values[68],
                                            values[69], values[70], values[71]);
                    utilityGate[1].process (right, numSamples,
                                            values[66], values[67], values[68],
                                            values[69], values[70], values[71]);
                    gateReductionDb = std::max (gateReductionDb,
                        std::max (utilityGate[0].gainReductionDb(), utilityGate[1].gainReductionDb()));
                    break;
                case ToneChain::Block::adaptiveGate:
                    adaptiveGate[0].process (left, numSamples,
                                             values[72], values[73], values[74],
                                             values[75], values[76], values[77]);
                    adaptiveGate[1].process (right, numSamples,
                                             values[72], values[73], values[74],
                                             values[75], values[76], values[77]);
                    gateReductionDb = std::max (gateReductionDb,
                        std::max (adaptiveGate[0].gainReductionDb(), adaptiveGate[1].gainReductionDb()));
                    break;
                case ToneChain::Block::sidechainGate:
                    sidechainGate[0].process (left, numSamples,
                                              values[78], values[79], values[80],
                                              values[81], values[82], values[83]);
                    sidechainGate[1].process (right, numSamples,
                                              values[78], values[79], values[80],
                                              values[81], values[82], values[83]);
                    gateReductionDb = std::max (gateReductionDb,
                        std::max (sidechainGate[0].gainReductionDb(), sidechainGate[1].gainReductionDb()));
                    break;
                case ToneChain::Block::compressor:
                    compressor[0].process (left, numSamples, values[2], values[3],
                                           values[4], values[5], values[6], values[7]);
                    compressor[1].process (right, numSamples, values[2], values[3],
                                           values[4], values[5], values[6], values[7]);
                    opticalReductionDb = std::max (opticalReductionDb,
                        std::max (compressor[0].gainReductionDb(), compressor[1].gainReductionDb()));
                    break;
                case ToneChain::Block::vintageCompressor:
                    vintageCompressor[0].process (left, numSamples, values[34], values[35],
                                                  values[36], values[37], values[38], values[39]);
                    vintageCompressor[1].process (right, numSamples, values[34], values[35],
                                                  values[36], values[37], values[38], values[39]);
                    vintageReductionDb = std::max (vintageReductionDb,
                        std::max (vintageCompressor[0].gainReductionDb(), vintageCompressor[1].gainReductionDb()));
                    break;
                case ToneChain::Block::vcaCompressor:
                    vcaCompressor[0].process (left, numSamples, values[46], values[47],
                                              values[48], values[49], values[50], values[51]);
                    vcaCompressor[1].process (right, numSamples, values[46], values[47],
                                              values[48], values[49], values[50], values[51]);
                    vcaReductionDb = std::max (vcaReductionDb,
                        std::max (vcaCompressor[0].gainReductionDb(), vcaCompressor[1].gainReductionDb()));
                    break;
                case ToneChain::Block::tubeCompressor:
                    tubeCompressor[0].process (left, numSamples, values[52], values[53],
                                               values[54], values[55], values[56], values[57]);
                    tubeCompressor[1].process (right, numSamples, values[52], values[53],
                                               values[54], values[55], values[56], values[57]);
                    tubeReductionDb = std::max (tubeReductionDb,
                        std::max (tubeCompressor[0].gainReductionDb(), tubeCompressor[1].gainReductionDb()));
                    break;
                case ToneChain::Block::digitalCompressor:
                    digitalCompressor[0].process (left, numSamples,
                                                  values[58], values[59], values[60], values[61],
                                                  values[62], values[63], values[64], values[65]);
                    digitalCompressor[1].process (right, numSamples,
                                                  values[58], values[59], values[60], values[61],
                                                  values[62], values[63], values[64], values[65]);
                    digitalReductionDb = std::max (digitalReductionDb,
                        std::max (digitalCompressor[0].gainReductionDb(), digitalCompressor[1].gainReductionDb()));
                    break;
                case ToneChain::Block::drive:
                    drive[0].process (left, numSamples, values[8], values[9], values[10], values[134]);
                    drive[1].process (right, numSamples, values[8], values[9], values[10], values[134]);
                    break;
                case ToneChain::Block::goldDrive:
                    goldDrive[0].process (left, numSamples, values[135], values[136], values[137], values[138], values[139]);
                    goldDrive[1].process (right, numSamples, values[135], values[136], values[137], values[138], values[139]);
                    break;
                case ToneChain::Block::timmyDrive:
                    timmyDrive[0].process (left, numSamples, values[140], values[141], values[142], values[143], values[144]);
                    timmyDrive[1].process (right, numSamples, values[140], values[141], values[142], values[143], values[144]);
                    break;
                case ToneChain::Block::ratDrive:
                    ratDrive[0].process (left, numSamples, values[145], values[146], values[147], values[148]);
                    ratDrive[1].process (right, numSamples, values[145], values[146], values[147], values[148]);
                    break;
                case ToneChain::Block::vintageFuzzDrive:
                    vintageFuzzDrive[0].process (left, numSamples, values[149], values[150], values[151], values[152], values[153]);
                    vintageFuzzDrive[1].process (right, numSamples, values[149], values[150], values[151], values[152], values[153]);
                    break;
                case ToneChain::Block::sustainFuzzDrive:
                    sustainFuzzDrive[0].process (left, numSamples, values[154], values[155], values[156], values[157], values[158]);
                    sustainFuzzDrive[1].process (right, numSamples, values[154], values[155], values[156], values[157], values[158]);
                    break;
                case ToneChain::Block::cleanBoosterDrive:
                    cleanBoosterDrive[0].process (left, numSamples, values[159], values[160], values[161], values[162], values[163]);
                    cleanBoosterDrive[1].process (right, numSamples, values[159], values[160], values[161], values[162], values[163]);
                    break;
                case ToneChain::Block::amp:
                    amp[0].process (left, numSamples, values[11], values[12], values[13],
                                    values[14], values[15], values[89], values[16]);
                    amp[1].process (right, numSamples, values[11], values[12], values[13],
                                    values[14], values[15], values[89], values[16]);
                    break;
                case ToneChain::Block::namAmp:
#if TC_USE_NAM
                    (void) namAmp.process (
                        left, right, numSamples,
                        (std::clamp (values[394], 0.0f, 100.0f) - 50.0f) * 0.24f,
                        (std::clamp (values[395], 0.0f, 100.0f) - 50.0f) * 0.24f,
                        (std::clamp (values[396], 0.0f, 100.0f) - 50.0f) * 0.24f,
                        (std::clamp (values[397], 0.0f, 100.0f) - 50.0f) * 0.24f,
                        20.0f * std::pow (25.0f, std::clamp (values[398], 0.0f, 100.0f) / 100.0f),
                        2000.0f * std::pow (10.0f, std::clamp (values[399], 0.0f, 100.0f) / 100.0f),
                        -18.0f + std::clamp (values[400], 0.0f, 100.0f) * 0.30f);
#endif
                    break;
                case ToneChain::Block::gritAmp:
                    gritAmp[0].process (left, numSamples, values[11], values[12], values[13],
                                        values[14], values[15], values[90], values[91], values[16]);
                    gritAmp[1].process (right, numSamples, values[11], values[12], values[13],
                                        values[14], values[15], values[90], values[91], values[16]);
                    break;
                case ToneChain::Block::odAmp:
                    odAmp[0].process (left, numSamples, values[11], values[12], values[13],
                                      values[14], values[15], values[92], values[93], values[16]);
                    odAmp[1].process (right, numSamples, values[11], values[12], values[13],
                                      values[14], values[15], values[92], values[93], values[16]);
                    break;
                case ToneChain::Block::leadAmp:
                    leadAmp[0].process (left, numSamples, values[11], values[12], values[13],
                                        values[14], values[15], values[92], values[94], values[16]);
                    leadAmp[1].process (right, numSamples, values[11], values[12], values[13],
                                        values[14], values[15], values[92], values[94], values[16]);
                    break;
                case ToneChain::Block::chimeCab:
                    chimeCab.process (left, right, numSamples,
                                      values[95], values[96], values[97], values[98], values[99],
                                      values[100], values[101], values[102], values[103],
                                      values[104], values[105], values[106], values[107]);
                    {
                        const float cabGain = values[17] / 65.0f;
                        juce::FloatVectorOperations::multiply (left, cabGain, numSamples);
                        juce::FloatVectorOperations::multiply (right, cabGain, numSamples);
                    }
                    break;
                case ToneChain::Block::americanCab:
                    americanCab.process (left, right, numSamples,
                                         values[108], values[109], values[110], values[111], values[112],
                                         values[113], values[114], values[115], values[116],
                                         values[117], values[118], values[119], values[120]);
                    {
                        const float cabGain = values[17] / 65.0f;
                        juce::FloatVectorOperations::multiply (left, cabGain, numSamples);
                        juce::FloatVectorOperations::multiply (right, cabGain, numSamples);
                    }
                    break;
                case ToneChain::Block::britishCab:
                    britishCab.process (left, right, numSamples,
                                        values[121], values[122], values[123], values[124], values[125],
                                        values[126], values[127], values[128], values[129],
                                        values[130], values[131], values[132], values[133]);
                    {
                        const float cabGain = values[17] / 65.0f;
                        juce::FloatVectorOperations::multiply (left, cabGain, numSamples);
                        juce::FloatVectorOperations::multiply (right, cabGain, numSamples);
                    }
                    break;
                case ToneChain::Block::orangeCab:
                    orangeCab.process (left, right, numSamples,
                                       values[401], values[402], values[403], values[404], values[405],
                                       values[406], values[407], values[408], values[409],
                                       values[410], values[411], values[412], values[413]);
                    {
                        const float cabGain = values[17] / 65.0f;
                        juce::FloatVectorOperations::multiply (left, cabGain, numSamples);
                        juce::FloatVectorOperations::multiply (right, cabGain, numSamples);
                    }
                    break;
                case ToneChain::Block::cab:
                {
                    cab.process (left, right, numSamples);
                    const float cabGain = values[17] / 65.0f;
                    juce::FloatVectorOperations::multiply (left, cabGain, numSamples);
                    juce::FloatVectorOperations::multiply (right, cabGain, numSamples);
                    break;
                }
                case ToneChain::Block::studioCompressor:
                    studioCompressor.process (left, right, numSamples,
                                              values[40], values[41], values[42],
                                              values[43], values[44], values[45],
                                              values[84]);
                    studioReductionDb = studioCompressor.gainReductionDb();
                    break;
                case ToneChain::Block::eq:
                    eq.process (left, right, numSamples, values + 164);
                    break;
                case ToneChain::Block::dynamicEq:
                    dynamicEq.process (left, right, numSamples, values[205], values[206], values[207],
                                       values[208], values[209], values[210], values[211], values[212]);
                    break;
                case ToneChain::Block::toneStackEq:
                    toneStackEq.process (left, right, numSamples, values[213], values[214], values[215],
                                         values[216], values[217], values[218]);
                    break;
                case ToneChain::Block::vintageEq:
                    vintageEq.process (left, right, numSamples, values[219], values[220], values[221],
                                       values[222], values[223], values[224], values[225]);
                    break;
                case ToneChain::Block::reverbHall:
                    reverbFx.process (0, left, right, numSamples, values[226], values[227], values[228],
                                      values[229], values[230], values[231], values[232]);
                    break;
                case ToneChain::Block::reverbPlate:
                    reverbFx.process (1, left, right, numSamples, values[233], values[234], values[235],
                                      values[236], values[237], values[238], values[239], values[240]);
                    break;
                case ToneChain::Block::reverbSpring:
                    reverbFx.process (2, left, right, numSamples, values[241], values[242], values[243],
                                      values[244], values[245], values[246], values[247]);
                    break;
                case ToneChain::Block::reverbShimmer:
                    reverbFx.process (3, left, right, numSamples, values[248], values[249], values[250],
                                      values[251], values[252], values[253], values[254], values[255]);
                    break;
                case ToneChain::Block::reverbCloud:
                    reverbFx.process (4, left, right, numSamples, values[256], values[257], values[258],
                                      values[259], values[260], values[261], values[262], values[263]);
                    break;
                case ToneChain::Block::reverbBloom:
                    reverbFx.process (5, left, right, numSamples, values[264], values[265], values[266],
                                      values[267], values[268], values[269], values[270], values[271],
                                      values[272]);
                    break;
                case ToneChain::Block::delay:
                    delayFx.process (0, left, right, numSamples, values[273], values[274], values[275],
                                     values[276], values[277], values[278], values[279], values[280],
                                     values[281], values[282], values[283]);
                    break;
                case ToneChain::Block::analogDelay:
                    delayFx.process (1, left, right, numSamples, values[284], values[285], values[286],
                                     values[287], values[288], values[289], values[290], values[291],
                                     values[292], values[293], values[294], values[295]);
                    break;
                case ToneChain::Block::tapeDelay:
                    delayFx.process (2, left, right, numSamples, values[296], values[297], values[298],
                                     values[299], values[300], values[301], values[302], values[303],
                                     values[304], values[305], values[306]);
                    break;
                case ToneChain::Block::dualDelay:
                    delayFx.process (3, left, right, numSamples, values[307], values[308], values[309],
                                     values[310], values[311], values[312], values[313], values[314],
                                     values[315], values[316], values[317], values[318], values[319]);
                    break;
                case ToneChain::Block::slapbackDelay:
                    delayFx.process (4, left, right, numSamples, values[320], values[321], values[322],
                                     values[323], values[324], values[325], values[326], values[327]);
                    break;
                case ToneChain::Block::stereoChorus:
                    modulationFx.process (0, left, right, numSamples, values[328], values[329], values[330],
                                          values[331], values[332], values[333], values[334], values[335]);
                    break;
                case ToneChain::Block::flanger:
                    modulationFx.process (1, left, right, numSamples, values[336], values[337], values[338],
                                          values[339], values[340], values[341], values[342], values[343]);
                    break;
                case ToneChain::Block::phaser:
                    modulationFx.process (2, left, right, numSamples, values[344], values[345], values[346],
                                          values[347], values[348], values[349], values[350], values[351]);
                    break;
                case ToneChain::Block::tremolo:
                    modulationFx.process (3, left, right, numSamples, values[352], values[353], values[354],
                                          values[355], values[356], values[357], values[358]);
                    break;
                case ToneChain::Block::vibrato:
                    modulationFx.process (4, left, right, numSamples, values[359], values[360], values[361],
                                          values[362], values[363], values[364], values[365]);
                    break;
                case ToneChain::Block::octaver:
                    pitchFx.process (0, left, right, numSamples, values[366], values[367], values[368],
                                     values[369], values[370]);
                    break;
                case ToneChain::Block::pitchShifter:
                    pitchFx.process (1, left, right, numSamples, values[371], values[372], values[373],
                                     values[374], values[375]);
                    break;
                case ToneChain::Block::whammy:
                    pitchFx.process (2, left, right, numSamples, values[376], values[377], values[378],
                                     values[379], values[380], values[381]);
                    break;
                case ToneChain::Block::volume:
                {
                    const float db = (values[382] - 50.0f) * 0.24f;
                    const float gain = std::pow (10.0f, db / 20.0f);
                    for (int i = 0; i < numSamples; ++i) { left[i] *= gain; right[i] *= gain; }
                    break;
                }
                case ToneChain::Block::gain:
                {
                    const float db = (values[383] - 50.0f) * 0.24f;
                    const float gain = std::pow (10.0f, db / 20.0f);
                    for (int i = 0; i < numSamples; ++i) { left[i] *= gain; right[i] *= gain; }
                    break;
                }
                case ToneChain::Block::phaseDoctor:
                {
                    const float align = std::clamp (values[384] / 100.0f, 0.0f, 1.0f);
                    const float extra = std::clamp (values[385] / 100.0f, 0.0f, 1.0f);
                    if (align > 0.5f)
                        for (int i = 0; i < numSamples; ++i) { float t = left[i]; left[i] = right[i]; right[i] = t; }
                    if (extra > 0.5f)
                        for (int i = 0; i < numSamples; ++i) { left[i] = -left[i]; }
                    break;
                }
                case ToneChain::Block::doubler:
                {
                    const float levelDb = (values[393] - 50.0f) * 0.24f;
                    const float level = std::pow (10.0f, levelDb / 20.0f);
                    const float spreadMs = values[392];
                    const int delaySamples = std::clamp ((int) (spreadMs / 100.0f * 0.05f * (float) sampleRate), 1, 4096);
                    const float inputSel = values[391];
                    for (int i = 0; i < numSamples; ++i)
                    {
                        float inL = left[i];
                        float inR = right[i];
                        if (inputSel < 33.0f) { inR = inL; }
                        else if (inputSel > 66.0f) { inL = inR; }
                        doublerBufferLeft[(size_t) doublerWritePosition] = inL;
                        doublerBufferRight[(size_t) doublerWritePosition] = inR;
                        int readPosition = doublerWritePosition - delaySamples;
                        if (readPosition < 0) readPosition += (int) doublerBufferLeft.size();
                        const float delayedLeft = doublerBufferLeft[(size_t) readPosition];
                        const float delayedRight = doublerBufferRight[(size_t) readPosition];
                        left[i] = left[i] + delayedLeft * level;
                        right[i] = right[i] + delayedRight * level;
                        if (++doublerWritePosition >= (int) doublerBufferLeft.size())
                            doublerWritePosition = 0;
                    }
                    break;
                }
                case ToneChain::Block::blend:
                {
                    const float blend = std::clamp (values[387] / 100.0f, 0.0f, 1.0f);
                    const float blendLevel = std::pow (10.0f, ((values[388] - 50.0f) * 0.24f) / 20.0f);
                    const float output = std::pow (10.0f, ((values[389] - 50.0f) * 0.24f) / 20.0f);
                    for (int i = 0; i < numSamples; ++i)
                    {
                        left[i] = left[i] * (1.0f - blend + blend * blendLevel) * output;
                        right[i] = right[i] * (1.0f - blend + blend * blendLevel) * output;
                    }
                    break;
                }
                case ToneChain::Block::reverb:
                    reverbParameters.roomSize = values[30] * 0.01f;
                    reverbParameters.damping = values[31] * 0.01f;
                    reverbParameters.wetLevel = values[32] * 0.006f;
                    reverb->setParameters (reverbParameters);
                    reverb->processStereo (left, right, numSamples);
                    break;
                default:
                    break;
            }
        }

        pendingGateReductionDb = std::max (pendingGateReductionDb, gateReductionDb);
        pendingStudioReductionDb = std::max (pendingStudioReductionDb, studioReductionDb);
        pendingOpticalReductionDb = std::max (pendingOpticalReductionDb, opticalReductionDb);
        pendingVintageReductionDb = std::max (pendingVintageReductionDb, vintageReductionDb);
        pendingVcaReductionDb = std::max (pendingVcaReductionDb, vcaReductionDb);
        pendingTubeReductionDb = std::max (pendingTubeReductionDb, tubeReductionDb);
        pendingDigitalReductionDb = std::max (pendingDigitalReductionDb, digitalReductionDb);

        if (publishTelemetry)
        {
            gateGainReductionDb.store (std::clamp (pendingGateReductionDb, 0.0f, 80.0f),
                                       std::memory_order_relaxed);
            studioGainReductionDb.store (pendingStudioReductionDb, std::memory_order_relaxed);
            opticalGainReductionDb.store (std::clamp (pendingOpticalReductionDb, 0.0f, 24.0f),
                                          std::memory_order_relaxed);
            vintageGainReductionDb.store (std::clamp (pendingVintageReductionDb, 0.0f, 24.0f),
                                          std::memory_order_relaxed);
            vcaGainReductionDb.store (std::clamp (pendingVcaReductionDb, 0.0f, 24.0f),
                                      std::memory_order_relaxed);
            tubeGainReductionDb.store (std::clamp (pendingTubeReductionDb, 0.0f, 24.0f),
                                       std::memory_order_relaxed);
            digitalGainReductionDb.store (std::clamp (pendingDigitalReductionDb, 0.0f, 24.0f),
                                          std::memory_order_relaxed);

            /* The fixed output trim is applied after the final main/branch DSP
             * segment, never to the signal at an intermediate split point. */
            const float outputGain = decibelsToGain (outputTrimDecibels)
                                     * (values[33] / 100.0f);
            juce::FloatVectorOperations::multiply (left, outputGain, numSamples);
            juce::FloatVectorOperations::multiply (right, outputGain, numSamples);

            const float blockPeak = std::max (peakOf (left, numSamples), peakOf (right, numSamples));
            peak.store (std::max (peak.load (std::memory_order_relaxed), blockPeak),
                        std::memory_order_relaxed);
        }
    }

    tc::TestTone tone;
    InputGain input[2];
    Gate gate[2];
    UtilityGate utilityGate[2];
    AdaptiveGate adaptiveGate[2];
    SidechainGate sidechainGate[2];
    OpticalCompressor compressor[2];
    VintageCompressor vintageCompressor[2];
    VCACompressor vcaCompressor[2];
    TubeCompressor tubeCompressor[2];
    DigitalCompressor digitalCompressor[2];
    StudioCompressor studioCompressor;
    Drive drive[2];
    GoldDrive goldDrive[2];
    TimmyDrive timmyDrive[2];
    RatDrive ratDrive[2];
    VintageFuzzDrive vintageFuzzDrive[2];
    SustainFuzzDrive sustainFuzzDrive[2];
    CleanBoosterDrive cleanBoosterDrive[2];
    CleanAmp amp[2];
#if TC_USE_NAM
    NamAmp namAmp;
#endif
    GritAmp gritAmp[2];
    ODAmp odAmp[2];
    LeadAmp leadAmp[2];
    IrCab chimeCab;
    IrCab americanCab;
    IrCab britishCab;
    IrCab orangeCab;
    Cab cab;
    Eq eq;
    DynamicEq dynamicEq;
    ToneStackEq toneStackEq;
    VintageEq vintageEq;
    ReverbFx reverbFx;
    DelayFx delayFx;
    ModulationFx modulationFx;
    PitchFx pitchFx;
    AdditionalFxProcessor additionalFx;
    std::unique_ptr<juce::Reverb> reverb;
    // Per-chain delay memory prevents cross-talk between the four grid lanes.
    std::array<float, 8192> doublerBufferLeft {};
    std::array<float, 8192> doublerBufferRight {};
    int doublerWritePosition = 0;
    std::array<float, (size_t) ToneChain::maxBlockSize> trailDryL {};
    std::array<float, (size_t) ToneChain::maxBlockSize> trailDryR {};
    std::array<bool, (size_t) ToneChain::blockCount> tailActive {};

    static constexpr std::array<ToneChain::Block, ToneChain::blockCount> defaultOrder {
        ToneChain::Block::inputGain,
        ToneChain::Block::gate,
        ToneChain::Block::compressor,
        ToneChain::Block::vintageCompressor,
        ToneChain::Block::drive,
        ToneChain::Block::amp,
        ToneChain::Block::cab,
        ToneChain::Block::studioCompressor,
        ToneChain::Block::eq,
        ToneChain::Block::delay,
        ToneChain::Block::reverb,
        ToneChain::Block::vcaCompressor,
        ToneChain::Block::tubeCompressor,
        ToneChain::Block::digitalCompressor,
        ToneChain::Block::utilityGate,
        ToneChain::Block::adaptiveGate,
        ToneChain::Block::sidechainGate,
        ToneChain::Block::gritAmp,
        ToneChain::Block::odAmp,
        ToneChain::Block::leadAmp,
        ToneChain::Block::chimeCab,
        ToneChain::Block::americanCab,
        ToneChain::Block::britishCab,
        ToneChain::Block::goldDrive,
        ToneChain::Block::timmyDrive,
        ToneChain::Block::ratDrive,
        ToneChain::Block::vintageFuzzDrive,
        ToneChain::Block::sustainFuzzDrive,
        ToneChain::Block::cleanBoosterDrive,
        ToneChain::Block::dynamicEq,
        ToneChain::Block::toneStackEq,
        ToneChain::Block::vintageEq,
        ToneChain::Block::reverbHall,
        ToneChain::Block::reverbPlate,
        ToneChain::Block::reverbSpring,
        ToneChain::Block::reverbShimmer,
        ToneChain::Block::reverbCloud,
        ToneChain::Block::reverbBloom,
        ToneChain::Block::analogDelay,
        ToneChain::Block::tapeDelay,
        ToneChain::Block::dualDelay,
        ToneChain::Block::slapbackDelay,
        ToneChain::Block::stereoChorus,
        ToneChain::Block::flanger,
        ToneChain::Block::phaser,
        ToneChain::Block::tremolo,
        ToneChain::Block::vibrato,
        ToneChain::Block::octaver,
        ToneChain::Block::pitchShifter,
        ToneChain::Block::whammy,
        ToneChain::Block::output,
        ToneChain::Block::routeSplit,
        ToneChain::Block::routeStereo,
        ToneChain::Block::routeParallel,
        ToneChain::Block::routeSingle,
        ToneChain::Block::routeSend,
        ToneChain::Block::routeMulti,
        ToneChain::Block::fxLoop,
        ToneChain::Block::send,
        ToneChain::Block::returnIn,
        ToneChain::Block::sidechain,
        ToneChain::Block::volume,
        ToneChain::Block::gain,
        ToneChain::Block::phaseDoctor,
        ToneChain::Block::blend,
        ToneChain::Block::doubler,
        ToneChain::Block::namAmp,
        ToneChain::Block::orangeCab,
    };
    std::array<std::atomic<int>, ToneChain::blockCount> orderedBlocks {};
    std::atomic<std::uint32_t> orderVersion { 0 };

    // Reserve output headroom for the optical compressor's makeup gain.
    static constexpr float outputTrimDecibels = 9.0f;

    /* Indexed by ToneChain::Block. False means the block is in the chain. */
    std::array<std::atomic<bool>, ToneChain::blockCount> bypassed {};
    std::array<std::atomic<float>, ToneChain::parameterCount> parameterValues {};
    std::atomic<std::uint32_t> parameterVersion { 0 };
    std::atomic<float> studioGainReductionDb { 0.0f };
    std::atomic<float> gateGainReductionDb { 0.0f };
    std::atomic<float> opticalGainReductionDb { 0.0f };
    std::atomic<float> vintageGainReductionDb { 0.0f };
    std::atomic<float> vcaGainReductionDb { 0.0f };
    std::atomic<float> tubeGainReductionDb { 0.0f };
    std::atomic<float> digitalGainReductionDb { 0.0f };
    // Audio-thread-owned reduction aggregation across main-prefix and suffix segments.
    float pendingGateReductionDb = 0.0f;
    float pendingStudioReductionDb = 0.0f;
    float pendingOpticalReductionDb = 0.0f;
    float pendingVintageReductionDb = 0.0f;
    float pendingVcaReductionDb = 0.0f;
    float pendingTubeReductionDb = 0.0f;
    float pendingDigitalReductionDb = 0.0f;
    // Audio-thread-owned smoothed values; keeps slider movement from zippering.
    std::array<float, ToneChain::parameterCount> currentValues {};
    std::uint32_t lastParameterVersion = 0;
    bool smoothingParameters = false;
    juce::Reverb::Parameters reverbParameters;

    static constexpr std::array<float, ToneChain::parameterCount> defaults {
        50.0f, 70.0f,
        42.0f, 33.0f, 55.0f, 30.0f, 50.0f, 100.0f,
        10.0f, 50.0f, 50.0f,
        20.0f, 50.0f, 50.0f, 50.0f, 50.0f, 65.0f,
        65.0f,
        50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f,
        32.0f, 30.0f, 20.0f,
        45.0f, 50.0f, 12.0f,
        100.0f,
        35.0f, 55.0f, 50.0f, 25.0f, 50.0f, 100.0f,
        50.0f, 18.0f, 30.0f, 33.0f, 50.0f, 13.0f,
        35.0f, 40.0f, 18.0f, 33.0f, 29.0f, 50.0f,
        25.0f, 50.0f, 40.0f, 21.0f, 25.0f, 50.0f,
        22.0f, 10.0f, 5.0f, 10.0f, 0.0f, 50.0f, 25.0f, 0.0f,
        48.0f, 1.0f, 16.0f, 15.0f, 25.0f, 30.0f,
        70.0f, 50.0f, 12.0f, 16.0f, 13.0f, 0.0f,
        50.0f, 0.0f, 0.0f, 35.0f, 1.0f, 12.0f,
        13.0f,
        2.0f, 10.0f, 12.0f, 75.0f,
        0.0f,
        40.0f, 50.0f, 45.0f, 55.0f, 33.0f,
        12.5f, 33.3f, 55.0f, 25.0f, 10.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f,
        14.6f, 38.9f, 55.0f, 45.0f, 8.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f,
        12.5f, 30.6f, 33.3f, 55.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f,
        60.0f,
        30.0f, 55.0f, 65.0f, 50.0f, 75.0f,
        45.0f, 55.0f, 50.0f, 100.0f, 65.0f,
        55.0f, 40.0f, 65.0f, 0.0f,
        65.0f, 50.0f, 60.0f, 65.0f, 30.0f,
        75.0f, 55.0f, 60.0f, 40.0f, 60.0f,
        25.0f, 50.0f, 50.0f, 80.0f, 50.0f,
        /* Parametric EQ (Source Audio EQ2): 8 flat active Peak bands at 1 kHz, 0 dB, Q 0.1, 0 dB output. */
        0.0f, 57.0f, 50.0f, 9.0f, 100.0f,
        0.0f, 57.0f, 50.0f, 9.0f, 100.0f,
        0.0f, 57.0f, 50.0f, 9.0f, 100.0f,
        0.0f, 57.0f, 50.0f, 9.0f, 100.0f,
        0.0f, 57.0f, 50.0f, 9.0f, 100.0f,
        0.0f, 57.0f, 50.0f, 9.0f, 100.0f,
        0.0f, 57.0f, 50.0f, 9.0f, 100.0f,
        0.0f, 57.0f, 50.0f, 9.0f, 100.0f,
        50.0f,
        /* Dynamic EQ (Origin Effects M-EQ Driver). */
        67.0f, 38.0f, 14.0f, 60.0f, 33.0f, 10.0f, 15.0f, 50.0f,
        /* Tone-Stack EQ (GFI System Enieqma). */
        50.0f, 50.0f, 55.0f, 45.0f, 45.0f, 50.0f,
        /* Vintage EQ (Origin Effects EQDELUXE). */
        15.0f, 17.0f, 0.0f, 47.0f, 17.0f, 47.0f, 50.0f,
        23.0f, 14.0f, 65.0f, 43.0f, 80.0f, 50.0f, 25.0f, 23.0f, 10.0f, 47.0f, 85.0f, 20.0f, 35.0f, 60.0f, 25.0f, 45.0f, 29.0f, 55.0f, 55.0f, 50.0f, 50.0f, 25.0f, 21.0f, 10.0f, 0.0f, 35.0f, 55.0f, 75.0f, 65.0f, 30.0f, 28.0f, 90.0f, 95.0f, 35.0f, 10.0f, 37.0f, 0.0f, 35.0f, 24.0f, 29.0f, 12.0f, 50.0f, 85.0f, 25.0f, 55.0f, 65.0f, 30.0f, 25.0f, 35.0f, 12.82f, 46.67f, 0.0f, 50.0f, 27.78f, 4.44f, 10.0f, 0.0f, 100.0f, 25.0f, 35.0f, 20.0f, 0.0f, 50.0f, 12.82f, 13.33f, 7.78f, 10.0f, 15.0f, 100.0f, 100.0f, 25.0f, 35.0f, 21.72f, 0.0f, 50.0f, 12.82f, 13.33f, 6.67f, 35.0f, 30.0f, 100.0f, 25.0f, 6.14f, 8.23f, 0.0f, 0.0f, 50.0f, 30.0f, 35.0f, 25.0f, 0.0f, 12.82f, 13.33f, 100.0f, 20.0f, 39.13f, 10.0f, 10.26f, 33.33f, 15.0f, 50.0f, 100.0f, 7.54f, 45.0f, 52.0f, 20.0f, 60.0f, 46.67f, 30.0f, 0.0f, 4.52f, 50.0f, 19.19f, 35.0f, 4.04f, 46.67f, 30.0f, 0.0f, 5.53f, 55.0f, 60.0f, 25.0f, 18.37f, 50.0f, 35.0f, 0.0f, 24.14f, 50.0f, 0.0f, 50.0f, 100.0f, 50.0f,         0.0f, 39.39f, 25.0f, 0.0f, 50.0f, 46.67f, 100.0f, 0.0f,
        100.0f, 45.0f, 30.0f, 0.0f, 46.67f,
        75.0f, 50.0f, 100.0f, 50.0f, 50.0f,
        50.0f, 75.0f, 0.0f, 100.0f, 50.0f, 0.0f,
        100.0f, 100.0f, 0.0f, 0.0f, 50.0f, 50.0f, 50.0f, 100.0f, 50.0f, 50.0f, 50.0f, 50.0f,
        /* NAM capture controls: neutral EQ/gain, 80 Hz low cut, 10 kHz high cut, 0 dB volume. */
        50.0f, 50.0f, 50.0f, 50.0f, 43.1f, 69.9f, 60.0f,
        /* Orange PPC212V cab controls (401..413). */
        12.5f, 33.3f, 55.0f, 25.0f, 10.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f,
        /* Additional FX (414..532). */
        50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f
    };

    std::atomic<float> peak { 0.0f };

    double sampleRate = 48000.0;
    int maxBlock = maxBlockSize;
    std::filesystem::path loadedIrPath;
    double loadedIrSampleRate = 0.0;
};

//==============================================================================
namespace tc
{
    ToneChain::ToneChain() : impl (std::make_unique<Impl>()) {}
    ToneChain::~ToneChain() = default;

    void ToneChain::prepare (double sampleRate, int blockSize)
    {
        impl->prepare (sampleRate, blockSize);
    }

    void ToneChain::reset()
    {
        impl->reset();
    }

    void ToneChain::process (const float* source, float* left, float* right, int numSamples)
    {
        impl->process (source, left, right, numSamples);
    }

    void ToneChain::setBypass (Block block, bool shouldBypass)
    {
        impl->bypassed[(size_t) block].store (shouldBypass, std::memory_order_relaxed);
    }

    void ToneChain::setParameter (int parameter, float value)
    {
        if (parameter < 0 || parameter >= parameterCount || ! std::isfinite (value))
            return;

        if (impl->parameterValues[(size_t) parameter].exchange (value, std::memory_order_relaxed) == value)
            return;
        impl->parameterVersion.fetch_add (1, std::memory_order_release);
    }

    void ToneChain::setBlockOrder (const Block* order, int count)
    {
        impl->setBlockOrder (order, count);
    }

    void ToneChain::setGridOrder (const int* slots, int columns)
    {
        impl->setGridOrder (slots, columns);
    }

    void ToneChain::processGridSegment (const float* source, float* left, float* right,
                                        int numSamples, int startColumn, int endColumn,
                                        bool initializeInput, bool updateParameters,
                                        bool publishTelemetry)
    {
        impl->process (source, left, right, numSamples, startColumn, endColumn,
                       initializeInput, updateParameters, publishTelemetry);
    }

    int ToneChain::loadNamModel (const std::filesystem::path& path, double sampleRate)
    {
#if TC_USE_NAM
        return impl->namAmp.load (path, sampleRate, maxBlockSize);
#else
        (void) path;
        (void) sampleRate;
        return 4;
#endif
    }

    int ToneChain::unloadNamModel()
    {
#if TC_USE_NAM
        return impl->namAmp.unload();
#else
        return 0;
#endif
    }

    void ToneChain::activatePendingNamModel()
    {
#if TC_USE_NAM
        impl->namAmp.activatePending();
#endif
    }

    bool ToneChain::isNamModelLoaded() const
    {
#if TC_USE_NAM
        return impl->namAmp.isLoaded();
#else
        return false;
#endif
    }

    int ToneChain::loadImpulseResponse (const std::filesystem::path& path, double sampleRate)
    {
        const double targetRate = sampleRate > 0.0 ? sampleRate : 48000.0;
        if (path.empty())
            return 1;
        /* Avoid decoding the same impulse file again during preset, scene and
         * stomp changes. The cab block keeps the staged impulse after the call,
         * so only a genuinely new file or sample rate needs to load. */
        if (impl->cab.isLoaded()
            && impl->loadedIrPath == path
            && std::abs (impl->loadedIrSampleRate - targetRate) < 0.5)
            return 0;

        tc::IrLoadOptions options;
        options.targetSampleRate = targetRate;
        tc::IrData data;
        const auto status = tc::loadWavImpulse (path, options, data);
        if (status != tc::IrLoadStatus::ok)
            return status == tc::IrLoadStatus::invalidPath ? 1 : 2;
        const int result = impl->cab.loadImpulse (data.samples);
        if (result == 0)
        {
            impl->loadedIrPath = path;
            impl->loadedIrSampleRate = targetRate;
        }
        return result;
    }

    int ToneChain::unloadImpulseResponse()
    {
        const int result = impl->cab.unloadImpulse();
        impl->loadedIrPath.clear();
        impl->loadedIrSampleRate = 0.0;
        return result;
    }

    void ToneChain::activatePendingImpulseResponse()
    {
        impl->cab.activatePending();
    }

    bool ToneChain::isImpulseResponseLoaded() const
    {
        return impl->cab.isLoaded();
    }

    float ToneChain::takePeakLevel()
    {
        return impl->peak.exchange (0.0f, std::memory_order_relaxed);
    }

    float ToneChain::takeStudioGainReductionDb()
    {
        return impl->studioGainReductionDb.load (std::memory_order_relaxed);
    }

    float ToneChain::takeOpticalGainReductionDb()
    {
        return impl->opticalGainReductionDb.load (std::memory_order_relaxed);
    }

    float ToneChain::takeVintageGainReductionDb()
    {
        return impl->vintageGainReductionDb.load (std::memory_order_relaxed);
    }

    float ToneChain::takeVcaGainReductionDb()
    {
        return impl->vcaGainReductionDb.load (std::memory_order_relaxed);
    }

    float ToneChain::takeTubeGainReductionDb()
    {
        return impl->tubeGainReductionDb.load (std::memory_order_relaxed);
    }

    float ToneChain::takeDigitalGainReductionDb()
    {
        return impl->digitalGainReductionDb.load (std::memory_order_relaxed);
    }

    float ToneChain::gateGainReductionDb()
    {
        return impl->gateGainReductionDb.load (std::memory_order_relaxed);
    }

    struct GridRouter::Impl
    {
        std::array<ToneChain, (size_t) GridRouter::rowCount> chains;
        std::array<std::array<bool, (size_t) ToneChain::blockCount>, (size_t) GridRouter::rowCount> present {};
        std::array<std::atomic<bool>, (size_t) ToneChain::blockCount> bypassed {};
        std::array<std::atomic<int>, (size_t) GridRouter::rowCount> routes {};
        std::array<std::atomic<bool>, (size_t) GridRouter::rowCount> active {};
        std::array<std::atomic<float>, (size_t) GridRouter::rowCount> levels {};
        std::array<std::atomic<float>, (size_t) GridRouter::rowCount> pans {};
        std::array<std::atomic<int>, (size_t) GridRouter::rowCount / 2> separateB {};
        std::array<std::atomic<int>, (size_t) GridRouter::rowCount / 2> phaseB {};
        std::array<std::atomic<int>, (size_t) GridRouter::rowCount / 2> mute {};
        std::array<std::atomic<float>, (size_t) GridRouter::rowCount / 2> outputLevels {};
        std::array<std::array<int, (size_t) GridRouter::columnCount>, (size_t) GridRouter::rowCount> gridSlots {};
        std::array<std::atomic<int>, (size_t) GridRouter::rowCount / 2> splitColumns {};
        std::array<std::atomic<int>, (size_t) GridRouter::rowCount / 2> mixColumns {};
        std::array<std::atomic<int>, (size_t) GridRouter::rowCount / 2> splitterTypes {};
        std::array<std::atomic<int>, (size_t) GridRouter::rowCount / 2> splitterStereo {};
        std::array<std::atomic<int>, (size_t) GridRouter::rowCount / 2> splitterMode {};
        std::array<std::atomic<int>, (size_t) GridRouter::rowCount / 2> splitterMute {};
        std::array<std::atomic<float>, (size_t) GridRouter::rowCount / 2> splitterBalance {};
        std::array<std::atomic<float>, (size_t) GridRouter::rowCount / 2> splitterLevelA {};
        std::array<std::atomic<float>, (size_t) GridRouter::rowCount / 2> splitterLevelB {};
        std::array<std::atomic<float>, (size_t) GridRouter::rowCount / 2> splitterFrequency {};
        std::array<std::array<float, 2>, (size_t) GridRouter::rowCount / 2> crossoverLow {};
        double sampleRate = 48000.0;
        std::atomic<float> peak { 0.0f };

        Impl()
        {
            for (auto& value : bypassed)
                value.store (false, std::memory_order_relaxed);
            for (int row = 0; row < GridRouter::rowCount; ++row)
            {
                routes[(size_t) row].store (row < 2 ? 0 : 1, std::memory_order_relaxed);
                active[(size_t) row].store (row % 2 == 0, std::memory_order_relaxed);
                levels[(size_t) row].store (50.0f, std::memory_order_relaxed);
                pans[(size_t) row].store (50.0f, std::memory_order_relaxed);
            }
            for (int pair = 0; pair < GridRouter::rowCount / 2; ++pair)
            {
                separateB[(size_t) pair].store (0, std::memory_order_relaxed);
                phaseB[(size_t) pair].store (0, std::memory_order_relaxed);
                mute[(size_t) pair].store (0, std::memory_order_relaxed);
                outputLevels[(size_t) pair].store (50.0f, std::memory_order_relaxed);
                splitColumns[(size_t) pair].store (0, std::memory_order_relaxed);
                mixColumns[(size_t) pair].store (
                    GridRouter::columnCount, std::memory_order_relaxed);
                splitterTypes[(size_t) pair].store (0, std::memory_order_relaxed);
                splitterStereo[(size_t) pair].store (0, std::memory_order_relaxed);
                splitterMode[(size_t) pair].store (0, std::memory_order_relaxed);
                splitterMute[(size_t) pair].store (0, std::memory_order_relaxed);
                splitterBalance[(size_t) pair].store (50.0f, std::memory_order_relaxed);
                splitterLevelA[(size_t) pair].store (50.0f, std::memory_order_relaxed);
                splitterLevelB[(size_t) pair].store (50.0f, std::memory_order_relaxed);
                splitterFrequency[(size_t) pair].store (50.0f, std::memory_order_relaxed);
                crossoverLow[(size_t) pair].fill (0.0f);
            }
        }

        void applyBypass()
        {
            for (int row = 0; row < GridRouter::rowCount; ++row)
            {
                bool anyActive = false;
                for (int block = 0; block < ToneChain::blockCount; ++block)
                {
                    const bool off = bypassed[(size_t) block].load (std::memory_order_relaxed);
                    const bool inRow = present[(size_t) row][(size_t) block];
                    chains[(size_t) row].setBypass (
                        static_cast<ToneChain::Block> (block), off || ! inRow);
                    if (inRow && ! off)
                        anyActive = true;
                }
                active[(size_t) row].store (
                    row % 2 == 0 || anyActive, std::memory_order_relaxed);
            }
        }
    };

    GridRouter::GridRouter() : impl (std::make_unique<Impl>()) {}
    GridRouter::~GridRouter() = default;

    void GridRouter::prepare (double sampleRate, int blockSize)
    {
        impl->sampleRate = sampleRate > 0.0 ? sampleRate : 48000.0;
        for (auto& chain : impl->chains)
            chain.prepare (sampleRate, blockSize);
        for (auto& state : impl->crossoverLow)
            state.fill (0.0f);
    }

    void GridRouter::reset()
    {
        for (auto& chain : impl->chains)
            chain.reset();
        for (auto& state : impl->crossoverLow)
            state.fill (0.0f);
        impl->peak.store (0.0f, std::memory_order_relaxed);
    }

    void GridRouter::setParameter (int parameter, float value)
    {
        for (auto& chain : impl->chains)
            chain.setParameter (parameter, value);
    }

    void GridRouter::setBypass (ToneChain::Block block, bool shouldBypass)
    {
        const int index = static_cast<int> (block);
        if (index < 0 || index >= ToneChain::blockCount)
            return;
        impl->bypassed[(size_t) index].store (shouldBypass, std::memory_order_relaxed);
        impl->applyBypass();
    }

    void GridRouter::setGrid (const int* slots, const int* outputs, int rows, int columns)
    {
        if (slots == nullptr || outputs == nullptr
            || rows != GridRouter::rowCount || columns != GridRouter::columnCount)
            return;

        for (int row = 0; row < GridRouter::rowCount; ++row)
        {
            impl->present[(size_t) row].fill (false);
            for (int column = 0; column < columns; ++column)
            {
                const int block = slots[row * columns + column];
                impl->gridSlots[(size_t) row][(size_t) column] = block;
                if (block >= 0 && block < ToneChain::blockCount)
                    impl->present[(size_t) row][(size_t) block] = true;
            }
            impl->chains[(size_t) row].setGridOrder (
                slots + row * columns, columns);
            impl->routes[(size_t) row].store (
                std::clamp (outputs[row], 0, 1), std::memory_order_relaxed);
        }
        impl->applyBypass();
    }

    void GridRouter::setMixer (const float* levels, const float* pans,
                               const int* separateB, const int* phaseB,
                               const int* mute, const float* outputLevels, int pairs)
    {
        if (levels == nullptr || pans == nullptr || separateB == nullptr
            || phaseB == nullptr || mute == nullptr || outputLevels == nullptr
            || pairs != GridRouter::rowCount / 2)
            return;

        for (int row = 0; row < GridRouter::rowCount; ++row)
        {
            const float level = std::clamp (levels[row], 0.0f, 100.0f);
            const float pan = std::clamp (pans[row], 0.0f, 100.0f);
            impl->levels[(size_t) row].store (level, std::memory_order_relaxed);
            impl->pans[(size_t) row].store (pan, std::memory_order_relaxed);
        }
        for (int pair = 0; pair < pairs; ++pair)
        {
            impl->separateB[(size_t) pair].store (
                separateB[pair] != 0 ? 1 : 0, std::memory_order_relaxed);
            impl->phaseB[(size_t) pair].store (
                phaseB[pair] != 0 ? 1 : 0, std::memory_order_relaxed);
            impl->mute[(size_t) pair].store (
                mute[pair] != 0 ? 1 : 0, std::memory_order_relaxed);
            impl->outputLevels[(size_t) pair].store (
                std::clamp (outputLevels[pair], 0.0f, 100.0f),
                std::memory_order_relaxed);
        }
    }

    void GridRouter::setSplitter (const int* splitColumns, const int* mixColumns,
                                  const int* types, const int* stereo, const int* mode,
                                  const int* mute, const float* balances,
                                  const float* levelA, const float* levelB,
                                  const float* frequencies, int pairs)
    {
        if (splitColumns == nullptr || mixColumns == nullptr || types == nullptr
            || stereo == nullptr || mode == nullptr || mute == nullptr
            || balances == nullptr || levelA == nullptr || levelB == nullptr
            || frequencies == nullptr || pairs != GridRouter::rowCount / 2)
            return;

        for (int pair = 0; pair < pairs; ++pair)
        {
            const int split = std::clamp (splitColumns[pair], 0, GridRouter::columnCount - 1);
            const int mix = std::clamp (mixColumns[pair], split + 1, GridRouter::columnCount);
            impl->splitColumns[(size_t) pair].store (split, std::memory_order_relaxed);
            impl->mixColumns[(size_t) pair].store (mix, std::memory_order_relaxed);
            impl->splitterTypes[(size_t) pair].store (
                std::clamp (types[pair], 0, 2), std::memory_order_relaxed);
            impl->splitterStereo[(size_t) pair].store (
                stereo[pair] != 0 ? 1 : 0, std::memory_order_relaxed);
            impl->splitterMode[(size_t) pair].store (
                mode[pair] != 0 ? 1 : 0, std::memory_order_relaxed);
            impl->splitterMute[(size_t) pair].store (
                mute[pair] != 0 ? 1 : 0, std::memory_order_relaxed);
            impl->splitterBalance[(size_t) pair].store (
                std::clamp (balances[pair], 0.0f, 100.0f), std::memory_order_relaxed);
            impl->splitterLevelA[(size_t) pair].store (
                std::clamp (levelA[pair], 0.0f, 100.0f), std::memory_order_relaxed);
            impl->splitterLevelB[(size_t) pair].store (
                std::clamp (levelB[pair], 0.0f, 100.0f), std::memory_order_relaxed);
            impl->splitterFrequency[(size_t) pair].store (
                std::clamp (frequencies[pair], 0.0f, 100.0f), std::memory_order_relaxed);
        }
    }

    int GridRouter::loadNamModel (const std::filesystem::path& path, double sampleRate)
    {
        int result = 0;
        for (int row = 0; row < GridRouter::rowCount; ++row)
        {
            if (! impl->present[(size_t) row][(size_t) ToneChain::Block::namAmp])
                continue;
            const int rowResult = impl->chains[(size_t) row].loadNamModel (path, sampleRate);
            if (rowResult != 0)
                result = rowResult;
        }
        return result;
    }

    int GridRouter::unloadNamModel()
    {
        int result = 0;
        for (auto& chain : impl->chains)
        {
            const int rowResult = chain.unloadNamModel();
            if (rowResult != 0)
                result = rowResult;
        }
        return result;
    }

    void GridRouter::activatePendingNamModel()
    {
        for (auto& chain : impl->chains)
            chain.activatePendingNamModel();
    }

    bool GridRouter::isNamModelLoaded() const
    {
        for (const auto& chain : impl->chains)
            if (chain.isNamModelLoaded())
                return true;
        return false;
    }

    int GridRouter::loadImpulseResponse (const std::filesystem::path& path, double sampleRate)
    {
        int result = 0;
        for (int row = 0; row < GridRouter::rowCount; ++row)
        {
            if (! impl->present[(size_t) row][(size_t) ToneChain::Block::cab])
                continue;
            const int rowResult = impl->chains[(size_t) row].loadImpulseResponse (path, sampleRate);
            if (rowResult != 0)
                result = rowResult;
        }
        return result;
    }

    int GridRouter::unloadImpulseResponse()
    {
        int result = 0;
        for (auto& chain : impl->chains)
        {
            const int rowResult = chain.unloadImpulseResponse();
            if (rowResult != 0)
                result = rowResult;
        }
        return result;
    }

    void GridRouter::activatePendingImpulseResponse()
    {
        for (auto& chain : impl->chains)
            chain.activatePendingImpulseResponse();
    }

    bool GridRouter::isImpulseResponseLoaded() const
    {
        for (const auto& chain : impl->chains)
            if (chain.isImpulseResponseLoaded())
                return true;
        return false;
    }

    void GridRouter::process (const float* source, float* left, float* right, int numSamples)
    {
        if (left == nullptr || right == nullptr || numSamples <= 0)
            return;
        numSamples = std::min (numSamples, ToneChain::maxBlockSize);
        std::fill (left, left + numSamples, 0.0f);
        std::fill (right, right + numSamples, 0.0f);

        auto levelGain = [] (float normalized)
        {
            const float value = std::clamp (normalized, 0.0f, 100.0f);
            if (value <= 0.01f)
                return 0.0f;
            const float db = value <= 50.0f
                ? (-60.0f + value * 1.2f)
                : ((value - 50.0f) * 0.12f);
            return std::pow (10.0f, db / 20.0f);
        };
        auto panGains = [] (float normalized, float& leftGain, float& rightGain)
        {
            // True stereo pan: 0 is hard left, 50 is centered, 100 is hard
            // right. The equal-power curve is independent of output route.
            const float pan = std::clamp ((normalized - 50.0f) / 50.0f, -1.0f, 1.0f);
            const float angle = (pan + 1.0f) * 0.78539816339f;
            leftGain = std::cos (angle);
            rightGain = std::sin (angle);
        };

        std::array<float, (size_t) ToneChain::maxBlockSize> mainLeft {};
        std::array<float, (size_t) ToneChain::maxBlockSize> mainRight {};
        std::array<float, (size_t) ToneChain::maxBlockSize> branchLeft {};
        std::array<float, (size_t) ToneChain::maxBlockSize> branchRight {};

        // Each visible pair is a true parallel path. Path A runs the main row,
        // the splitter feeds Path B from the selected column boundary, both
        // paths run in parallel, and the mixer merges Path B back before the
        // remaining main-row blocks.
        for (int group = 0; group < GridRouter::rowCount / 2; ++group)
        {
            const int mainRow = group * 2;
            const int branchRow = mainRow + 1;

            if (! impl->active[(size_t) mainRow].load (std::memory_order_relaxed))
                continue;

            auto& mainChain = impl->chains[(size_t) mainRow];
            auto& branchChain = impl->chains[(size_t) branchRow];
            const int splitColumn = std::clamp (
                impl->splitColumns[(size_t) group].load (std::memory_order_relaxed),
                0, GridRouter::columnCount - 1);
            const int mixColumn = std::clamp (
                impl->mixColumns[(size_t) group].load (std::memory_order_relaxed),
                splitColumn + 1, GridRouter::columnCount);

            mainChain.processGridSegment (
                source, mainLeft.data(), mainRight.data(), numSamples,
                0, splitColumn, true, true, false);

            bool branchActive = false;
            for (int column = splitColumn; column < mixColumn; ++column)
            {
                const int block = impl->gridSlots[(size_t) branchRow][(size_t) column];
                if (block >= 0 && block < ToneChain::blockCount
                    && ! impl->bypassed[(size_t) block].load (std::memory_order_relaxed))
                {
                    branchActive = true;
                    break;
                }
            }

            const bool splitterMuted = impl->splitterMute[(size_t) group].load (
                std::memory_order_relaxed) != 0;
            const bool splitterStereo = impl->splitterStereo[(size_t) group].load (
                std::memory_order_relaxed) != 0;
            const int splitterType = impl->splitterTypes[(size_t) group].load (
                std::memory_order_relaxed);
            const float balance = impl->splitterBalance[(size_t) group].load (
                std::memory_order_relaxed) / 100.0f;
            const float splitGainA = splitterType == 1
                ? levelGain (impl->splitterLevelA[(size_t) group].load (std::memory_order_relaxed))
                : 1.0f - balance;
            const float splitGainB = splitterType == 1
                ? levelGain (impl->splitterLevelB[(size_t) group].load (std::memory_order_relaxed))
                : balance;
            const float frequency = 20.0f * std::pow (
                1000.0f, impl->splitterFrequency[(size_t) group].load (std::memory_order_relaxed) / 100.0f);
            const float crossoverCoeff = std::clamp (
                1.0f - std::exp (-6.28318530718f * frequency / (float) impl->sampleRate),
                0.0f, 0.9999f);
            const bool crossoverSwap = impl->splitterMode[(size_t) group].load (
                std::memory_order_relaxed) != 0;
            auto& lowState = impl->crossoverLow[(size_t) group];

            for (int i = 0; i < numSamples; ++i)
            {
                const float xL = mainLeft[(size_t) i];
                const float xR = mainRight[(size_t) i];
                float aL = 0.0f, aR = 0.0f, bL = 0.0f, bR = 0.0f;
                if (splitterMuted)
                {
                    aL = 0.0f;
                    aR = 0.0f;
                    bL = 0.0f;
                    bR = 0.0f;
                }
                else if (! branchActive)
                {
                    // An unused branch must not steal half of the signal in the
                    // default balance splitter mode.
                    aL = xL;
                    aR = xR;
                    bL = 0.0f;
                    bR = 0.0f;
                }
                else if (splitterStereo)
                    {
                        aL = xL;
                        bR = xR;
                    }
                    else if (splitterType == 2)
                    {
                        lowState[0] += crossoverCoeff * (xL - lowState[0]);
                        lowState[1] += crossoverCoeff * (xR - lowState[1]);
                        const float lowL = lowState[0];
                        const float lowR = lowState[1];
                        const float highL = xL - lowL;
                        const float highR = xR - lowR;
                        aL = crossoverSwap ? highL : lowL;
                        aR = crossoverSwap ? highR : lowR;
                        bL = crossoverSwap ? lowL : highL;
                        bR = crossoverSwap ? lowR : highR;
                    }
                    else
                    {
                        aL = xL * splitGainA;
                        aR = xR * splitGainA;
                        bL = xL * splitGainB;
                        bR = xR * splitGainB;
                    }
                mainLeft[(size_t) i] = aL;
                mainRight[(size_t) i] = aR;
                branchLeft[(size_t) i] = bL;
                branchRight[(size_t) i] = bR;
            }

            if (branchActive)
            {
                branchChain.processGridSegment (
                    nullptr, branchLeft.data(), branchRight.data(), numSamples,
                    splitColumn, mixColumn, false, true, false);
            }
            if (mixColumn > splitColumn)
            {
                mainChain.processGridSegment (
                    nullptr, mainLeft.data(), mainRight.data(), numSamples,
                    splitColumn, mixColumn, false, false, false);
            }

            const float mainGain = levelGain (
                impl->levels[(size_t) mainRow].load (std::memory_order_relaxed));
            const float branchGain = levelGain (
                impl->levels[(size_t) branchRow].load (std::memory_order_relaxed));
            float aPanL = 1.0f;
            float aPanR = 0.0f;
            float bPanL = 1.0f;
            float bPanR = 0.0f;
            panGains (impl->pans[(size_t) mainRow].load (std::memory_order_relaxed), aPanL, aPanR);
            panGains (impl->pans[(size_t) branchRow].load (std::memory_order_relaxed), bPanL, bPanR);

            // Pair output level scales both paths together. Mute silences the
            // pair; Phase B flips the polarity of the branch path only.
            const bool pairMuted = impl->mute[(size_t) group].load (
                std::memory_order_relaxed) != 0;
            const float pairGain = pairMuted ? 0.0f : levelGain (
                impl->outputLevels[(size_t) group].load (std::memory_order_relaxed));
            const float branchPolarity = impl->phaseB[(size_t) group].load (
                std::memory_order_relaxed) != 0 ? -1.0f : 1.0f;

            const float aLeftGain = mainGain * aPanL * pairGain;
            const float aRightGain = mainGain * aPanR * pairGain;
            const float bLeftGain = branchGain * bPanL * branchPolarity * pairGain;
            const float bRightGain = branchGain * bPanR * branchPolarity * pairGain;

            for (int i = 0; i < numSamples; ++i)
            {
                float outLeft = mainLeft[(size_t) i] * aLeftGain;
                float outRight = mainRight[(size_t) i] * aRightGain;
                if (branchActive)
                {
                    outLeft += branchLeft[(size_t) i] * bLeftGain;
                    outRight += branchRight[(size_t) i] * bRightGain;
                }
                mainLeft[(size_t) i] = outLeft;
                mainRight[(size_t) i] = outRight;
            }

            mainChain.processGridSegment (
                nullptr, mainLeft.data(), mainRight.data(), numSamples,
                mixColumn, GridRouter::columnCount, false, false, true);

            for (int i = 0; i < numSamples; ++i)
            {
                left[i] += mainLeft[(size_t) i];
                right[i] += mainRight[(size_t) i];
            }
        }

        const float blockPeak = std::max (peakOf (left, numSamples), peakOf (right, numSamples));
        impl->peak.store (
            std::max (impl->peak.load (std::memory_order_relaxed), blockPeak),
            std::memory_order_relaxed);
    }

    float GridRouter::takePeakLevel()
    {
        return impl->peak.exchange (0.0f, std::memory_order_relaxed);
    }

    float GridRouter::takeStudioGainReductionDb()
    {
        float result = 0.0f;
        for (auto& chain : impl->chains)
            result = std::max (result, chain.takeStudioGainReductionDb());
        return result;
    }

    float GridRouter::takeOpticalGainReductionDb()
    {
        float result = 0.0f;
        for (auto& chain : impl->chains)
            result = std::max (result, chain.takeOpticalGainReductionDb());
        return result;
    }

    float GridRouter::takeVintageGainReductionDb()
    {
        float result = 0.0f;
        for (auto& chain : impl->chains)
            result = std::max (result, chain.takeVintageGainReductionDb());
        return result;
    }

    float GridRouter::takeVcaGainReductionDb()
    {
        float result = 0.0f;
        for (auto& chain : impl->chains)
            result = std::max (result, chain.takeVcaGainReductionDb());
        return result;
    }

    float GridRouter::takeTubeGainReductionDb()
    {
        float result = 0.0f;
        for (auto& chain : impl->chains)
            result = std::max (result, chain.takeTubeGainReductionDb());
        return result;
    }

    float GridRouter::takeDigitalGainReductionDb()
    {
        float result = 0.0f;
        for (auto& chain : impl->chains)
            result = std::max (result, chain.takeDigitalGainReductionDb());
        return result;
    }

    float GridRouter::gateGainReductionDb()
    {
        float result = 0.0f;
        for (auto& chain : impl->chains)
            result = std::max (result, chain.gateGainReductionDb());
        return result;
    }
}
