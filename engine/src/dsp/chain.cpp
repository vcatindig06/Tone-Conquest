/* Tone Conquest engine — the tone chain.
 *
 * Eight blocks in the order the design fixes. Every block is a small class in
 * this file: the chain is the unit that is prepared, reset and processed, so
 * the blocks have no public surface of their own yet. Parameter changes will
 * arrive through the bridge in a later phase; for now each block holds the
 * values of the default tone.
 *
 * Nothing here allocates or locks in process(); all buffers are sized in
 * prepare() on the thread that opens the device.
 */

#include "dsp/chain.h"
#include "dsp/test_tone.h"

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

        void process (float* data, int numSamples)
        {
            const float openThreshold = decibelsToGain (-25.0f);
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

    private:
        float envelopeCoefficient = 0.001f;
        float attackCoefficient = 0.01f;
        float releaseCoefficient = 0.001f;
        float envelope = 0.0f;
        float appliedGain = 0.0f;
        bool open = false;
    };

    //==============================================================================
    /* Overdrive: gain into a soft clip, then a tone low pass. Runs at 2x the
     * device rate so the harmonics the clip makes do not fold back. */
    class Drive
    {
    public:
        void prepare (double sampleRate, int maxBlockSize)
        {
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (
                1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);

            toneFilter.reset();
            toneFilter.coefficients = juce::dsp::IIR::Coefficients<float>::makeLowPass (
                sampleRate * 2.0, 4200.0);

            reset();
        }

        void reset()
        {
            if (oversampling != nullptr)
                oversampling->reset();

            toneFilter.reset();
        }

        void process (float* data, int numSamples)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto upsampled = oversampling->processSamplesUp (block);

            float* samples = upsampled.getChannelPointer (0);
            const int upsampledCount = (int) upsampled.getNumSamples();

            for (int i = 0; i < upsampledCount; ++i)
                samples[i] = std::tanh (samples[i] * preGain) * outputTrim;

            processFilter (toneFilter, samples, upsampledCount);

            oversampling->processSamplesDown (block);
        }

    private:
        /* Gentle by default: the default tone is clean, and the drive is there
         * for the player who turns it up. */
        static constexpr float preGain = 1.8f;
        static constexpr float outputTrim = 0.82f;

        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        juce::dsp::IIR::Filter<float> toneFilter;
    };

    //==============================================================================
    /* Built-in clean amp: a soft-clipping input stage and a four-band tone
     * stack, at 2x the device rate. This is our own model; it carries no brand
     * name and is also the fallback when a .nam file will not load. */
    class CleanAmp
    {
    public:
        void prepare (double sampleRate, int maxBlockSize)
        {
            oversampling = std::make_unique<juce::dsp::Oversampling<float>> (
                1, 1, juce::dsp::Oversampling<float>::FilterType::filterHalfBandPolyphaseIIR, true);
            oversampling->initProcessing ((size_t) maxBlockSize);

            const double oversampledRate = sampleRate * 2.0;

            bass.coefficients = juce::dsp::IIR::Coefficients<float>::makeLowShelf (
                oversampledRate, 120.0, 0.7, decibelsToGain (0.0f));
            mid.coefficients = juce::dsp::IIR::Coefficients<float>::makePeakFilter (
                oversampledRate, 750.0, 0.9, decibelsToGain (0.0f));
            treble.coefficients = juce::dsp::IIR::Coefficients<float>::makeHighShelf (
                oversampledRate, 3000.0, 0.7, decibelsToGain (0.0f));
            presence.coefficients = juce::dsp::IIR::Coefficients<float>::makePeakFilter (
                oversampledRate, 6000.0, 0.8, decibelsToGain (0.0f));
            dcBlock.coefficients = juce::dsp::IIR::Coefficients<float>::makeHighPass (
                oversampledRate, 20.0);

            reset();
        }

        void reset()
        {
            if (oversampling != nullptr)
                oversampling->reset();

            bass.reset();
            mid.reset();
            treble.reset();
            presence.reset();
            dcBlock.reset();
        }

        void process (float* data, int numSamples)
        {
            float* channels[1] = { data };
            juce::dsp::AudioBlock<float> block (channels, 1, (size_t) numSamples);
            auto upsampled = oversampling->processSamplesUp (block);

            float* samples = upsampled.getChannelPointer (0);
            const int upsampledCount = (int) upsampled.getNumSamples();

            for (int i = 0; i < upsampledCount; ++i)
                samples[i] = std::tanh (samples[i] * inputGain) * outputTrim;

            processFilter (dcBlock, samples, upsampledCount);
            processFilter (bass, samples, upsampledCount);
            processFilter (mid, samples, upsampledCount);
            processFilter (treble, samples, upsampledCount);
            processFilter (presence, samples, upsampledCount);

            oversampling->processSamplesDown (block);
        }

    private:
        static constexpr float inputGain = 1.6f;
        static constexpr float outputTrim = 0.85f;

        std::unique_ptr<juce::dsp::Oversampling<float>> oversampling;
        juce::dsp::IIR::Filter<float> bass, mid, treble, presence, dcBlock;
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
        }

        void reset() { convolution.reset(); }

        void process (float* left, float* right, int numSamples)
        {
            float* channels[2] = { left, right };
            juce::dsp::AudioBlock<float> block (channels, 2, (size_t) numSamples);
            juce::dsp::ProcessContextReplacing<float> context (block);
            convolution.process (context);
        }

    private:
        juce::dsp::Convolution convolution;
    };

    //==============================================================================
    /* EQ: a graphic EQ on nine bands, plus a high pass and a low pass. Flat by
     * default; the filters keep the amp's bottom end and top end in the range a
     * guitar speaker has. */
    class Eq
    {
    public:
        void prepare (double sampleRate, int)
        {
            bandHertz[0] = 63.0f;
            bandHertz[1] = 125.0f;
            bandHertz[2] = 250.0f;
            bandHertz[3] = 500.0f;
            bandHertz[4] = 1000.0f;
            bandHertz[5] = 2000.0f;
            bandHertz[6] = 4000.0f;
            bandHertz[7] = 8000.0f;
            bandHertz[8] = 12000.0f;

            for (int channel = 0; channel < 2; ++channel)
            {
                highPass[channel].coefficients =
                    juce::dsp::IIR::Coefficients<float>::makeHighPass (sampleRate, 60.0);
                lowPass[channel].coefficients =
                    juce::dsp::IIR::Coefficients<float>::makeLowPass (sampleRate, 10000.0);

                for (int band = 0; band < 9; ++band)
                    bands[band][channel].coefficients =
                        juce::dsp::IIR::Coefficients<float>::makePeakFilter (
                            sampleRate, bandHertz[band], 0.9f, decibelsToGain (0.0f));
            }

            reset();
        }

        void reset()
        {
            for (int channel = 0; channel < 2; ++channel)
            {
                highPass[channel].reset();
                lowPass[channel].reset();

                for (auto& band : bands)
                    band[channel].reset();
            }
        }

        void process (float* left, float* right, int numSamples)
        {
            float* channels[2] = { left, right };

            for (int channel = 0; channel < 2; ++channel)
            {
                float* samples = channels[channel];

                processFilter (highPass[channel], samples, numSamples);

                for (auto& band : bands)
                    processFilter (band[channel], samples, numSamples);

                processFilter (lowPass[channel], samples, numSamples);
            }
        }

    private:
        float bandHertz[9] {};
        juce::dsp::IIR::Filter<float> highPass[2], lowPass[2];
        juce::dsp::IIR::Filter<float> bands[9][2];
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

            delayLeft = sampleRate * timeSeconds;
            delayRight = delayLeft * (1.0 + spread);

            reset();
        }

        void reset()
        {
            line.reset();
            dampLeft = 0.0f;
            dampRight = 0.0f;
        }

        void process (float* left, float* right, int numSamples)
        {
            for (int i = 0; i < numSamples; ++i)
            {
                const float dryLeft = left[i];
                const float dryRight = right[i];

                float wetLeft = line.popSample (0, delayLeft);
                float wetRight = line.popSample (1, delayRight);

                /* Low pass in the feedback path: 3 kHz. */
                dampLeft += 0.35f * (wetLeft - dampLeft);
                dampRight += 0.35f * (wetRight - dampRight);
                wetLeft = dampLeft;
                wetRight = dampRight;

                line.pushSample (0, dryLeft + wetLeft * feedback);
                line.pushSample (1, dryRight + wetRight * feedback);

                left[i] = dryLeft * (1.0f - mix) + wetLeft * mix;
                right[i] = dryRight * (1.0f - mix) + wetRight * mix;
            }
        }

    private:
        static constexpr float timeSeconds = 0.35f;
        static constexpr float feedback = 0.28f;
        static constexpr float mix = 0.18f;
        static constexpr float spread = 0.18f;

        juce::dsp::DelayLine<float, juce::dsp::DelayLineInterpolationTypes::Linear> line { 2 };
        double sampleRate = 48000.0;
        float delayLeft = 0.0f;
        float delayRight = 0.0f;
        float dampLeft = 0.0f;
        float dampRight = 0.0f;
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
        drive.prepare (sampleRate, maxBlock);
        amp.prepare (sampleRate, maxBlock);
        cab.prepare (sampleRate, maxBlock);
        eq.prepare (sampleRate, maxBlock);
        delay.prepare (sampleRate, maxBlock);

        reverb.setSampleRate (sampleRate);

        juce::Reverb::Parameters parameters;
        parameters.roomSize = 0.45f;
        parameters.damping = 0.5f;
        parameters.wetLevel = 0.04f;
        parameters.dryLevel = 0.5f;
        parameters.width = 1.0f;
        parameters.freezeMode = 0.0f;
        reverb.setParameters (parameters);

        mono.assign ((size_t) maxBlock, 0.0f);
        reset();
    }

    void reset()
    {
        tone.reset();
        input.reset();
        gate.reset();
        drive.reset();
        amp.reset();
        cab.reset();
        eq.reset();
        delay.reset();
        reverb.reset();
        peak.store (0.0f, std::memory_order_relaxed);
    }

    void process (const float* source, float* left, float* right, int numSamples)
    {
        if (numSamples > maxBlock)
            numSamples = maxBlock;

        const auto skipped = [this] (ToneChain::Block block)
        {
            return bypassed[(size_t) block];
        };

        /* The guitar fills the chain when the device has an input. Without one
         * the test tone stands in, so the app still makes sound. */
        if (source != nullptr)
            juce::FloatVectorOperations::copy (mono.data(), source, numSamples);
        else
            tone.render (mono.data(), numSamples);

        if (! skipped (ToneChain::Block::inputGain))
            input.process (mono.data(), numSamples);

        if (! skipped (ToneChain::Block::gate))
            gate.process (mono.data(), numSamples);

        if (! skipped (ToneChain::Block::drive))
            drive.process (mono.data(), numSamples);

        if (! skipped (ToneChain::Block::amp))
            amp.process (mono.data(), numSamples);

        juce::FloatVectorOperations::copy (left, mono.data(), numSamples);
        juce::FloatVectorOperations::copy (right, mono.data(), numSamples);

        if (! skipped (ToneChain::Block::cab))
            cab.process (left, right, numSamples);

        if (! skipped (ToneChain::Block::eq))
            eq.process (left, right, numSamples);

        if (! skipped (ToneChain::Block::delay))
            delay.process (left, right, numSamples);

        if (! skipped (ToneChain::Block::reverb))
            reverb.processStereo (left, right, numSamples);

        /* Make-up gain. The cab normalises its impulse, which costs most of the
         * level the amp puts in, so the chain brings it back here. Kept below
         * the point where the default tone clips. */
        const float outputGain = decibelsToGain (outputTrimDecibels);
        juce::FloatVectorOperations::multiply (left, outputGain, numSamples);
        juce::FloatVectorOperations::multiply (right, outputGain, numSamples);

        const float blockPeak = std::max (peakOf (left, numSamples), peakOf (right, numSamples));
        peak.store (std::max (peak.load (std::memory_order_relaxed), blockPeak),
                    std::memory_order_relaxed);
    }

    tc::TestTone tone;
    InputGain input;
    Gate gate;
    Drive drive;
    CleanAmp amp;
    Cab cab;
    Eq eq;
    Delay delay;
    juce::Reverb reverb;

    static constexpr float outputTrimDecibels = 12.0f;

    /* Indexed by ToneChain::Block. False means the block is in the chain. */
    std::array<bool, 8> bypassed {};

    std::vector<float> mono;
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
        impl->bypassed[(size_t) block] = shouldBypass;
    }

    float ToneChain::takePeakLevel()
    {
        return impl->peak.exchange (0.0f, std::memory_order_relaxed);
    }
}
