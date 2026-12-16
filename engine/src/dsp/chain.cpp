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
#include "dsp/test_tone.h"
#include "nam/nam_model.h"

#include <algorithm>

#include <juce_audio_basics/juce_audio_basics.h>
#include <juce_dsp/juce_dsp.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <vector>

namespace
{
    inline float decibelsToGain (float decibels)
    {
        return std::pow (10.0f, decibels / 20.0f);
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
    /* Gate with hysteresis: it opens at the threshold and closes 6 dB below it,
     * so a note that sits near the threshold does not chatter. A gain ramp of
     * 3 ms attack and 120 ms release keeps the edges soft. */
    class Gate
    {
    public:
        void prepare (double sampleRate, int)
        {
            envelopeCoefficient = onePoleCoefficient (sampleRate, 0.05);
            attackCoefficient = onePoleCoefficient (sampleRate, 0.003);
            releaseCoefficient = onePoleCoefficient (sampleRate, 0.12);
            reset();
        }

        void reset()
        {
            envelope = 0.0f;
            appliedGain = 0.0f;
            open = false;
        }

        void process (float* data, int numSamples, float thresholdDb)
        {
            const float openThreshold = decibelsToGain (std::clamp (thresholdDb, -60.0f, -10.0f));
            const float closeThreshold = openThreshold * 0.5f;

            for (int i = 0; i < numSamples; ++i)
            {
                const float magnitude = std::abs (data[i]);

                if (magnitude > envelope)
                    envelope = magnitude;
                else
                    envelope += envelopeCoefficient * (magnitude - envelope);

                if (! open && envelope > openThreshold)
                    open = true;
                else if (open && envelope < closeThreshold)
                    open = false;

                const float target = open ? 1.0f : 0.0f;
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
        float envelopeCoefficient = 0.001f;
        float attackCoefficient = 0.01f;
        float releaseCoefficient = 0.001f;
        float envelope = 0.0f;
        float appliedGain = 0.0f;
        bool open = false;
    };

    //==============================================================================
    /* Utility Gate: conventional peak detector with user-set hysteresis and hold.
     * Range sets maximum attenuation rather than forcing an abrupt hard mute. */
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
            const float thresholdDb = -72.0f
                + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.5f;
            const float attackMs = 0.2f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.198f;
            const float holdMs = 5.0f
                + std::clamp (holdValue, 0.0f, 100.0f) * 2.95f;
            const float releaseMs = 10.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 4.9f;
            const float rangeDb = -80.0f
                + std::clamp (rangeValue, 0.0f, 100.0f) * 0.8f;
            const float hysteresisDb = 2.0f
                + std::clamp (hysteresisValue, 0.0f, 100.0f) * 0.18f;

            const float detectorAttack = onePoleCoefficient (sampleRate, 0.0005);
            const float detectorRelease = onePoleCoefficient (sampleRate, 0.025);
            const float gainAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float gainRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const int holdSamples = (int) (holdMs * 0.001 * sampleRate);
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
    /* Adaptive Gate: slow RMS noise-floor estimate while closed.
     * Sensitivity controls the level margin above the measured floor. Floor
     * tracking rises faster than it falls and freezes on a clearly open note. */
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
            detectorPower = 0.0f;
            noiseFloorPower = 1.0e-8f;
            appliedGain = 0.0f;
            holdSamplesRemaining = 0;
            open = false;
        }

        void process (float* data, int numSamples,
                      float baseThresholdValue, float sensitivityValue,
                      float attackValue, float holdValue,
                      float releaseValue, float rangeValue)
        {
            const float baseThresholdDb = -72.0f
                + std::clamp (baseThresholdValue, 0.0f, 100.0f) * 0.5f;
            const float noiseMarginDb = 18.0f
                - std::clamp (sensitivityValue, 0.0f, 100.0f) * 0.15f;
            const float attackMs = 0.2f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.198f;
            const float holdMs = 5.0f
                + std::clamp (holdValue, 0.0f, 100.0f) * 2.95f;
            const float releaseMs = 10.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 4.9f;
            const float rangeDb = -80.0f
                + std::clamp (rangeValue, 0.0f, 100.0f) * 0.8f;

            /* Smooth squared amplitude so an 82 Hz low-E fundamental does not
             * produce a threshold ripple at every waveform peak and zero-crossing. */
            const float detectorAttack = onePoleCoefficient (sampleRate, 0.0035);
            const float detectorRelease = onePoleCoefficient (sampleRate, 0.05);
            /* The floor learns room/pickup noise over hundreds of milliseconds,
             * not fast enough to chase a slow guitar-note attack. */
            const float floorRise = onePoleCoefficient (sampleRate, 0.4);
            const float floorFall = onePoleCoefficient (sampleRate, 1.2);
            const float gainAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float gainRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const int holdSamples = (int) (holdMs * 0.001 * sampleRate);
            const float closedGain = decibelsToGain (rangeDb);

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                const float power = input * input;
                const float detectorCoefficient = power > detectorPower
                    ? detectorAttack : detectorRelease;
                detectorPower += detectorCoefficient * (power - detectorPower);

                /* Convert the smoothed RMS detector back to a peak-equivalent
                 * dB reference so existing threshold settings retain their feel. */
                const float detectorDb = 10.0f
                    * std::log10 (std::max (detectorPower, 1.0e-12f)) + 3.0103f;
                const float noiseFloorDb = 10.0f
                    * std::log10 (std::max (noiseFloorPower, 1.0e-12f)) + 3.0103f;
                const float effectiveThresholdDb = std::clamp (
                    std::max (baseThresholdDb, noiseFloorDb + noiseMarginDb),
                    -72.0f, -12.0f);
                /* When the floor-derived threshold is active, keep the close
                 * point above the measured floor. A fixed 5 dB hysteresis can
                 * otherwise let pickup hiss hold the gate open at low margins. */
                const float closeThresholdDb = std::max (
                    baseThresholdDb - 5.0f,
                    noiseFloorDb + std::max (1.0f, noiseMarginDb * 0.5f));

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

                /* Freeze the estimate while a note is open. This prevents a
                 * decaying low string from dragging its own threshold upward. */
                if (! open)
                {
                    /* Learn from the same smoothed RMS power signal used
                     * for threshold decisions, not the instantaneous sample
                     * power. This keeps asymmetric envelope attack from making
                     * the detector sit permanently above its learned floor. */
                    const float floorCoefficient = detectorPower > noiseFloorPower
                        ? floorRise : floorFall;
                    noiseFloorPower += floorCoefficient * (detectorPower - noiseFloorPower);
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
        float detectorPower = 0.0f;
        float noiseFloorPower = 1.0e-8f;
        float appliedGain = 0.0f;
        int holdSamplesRemaining = 0;
        bool open = false;
    };

    //==============================================================================
    /* Sidechain Gate: internal high-pass detector tap, independent from the
     * full-band audio path. This does not yet expose an external sidechain input. */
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
            detectorPower = 0.0f;
            appliedGain = 0.0f;
            holdSamplesRemaining = 0;
            open = false;
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float highPassValue,
                      float attackValue, float holdValue,
                      float releaseValue, float rangeValue)
        {
            const float thresholdDb = -72.0f
                + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.5f;
            const float normalizedHpf = std::clamp (highPassValue, 0.0f, 100.0f) * 0.01f;
            const float cutoffHz = 50.0f * std::pow (80.0f, normalizedHpf);
            const float hpfCoefficient = (float) (1.0
                - std::exp (-2.0 * 3.14159265358979323846 * cutoffHz / sampleRate));
            const float attackMs = 0.2f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.198f;
            const float holdMs = 5.0f
                + std::clamp (holdValue, 0.0f, 100.0f) * 5.95f;
            const float releaseMs = 10.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 9.9f;
            const float rangeDb = -80.0f
                + std::clamp (rangeValue, 0.0f, 100.0f) * 0.8f;

            /* RMS smoothing keeps the internal high-pass detector stable on
             * low guitar fundamentals while preserving the separate audio path. */
            const float detectorAttack = onePoleCoefficient (sampleRate, 0.003);
            const float detectorRelease = onePoleCoefficient (sampleRate, 0.04);
            const float gainAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float gainRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const int holdSamples = (int) (holdMs * 0.001 * sampleRate);
            const float closeThresholdDb = thresholdDb - 5.0f;
            const float closedGain = decibelsToGain (rangeDb);

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                lowpassState += hpfCoefficient * (input - lowpassState);
                const float sidechainSample = input - lowpassState;
                const float samplePower = sidechainSample * sidechainSample;
                const float detectorCoefficient = samplePower > detectorPower
                    ? detectorAttack : detectorRelease;
                detectorPower += detectorCoefficient
                    * (samplePower - detectorPower);
                const float detectorDb = 10.0f
                    * std::log10 (std::max (detectorPower, 1.0e-12f)) + 3.0103f;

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
        float detectorPower = 0.0f;
        float appliedGain = 0.0f;
        int holdSamplesRemaining = 0;
        bool open = false;
    };

    //==============================================================================
    /* Optical-style compressor.
     *
     * A smoothed peak detector drives a soft-knee static curve. Attack and
     * release are sample-rate aware, and the wet/dry blend supports parallel
     * compression. All detector state is owned by the audio thread; process()
     * does not allocate, lock, or call into the UI.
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
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float ratioValue,
                      float attackValue, float releaseValue,
                      float makeupValue, float mixValue)
        {
            const float thresholdDb = -42.0f + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.36f;
            const float ratio = 1.0f + std::clamp (ratioValue, 0.0f, 100.0f) * 0.09f;
            const float attackMs = 0.5f + std::clamp (attackValue, 0.0f, 100.0f) * 1.495f;
            const float releaseMs = 20.0f + std::clamp (releaseValue, 0.0f, 100.0f) * 4.8f;
            const float makeupDb = std::clamp (makeupValue, 0.0f, 100.0f) * 0.12f;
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
                const float magnitude = std::abs (input);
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

                const float compressed = input
                    * decibelsToGain (-gainReductionDb)
                    * makeupGain;
                data[i] = input + (compressed - input) * mix;
            }
        }

    private:
        double sampleRate = 48000.0;
        float envelope = 0.0f;
    };

    //==============================================================================
    /* Vintage-style compressor.
     *
     * Unlike the optical model's peak detector, this design uses two RMS
     * detector time constants blended together. The fast path follows picking
     * dynamics; the slow path supplies program-dependent recovery after a
     * sustained note. A smoothed gain cell and restrained soft saturation add
     * a little density without using the optical model's envelope curve.
     *
     * All state is prepared ahead of time and remains local to the audio thread.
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
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float ratioValue,
                      float attackValue, float releaseValue,
                      float makeupValue, float mixValue)
        {
            const float thresholdDb = -42.0f
                + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.36f;
            const float ratio = 1.0f
                + std::clamp (ratioValue, 0.0f, 100.0f) * 0.07f;
            const float attackMs = 1.0f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.79f;
            const float releaseMs = 60.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 5.0f;
            const float makeupDb = std::clamp (makeupValue, 0.0f, 100.0f) * 0.12f;
            const float mix = std::clamp (mixValue, 0.0f, 100.0f) * 0.01f;

            const float attackCoefficient = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float fastReleaseCoefficient = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const float slowReleaseCoefficient = onePoleCoefficient (sampleRate, releaseMs * 0.0032);
            const float gainAttackCoefficient = onePoleCoefficient (sampleRate, 0.0035);
            const float gainReleaseCoefficient = onePoleCoefficient (sampleRate, releaseMs * 0.0012);

            constexpr float kneeWidthDb = 9.0f;
            constexpr float halfKneeDb = kneeWidthDb * 0.5f;
            constexpr float saturationDrive = 1.08f;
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

                const float compressed = input
                    * decibelsToGain (appliedGainDb)
                    * makeupGain;

                // Gentle symmetric saturation on the gain-cell output.
                const float warm = std::tanh (compressed * saturationDrive) / saturationDrive;
                data[i] = input + (warm - input) * mix;
            }
        }

    private:
        double sampleRate = 48000.0;
        float fastPower = 0.0f;
        float slowPower = 0.0f;
        float appliedGainDb = 0.0f;
    };

    //==============================================================================
    /* VCA-style peak compressor.
     *
     * This model is intentionally tighter than the Optical and Vintage designs:
     * a fast rectified-peak envelope, a narrow knee, high ratio range and a
     * separately smoothed VCA control signal. It sits before Drive in the mono
     * preamp path, so it clamps pick transients before the clipping stages.
     *
     * It has no saturation stage; makeup gain and parallel blend are explicit.
     * Detector and gain state stay on the audio thread.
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
            appliedGainDb = 0.0f;
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float ratioValue,
                      float attackValue, float releaseValue,
                      float makeupValue, float mixValue)
        {
            const float thresholdDb = -42.0f
                + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.36f;
            const float ratio = 1.0f
                + std::clamp (ratioValue, 0.0f, 100.0f) * 0.19f;
            const float attackMs = 0.05f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.2995f;
            const float releaseMs = 5.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 2.95f;
            const float makeupDb = std::clamp (makeupValue, 0.0f, 100.0f) * 0.12f;
            const float mix = std::clamp (mixValue, 0.0f, 100.0f) * 0.01f;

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
                const float magnitude = std::abs (input);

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

                const float targetGainDb = -gainReductionDb;
                const float gainCoefficient = targetGainDb < appliedGainDb
                    ? gainAttack
                    : gainRelease;
                appliedGainDb += gainCoefficient * (targetGainDb - appliedGainDb);

                const float compressed = input
                    * decibelsToGain (appliedGainDb)
                    * makeupGain;
                data[i] = input + (compressed - input) * mix;
            }
        }

    private:
        double sampleRate = 48000.0;
        float peakEnvelope = 0.0f;
        float appliedGainDb = 0.0f;
    };

    //==============================================================================
    /* Tube-style variable-mu-inspired compressor.
     *
     * The ratio rises gradually with the amount of signal above threshold,
     * rather than switching to one fixed ratio. Fast and slow RMS paths are
     * blended for programme-dependent recovery: short peaks return faster,
     * while sustained notes release more gently.
     *
     * A zero-centred asymmetric transfer adds restrained even-order harmonic
     * content. Subtracting the transfer's zero-input bias keeps silence at
     * zero, and normalising its small-signal slope avoids a needless level jump.
     * This is an original DSP model, not a circuit emulation of a specific unit.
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
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float ratioValue,
                      float attackValue, float releaseValue,
                      float makeupValue, float mixValue)
        {
            const float thresholdDb = -42.0f
                + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.36f;
            const float baseRatio = 1.25f
                + std::clamp (ratioValue, 0.0f, 100.0f) * 0.035f;
            const float attackMs = 2.0f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.48f;
            const float releaseMs = 80.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 8.2f;
            const float makeupGain = decibelsToGain (
                std::clamp (makeupValue, 0.0f, 100.0f) * 0.12f);
            const float mix = std::clamp (mixValue, 0.0f, 100.0f) * 0.01f;

            const float detectorAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float fastRelease = onePoleCoefficient (sampleRate, releaseMs * 0.00055);
            const float slowRelease = onePoleCoefficient (sampleRate, releaseMs * 0.0018);
            const float slowAttack = onePoleCoefficient (sampleRate, 0.080);
            const float gainAttack = onePoleCoefficient (sampleRate, attackMs * 0.0008);
            constexpr float kneeWidthDb = 8.0f;
            constexpr float halfKneeDb = kneeWidthDb * 0.5f;
            constexpr float tubeBias = 0.045f;

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                const float inputPower = input * input;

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
                const float saturationDrive = 1.05f + reduction * 0.65f;
                const float biasOutput = std::tanh (tubeBias * saturationDrive);
                const float smallSignalSlope = std::max (
                    saturationDrive * (1.0f - biasOutput * biasOutput), 1.0e-4f);

                const float compressed = input
                    * decibelsToGain (appliedGainDb) * makeupGain;
                const float saturated = (std::tanh (
                    (compressed + tubeBias) * saturationDrive) - biasOutput)
                    / smallSignalSlope;

                data[i] = input + (saturated - input) * mix;
            }
        }

    private:
        double sampleRate = 48000.0;
        float fastPower = 0.0f;
        float slowPower = 0.0f;
        float appliedGainDb = 0.0f;
    };

    //==============================================================================
    /* Overdrive: gain into a soft clip, then a tone low pass. Runs at 2x the
     * device rate so the harmonics the clip makes do not fold back. */
    class Drive
    {
    public:
        void prepare (double newSampleRate, int maxBlockSize)
        {
            sampleRate = newSampleRate;
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (
                1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);
            toneState = 0.0f;
            reset();
        }

        void reset()
        {
            if (oversampling != nullptr)
                oversampling->reset();
            toneState = 0.0f;
        }

        void process (float* data, int numSamples, float gainValue, float toneValue,
                      float levelValue, float modelValue)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto upsampled = oversampling->processSamplesUp (block);
            float* samples = upsampled.getChannelPointer (0);
            const int count = (int) upsampled.getNumSamples();

            const int model = (int) std::lround (std::clamp (modelValue, 0.0f, 7.0f));
            float preGain = 1.0f + std::clamp (gainValue, 0.0f, 100.0f) * 0.075f;
            float cutoff = 1100.0f + std::clamp (toneValue, 0.0f, 100.0f) * 69.0f;
            float blend = 1.0f;
            if (model == 1) { preGain *= 1.18f; cutoff *= 0.78f; }          // Verdant OD
            else if (model == 2) { preGain *= 0.92f; blend = 0.62f; }      // Gilded Drive
            else if (model == 3) { preGain *= 1.42f; cutoff *= 0.90f; }    // Open Circuit
            else if (model == 4) { preGain *= 2.1f; cutoff *= 0.62f; }    // Redline
            else if (model == 5) { preGain *= 3.2f; cutoff *= 0.48f; }    // Feral Fuzz
            else if (model == 6) { preGain *= 4.0f; cutoff *= 0.56f; }    // Velvet Sustain
            else if (model == 7) { preGain = 1.0f + std::clamp (gainValue, 0.0f, 100.0f) * 0.095f; blend = 0.0f; } // Clean lift

            const float alpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi
                                                        * cutoff / (sampleRate * 2.0)));
            const float outputGain = std::clamp (levelValue, 0.0f, 100.0f) / 50.0f * 0.80f;
            const float bias = model == 3 ? 0.16f : 0.0f;

            for (int i = 0; i < count; ++i)
            {
                const float input = samples[i];
                float clipped = input;
                if (model == 4)
                    clipped = std::clamp (input * preGain * 1.35f, -0.78f, 0.78f);
                else if (model == 5 || model == 6)
                {
                    const float driven = input * preGain;
                    const float fuzz = std::copysign (
                        std::pow (std::min (1.0f, std::abs (driven)), model == 5 ? 0.62f : 0.48f),
                        driven);
                    clipped = std::tanh (fuzz * (model == 6 ? 1.8f : 1.35f));
                }
                else if (model == 7)
                    clipped = input * preGain;
                else if (model == 3)
                    clipped = (std::tanh (input * preGain + bias)
                               - std::tanh (bias)) / (1.0f - std::tanh (bias));
                else
                    clipped = std::tanh (input * preGain);

                if (model == 2)
                    clipped = input * (1.0f - blend) + clipped * blend;

                toneState += alpha * (clipped - toneState);
                float shaped = toneState;
                if (model == 1)
                    shaped = 0.78f * toneState + 0.22f * (clipped - toneState) * 1.7f;
                samples[i] = shaped * outputGain;
            }

            oversampling->processSamplesDown (block);
        }

    private:
        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        double sampleRate = 48000.0;
        float toneState = 0.0f;
    };

    //==============================================================================
    /* Built-in clean amp: a soft-clipping input stage and a four-band tone
     * stack, at 2x the device rate. This is our own model; it carries no brand
     * name and is also the fallback when a .nam file will not load. */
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
                      float trebleValue, float presenceValue, float levelValue,
                      float modelValue)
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

            const int model = (int) std::lround (std::clamp (modelValue, 0.0f, 3.0f));
            float bassGain = dbGain (bassValue);
            float midGain = dbGain (midValue);
            float trebleGain = dbGain (trebleValue);
            float presenceGain = dbGain (presenceValue);
            float inputGain = 0.8f + std::clamp (gainValue, 0.0f, 100.0f) * 0.04f;
            float outputGain = std::clamp (levelValue, 0.0f, 100.0f) / 65.0f;
            if (model == 1) { inputGain *= 1.28f; midGain *= 1.08f; }   // Velvet Edge
            else if (model == 2) { inputGain *= 1.75f; bassGain *= 0.9f; trebleGain *= 0.94f; } // Copper Stack
            else if (model == 3) { inputGain *= 2.35f; midGain *= 1.22f; presenceGain *= 1.2f; outputGain *= 0.82f; } // Iron Lead

            for (int i = 0; i < count; ++i)
            {
                const float input = samples[i];
                const float driven = model == 0
                    ? std::tanh (input * inputGain)
                    : model == 1
                        ? std::tanh (input * inputGain * 1.06f)
                        : model == 2
                            ? std::tanh (input * inputGain * 1.22f)
                            : std::tanh (input * inputGain * 1.38f);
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
    /* Cab: true stereo convolution of one mono impulse, so the delay and reverb
     * that follow can place a stereo image.
     *
     * The impulse is built here, in code, from a fixed seed. It is a short,
     * dark, decaying response, the shape a speaker and a close microphone give.
     * A later phase loads the shipped .wav impulse instead; the sound and the
     * level stay the same because the file is rendered from this formula. */
    class Cab
    {
    public:
        void prepare (double sampleRate, int maxBlockSize)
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

            convolution.loadImpulseResponse (std::move (impulse), sampleRate,
                                             juce::dsp::Convolution::Stereo::no,
                                             juce::dsp::Convolution::Trim::no,
                                             juce::dsp::Convolution::Normalise::yes);

            juce::dsp::ProcessSpec spec { sampleRate, (juce::uint32) maxBlockSize, 2 };
            convolution.prepare (spec);
            rate = sampleRate;
            lowCutState.fill (0.0f);
            highCutState.fill (0.0f);
        }

        void reset()
        {
            convolution.reset();
            lowCutState.fill (0.0f);
            highCutState.fill (0.0f);
        }

        void process (float* left, float* right, int numSamples,
                      float modelValue, float lowCutValue, float highCutValue)
        {
            float* channels[2] = { left, right };
            juce::dsp::AudioBlock<float> block (channels, 2, (size_t) numSamples);
            juce::dsp::ProcessContextReplacing<float> context (block);
            convolution.process (context);

            const int model = (int) std::lround (std::clamp (modelValue, 0.0f, 2.0f));
            float lowHz = 25.0f + std::clamp (lowCutValue, 0.0f, 100.0f) * 1.55f;
            float highHz = 3500.0f + std::clamp (highCutValue, 0.0f, 100.0f) * 75.0f;
            if (model == 0) { lowHz = std::max (lowHz, 75.0f); highHz = std::max (highHz, 8500.0f); }
            else if (model == 1) { lowHz = std::max (25.0f, lowHz * 0.78f); highHz = std::max (highHz, 7600.0f); }
            else { lowHz = std::max (lowHz, 85.0f); highHz = std::min (highHz, 6500.0f); }

            const float lowAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * lowHz / rate));
            const float highAlpha = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi * highHz / rate));
            for (int channel = 0; channel < 2; ++channel)
            {
                float* samples = channels[channel];
                float& lowState = lowCutState[(size_t) channel];
                float& highState = highCutState[(size_t) channel];
                for (int i = 0; i < numSamples; ++i)
                {
                    lowState += lowAlpha * (samples[i] - lowState);
                    const float highPassed = samples[i] - lowState;
                    highState += highAlpha * (highPassed - highState);
                    samples[i] = highState;
                }
            }
        }

    private:
        juce::dsp::Convolution convolution;
        double rate = 48000.0;
        std::array<float, 2> lowCutState {};
        std::array<float, 2> highCutState {};
    };

    //==============================================================================
    /* EQ: a graphic EQ on nine bands, plus a high pass and a low pass. Flat by
     * default; the filters keep the amp's bottom end and top end in the range a
     * guitar speaker has. */
    class Eq
    {
    public:
        static constexpr int bandCount = 9;

        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate;
            for (int band = 0; band < bandCount; ++band)
                alpha[(size_t) band] = (float) (1.0 - std::exp (-2.0 * juce::MathConstants<double>::pi
                                                               * frequencies[(size_t) band] / sampleRate));
            reset();
        }

        void reset()
        {
            for (auto& channel : states)
                channel.fill (0.0f);
            for (auto& channel : dynamicEnvelopes)
                channel.fill (0.0f);
            for (auto& channel : parametricStates)
                for (auto& band : channel)
                    band.fill (0.0f);
        }

        void process (float* left, float* right, int numSamples,
                      const std::array<float, bandCount>& values,
                      float modeValue, float qValue, float dynamicThresholdValue,
                      float dynamicRangeValue, float lowFrequencyValue,
                      float midFrequencyValue, float highFrequencyValue)
        {
            float* channels[2] = { left, right };
            std::array<float, bandCount> gains {};
            const int mode = (int) std::lround (std::clamp (modeValue, 0.0f, 4.0f));
            const float q = 0.55f + std::clamp (qValue, 0.0f, 100.0f) * 0.0445f;
            const float dynamicThresholdDb = -48.0f + std::clamp (dynamicThresholdValue, 0.0f, 100.0f) * 0.42f;
            const float dynamicRangeDb = std::clamp (dynamicRangeValue, 0.0f, 100.0f) * 0.12f;
            const float dynamicAttack = onePoleCoefficient (sampleRate, 0.008);
            for (int band = 0; band < bandCount; ++band)
            {
                const float db = (std::clamp (values[(size_t) band], 0.0f, 100.0f) - 50.0f) * 0.24f;
                gains[(size_t) band] = decibelsToGain (db);
            }

            /* Three real peaking filters: 250 Hz, 1 kHz and 4 kHz. Gain is
             * independently controlled at IDs 18, 22 and 26; Q is shared. The
             * coefficients are calculated in-place with no allocation. */
            if (mode == 1)
            {
                const float centres[3] = {
                    60.0f * std::pow (10.0f, std::clamp (lowFrequencyValue, 0.0f, 100.0f) * 0.01f),
                    250.0f * std::pow (10.0f, std::clamp (midFrequencyValue, 0.0f, 100.0f) * 0.01f),
                    1000.0f * std::pow (10.0f, std::clamp (highFrequencyValue, 0.0f, 100.0f) * 0.01f)
                };
                constexpr int gainBands[3] = { 0, 4, 8 };
                for (int channel = 0; channel < 2; ++channel)
                {
                    float* samples = channels[channel];
                    auto& filterState = parametricStates[(size_t) channel];
                    for (int band = 0; band < 3; ++band)
                    {
                        const float gainDb = (std::clamp (
                            values[(size_t) gainBands[band]], 0.0f, 100.0f) - 50.0f) * 0.24f;
                        const float omega = 2.0f * juce::MathConstants<float>::pi
                            * centres[band] / (float) sampleRate;
                        const float cosine = std::cos (omega);
                        const float alpha = std::sin (omega) / (2.0f * q);
                        const float amplitude = std::pow (10.0f, gainDb / 40.0f);
                        const float a0 = 1.0f + alpha / amplitude;
                        const float b0 = (1.0f + alpha * amplitude) / a0;
                        const float b1 = (-2.0f * cosine) / a0;
                        const float b2 = (1.0f - alpha * amplitude) / a0;
                        const float a1 = (-2.0f * cosine) / a0;
                        const float a2 = (1.0f - alpha / amplitude) / a0;
                        float& z1 = filterState[(size_t) band][0];
                        float& z2 = filterState[(size_t) band][1];

                        for (int i = 0; i < numSamples; ++i)
                        {
                            const float input = samples[i];
                            const float output = b0 * input + z1;
                            z1 = b1 * input - a1 * output + z2;
                            z2 = b2 * input - a2 * output;
                            samples[i] = output;
                        }
                    }
                }
                return;
            }

            for (int channel = 0; channel < 2; ++channel)
            {
                auto& channelStates = states[(size_t) channel];
                auto& envelopes = dynamicEnvelopes[(size_t) channel];
                float* samples = channels[channel];

                for (int i = 0; i < numSamples; ++i)
                {
                    const float input = samples[i];
                    float previous = 0.0f;
                    float output = 0.0f;

                    for (int band = 0; band < bandCount; ++band)
                    {
                        float& state = channelStates[(size_t) band];
                        state += alpha[(size_t) band] * (input - state);
                        float component = state - previous;
                        previous = state;

                        float bandGain = gains[(size_t) band];
                        if (mode == 1) // Parametric contour: Q narrows the per-band correction.
                            bandGain = 1.0f + (bandGain - 1.0f) * q;
                        else if (mode == 2) // Dynamic contour: reduce only bands that cross the detector threshold.
                        {
                            float& envelope = envelopes[(size_t) band];
                            envelope += dynamicAttack * (std::abs (component) - envelope);
                            const float levelDb = 20.0f * std::log10 (std::max (envelope, 1.0e-7f));
                            const float reductionDb = std::clamp (levelDb - dynamicThresholdDb,
                                                                 0.0f, dynamicRangeDb);
                            bandGain *= decibelsToGain (-reductionDb);
                        }
                        else if (mode == 3) // Classic three-control tone stack.
                        {
                            if (band < 3) bandGain = gains[0];
                            else if (band < 6) bandGain = gains[4];
                            else bandGain = gains[8];
                        }
                        else if (mode == 4) // Broad vintage shelves with softened upper bands.
                        {
                            const float neighbour = band == 0 ? gains[1]
                                : band == bandCount - 1 ? gains[band - 1]
                                : 0.5f * (gains[(size_t) band - 1] + gains[(size_t) band + 1]);
                            bandGain = 0.72f * bandGain + 0.28f * neighbour;
                        }

                        output += component * bandGain;
                    }

                    const float finalBand = input - previous;
                    output += finalBand * gains[bandCount - 1];
                    samples[i] = output;
                }
            }
        }

    private:
        static constexpr std::array<float, bandCount> frequencies {
            63.0f, 125.0f, 250.0f, 500.0f, 1000.0f, 2000.0f, 4000.0f, 8000.0f, 12000.0f
        };
        double sampleRate = 48000.0;
        std::array<float, bandCount> alpha {};
        std::array<std::array<float, bandCount>, 2> states {};
        std::array<std::array<float, bandCount>, 2> dynamicEnvelopes {};
        std::array<std::array<std::array<float, 2>, 3>, 2> parametricStates {};
    };

    //==============================================================================
    /* Studio VCA-style bus compressor.
     *
     * Feed-forward RMS detection uses the louder of the left/right channel
     * powers as a linked sidechain. One gain computer and one smoothed gain
     * cell control both channels, so stereo balance is not pulled toward the
     * louder side. The clean static curve deliberately avoids the Vintage
     * model's saturation stage.
     *
     * The maximum gain reduction in the current audio block is published for
     * the UI meter. No allocations, locks, or platform calls occur here.
     */
    //==============================================================================
    /* Digital compressor with selectable peak/RMS detection and hard/soft knee.
     *
     * Peak mode tracks pick transients with a rectified envelope. RMS mode uses
     * a power detector and square-root conversion for average programme level.
     * Both detectors are maintained continuously so switching modes does not
     * require allocation or a discontinuous detector reset.
     *
     * Hard knee applies the ratio immediately at threshold; soft knee blends
     * into compression over a six-dB region. This is a clean digital model with
     * explicit timing, makeup and parallel controls, not a hardware emulation.
     */
    class DigitalCompressor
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
            rmsPower = 0.0f;
            appliedGainDb = 0.0f;
        }

        void process (float* data, int numSamples,
                      float thresholdValue, float ratioValue,
                      float attackValue, float releaseValue,
                      float makeupValue, float mixValue,
                      float detectorModeValue, float kneeModeValue)
        {
            const float thresholdDb = -48.0f
                + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.42f;
            const float ratio = 1.0f
                + std::clamp (ratioValue, 0.0f, 100.0f) * 0.19f;
            const float attackMs = 0.1f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.499f;
            const float releaseMs = 10.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 9.9f;
            const float makeupGain = decibelsToGain (
                std::clamp (makeupValue, 0.0f, 100.0f) * 0.18f);
            const float mix = std::clamp (mixValue, 0.0f, 100.0f) * 0.01f;
            const bool useRmsDetector = detectorModeValue >= 50.0f;
            const bool useSoftKnee = kneeModeValue >= 50.0f;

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

                const float detectorLevel = useRmsDetector
                    ? std::sqrt (std::max (rmsPower, 1.0e-12f))
                    : peakEnvelope;
                const float detectorDb = 20.0f
                    * std::log10 (std::max (detectorLevel, 1.0e-7f));
                const float overThresholdDb = detectorDb - thresholdDb;
                float gainReductionDb = 0.0f;

                if (! useSoftKnee)
                {
                    if (overThresholdDb > 0.0f)
                        gainReductionDb = overThresholdDb * compressionSlope;
                }
                else if (overThresholdDb >= halfKneeDb)
                {
                    gainReductionDb = overThresholdDb * compressionSlope;
                }
                else if (overThresholdDb > -halfKneeDb)
                {
                    const float kneePosition = overThresholdDb + halfKneeDb;
                    gainReductionDb = (kneePosition * kneePosition
                        / (2.0f * kneeWidthDb)) * compressionSlope;
                }

                const float targetGainDb = -gainReductionDb;
                const float gainCoefficient = targetGainDb < appliedGainDb
                    ? gainAttack
                    : gainRelease;
                appliedGainDb += gainCoefficient * (targetGainDb - appliedGainDb);

                const float compressed = input
                    * decibelsToGain (appliedGainDb) * makeupGain;
                data[i] = input + (compressed - input) * mix;
            }
        }

    private:
        double sampleRate = 48000.0;
        float peakEnvelope = 0.0f;
        float rmsPower = 0.0f;
        float appliedGainDb = 0.0f;
    };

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
        }

        void process (float* left, float* right, int numSamples,
                      float thresholdValue, float ratioValue,
                      float attackValue, float releaseValue,
                      float makeupValue, float mixValue)
        {
            const float thresholdDb = -42.0f
                + std::clamp (thresholdValue, 0.0f, 100.0f) * 0.36f;
            const float ratio = 1.0f
                + std::clamp (ratioValue, 0.0f, 100.0f) * 0.09f;
            const float attackMs = 0.1f
                + std::clamp (attackValue, 0.0f, 100.0f) * 0.799f;
            const float releaseMs = 10.0f
                + std::clamp (releaseValue, 0.0f, 100.0f) * 3.9f;
            const float makeupDb = std::clamp (makeupValue, 0.0f, 100.0f) * 0.12f;
            const float mix = std::clamp (mixValue, 0.0f, 100.0f) * 0.01f;

            const float detectorAttack = onePoleCoefficient (sampleRate, attackMs * 0.001);
            const float detectorRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            const float gainAttack = onePoleCoefficient (sampleRate, attackMs * 0.0007);
            const float gainRelease = onePoleCoefficient (sampleRate, releaseMs * 0.001);
            constexpr float kneeWidthDb = 4.0f;
            constexpr float halfKneeDb = kneeWidthDb * 0.5f;
            const float compressionSlope = 1.0f - 1.0f / ratio;
            const float makeupGain = decibelsToGain (makeupDb);
            float maximumReductionDb = 0.0f;

            for (int i = 0; i < numSamples; ++i)
            {
                const float dryLeft = left[i];
                const float dryRight = right[i];

                // One linked detector: the louder side drives the common VCA.
                const float sidechainPeak = std::max (std::abs (dryLeft), std::abs (dryRight));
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
                left[i] = dryLeft + (wetLeft - dryLeft) * mix;
                right[i] = dryRight + (wetRight - dryRight) * mix;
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
    };

    //==============================================================================
    /* Delay: a stereo delay with a small offset between the sides and a low pass
     * in the feedback path, so repeats get darker as they fade. */
    class Delay
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate;
            line.setMaximumDelayInSamples ((int) (sampleRate * 2.0));
            juce::dsp::ProcessSpec spec { sampleRate, (juce::uint32) 1, 2 };
            line.prepare (spec);
            reset();
        }

        void reset()
        {
            line.reset();
            dampLeft = 0.0f;
            dampRight = 0.0f;
        }

        void process (float* left, float* right, int numSamples,
                      float timeValue, float feedbackValue, float mixValue,
                      float modelValue)
        {
            const int model = (int) std::lround (std::clamp (modelValue, 0.0f, 4.0f));
            float timeSeconds = 0.04f + std::clamp (timeValue, 0.0f, 100.0f) * 0.0096f;
            float feedback = std::clamp (feedbackValue, 0.0f, 100.0f) * 0.0085f;
            const float mix = std::clamp (mixValue, 0.0f, 100.0f) * 0.006f;
            if (model == 1) feedback *= 0.92f;                     // Analog: shorter, darker repeats.
            else if (model == 2) feedback *= 0.96f;                // Tape: saturated and softened.
            else if (model == 3) feedback = std::min (0.78f, feedback * 1.12f);
            else if (model == 4) { timeSeconds = 0.085f + std::clamp (timeValue, 0.0f, 100.0f) * 0.00055f; feedback = std::min (feedback, 0.16f); }

            const float delayLeft = (float) (sampleRate * timeSeconds);
            const float delayRight = delayLeft * (model == 3 ? 1.47f : model == 4 ? 1.08f : 1.18f);
            const float dampCoefficient = model == 0 ? 0.35f : model == 1 ? 0.20f : model == 2 ? 0.12f : 0.30f;

            for (int i = 0; i < numSamples; ++i)
            {
                const float dryLeft = left[i];
                const float dryRight = right[i];
                float wetLeft = line.popSample (0, delayLeft);
                float wetRight = line.popSample (1, delayRight);
                dampLeft += dampCoefficient * (wetLeft - dampLeft);
                dampRight += dampCoefficient * (wetRight - dampRight);
                wetLeft = dampLeft;
                wetRight = dampRight;
                if (model == 2) { wetLeft = std::tanh (wetLeft * 1.45f) / 1.45f; wetRight = std::tanh (wetRight * 1.45f) / 1.45f; }

                line.pushSample (0, dryLeft + wetLeft * feedback);
                line.pushSample (1, dryRight + wetRight * feedback);
                left[i] = dryLeft * (1.0f - mix) + wetLeft * mix;
                right[i] = dryRight * (1.0f - mix) + wetRight * mix;
            }
        }

    private:
        juce::dsp::DelayLine<float, juce::dsp::DelayLineInterpolationTypes::Linear> line { 2 };
        double sampleRate = 48000.0;
        float dampLeft = 0.0f;
        float dampRight = 0.0f;
    };

    //==============================================================================
    /* Modulation family: chorus, flanger, phaser, tremolo and vibrato share one
     * preallocated stereo processor. Delay buffers are allocated only in prepare(). */
    class Modulation
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            const size_t capacity = (size_t) std::ceil (sampleRate * 0.06) + 8;
            for (auto& buffer : delayBuffers) buffer.assign (capacity, 0.0f);
            reset();
        }

        void reset()
        {
            for (auto& buffer : delayBuffers) std::fill (buffer.begin(), buffer.end(), 0.0f);
            writeIndex = 0;
            phase = 0.0;
            allpassState = {};
        }

        void process (float* left, float* right, int numSamples,
                      float modelValue, float rateValue, float depthValue, float mixValue)
        {
            const int model = (int) std::lround (std::clamp (modelValue, 0.0f, 4.0f));
            const float rate = 0.08f + std::clamp (rateValue, 0.0f, 100.0f) * 0.0792f;
            const float depth = std::clamp (depthValue, 0.0f, 100.0f) * 0.01f;
            const float mix = std::clamp (mixValue, 0.0f, 100.0f) * 0.01f;
            const size_t capacity = delayBuffers[0].size();
            if (capacity < 4) return;

            for (int i = 0; i < numSamples; ++i)
            {
                const float dryL = left[i], dryR = right[i];
                const float lfoL = (float) std::sin (2.0 * juce::MathConstants<double>::pi * phase);
                const float phaseR = phase + 0.25;
                const float lfoR = (float) std::sin (2.0 * juce::MathConstants<double>::pi
                                                    * (phaseR >= 1.0 ? phaseR - 1.0 : phaseR));
                float wetL = dryL, wetR = dryR;

                /* Keep the delay history warm in every mode so switching
                 * between chorus/flanger/vibrato and phaser/tremolo is clean. */
                delayBuffers[0][writeIndex] = dryL;
                delayBuffers[1][writeIndex] = dryR;

                if (model == 2) // Four cascaded all-pass stages produce the phaser sweep.
                {
                    const float coefficientL = 0.20f + 0.72f * (0.5f + 0.5f * lfoL) * depth;
                    const float coefficientR = 0.20f + 0.72f * (0.5f + 0.5f * lfoR) * depth;
                    wetL = allpass (dryL, 0, coefficientL);
                    wetR = allpass (dryR, 1, coefficientR);
                }
                else if (model == 3) // Tremolo is amplitude modulation, not a delay effect.
                {
                    const float gainL = 1.0f - depth * 0.72f * (0.5f + 0.5f * lfoL);
                    const float gainR = 1.0f - depth * 0.72f * (0.5f + 0.5f * lfoR);
                    wetL = dryL * gainL;
                    wetR = dryR * gainR;
                }
                else
                {
                    const float baseMs = model == 1 ? 2.2f : model == 4 ? 5.0f : 12.0f;
                    const float swingMs = model == 1 ? 2.8f : model == 4 ? 4.0f : 10.0f;
                    const float delayL = (baseMs + swingMs * depth * (0.5f + 0.5f * lfoL)) * (float) sampleRate * 0.001f;
                    const float delayR = (baseMs + swingMs * depth * (0.5f + 0.5f * lfoR)) * (float) sampleRate * 0.001f;
                    wetL = readDelay (delayBuffers[0], delayL);
                    wetR = readDelay (delayBuffers[1], delayR);
                }

                if (model == 3)
                {
                    left[i] = dryL * (1.0f - mix) + wetL * mix;
                    right[i] = dryR * (1.0f - mix) + wetR * mix;
                }
                else if (model == 4) // Vibrato is pitch modulation: mix controls dry/wet.
                {
                    left[i] = dryL * (1.0f - mix) + wetL * mix;
                    right[i] = dryR * (1.0f - mix) + wetR * mix;
                }
                else
                {
                    left[i] = dryL * (1.0f - mix) + wetL * mix;
                    right[i] = dryR * (1.0f - mix) + wetR * mix;
                }

                writeIndex = (writeIndex + 1) % capacity;
                phase += (double) rate / sampleRate;
                if (phase >= 1.0) phase -= 1.0;
            }
        }

    private:
        float readDelay (const std::vector<float>& buffer, float delaySamples) const
        {
            const double position = (double) writeIndex - (double) delaySamples;
            double wrapped = position;
            while (wrapped < 0.0) wrapped += (double) buffer.size();
            while (wrapped >= (double) buffer.size()) wrapped -= (double) buffer.size();
            const size_t first = (size_t) wrapped;
            const size_t second = (first + 1) % buffer.size();
            const float fraction = (float) (wrapped - (double) first);
            return buffer[first] + (buffer[second] - buffer[first]) * fraction;
        }

        float allpass (float input, int channel, float coefficient)
        {
            float output = input;
            for (int stage = 0; stage < 4; ++stage)
            {
                float& state = allpassState[(size_t) channel][(size_t) stage];
                const float next = -coefficient * output + state;
                state = output + coefficient * next;
                output = next;
            }
            return output;
        }

        double sampleRate = 48000.0;
        std::array<std::vector<float>, 2> delayBuffers;
        std::array<std::array<float, 4>, 2> allpassState {};
        size_t writeIndex = 0;
        double phase = 0.0;
    };

    //==============================================================================
    /* Granular dual-head shifter. Two Hann-crossfaded read heads move through a
     * preallocated ring buffer at a semitone ratio; no allocation occurs in process(). */
    class PitchShifter
    {
    public:
        void prepare (double newSampleRate, int)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            buffer.assign ((size_t) (sampleRate * 0.25) + 8, 0.0f);
            reset();
        }

        void reset()
        {
            std::fill (buffer.begin(), buffer.end(), 0.0f);
            writeIndex = 0;
            phase = 0.0;
        }

        void process (float* data, int numSamples, float semitoneValue,
                      float mixValue, float modelValue)
        {
            const int model = (int) std::lround (std::clamp (modelValue, 0.0f, 2.0f));
            float semitones = -12.0f + std::clamp (semitoneValue, 0.0f, 100.0f) * 0.24f;
            if (model == 0 && std::abs (semitones) < 2.0f) semitones = 12.0f;
            const double ratio = std::pow (2.0, (double) semitones / 12.0);
            const double grainSeconds = 0.12;
            const double span = grainSeconds * std::abs (1.0 - ratio);
            const double baseDelay = 0.025;
            const float mix = std::clamp (mixValue, 0.0f, 100.0f) * 0.01f;
            const double phaseStep = 1.0 / (grainSeconds * sampleRate);
            if (buffer.size() < 8) return;

            for (int i = 0; i < numSamples; ++i)
            {
                const float input = data[i];
                buffer[writeIndex] = input;
                double p1 = phase;
                double p2 = phase + 0.5;
                if (p2 >= 1.0) p2 -= 1.0;
                const double delay1 = baseDelay + (ratio >= 1.0 ? span * (1.0 - p1) : span * p1);
                const double delay2 = baseDelay + (ratio >= 1.0 ? span * (1.0 - p2) : span * p2);
                const float w1 = (float) (0.5 - 0.5 * std::cos (2.0 * juce::MathConstants<double>::pi * p1));
                const float w2 = 1.0f - w1;
                const float shifted = read (delay1) * w1 + read (delay2) * w2;
                data[i] = input * (1.0f - mix) + shifted * mix;

                writeIndex = (writeIndex + 1) % buffer.size();
                phase += phaseStep;
                if (phase >= 1.0) phase -= 1.0;
            }
        }

    private:
        float read (double delaySeconds) const
        {
            double position = (double) writeIndex - delaySeconds * sampleRate;
            while (position < 0.0) position += (double) buffer.size();
            while (position >= (double) buffer.size()) position -= (double) buffer.size();
            const size_t first = (size_t) position;
            const size_t second = (first + 1) % buffer.size();
            const float fraction = (float) (position - (double) first);
            return buffer[first] + (buffer[second] - buffer[first]) * fraction;
        }

        double sampleRate = 48000.0;
        std::vector<float> buffer;
        size_t writeIndex = 0;
        double phase = 0.0;
    };

    //==============================================================================
    /* Output routing: stereo width, balance/mono blend, and a post-FX parallel
     * blend against the prepared pre-delay/reverb tap. */
    class OutputRouting
    {
    public:
        void prepare (double, int) {}
        void reset() {}

        void process (float* left, float* right, const float* dryLeft,
                      const float* dryRight, int numSamples, float modelValue,
                      float balanceValue, float widthValue, float parallelValue)
        {
            const int model = (int) std::lround (std::clamp (modelValue, 0.0f, 2.0f));
            const float width = std::clamp (widthValue, 0.0f, 100.0f) * 0.02f;
            if (model == 0) // Stereo Split: mid/side width.
            {
                for (int i = 0; i < numSamples; ++i)
                {
                    const float mid = 0.5f * (left[i] + right[i]);
                    const float side = 0.5f * (left[i] - right[i]) * width;
                    left[i] = mid + side;
                    right[i] = mid - side;
                }
            }
            else if (model == 1) // Bus Mixer: balance plus mono/stereo width.
            {
                const float balance = (std::clamp (balanceValue, 0.0f, 100.0f) - 50.0f) * 0.02f;
                const float angle = (balance + 1.0f) * juce::MathConstants<float>::pi * 0.25f;
                const float gainL = std::sqrt (2.0f) * std::cos (angle);
                const float gainR = std::sqrt (2.0f) * std::sin (angle);
                for (int i = 0; i < numSamples; ++i)
                {
                    const float mid = 0.5f * (left[i] + right[i]);
                    const float side = 0.5f * (left[i] - right[i]) * width;
                    left[i] = (mid + side) * gainL;
                    right[i] = (mid - side) * gainR;
                }
            }
            else // Parallel Blend: blend the pre-time-FX tap with the wet return.
            {
                const float wet = std::clamp (parallelValue, 0.0f, 100.0f) * 0.01f;
                for (int i = 0; i < numSamples; ++i)
                {
                    left[i] = dryLeft[i] * (1.0f - wet) + left[i] * wet;
                    right[i] = dryRight[i] * (1.0f - wet) + right[i] * wet;
                }
            }
        }
    };

    //==============================================================================
    /* Fixed safety limiter: instant peak containment and a smoothed release. */
    class OutputLimiter
    {
    public:
        void prepare (double newSampleRate) { release = onePoleCoefficient (newSampleRate, 0.08); reset(); }
        void reset() { gain = 1.0f; }
        void process (float* left, float* right, int numSamples)
        {
            constexpr float ceiling = 0.8912509f; // -1 dBFS
            for (int i = 0; i < numSamples; ++i)
            {
                const float peak = std::max (std::abs (left[i]), std::abs (right[i]));
                const float target = peak > ceiling ? ceiling / peak : 1.0f;
                if (target < gain) gain = target;
                else gain += release * (1.0f - gain);
                if (peak * gain > ceiling) gain = ceiling / peak;
                left[i] *= gain;
                right[i] *= gain;
            }
        }
    private:
        float release = 0.001f;
        float gain = 1.0f;
    };

}

//==============================================================================
struct tc::ToneChain::Impl
{
    void prepare (double newSampleRate, int blockSize)
    {
        sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
        maxBlock = std::clamp (blockSize, 1, maxBlockSize);

        tone.prepare (sampleRate);
        input.prepare (sampleRate, maxBlock);
        gate.prepare (sampleRate, maxBlock);
        utilityGate.prepare (sampleRate, maxBlock);
        adaptiveGate.prepare (sampleRate, maxBlock);
        sidechainGate.prepare (sampleRate, maxBlock);
        compressor.prepare (sampleRate, maxBlock);
        vintageCompressor.prepare (sampleRate, maxBlock);
        vcaCompressor.prepare (sampleRate, maxBlock);
        tubeCompressor.prepare (sampleRate, maxBlock);
        digitalCompressor.prepare (sampleRate, maxBlock);
        drive.prepare (sampleRate, maxBlock);
        amp.prepare (sampleRate, maxBlock);
        namModel.prepare (sampleRate, maxBlock);
        cab.prepare (sampleRate, maxBlock);
        studioCompressor.prepare (sampleRate, maxBlock);
        eq.prepare (sampleRate, maxBlock);
        delay.prepare (sampleRate, maxBlock);
        modulation.prepare (sampleRate, maxBlock);
        pitchShifter.prepare (sampleRate, maxBlock);
        routing.prepare (sampleRate, maxBlock);
        limiter.prepare (sampleRate);
        routingDryLeft.assign ((size_t) maxBlock, 0.0f);
        routingDryRight.assign ((size_t) maxBlock, 0.0f);
        namFallback.assign ((size_t) maxBlock, 0.0f);
        namInput.assign ((size_t) maxBlock, 0.0f);
        namOutput.assign ((size_t) maxBlock, 0.0f);

        reverb.setSampleRate (sampleRate);

        juce::Reverb::Parameters parameters;
        parameters.roomSize = 0.45f;
        parameters.damping = 0.5f;
        parameters.wetLevel = 0.04f;
        parameters.dryLevel = 0.5f;
        parameters.width = 1.0f;
        parameters.freezeMode = 0.0f;
        reverbParameters = parameters;
        reverb.setParameters (reverbParameters);

        for (int i = 0; i < ToneChain::parameterCount; ++i)
        {
            parameterValues[(size_t) i].store (defaults[(size_t) i], std::memory_order_relaxed);
            currentValues[(size_t) i] = defaults[(size_t) i];
        }
        // Optional compressors start bypassed so existing tones remain unchanged.
        bypassed[(size_t) ToneChain::Block::vintageCompressor].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::studioCompressor].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::vcaCompressor].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::tubeCompressor].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::digitalCompressor].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::utilityGate].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::adaptiveGate].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::sidechainGate].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::modulation].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::pitch].store (true, std::memory_order_relaxed);
        bypassed[(size_t) ToneChain::Block::routing].store (true, std::memory_order_relaxed);
        studioGainReductionDb.store (0.0f, std::memory_order_relaxed);
        gateGainReductionDb.store (0.0f, std::memory_order_relaxed);

        mono.assign ((size_t) maxBlock, 0.0f);
        reset();
    }

    void reset()
    {
        tone.reset();
        input.reset();
        gate.reset();
        utilityGate.reset();
        adaptiveGate.reset();
        sidechainGate.reset();
        compressor.reset();
        vintageCompressor.reset();
        vcaCompressor.reset();
        tubeCompressor.reset();
        digitalCompressor.reset();
        studioCompressor.reset();
        studioGainReductionDb.store (0.0f, std::memory_order_relaxed);
        gateGainReductionDb.store (0.0f, std::memory_order_relaxed);
        drive.reset();
        amp.reset();
        cab.reset();
        eq.reset();
        delay.reset();
        modulation.reset();
        pitchShifter.reset();
        routing.reset();
        limiter.reset();
        std::fill (routingDryLeft.begin(), routingDryLeft.end(), 0.0f);
        std::fill (routingDryRight.begin(), routingDryRight.end(), 0.0f);
        reverb.reset();
        shimmerEnvelope.fill (0.0f);
        peak.store (0.0f, std::memory_order_relaxed);
        namModelMix = 0.0f;
    }

    void process (const float* source, float* left, float* right, int numSamples)
    {
        if (numSamples > maxBlock)
            numSamples = maxBlock;

        const auto skipped = [this] (ToneChain::Block block)
        {
            return bypassed[(size_t) block].load (std::memory_order_relaxed);
        };

        // If amp is bypassed or the model blend is already at the clean amp,
        // a queued model replacement can be committed immediately.
        if (skipped (ToneChain::Block::amp) || namModelMix <= 0.0005f)
            namModel.applyPendingCommand();

        std::array<float, ToneChain::parameterCount> values {};
        for (int i = 0; i < ToneChain::parameterCount; ++i)
        {
            const float target = parameterValues[(size_t) i].load (std::memory_order_relaxed);
            float& current = currentValues[(size_t) i];
            current += 0.18f * (target - current);
            values[(size_t) i] = current;
        }

        /* The guitar fills the chain when the device has an input. Without one
         * the test tone stands in, so the app still makes sound. */
        if (source != nullptr)
            juce::FloatVectorOperations::copy (mono.data(), source, numSamples);
        else
            tone.render (mono.data(), numSamples);

        if (! skipped (ToneChain::Block::inputGain))
        {
            input.setGainDecibels ((values[0] - 50.0f) * 0.48f);
            input.process (mono.data(), numSamples);
        }

        float gateReductionDb = 0.0f;
        if (! skipped (ToneChain::Block::gate))
        {
            gate.process (mono.data(), numSamples, -60.0f + values[1] * 0.5f);
            gateReductionDb += gate.gainReductionDb();
        }

        if (! skipped (ToneChain::Block::utilityGate))
        {
            utilityGate.process (mono.data(), numSamples,
                                 values[66], values[67], values[68],
                                 values[69], values[70], values[71]);
            gateReductionDb += utilityGate.gainReductionDb();
        }

        if (! skipped (ToneChain::Block::adaptiveGate))
        {
            adaptiveGate.process (mono.data(), numSamples,
                                  values[72], values[73], values[74],
                                  values[75], values[76], values[77]);
            gateReductionDb += adaptiveGate.gainReductionDb();
        }

        if (! skipped (ToneChain::Block::sidechainGate))
        {
            sidechainGate.process (mono.data(), numSamples,
                                   values[78], values[79], values[80],
                                   values[81], values[82], values[83]);
            gateReductionDb += sidechainGate.gainReductionDb();
        }

        gateGainReductionDb.store (std::clamp (gateReductionDb, 0.0f, 80.0f),
                                   std::memory_order_relaxed);

        if (! skipped (ToneChain::Block::compressor))
            compressor.process (mono.data(), numSamples, values[2], values[3],
                                values[4], values[5], values[6], values[7]);

        if (! skipped (ToneChain::Block::vintageCompressor))
            vintageCompressor.process (mono.data(), numSamples, values[34], values[35],
                                       values[36], values[37], values[38], values[39]);

        if (! skipped (ToneChain::Block::vcaCompressor))
            vcaCompressor.process (mono.data(), numSamples, values[46], values[47],
                                   values[48], values[49], values[50], values[51]);

        if (! skipped (ToneChain::Block::tubeCompressor))
            tubeCompressor.process (mono.data(), numSamples, values[52], values[53],
                                    values[54], values[55], values[56], values[57]);

        if (! skipped (ToneChain::Block::digitalCompressor))
            digitalCompressor.process (mono.data(), numSamples,
                                       values[58], values[59], values[60], values[61],
                                       values[62], values[63], values[64], values[65]);

        if (! skipped (ToneChain::Block::drive))
            drive.process (mono.data(), numSamples, values[8], values[9], values[10], values[84]);

        if (! skipped (ToneChain::Block::amp))
        {
            const int ampMode = (int) std::lround (std::clamp (values[85], 0.0f, 4.0f));
            if (ampMode == 4 || namModelMix > 0.0005f)
            {
                // Render the built-in clean amp in parallel. It is always the
                // fallback and gives model changes a short equal-power-style
                // blend instead of an abrupt block-boundary discontinuity.
                juce::FloatVectorOperations::copy (namFallback.data(), mono.data(), numSamples);
                juce::FloatVectorOperations::copy (namInput.data(), mono.data(), numSamples);
                amp.process (namFallback.data(), numSamples, values[11], values[12],
                             values[13], values[14], values[15], values[16], ampMode == 4 ? 0.0f : values[85]);

                // A ready replacement is applied only after the current model
                // has faded to the built-in amp. Old objects are retired by the
                // worker, not deleted in the audio callback.
                if (namModel.hasPendingCommand() && namModelMix <= 0.0005f)
                    namModel.applyPendingCommand();

                const bool haveModel = namModel.hasActiveModel();
                if (haveModel)
                    namModel.process (namInput.data(), namOutput.data(), numSamples,
                                      (values[110] - 50.0f) * 0.48f,
                                      (values[111] - 50.0f) * 0.48f);
                else
                    juce::FloatVectorOperations::clear (namOutput.data(), numSamples);

                const bool waitingForSwap = namModel.hasPendingCommand();
                const float targetMix = ampMode == 4 && haveModel && !waitingForSwap ? 1.0f : 0.0f;
                const float mixCoefficient = onePoleCoefficient (sampleRate, 0.006);
                for (int i = 0; i < numSamples; ++i)
                {
                    namModelMix += mixCoefficient * (targetMix - namModelMix);
                    const float mix = std::clamp (namModelMix, 0.0f, 1.0f);
                    mono[(size_t) i] = namFallback[(size_t) i] * (1.0f - mix)
                                     + namOutput[(size_t) i] * mix;
                }
            }
            else
            {
                amp.process (mono.data(), numSamples, values[11], values[12], values[13],
                             values[14], values[15], values[16], values[85]);
            }
        }

        if (! skipped (ToneChain::Block::pitch))
            pitchShifter.process (mono.data(), numSamples, values[95], values[96], values[94]);

        juce::FloatVectorOperations::copy (left, mono.data(), numSamples);
        juce::FloatVectorOperations::copy (right, mono.data(), numSamples);

        if (! skipped (ToneChain::Block::cab))
        {
            cab.process (left, right, numSamples, values[86], values[104], values[105]);
            const float cabGain = values[17] / 65.0f;
            juce::FloatVectorOperations::multiply (left, cabGain, numSamples);
            juce::FloatVectorOperations::multiply (right, cabGain, numSamples);
        }

        if (! skipped (ToneChain::Block::studioCompressor))
        {
            studioCompressor.process (left, right, numSamples,
                                      values[40], values[41], values[42],
                                      values[43], values[44], values[45]);
            studioGainReductionDb.store (studioCompressor.gainReductionDb(),
                                         std::memory_order_relaxed);
        }
        else
        {
            studioGainReductionDb.store (0.0f, std::memory_order_relaxed);
        }

        if (! skipped (ToneChain::Block::eq))
        {
            std::array<float, Eq::bandCount> eqValues {};
            for (int i = 0; i < Eq::bandCount; ++i)
                eqValues[(size_t) i] = values[(size_t) (18 + i)];
            eq.process (left, right, numSamples, eqValues,
                        values[87], values[106], values[107], values[108],
                        values[101], values[102], values[103]);
        }

        /* Save the parallel dry tap after cab and EQ but before modulation and
         * ambience. Buffers are sized in prepare(), never here. */
        juce::FloatVectorOperations::copy (routingDryLeft.data(), left, numSamples);
        juce::FloatVectorOperations::copy (routingDryRight.data(), right, numSamples);

        if (! skipped (ToneChain::Block::modulation))
            modulation.process (left, right, numSamples, values[90], values[91],
                                values[92], values[93]);

        if (! skipped (ToneChain::Block::delay))
            delay.process (left, right, numSamples, values[27], values[28],
                           values[29], values[89]);

        if (! skipped (ToneChain::Block::reverb))
        {
            const int reverbMode = (int) std::lround (std::clamp (values[88], 0.0f, 5.0f));
            float room = values[30] * 0.01f;
            float damping = values[31] * 0.01f;
            float width = 1.0f;
            if (reverbMode == 0) { room = std::max (room, 0.68f); damping = std::min (damping, 0.42f); }
            else if (reverbMode == 1) { room = std::max (room, 0.60f); damping = std::min (damping, 0.52f); }
            else if (reverbMode == 2) { room = std::min (room, 0.58f); damping = std::max (damping, 0.62f); width = 0.72f; }
            else if (reverbMode == 3) { room = std::max (room, 0.88f); damping = std::min (damping, 0.22f); }
            else if (reverbMode == 4) { room = std::max (room, 0.96f); damping = std::min (damping, 0.18f); width = 1.0f; }
            else { room = std::max (room, 0.90f); damping = std::min (damping, 0.30f); width = 0.92f; }

            reverbParameters.roomSize = std::clamp (room, 0.1f, 0.98f);
            reverbParameters.damping = std::clamp (damping, 0.05f, 0.95f);
            reverbParameters.wetLevel = values[32] * 0.006f;
            reverbParameters.dryLevel = 0.5f;
            reverbParameters.width = width;
            reverbParameters.freezeMode = 0.0f;
            reverb.setParameters (reverbParameters);

            /* Full-wave harmonic excitation adds a restrained octave-rich tail
             * for the shimmer voicing; the dry path remains substantially intact. */
            if (reverbMode == 3)
            {
                for (int i = 0; i < numSamples; ++i)
                {
                    shimmerEnvelope[0] += 0.025f * (std::abs (left[i]) - shimmerEnvelope[0]);
                    shimmerEnvelope[1] += 0.025f * (std::abs (right[i]) - shimmerEnvelope[1]);
                    left[i] += 0.12f * (std::abs (left[i]) - shimmerEnvelope[0]);
                    right[i] += 0.12f * (std::abs (right[i]) - shimmerEnvelope[1]);
                }
            }
            reverb.processStereo (left, right, numSamples);
        }

        if (! skipped (ToneChain::Block::routing))
            routing.process (left, right, routingDryLeft.data(), routingDryRight.data(),
                             numSamples, values[97], values[98], values[99], values[100]);

        /* Make-up gain. The cab normalises its impulse, which costs most of the
         * level the amp puts in, so the chain brings it back here. Kept below
         * the point where the default tone clips. */
        const float outputGain = decibelsToGain (outputTrimDecibels)
                                 * (values[33] / 100.0f);
        juce::FloatVectorOperations::multiply (left, outputGain, numSamples);
        juce::FloatVectorOperations::multiply (right, outputGain, numSamples);
        limiter.process (left, right, numSamples);

        const float blockPeak = std::max (peakOf (left, numSamples), peakOf (right, numSamples));
        peak.store (std::max (peak.load (std::memory_order_relaxed), blockPeak),
                    std::memory_order_relaxed);
    }

    tc::TestTone tone;
    InputGain input;
    Gate gate;
    UtilityGate utilityGate;
    AdaptiveGate adaptiveGate;
    SidechainGate sidechainGate;
    OpticalCompressor compressor;
    VintageCompressor vintageCompressor;
    VCACompressor vcaCompressor;
    TubeCompressor tubeCompressor;
    DigitalCompressor digitalCompressor;
    StudioCompressor studioCompressor;
    Drive drive;
    CleanAmp amp;
    tc::NamModelHost namModel;
    Cab cab;
    Eq eq;
    Delay delay;
    Modulation modulation;
    PitchShifter pitchShifter;
    OutputRouting routing;
    OutputLimiter limiter;
    std::vector<float> routingDryLeft, routingDryRight;
    std::array<float, 2> shimmerEnvelope {};
    juce::Reverb reverb;

    // Reserve output headroom for the optical compressor's makeup gain.
    static constexpr float outputTrimDecibels = 9.0f;

    /* Indexed by ToneChain::Block. False means the block is in the chain. */
    std::array<std::atomic<bool>, 20> bypassed {};
    std::array<std::atomic<float>, ToneChain::parameterCount> parameterValues {};
    std::atomic<float> studioGainReductionDb { 0.0f };
    std::atomic<float> gateGainReductionDb { 0.0f };
    // Audio-thread-owned smoothed values; keeps slider movement from zippering.
    std::array<float, ToneChain::parameterCount> currentValues {};
    juce::Reverb::Parameters reverbParameters;

    static constexpr std::array<float, ToneChain::parameterCount> defaults {
        50.0f, 70.0f,
        45.0f, 45.0f, 8.0f, 35.0f, 10.0f, 100.0f,
        10.0f, 50.0f, 50.0f,
        20.0f, 50.0f, 50.0f, 50.0f, 50.0f, 65.0f,
        65.0f,
        50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f, 50.0f,
        32.0f, 30.0f, 20.0f,
        45.0f, 50.0f, 12.0f,
        100.0f,
        48.0f, 35.0f, 22.0f, 36.0f, 10.0f, 100.0f,
        48.0f, 35.0f, 30.0f, 34.0f, 8.0f, 100.0f,
        45.0f, 25.0f, 18.0f, 30.0f, 6.0f, 100.0f,
        48.0f, 30.0f, 28.0f, 42.0f, 8.0f, 100.0f,
        48.0f, 35.0f, 18.0f, 24.0f, 8.0f, 100.0f, 0.0f, 100.0f,
        88.0f, 20.0f, 18.0f, 38.0f, 25.0f, 42.0f,
        90.0f, 60.0f, 22.0f, 18.0f, 42.0f, 30.0f,
        60.0f, 35.0f, 18.0f, 18.0f, 42.0f, 25.0f,
        0.0f, 0.0f, 1.0f, 0.0f, 0.0f, 0.0f,
        0.0f, 20.0f, 25.0f, 25.0f, 0.0f, 100.0f,
        100.0f, 0.0f, 50.0f, 50.0f, 65.0f, 62.0f,
        60.0f, 60.0f, 40.0f, 60.0f, 45.0f, 55.0f,
        30.0f, 50.0f,
        50.0f, 50.0f
    };

    std::vector<float> mono;
    std::vector<float> namFallback, namInput, namOutput;
    float namModelMix = 0.0f;
    std::atomic<float> peak { 0.0f };

    double sampleRate = 48000.0;
    int maxBlock = maxBlockSize;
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

        impl->parameterValues[(size_t) parameter].store (value, std::memory_order_relaxed);
    }

    bool ToneChain::loadNamModel (const char* path)
    {
        return impl->namModel.requestLoad (path);
    }

    void ToneChain::unloadNamModel()
    {
        impl->namModel.requestUnload();
    }

    int ToneChain::namModelStatus() const
    {
        return impl->namModel.status();
    }

    void ToneChain::copyNamModelName (char* destination, int capacity) const
    {
        impl->namModel.copyName (destination, capacity);
    }

    void ToneChain::copyNamModelError (char* destination, int capacity) const
    {
        impl->namModel.copyError (destination, capacity);
    }

    float ToneChain::takePeakLevel()
    {
        return impl->peak.exchange (0.0f, std::memory_order_relaxed);
    }

    float ToneChain::takeStudioGainReductionDb()
    {
        return impl->studioGainReductionDb.load (std::memory_order_relaxed);
    }

    float ToneChain::gateGainReductionDb()
    {
        return impl->gateGainReductionDb.load (std::memory_order_relaxed);
    }
}
