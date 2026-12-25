/* Host test for the six reverb pedal blocks. */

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
        std::printf ("\n");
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
        std::printf ("\n=== %s ===\n", name);
        const Result baseResult = render (block, base, input);
        if (! baseResult.finite || baseResult.rms < 0.001)
        {
            std::printf ("  [FAIL: pedal is silent or produces a non-finite value]\n");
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

    const std::vector<std::pair<int, float>> hallBase {
        { 226, 23.0f }, { 227, 14.0f }, { 228, 65.0f }, { 229, 43.0f },
        { 230, 80.0f }, { 231, 50.0f }, { 232, 25.0f }
    };
    const std::vector<Control> hallControls {
        { 226, "Decay", false }, { 227, "Pre-Delay", false }, { 228, "Size", false },
        { 229, "Damping", false }, { 230, "Diffusion", false },
        { 231, "Stereo Width", false }, { 232, "Mix", false }
    };
    testPedal ("Strymon BigSky Hall (stage 32, reverbHall)",
               tc::ToneChain::Block::reverbHall, hallBase, hallControls, input);

    const std::vector<std::pair<int, float>> plateBase {
        { 233, 23.0f }, { 234, 10.0f }, { 235, 47.0f }, { 236, 85.0f },
        { 237, 20.0f }, { 238, 35.0f }, { 239, 60.0f }, { 240, 25.0f }
    };
    const std::vector<Control> plateControls {
        { 233, "Decay", false }, { 234, "Pre-Delay", false }, { 235, "Damping", false },
        { 236, "Diffusion", false }, { 237, "Modulation", false },
        { 238, "Metal", false }, { 239, "Stereo Width", false }, { 240, "Mix", false }
    };
    testPedal ("Empress Effects Reverb Plate (stage 33, reverbPlate)",
               tc::ToneChain::Block::reverbPlate, plateBase, plateControls, input);

    const std::vector<std::pair<int, float>> springBase {
        { 241, 45.0f }, { 242, 29.0f }, { 243, 55.0f }, { 244, 55.0f },
        { 245, 50.0f }, { 246, 50.0f }, { 247, 25.0f }
    };
    const std::vector<Control> springControls {
        { 241, "Dwell", false }, { 242, "Decay", false }, { 243, "Drip", false },
        { 244, "Tone", false }, { 245, "Spring Resonance", false },
        { 246, "Stereo Width", false }, { 247, "Mix", false }
    };
    testPedal ("Boss FRV-1 '63 Fender Reverb (stage 34, reverbSpring)",
               tc::ToneChain::Block::reverbSpring, springBase, springControls, input);

    const std::vector<std::pair<int, float>> shimmerBase {
        { 248, 21.0f }, { 249, 10.0f }, { 250, 0.0f }, { 251, 35.0f },
        { 252, 55.0f }, { 253, 75.0f }, { 254, 65.0f }, { 255, 30.0f }
    };
    const std::vector<Control> shimmerControls {
        { 248, "Decay", false }, { 249, "Pre-Delay", false }, { 250, "Pitch Shift", false },
        { 251, "Shimmer Level", false }, { 252, "Tone", false },
        { 253, "Diffusion", false }, { 254, "Stereo Width", false }, { 255, "Mix", false }
    };
    testPedal ("EarthQuaker Devices Astral Destiny (stage 35, reverbShimmer)",
               tc::ToneChain::Block::reverbShimmer, shimmerBase, shimmerControls, input);

    const std::vector<std::pair<int, float>> cloudBase {
        { 256, 28.0f }, { 257, 90.0f }, { 258, 95.0f }, { 259, 35.0f },
        { 260, 10.0f }, { 261, 37.0f }, { 262, 0.0f }, { 263, 35.0f }
    };
    const std::vector<Control> cloudControls {
        { 256, "Decay", false }, { 257, "Density", false }, { 258, "Diffusion", false },
        { 259, "Modulation Depth", false }, { 260, "HPF", false },
        { 261, "LPF", false }, { 262, "Freeze", false }, { 263, "Mix", false }
    };
    testPedal ("Strymon Cloudburst (stage 36, reverbCloud)",
               tc::ToneChain::Block::reverbCloud, cloudBase, cloudControls, input);

    const std::vector<std::pair<int, float>> bloomBase {
        { 264, 24.0f }, { 265, 29.0f }, { 266, 12.0f }, { 267, 50.0f },
        { 268, 85.0f }, { 269, 25.0f }, { 270, 55.0f }, { 271, 65.0f },
        { 272, 30.0f }
    };
    const std::vector<Control> bloomControls {
        { 264, "Bloom Time", false }, { 265, "Decay", false }, { 266, "Pre-Delay", false },
        { 267, "Bloom Amount", false }, { 268, "Diffusion", false },
        { 269, "Modulation Depth", false }, { 270, "Tone", false },
        { 271, "Stereo Width", false }, { 272, "Mix", false }
    };
    testPedal ("Strymon BigSky Bloom (stage 37, reverbBloom)",
               tc::ToneChain::Block::reverbBloom, bloomBase, bloomControls, input);

    std::printf ("\n=== Reverb model comparison ===\n");
    struct Model
    {
        const char* name;
        tc::ToneChain::Block block;
        std::vector<std::pair<int, float>> parameters;
    };
    const std::vector<Model> models {
        { "Strymon BigSky Hall", tc::ToneChain::Block::reverbHall, hallBase },
        { "Empress Effects Reverb Plate", tc::ToneChain::Block::reverbPlate, plateBase },
        { "Boss FRV-1 '63 Fender Reverb", tc::ToneChain::Block::reverbSpring, springBase },
        { "EarthQuaker Devices Astral Destiny", tc::ToneChain::Block::reverbShimmer, shimmerBase },
        { "Strymon Cloudburst", tc::ToneChain::Block::reverbCloud, cloudBase },
        { "Strymon BigSky Bloom", tc::ToneChain::Block::reverbBloom, bloomBase }
    };
    std::vector<Result> results;
    for (const Model& model : models)
        results.push_back (render (model.block, model.parameters, input));
    for (size_t a = 0; a < models.size(); ++a)
    {
        for (size_t b = a + 1; b < models.size(); ++b)
        {
            const double difference = differenceRatio (results[a].left, results[b].left);
            std::printf ("  Difference %s / %s: %.2f%%\n",
                         models[a].name, models[b].name, difference * 100.0);
            if (difference < 0.01)
            {
                std::printf ("  [FAIL: two reverb pedals produce the same response]\n");
                ++failures;
            }
        }
    }

    std::printf ("\n=== Control coverage ===\n");
    for (int id = 226; id <= 272; ++id)
    {
        if (std::find (testedParameters.begin(), testedParameters.end(), id) == testedParameters.end())
        {
            std::printf ("  [FAIL: parameter %d was not tested]\n", id);
            ++failures;
        }
    }

    std::printf ("\n%s (%d failures)\n", failures == 0 ? "REVERB PASS" : "REVERB FAIL", failures);
    return failures == 0 ? 0 : 1;
}
