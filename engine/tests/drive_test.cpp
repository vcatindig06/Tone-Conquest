/* Host test for the drive pedal blocks.
 *
 * Each drive block is isolated and fed the same four-tone signal. For every
 * control the test renders a low and a high setting and checks that the output
 * changes. Output controls must also raise the RMS level. Every pedal must
 * make sound, stay finite and differ from the other pedals.
 */

#include "dsp/chain.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <utility>
#include <vector>

namespace
{
    constexpr double sampleRate = 48000.0;
    constexpr int blockSize = 256;
    constexpr int renderBlocks = 200;
    constexpr int settleBlocks = 64;
    constexpr int sampleCount = renderBlocks * blockSize;
    constexpr int settleSample = settleBlocks * blockSize;
    constexpr int toneCount = 4;
    constexpr double toneHz[toneCount] = { 100.0, 400.0, 5000.0, 9000.0 };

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
        for (int i = 0; i < sampleCount; ++i)
        {
            const double t = (double) i / sampleRate;
            double value = 0.0;
            for (int tone = 0; tone < toneCount; ++tone)
                value += 0.030 * std::sin (twoPi * toneHz[tone] * t);
            input[(size_t) i] = (float) value;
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
            "Ibanez Tube Screamer TS808 (stage 4, drive)",
            tc::ToneChain::Block::drive,
            { { 8, 40.0f }, { 9, 50.0f }, { 10, 50.0f }, { 134, 50.0f } },
            { { 8, "Drive", false }, { 9, "Tone", false }, { 10, "Level", true }, { 134, "Mid Push", false } }
        },
        {
            "Klon Centaur (stage 23, goldDrive)",
            tc::ToneChain::Block::goldDrive,
            { { 135, 40.0f }, { 136, 50.0f }, { 137, 50.0f }, { 138, 50.0f }, { 139, 50.0f } },
            { { 135, "Gain", false }, { 136, "Treble", false }, { 137, "Output", true },
              { 138, "Clean Blend", false }, { 139, "Headroom", false } }
        },
        {
            "Paul Cochrane Timmy Overdrive (stage 24, timmyDrive)",
            tc::ToneChain::Block::timmyDrive,
            { { 140, 40.0f }, { 141, 50.0f }, { 142, 50.0f }, { 143, 50.0f }, { 144, 50.0f } },
            { { 140, "Drive", false }, { 141, "Tone", false }, { 142, "Presence", false },
              { 143, "Clipping", false }, { 144, "Level", true } }
        },
        {
            "Pro Co RAT 2 (stage 25, ratDrive)",
            tc::ToneChain::Block::ratDrive,
            { { 145, 40.0f }, { 146, 50.0f }, { 147, 50.0f }, { 148, 50.0f } },
            { { 145, "Distortion", false }, { 146, "Filter", false }, { 147, "Volume", true },
              { 148, "Clipping", false } }
        },
        {
            "Dallas Arbiter Fuzz Face (stage 26, vintageFuzzDrive)",
            tc::ToneChain::Block::vintageFuzzDrive,
            { { 149, 60.0f }, { 150, 50.0f }, { 151, 50.0f }, { 152, 50.0f }, { 153, 30.0f } },
            { { 149, "Fuzz", false }, { 150, "Tone", false }, { 151, "Volume", true },
              { 152, "Bias", false }, { 153, "Cleanup", false } }
        },
        {
            "Electro-Harmonix Big Muff Pi (stage 27, sustainFuzzDrive)",
            tc::ToneChain::Block::sustainFuzzDrive,
            { { 154, 50.0f }, { 155, 50.0f }, { 156, 50.0f }, { 157, 50.0f }, { 158, 50.0f } },
            { { 154, "Sustain", false }, { 155, "Tone", false }, { 156, "Compression", false },
              { 157, "Texture", false }, { 158, "Level", true } }
        },
        {
            "Xotic RC Booster (stage 28, cleanBoosterDrive)",
            tc::ToneChain::Block::cleanBoosterDrive,
            { { 159, 40.0f }, { 160, 50.0f }, { 161, 50.0f }, { 162, 50.0f }, { 163, 50.0f } },
            { { 159, "Boost", false }, { 160, "Bass", false }, { 161, "Treble", false },
              { 162, "Headroom", false }, { 163, "Output", true } }
        }
    };

    for (const Pedal& pedal : pedals)
        testPedal (pedal, input);

    std::printf ("\n=== Drive model comparison ===\n");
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
                std::printf ("  [FAIL: two drive pedals produce the same response]\n");
                ++failures;
            }
        }
    }

    std::printf ("\n%s (%d failures)\n", failures == 0 ? "DRIVE PASS" : "DRIVE FAIL", failures);
    return failures == 0 ? 0 : 1;
}
