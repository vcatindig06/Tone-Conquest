/* Host test for delay and reverb trails when the block is switched off. */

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
    constexpr float twoPi = 6.28318530717958647692f;
    constexpr float audibleThreshold = 0.001f;

    struct TrailResult
    {
        float activePeak = 0.0f;
        float tailPeak = 0.0f;
        bool finite = true;
    };

    std::vector<std::pair<int, float>> withDefaults (
        std::vector<std::pair<int, float>> parameters)
    {
        return parameters;
    }

    TrailResult renderTrail (tc::ToneChain::Block block,
                             const std::vector<std::pair<int, float>>& parameters)
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        const tc::ToneChain::Block order[] = { block };
        chain.setBlockOrder (order, 1);
        for (int i = 0; i < tc::ToneChain::blockCount; ++i)
            chain.setBypass (static_cast<tc::ToneChain::Block> (i), true);
        chain.setBypass (block, false);
        for (const auto& parameter : parameters)
            chain.setParameter (parameter.first, parameter.second);
        chain.reset();

        std::vector<float> input ((size_t) blockSize);
        std::vector<float> left ((size_t) blockSize);
        std::vector<float> right ((size_t) blockSize);
        TrailResult result;

        /* Feed a steady tone so the effect fills its delay or reverb line. */
        for (int b = 0; b < 100; ++b)
        {
            for (int i = 0; i < blockSize; ++i)
            {
                const double sample = (double) b * blockSize + i;
                input[(size_t) i] = 0.25f * std::sin (twoPi
                    * 440.0f * (float) (sample / sampleRate));
            }
            chain.process (input.data(), left.data(), right.data(), blockSize);
            for (float value : left)
            {
                if (! std::isfinite (value))
                    result.finite = false;
                result.activePeak = std::max (result.activePeak, std::fabs (value));
            }
        }

        /* Switch the block off and feed silence. The dry signal is gone, so
         * any remaining output must come from the ringing tail. */
        chain.setBypass (block, true);
        std::fill (input.begin(), input.end(), 0.0f);
        for (int b = 0; b < 100; ++b)
        {
            chain.process (input.data(), left.data(), right.data(), blockSize);
            if (b < 4)
                continue;
            for (float value : left)
            {
                if (! std::isfinite (value))
                    result.finite = false;
                result.tailPeak = std::max (result.tailPeak, std::fabs (value));
            }
        }
        return result;
    }

    int failures = 0;

    bool require (bool condition, const char* message)
    {
        if (! condition)
        {
            std::printf ("  [FAIL: %s]\n", message);
            ++failures;
        }
        return condition;
    }

    void testTrail (const char* name, tc::ToneChain::Block block,
                    const std::vector<std::pair<int, float>>& parameters)
    {
        std::printf ("\n=== %s ===\n", name);
        const TrailResult result = renderTrail (block, parameters);
        std::printf ("  active peak %.4f, bypass tail peak %.4f\n",
                     (double) result.activePeak, (double) result.tailPeak);
        if (! require (result.finite, "output is finite")
            || ! require (result.activePeak > 0.01f, "block is audible while on")
            || ! require (result.tailPeak > audibleThreshold,
                          "tail stays audible after the block is switched off"))
            return;
    }
}

int main()
{
    testTrail ("Boss DD-8 Digital Delay (stage 9, delay)",
               tc::ToneChain::Block::delay,
               withDefaults ({ { 273, 50.0f }, { 274, 70.0f },
                               { 279, 10.0f }, { 283, 100.0f } }));

    testTrail ("Strymon BigSky Hall (stage 32, reverbHall)",
               tc::ToneChain::Block::reverbHall,
               withDefaults ({ { 226, 80.0f }, { 232, 50.0f } }));

    testTrail ("Reverse Delay (stage 84, reverseDelay)",
               tc::ToneChain::Block::reverseDelay,
               withDefaults ({ { 494, 50.0f }, { 495, 40.0f }, { 496, 70.0f },
                               { 497, 0.0f }, { 498, 50.0f }, { 499, 50.0f },
                               { 500, 50.0f }, { 501, 100.0f } }));

    testTrail ("Granular Delay (stage 85, granularDelay)",
               tc::ToneChain::Block::granularDelay,
               withDefaults ({ { 502, 50.0f }, { 503, 50.0f }, { 504, 60.0f },
                               { 505, 20.0f }, { 506, 50.0f }, { 507, 50.0f },
                               { 508, 0.0f }, { 509, 0.0f } }));

    testTrail ("Room Reverb (stage 86, roomReverb)",
               tc::ToneChain::Block::roomReverb,
               withDefaults ({ { 510, 50.0f }, { 511, 80.0f }, { 512, 50.0f } }));

    std::printf ("\n%s (%d failures)\n",
                 failures == 0 ? "TRAILS PASS" : "TRAILS FAIL", failures);
    return failures == 0 ? 0 : 1;
}
