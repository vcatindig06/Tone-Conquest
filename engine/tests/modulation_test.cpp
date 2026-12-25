/* Host test for the five modulation pedal blocks. */

#include "dsp/chain.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <string>
#include <utility>
#include <vector>

namespace
{
    constexpr double sampleRate = 48000.0;
    constexpr int blockSize = 256;
    constexpr int renderBlocks = 750;
    constexpr int settleBlocks = 25;
    constexpr int sampleCount = renderBlocks * blockSize;
    constexpr int settleSample = settleBlocks * blockSize;

    struct Result
    {
        std::vector<float> left;
        double rms = 0.0;
        bool finite = true;
    };

    std::vector<float> makeBurstInput()
    {
        std::vector<float> input ((size_t) sampleCount, 0.0f);
        constexpr double twoPi = 6.28318530717958647692;
        const double burstStarts[] = { 0.25, 1.25, 2.25, 3.25 };
        const double tones[] = { 55.0, 80.0, 110.0, 220.0, 440.0, 880.0, 1000.0,
                                 1200.0, 1760.0, 3520.0, 4000.0, 6000.0, 8000.0 };
        std::uint32_t noise = 0x51deca7u;

        for (int i = 0; i < sampleCount; ++i)
        {
            const double time = (double) i / sampleRate;
            noise = noise * 1664525u + 1013904223u;
            const float noiseSample = ((float) ((noise >> 9) & 0x7ffffu)
                / (float) 0x400000u - 1.0f) * 0.015f;
            float guitar = 0.0f;

            for (double burstStart : burstStarts)
            {
                const double localTime = time - burstStart;
                if (localTime >= 0.0 && localTime < 0.60)
                {
                    const float attackRamp = (float) std::min (1.0, localTime * 200.0);
                    const float tail = localTime < 0.38
                        ? 1.0f : (float) std::exp (-(localTime - 0.38) / 0.045);
                    const float envelope = 0.90f * attackRamp * tail;
                    float tone = 0.0f;
                    for (double frequency : tones)
                        tone += 0.042f * std::sin ((float) (twoPi * localTime * frequency));
                    guitar = envelope * tone;
                    break;
                }
            }

            const float bed = 0.012f * std::sin ((float) (twoPi * time * 440.0))
                              + 0.012f * std::sin ((float) (twoPi * time * 1000.0));
            input[(size_t) i] = guitar + bed + noiseSample;
        }
        return input;
    }

    Result render (tc::ToneChain::Block target,
                   const std::vector<std::pair<int, float>>& parameters,
                   const std::vector<float>& input)
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        for (int block = 0; block < tc::ToneChain::blockCount; ++block)
            chain.setBypass ((tc::ToneChain::Block) block, true);
        chain.setBypass (target, false);
        for (const auto& parameter : parameters)
            chain.setParameter (parameter.first, parameter.second);
        chain.reset();

        Result result;
        result.left.assign ((size_t) sampleCount, 0.0f);
        std::vector<float> right ((size_t) sampleCount, 0.0f);
        for (int block = 0; block < renderBlocks; ++block)
        {
            const size_t offset = (size_t) block * (size_t) blockSize;
            chain.process (input.data() + offset,
                           result.left.data() + offset,
                           right.data() + offset,
                           blockSize);
        }

        double sum = 0.0;
        for (int i = settleSample; i < sampleCount; ++i)
        {
            const float value = result.left[(size_t) i];
            if (! std::isfinite (value))
                result.finite = false;
            sum += (double) value * (double) value;
        }
        result.rms = std::sqrt (sum / (double) std::max (1, sampleCount - settleSample));
        return result;
    }

    double differenceRatio (const std::vector<float>& a, const std::vector<float>& b)
    {
        double sum = 0.0;
        double reference = 0.0;
        for (size_t i = 0; i < a.size(); ++i)
        {
            const double difference = (double) a[i] - (double) b[i];
            sum += difference * difference;
            reference += (double) a[i] * (double) a[i];
        }
        return std::sqrt (sum / std::max (1.0, reference));
    }

    int failures = 0;
    std::vector<int> testedParameters;

    void record (int id) { testedParameters.push_back (id); }

    struct Control
    {
        int id;
        const char* name;
        bool outputControl;
    };

    void checkChange (const char* label, int id, const Result& low, const Result& high,
                      bool outputControl)
    {
        const double change = differenceRatio (low.left, high.left);
        std::printf ("  %-24s %5.1f -> %5.1f : change %6.2f%%  RMS %8.5f -> %8.5f",
                     label, 20.0, 80.0, change * 100.0, low.rms, high.rms);
        bool failed = false;
        if (! low.finite || ! high.finite)
        {
            std::printf ("  [FAIL: non-finite output]");
            failed = true;
        }
        if (change < 0.01)
        {
            std::printf ("  [FAIL: no sound change]");
            failed = true;
        }
        if (outputControl && high.rms <= low.rms * 1.15)
        {
            std::printf ("  [FAIL: output level did not rise]");
            failed = true;
        }
        std::printf ("\\n");
        if (failed)
            ++failures;
    }

    void setParameter (std::vector<std::pair<int, float>>& parameters, int id, float value)
    {
        for (auto& parameter : parameters)
        {
            if (parameter.first == id)
            {
                parameter.second = value;
                return;
            }
        }
        parameters.emplace_back (id, value);
    }

    void testPedal (const char* name, tc::ToneChain::Block block,
                    const std::vector<std::pair<int, float>>& base,
                    const std::vector<Control>& controls,
                    const std::vector<float>& input)
    {
        std::printf ("\\n=== %s ===\\n", name);
        const Result baseResult = render (block, base, input);
        if (! baseResult.finite || baseResult.rms < 0.001)
        {
            std::printf ("  [FAIL: pedal is silent or produces a non-finite value]\\n");
            ++failures;
        }

        for (const Control& control : controls)
        {
            auto lowParameters = base;
            auto highParameters = base;
            setParameter (lowParameters, control.id, 20.0f);
            setParameter (highParameters, control.id, 80.0f);
            const Result low = render (block, lowParameters, input);
            const Result high = render (block, highParameters, input);
            checkChange (control.name, control.id, low, high, control.outputControl);
            record (control.id);
        }
    }
}

int main()
{
    const std::vector<float> input = makeBurstInput();

    const std::vector<std::pair<int, float>> chorusBase {
        { 328, 7.54f }, { 329, 45.0f }, { 330, 52.0f }, { 331, 20.0f },
        { 332, 60.0f }, { 333, 46.67f }, { 334, 30.0f }, { 335, 0.0f }
    };
    const std::vector<Control> chorusControls {
        { 328, "Rate", false }, { 329, "Depth", false }, { 330, "Delay", false },
        { 331, "Feedback", false }, { 332, "Width", false }, { 333, "Tone", false },
        { 334, "Mix", false }, { 335, "Sync", false }
    };
    testPedal ("Boss CE-2 Chorus (stage 42, stereoChorus)", tc::ToneChain::Block::stereoChorus,
               chorusBase, chorusControls, input);

    const std::vector<std::pair<int, float>> flangerBase {
        { 336, 4.52f }, { 337, 50.0f }, { 338, 19.19f }, { 339, 35.0f },
        { 340, 4.04f }, { 341, 46.67f }, { 342, 30.0f }, { 343, 0.0f }
    };
    const std::vector<Control> flangerControls {
        { 336, "Rate", false }, { 337, "Depth", false }, { 338, "Manual", false },
        { 339, "Feedback", false }, { 340, "HPF", false }, { 341, "LPF", false },
        { 342, "Mix", false }, { 343, "Sync", false }
    };
    testPedal ("Electro-Harmonix Electric Mistress (stage 43, flanger)", tc::ToneChain::Block::flanger,
               flangerBase, flangerControls, input);

    const std::vector<std::pair<int, float>> phaserBase {
        { 344, 5.53f }, { 345, 55.0f }, { 346, 60.0f }, { 347, 25.0f },
        { 348, 18.37f }, { 349, 50.0f }, { 350, 35.0f }, { 351, 0.0f }
    };
    const std::vector<Control> phaserControls {
        { 344, "Rate", false }, { 345, "Depth", false }, { 346, "Stages", false },
        { 347, "Feedback", false }, { 348, "Center Frequency", false },
        { 349, "Stereo Width", false }, { 350, "Mix", false }, { 351, "Sync", false }
    };
    testPedal ("MXR Phase 90 (stage 44, phaser)", tc::ToneChain::Block::phaser,
               phaserBase, phaserControls, input);

    const std::vector<std::pair<int, float>> tremoloBase {
        { 352, 5.53f }, { 353, 55.0f }, { 354, 60.0f }, { 355, 25.0f },
        { 356, 18.37f }, { 357, 50.0f }, { 358, 0.0f }
    };
    const std::vector<Control> tremoloControls {
        { 352, "Rate", false }, { 353, "Depth", false }, { 354, "Waveform", false },
        { 355, "Symmetry", false }, { 356, "Stereo Phase", false },
        { 357, "Level", false }, { 358, "Sync", false }
    };
    testPedal ("Demeter Tremulator (stage 45, tremolo)", tc::ToneChain::Block::tremolo,
               tremoloBase, tremoloControls, input);

    const std::vector<std::pair<int, float>> vibratoBase {
        { 359, 5.53f }, { 360, 55.0f }, { 361, 60.0f }, { 362, 25.0f },
        { 363, 18.37f }, { 364, 35.0f }, { 365, 0.0f }
    };
    const std::vector<Control> vibratoControls {
        { 359, "Rate", false }, { 360, "Pitch Depth", false }, { 361, "Waveform", false },
        { 362, "Stereo Width", false }, { 363, "Tone", false },
        { 364, "Mix", false }, { 365, "Sync", false }
    };
    testPedal ("Boss VB-2 Vibrato (stage 46, vibrato)", tc::ToneChain::Block::vibrato,
               vibratoBase, vibratoControls, input);

    std::printf ("\\n=== Modulation model comparison ===\\n");
    struct Model
    {
        const char* name;
        tc::ToneChain::Block block;
        std::vector<std::pair<int, float>> parameters;
    };
    const std::vector<Model> models {
        { "Boss CE-2 Chorus", tc::ToneChain::Block::stereoChorus, chorusBase },
        { "Electro-Harmonix Electric Mistress", tc::ToneChain::Block::flanger, flangerBase },
        { "MXR Phase 90", tc::ToneChain::Block::phaser, phaserBase },
        { "Demeter Tremulator", tc::ToneChain::Block::tremolo, tremoloBase },
        { "Boss VB-2 Vibrato", tc::ToneChain::Block::vibrato, vibratoBase }
    };
    std::vector<Result> results;
    for (const Model& model : models)
        results.push_back (render (model.block, model.parameters, input));
    for (size_t a = 0; a < models.size(); ++a)
    {
        for (size_t b = a + 1; b < models.size(); ++b)
        {
            const double difference = differenceRatio (results[a].left, results[b].left);
            std::printf ("  Difference %s / %s: %.2f%%\\n",
                         models[a].name, models[b].name, difference * 100.0);
            if (difference < 0.01)
            {
                std::printf ("  [FAIL: two modulation pedals produce the same response]\\n");
                ++failures;
            }
        }
    }

    std::printf ("\\n=== Control coverage ===\\n");
    for (int id = 328; id <= 365; ++id)
    {
        if (std::find (testedParameters.begin(), testedParameters.end(), id) == testedParameters.end())
        {
            std::printf ("  [FAIL: parameter %d was not tested]\\n", id);
            ++failures;
        }
    }

    std::printf ("\\n%s (%d failures)\\n", failures == 0 ? "MODULATION PASS" : "MODULATION FAIL", failures);
    return failures == 0 ? 0 : 1;
}
