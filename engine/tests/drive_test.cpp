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
        double peak = 0.0;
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
        for (int i = 0; i < sampleCount; ++i)
        {
            const float value = result.left[(size_t) i];
            if (! std::isfinite (value))
                result.finite = false;
            result.peak = std::max (result.peak, (double) std::abs (value));
            if (i >= settleSample)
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
        int toneDirection; // +1: higher control lifts the high end, -1: higher control darkens it, 0: not a tone control
    };

    struct ToneBalance
    {
        double high = 0.0;
        double low = 0.0;
        double ratio() const { return high / std::max (1e-12, low); }
    };

    // Measure the energy of the 5 kHz and 9 kHz input tones against the 100 Hz
    // and 400 Hz tones after the pedal has settled.
    ToneBalance toneBalance (const std::vector<float>& samples)
    {
        const int count = sampleCount - settleSample;
        auto magnitudeSquared = [&] (double frequency)
        {
            const double step = 2.0 * 3.14159265358979323846 * frequency / sampleRate;
            double real = 0.0;
            double imaginary = 0.0;
            for (int i = settleSample; i < sampleCount; ++i)
            {
                const double phase = step * (double) i;
                const double value = (double) samples[(size_t) i];
                real += value * std::cos (phase);
                imaginary += value * std::sin (phase);
            }
            return (real * real + imaginary * imaginary) / ((double) count * (double) count);
        };
        ToneBalance balance;
        balance.high = magnitudeSquared (5000.0) + magnitudeSquared (9000.0);
        balance.low = magnitudeSquared (100.0) + magnitudeSquared (400.0);
        return balance;
    }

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
        std::printf ("  Base output: peak %.5f  RMS %.5f\n", base.peak, base.rms);
        if (base.peak >= 1.0)
        {
            std::printf ("  [FAIL: base output peak reaches full scale]\n");
            ++failures;
        }
        if (base.rms >= 0.85)
        {
            std::printf ("  [FAIL: base output RMS is too high]\n");
            ++failures;
        }

        // Worst-case settings must stay below full scale too.
        auto hotParameters = pedal.base;
        for (auto& parameter : hotParameters)
            parameter.second = 100.0f;
        const Result hot = render (pedal.block, hotParameters, input);
        std::printf ("  Hot output:  peak %.5f  RMS %.5f\n", hot.peak, hot.rms);
        if (hot.peak >= 1.0)
        {
            std::printf ("  [FAIL: hot output peak reaches full scale]\n");
            ++failures;
        }
        if (hot.rms >= 0.90)
        {
            std::printf ("  [FAIL: hot output RMS is too high]\n");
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

            std::printf ("  %-16s %5.1f -> %5.1f : change %6.2f%%  RMS %8.5f -> %8.5f  peak %8.5f -> %8.5f",
                         control.name, 20.0, 80.0, change * 100.0, low.rms, high.rms, low.peak, high.peak);

            bool failed = false;
            if (! low.finite || ! high.finite)
            {
                std::printf ("  [FAIL: non-finite output]");
                failed = true;
            }
            if (low.peak >= 1.0 || high.peak >= 1.0)
            {
                std::printf ("  [FAIL: output peak reaches full scale]");
                failed = true;
            }
            if (low.rms >= 0.85 || high.rms >= 0.85)
            {
                std::printf ("  [FAIL: output RMS is too high]");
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
            if (control.toneDirection != 0)
            {
                const double lowRatio = toneBalance (low.left).ratio();
                const double highRatio = toneBalance (high.left).ratio();
                const bool rises = highRatio > lowRatio * 1.05;
                const bool falls = highRatio < lowRatio * 0.95;
                std::printf ("  high/low %8.5f -> %8.5f", lowRatio, highRatio);
                if (control.toneDirection > 0 && ! rises)
                {
                    std::printf ("  [FAIL: high end did not rise]");
                    failed = true;
                }
                if (control.toneDirection < 0 && ! falls)
                {
                    std::printf ("  [FAIL: high end did not fall]");
                    failed = true;
                }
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
            { { 8, "Drive", false, 0 }, { 9, "Tone", false, 1 }, { 10, "Level", true, 0 }, { 134, "Mid Push", false, 0 } }
        },
        {
            "Klon Centaur (stage 23, goldDrive)",
            tc::ToneChain::Block::goldDrive,
            { { 135, 40.0f }, { 136, 50.0f }, { 137, 50.0f }, { 138, 50.0f }, { 139, 50.0f } },
            { { 135, "Gain", false, 0 }, { 136, "Treble", false, 1 }, { 137, "Output", true, 0 },
              { 138, "Clean Blend", false, 0 }, { 139, "Headroom", false, 0 } }
        },
        {
            "Paul Cochrane Timmy Overdrive (stage 24, timmyDrive)",
            tc::ToneChain::Block::timmyDrive,
            { { 140, 40.0f }, { 141, 50.0f }, { 142, 50.0f }, { 143, 50.0f }, { 144, 50.0f } },
            { { 140, "Drive", false, 0 }, { 141, "Tone", false, 1 }, { 142, "Presence", false, 1 },
              { 143, "Clipping", false, 0 }, { 144, "Level", true, 0 } }
        },
        {
            "Pro Co RAT 2 (stage 25, ratDrive)",
            tc::ToneChain::Block::ratDrive,
            { { 145, 40.0f }, { 146, 50.0f }, { 147, 50.0f }, { 148, 50.0f } },
            { { 145, "Distortion", false, 0 }, { 146, "Filter", false, -1 }, { 147, "Volume", true, 0 },
              { 148, "Clipping", false, 0 } }
        },
        {
            "Dallas Arbiter Fuzz Face (stage 26, vintageFuzzDrive)",
            tc::ToneChain::Block::vintageFuzzDrive,
            { { 149, 60.0f }, { 150, 50.0f }, { 151, 50.0f }, { 152, 50.0f }, { 153, 30.0f } },
            { { 149, "Fuzz", false, 0 }, { 150, "Tone", false, 1 }, { 151, "Volume", true, 0 },
              { 152, "Bias", false, 0 }, { 153, "Cleanup", false, 0 } }
        },
        {
            "Electro-Harmonix Big Muff Pi (stage 27, sustainFuzzDrive)",
            tc::ToneChain::Block::sustainFuzzDrive,
            { { 154, 50.0f }, { 155, 50.0f }, { 156, 50.0f }, { 157, 50.0f }, { 158, 50.0f } },
            { { 154, "Sustain", false, 0 }, { 155, "Tone", false, 1 }, { 156, "Compression", false, 0 },
              { 157, "Texture", false, 0 }, { 158, "Level", true, 0 } }
        },
        {
            "Xotic RC Booster (stage 28, cleanBoosterDrive)",
            tc::ToneChain::Block::cleanBoosterDrive,
            { { 159, 40.0f }, { 160, 50.0f }, { 161, 50.0f }, { 162, 50.0f }, { 163, 50.0f } },
            { { 159, "Boost", false, 0 }, { 160, "Bass", false, 0 }, { 161, "Treble", false, 1 },
              { 162, "Headroom", false, 0 }, { 163, "Output", true, 0 } }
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
