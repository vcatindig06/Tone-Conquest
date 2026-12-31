/* Host test for the five delay pedal blocks. */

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

    const std::vector<std::pair<int, float>> digitalBase {
        { 273, 25.0f }, { 274, 35.0f }, { 275, 12.82f }, { 276, 46.67f },
        { 277, 80.0f }, { 278, 50.0f }, { 279, 27.78f }, { 280, 4.44f },
        { 281, 10.0f }, { 282, 0.0f }, { 283, 100.0f }
    };
    const std::vector<Control> digitalControls {
        { 273, "Mix", false }, { 274, "Feedback", false }, { 275, "High Pass", false },
        { 276, "Low Pass", false }, { 277, "Sync", false }, { 278, "Sync Note", false },
        { 279, "Delay Time", false }, { 280, "Mod Rate", false },
        { 281, "Mod Depth", false }, { 282, "Drive", false }, { 283, "Trails", false }
    };
    testPedal ("Boss DD-8 Digital Delay (stage 9, delay)", tc::ToneChain::Block::delay,
               digitalBase, digitalControls, input);

    const std::vector<std::pair<int, float>> analogBase {
        { 284, 25.0f }, { 285, 35.0f }, { 286, 20.0f }, { 287, 80.0f },
        { 288, 50.0f }, { 289, 12.82f }, { 290, 13.33f }, { 291, 7.78f },
        { 292, 10.0f }, { 293, 15.0f }, { 294, 100.0f }, { 295, 100.0f }
    };
    const std::vector<Control> analogControls {
        { 284, "Mix", false }, { 285, "Feedback", false }, { 286, "Delay Time", false },
        { 287, "Sync", false }, { 288, "Sync Note", false }, { 289, "High Pass", false },
        { 290, "Low Pass", false }, { 291, "Mod Rate", false }, { 292, "Mod Depth", false },
        { 293, "Drive", false }, { 294, "Width", false }, { 295, "Trails", false }
    };
    testPedal ("MXR Carbon Copy (stage 38, analogDelay)", tc::ToneChain::Block::analogDelay,
               analogBase, analogControls, input);

    const std::vector<std::pair<int, float>> tapeBase {
        { 296, 25.0f }, { 297, 35.0f }, { 298, 21.72f }, { 299, 80.0f },
        { 300, 50.0f }, { 301, 12.82f }, { 302, 13.33f }, { 303, 6.67f },
        { 304, 35.0f }, { 305, 30.0f }, { 306, 100.0f }
    };
    const std::vector<Control> tapeControls {
        { 296, "Mix", false }, { 297, "Feedback", false }, { 298, "Delay Time", false },
        { 299, "Sync", false }, { 300, "Sync Note", false }, { 301, "High Pass", false },
        { 302, "Low Pass", false }, { 303, "Mod Rate", false }, { 304, "Mod Depth", false },
        { 305, "Drive", false }, { 306, "Trails", false }
    };
    testPedal ("Roland RE-201 Space Echo (stage 39, tapeDelay)", tc::ToneChain::Block::tapeDelay,
               tapeBase, tapeControls, input);

    const std::vector<std::pair<int, float>> dualBase {
        { 307, 25.0f }, { 308, 6.14f }, { 309, 8.23f }, { 310, 80.0f },
        { 311, 80.0f }, { 312, 25.0f }, { 313, 30.0f }, { 314, 35.0f },
        { 315, 25.0f }, { 316, 0.0f }, { 317, 12.82f }, { 318, 13.33f },
        { 319, 100.0f }
    };
    const std::vector<Control> dualControls {
        { 307, "Mix", false }, { 308, "Delay Time L", false }, { 309, "Delay Time R", false },
        { 310, "Sync L", false }, { 311, "Sync R", false }, { 312, "Sync Note R", false },
        { 313, "Feedback L", false }, { 314, "Feedback R", false },
        { 315, "X-Feedback", false }, { 316, "Link Feedback", false },
        { 317, "High Pass", false }, { 318, "Low Pass", false }, { 319, "Trails", false }
    };
    testPedal ("Boss DD-20 Giga Delay (stage 40, dualDelay)", tc::ToneChain::Block::dualDelay,
               dualBase, dualControls, input);

    const std::vector<std::pair<int, float>> slapbackBase {
        { 320, 20.0f }, { 321, 39.13f }, { 322, 10.0f }, { 323, 10.26f },
        { 324, 33.33f }, { 325, 15.0f }, { 326, 50.0f }, { 327, 100.0f }
    };
    const std::vector<Control> slapbackControls {
        { 320, "Mix", false }, { 321, "Delay Time", false }, { 322, "Feedback", false },
        { 323, "High Pass", false }, { 324, "Low Pass", false }, { 325, "Drive", false },
        { 326, "Width", false }, { 327, "Trails", false }
    };
    testPedal ("Catalinbread Belle Epoch (stage 41, slapbackDelay)", tc::ToneChain::Block::slapbackDelay,
               slapbackBase, slapbackControls, input);

    std::printf ("\\n=== Delay model comparison ===\\n");
    struct Model
    {
        const char* name;
        tc::ToneChain::Block block;
        std::vector<std::pair<int, float>> parameters;
    };
    const std::vector<Model> models {
        { "Boss DD-8 Digital Delay", tc::ToneChain::Block::delay, digitalBase },
        { "MXR Carbon Copy", tc::ToneChain::Block::analogDelay, analogBase },
        { "Roland RE-201 Space Echo", tc::ToneChain::Block::tapeDelay, tapeBase },
        { "Boss DD-20 Giga Delay", tc::ToneChain::Block::dualDelay, dualBase },
        { "Catalinbread Belle Epoch", tc::ToneChain::Block::slapbackDelay, slapbackBase }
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
                std::printf ("  [FAIL: two delay pedals produce the same response]\\n");
                ++failures;
            }
        }
    }

    std::printf ("\\n=== Control coverage ===\\n");
    for (int id = 273; id <= 327; ++id)
    {
        if (std::find (testedParameters.begin(), testedParameters.end(), id) == testedParameters.end())
        {
            std::printf ("  [FAIL: parameter %d was not tested]\\n", id);
            ++failures;
        }
    }

    std::printf ("\\n%s (%d failures)\\n", failures == 0 ? "DELAY PASS" : "DELAY FAIL", failures);
    return failures == 0 ? 0 : 1;
}
