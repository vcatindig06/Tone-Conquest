/* Host test for the compressor and gate pedal blocks.
 *
 * Each block is isolated and fed bursts with a decay tail over a low noise
 * floor. For every control the test renders a low and a high setting and checks
 * that the output changes. Output controls must also raise the RMS level. Every
 * block must make sound, stay finite and differ from the other blocks.
 */

#include "dsp/chain.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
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

    std::vector<float> makeInput()
    {
        std::vector<float> input ((size_t) sampleCount, 0.0f);
        constexpr double twoPi = 6.28318530717958647692;
        const double burstStarts[] = { 0.12, 1.12, 2.12, 3.12 };
        std::uint32_t noise = 0x51deca7u;

        for (int i = 0; i < sampleCount; ++i)
        {
            const double time = (double) i / sampleRate;
            noise = noise * 1664525u + 1013904223u;
            const float noiseSample = ((float) ((noise >> 9) & 0x7ffffu)
                / (float) 0x400000u - 1.0f) * 0.0200f;
            float guitar = 0.0f;

            for (double burstStart : burstStarts)
            {
                const double localTime = time - burstStart;
                if (localTime >= 0.0 && localTime < 0.65)
                {
                    const float attackRamp = (float) std::min (1.0, localTime * 200.0);
                    const float tail = localTime < 0.40
                        ? 1.0f : (float) std::exp (-(localTime - 0.40) / 0.04);
                    const float envelope = 0.85f * attackRamp * tail;
                    const double phase = twoPi * localTime;
                    guitar = envelope * (
                        0.10f * std::sin ((float) (phase * 110.0))
                        + 0.08f * std::sin ((float) (phase * 220.0))
                        + 0.07f * std::sin ((float) (phase * 440.0))
                        + 0.06f * std::sin ((float) (phase * 880.0))
                        + 0.05f * std::sin ((float) (phase * 1760.0))
                        + 0.045f * std::sin ((float) (phase * 3520.0))
                        + 0.04f * std::sin ((float) (phase * 5280.0)));
                    break;
                }
            }

            input[(size_t) i] = guitar + noiseSample;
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

    struct Control
    {
        int id;
        const char* name;
        bool outputControl;
    };

    struct Pedal
    {
        const char* name;
        tc::ToneChain::Block block;
        std::vector<std::pair<int, float>> base;
        std::vector<Control> controls;
    };

    void testPedal (const Pedal& pedal, const std::vector<float>& input)
    {
        std::printf ("\n=== %s ===\n", pedal.name);
        const Result base = render (pedal.block, pedal.base, input);
        if (! base.finite || base.rms < 0.001)
        {
            std::printf ("  [FAIL: pedal is silent or produces a non-finite value]\n");
            ++failures;
        }

        for (const Control& control : pedal.controls)
        {
            auto lowParameters = pedal.base;
            auto highParameters = pedal.base;
            lowParameters.emplace_back (control.id, 20.0f);
            highParameters.emplace_back (control.id, 80.0f);

            const Result low = render (pedal.block, lowParameters, input);
            const Result high = render (pedal.block, highParameters, input);
            const double change = differenceRatio (low.left, high.left);

            std::printf ("  %-16s %5.1f -> %5.1f : change %6.2f%%  RMS %8.5f -> %8.5f",
                         control.name, 20.0, 80.0, change * 100.0, low.rms, high.rms);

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
            if (control.outputControl && high.rms <= low.rms * 1.15)
            {
                std::printf ("  [FAIL: output level did not rise]");
                failed = true;
            }
            std::printf ("\n");
            if (failed)
                ++failures;
        }
    }
}

int main()
{
    const std::vector<float> input = makeInput();

    const std::vector<Pedal> pedals = {
        {
            "ISP Technologies Decimator (stage 1, gate)",
            tc::ToneChain::Block::gate,
            { { 1, 70.0f }, { 85, 2.0f }, { 86, 10.0f }, { 87, 12.0f }, { 88, 75.0f } },
            { { 1, "Threshold", false }, { 85, "Attack", false }, { 86, "Hold", false },
              { 87, "Release", false }, { 88, "Depth", false } }
        },
        {
            "Diamond Compressor CPR-1 (stage 2, compressor)",
            tc::ToneChain::Block::compressor,
            { { 2, 42.0f }, { 3, 33.0f }, { 4, 55.0f }, { 5, 30.0f }, { 6, 50.0f }, { 7, 100.0f } },
            { { 2, "Sensitivity", false }, { 3, "Recovery", false }, { 4, "Memory", false },
              { 5, "Low-End Reject", false }, { 6, "Output Trim", true }, { 7, "Parallel", false } }
        },
        {
            "MXR Dyna Comp (stage 3, vintageCompressor)",
            tc::ToneChain::Block::vintageCompressor,
            { { 34, 35.0f }, { 35, 55.0f }, { 36, 50.0f }, { 37, 25.0f }, { 38, 50.0f }, { 39, 100.0f } },
            { { 34, "Sustain", false }, { 35, "Pick Attack", false }, { 36, "Tone", false },
              { 37, "Color", false }, { 38, "Level", true }, { 39, "Blend", false } }
        },
        {
            "MXR M76 Studio Compressor (stage 11, vcaCompressor)",
            tc::ToneChain::Block::vcaCompressor,
            { { 46, 35.0f }, { 47, 40.0f }, { 48, 18.0f }, { 49, 33.0f }, { 50, 29.0f }, { 51, 50.0f } },
            { { 46, "Clamp", false }, { 47, "Punch", false }, { 48, "Snap", false },
              { 49, "Max Reduction", false }, { 50, "Detector HPF", false }, { 51, "Output", true } }
        },
        {
            "Effectrode PC-2A Tube Compressor (stage 12, tubeCompressor)",
            tc::ToneChain::Block::tubeCompressor,
            { { 52, 25.0f }, { 53, 50.0f }, { 54, 40.0f }, { 55, 21.0f }, { 56, 25.0f }, { 57, 50.0f } },
            { { 52, "Input Drive", false }, { 53, "Bias", false }, { 54, "Density", false },
              { 55, "Bloom", false }, { 56, "Harmonics", false }, { 57, "Output", true } }
        },
        {
            "Source Audio Atlas Compressor (stage 13, digitalCompressor)",
            tc::ToneChain::Block::digitalCompressor,
            { { 58, 22.0f }, { 59, 10.0f }, { 60, 5.0f }, { 61, 10.0f },
              { 62, 0.0f }, { 63, 50.0f }, { 64, 25.0f }, { 65, 0.0f } },
            { { 58, "Reduction", false }, { 59, "Response", false }, { 60, "Return", false },
              { 61, "Ahead", false }, { 62, "Hold", false }, { 63, "Detector", false },
              { 64, "Transient Keep", false }, { 65, "Output Guard", false } }
        },
        {
            "Empress Effects Compressor MkII (stage 7, studioCompressor)",
            tc::ToneChain::Block::studioCompressor,
            { { 40, 50.0f }, { 41, 18.0f }, { 42, 15.0f }, { 43, 11.0f },
              { 44, 33.0f }, { 45, 50.0f }, { 84, 13.0f } },
            { { 40, "Threshold", false }, { 41, "Ratio", false }, { 42, "Attack", false },
              { 43, "Release", false }, { 44, "Knee", false }, { 45, "Makeup Gain", true },
              { 84, "Sidechain HPF", false } }
        },
        {
            "BOSS NS-2 Noise Suppressor (stage 14, utilityGate)",
            tc::ToneChain::Block::utilityGate,
            { { 66, 70.0f }, { 67, 1.0f }, { 68, 16.0f }, { 69, 15.0f }, { 70, 25.0f }, { 71, 30.0f } },
            { { 66, "Threshold", false }, { 67, "Attack", false }, { 68, "Decay", false },
              { 69, "Release", false }, { 70, "Floor", false }, { 71, "Softness", false } }
        },
        {
            "TC Electronic Sentry Noise Gate (stage 15, adaptiveGate)",
            tc::ToneChain::Block::adaptiveGate,
            { { 72, 60.0f }, { 73, 50.0f }, { 74, 12.0f }, { 75, 16.0f }, { 76, 13.0f }, { 77, 60.0f } },
            { { 73, "Sensitivity", false }, { 77, "Noise Learn", false }, { 74, "Adapt Speed", false },
              { 72, "Threshold", false }, { 75, "Hold", false }, { 76, "Release", false } }
        },
        {
            "Fortin Zuul Noise Gate (stage 16, sidechainGate)",
            tc::ToneChain::Block::sidechainGate,
            { { 78, 60.0f }, { 79, 50.0f }, { 80, 0.0f }, { 81, 35.0f }, { 82, 1.0f }, { 83, 12.0f } },
            { { 78, "Threshold", false }, { 79, "Sidechain Source", false }, { 80, "Detector", false },
              { 81, "Sidechain Filter", false }, { 82, "Attack", false }, { 83, "Release", false } }
        }
    };

    for (const Pedal& pedal : pedals)
        testPedal (pedal, input);

    std::printf ("\n=== Dynamics model comparison ===\n");
    std::vector<Result> results;
    results.reserve (pedals.size());
    for (const Pedal& pedal : pedals)
        results.push_back (render (pedal.block, pedal.base, input));

    for (size_t a = 0; a < pedals.size(); ++a)
    {
        for (size_t b = a + 1; b < pedals.size(); ++b)
        {
            const double difference = differenceRatio (results[a].left, results[b].left);
            std::printf ("  Difference %s / %s: %.2f%%\n", pedals[a].name, pedals[b].name, difference * 100.0);
            if (difference < 0.01)
            {
                std::printf ("  [FAIL: two dynamics pedals produce the same response]\n");
                ++failures;
            }
        }
    }

    std::printf ("\n%s (%d failures)\n", failures == 0 ? "DYNAMICS PASS" : "DYNAMICS FAIL", failures);
    return failures == 0 ? 0 : 1;
}
