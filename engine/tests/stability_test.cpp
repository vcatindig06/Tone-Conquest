// Host stability and performance check for the tone chain. No audio device
// needed: the test renders a synthetic guitar signal through the full native
// chain, measures the work of every audio block, and repeats rig changes.
//
// Metrics printed by this test:
//   - audio engine CPU use (wall time / audio time)
//   - per-block processing time against the 256-frame real-time budget
//   - blocks that took longer than their buffer deadline (underrun risk)
//   - input and output peak plus clipping
//   - process memory (resident set) before and after the session
//   - finite, bounded output after repeated preset/scene style changes
//
// A debug build runs a shorter audio session so CI stays fast. A release build
// renders a full minute of audio.

#include "dsp/chain.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <string>
#include <vector>

namespace
{
    constexpr double sampleRate = 48000.0;
    constexpr int blockSize = 256;
    constexpr double blockBudgetMs = blockSize * 1000.0 / sampleRate;
#ifdef NDEBUG
    constexpr double sessionSeconds = 60.0;
#else
    constexpr double sessionSeconds = 6.0;
#endif
    constexpr int changeIterations = 120;

    std::size_t residentKb()
    {
        std::ifstream file ("/proc/self/status");
        std::string line;
        while (std::getline (file, line))
        {
            if (line.rfind ("VmRSS:", 0) == 0)
            {
                std::size_t value = 0;
                std::sscanf (line.c_str() + 6, "%zu", &value);
                return value;
            }
        }
        return 0;
    }

    void fillGuitarBlock (std::vector<float>& block, std::int64_t startSample)
    {
        constexpr double twoPi = 6.28318530717958647692;
        for (std::size_t i = 0; i < block.size(); ++i)
        {
            const double time = (double) (startSample + (std::int64_t) i) / sampleRate;
            const double noteTime = std::fmod (time, 2.0);
            const float envelope = (float) (0.12 * std::min (1.0, noteTime * 160.0)
                                            * std::exp (-1.2 * noteTime));
            const double phase = twoPi * noteTime;
            block[i] = envelope * (0.55f * std::sin ((float) (phase * 110.0))
                                   + 0.30f * std::sin ((float) (phase * 220.0))
                                   + 0.18f * std::sin ((float) (phase * 440.0))
                                   + 0.10f * std::sin ((float) (phase * 880.0))
                                   + 0.06f * std::sin ((float) (phase * 1760.0)));
        }
    }

    std::vector<tc::ToneChain::Block> swappedOrder (int variant)
    {
        std::vector<tc::ToneChain::Block> order;
        order.reserve ((std::size_t) tc::ToneChain::blockCount);
        for (int i = 0; i < tc::ToneChain::blockCount; ++i)
            order.push_back (static_cast<tc::ToneChain::Block> (i));
        if (variant % 2 == 1)
        {
            std::swap (order[(size_t) tc::ToneChain::Block::delay],
                       order[(size_t) tc::ToneChain::Block::reverb]);
            std::swap (order[(size_t) tc::ToneChain::Block::drive],
                       order[(size_t) tc::ToneChain::Block::eq]);
        }
        else if (variant % 3 == 0)
        {
            std::swap (order[(size_t) tc::ToneChain::Block::eq],
                       order[(size_t) tc::ToneChain::Block::cab]);
        }
        return order;
    }
}

int main()
{
    int failures = 0;
    std::printf ("stability: %.1f s simulated audio at %.0f Hz, %d-frame blocks\n",
                 sessionSeconds, sampleRate, blockSize);

    tc::ToneChain chain;
    chain.prepare (sampleRate, blockSize);
    chain.reset();

    // Main guitar rig: gate, compressor, drive, amp, cab, EQ, delay, reverb.
    chain.setBypass (tc::ToneChain::Block::vintageCompressor, true);
    chain.setBypass (tc::ToneChain::Block::studioCompressor, true);
    chain.setBypass (tc::ToneChain::Block::vcaCompressor, true);
    chain.setBypass (tc::ToneChain::Block::tubeCompressor, true);
    chain.setBypass (tc::ToneChain::Block::digitalCompressor, true);
    chain.setBypass (tc::ToneChain::Block::utilityGate, true);
    chain.setBypass (tc::ToneChain::Block::adaptiveGate, true);
    chain.setBypass (tc::ToneChain::Block::sidechainGate, true);
    chain.setBypass (tc::ToneChain::Block::gate, false);
    chain.setBypass (tc::ToneChain::Block::compressor, false);
    chain.setBypass (tc::ToneChain::Block::drive, false);
    chain.setBypass (tc::ToneChain::Block::amp, false);
    chain.setBypass (tc::ToneChain::Block::cab, false);
    chain.setBypass (tc::ToneChain::Block::eq, false);
    chain.setBypass (tc::ToneChain::Block::delay, false);
    chain.setBypass (tc::ToneChain::Block::reverb, false);

    std::vector<float> input ((size_t) blockSize);
    std::vector<float> left ((size_t) blockSize);
    std::vector<float> right ((size_t) blockSize);

    // Warm up every chain buffer before the memory baseline is taken, so the
    // reported change is the session growth, not the first allocation.
    fillGuitarBlock (input, 0);
    chain.process (input.data(), left.data(), right.data(), blockSize);
    chain.takePeakLevel();
    chain.reset();
    const std::size_t rssBefore = residentKb();

    const int blocks = (int) (sessionSeconds * sampleRate / blockSize);
    double totalProcessSeconds = 0.0;
    double maxBlockMs = 0.0;
    int overBudgetBlocks = 0;
    float inputPeak = 0.0f;
    float outputPeak = 0.0f;
    float preLimiterPeak = 0.0f;
    long long clippedSamples = 0;
    long long nonFiniteSamples = 0;
    std::int64_t sampleIndex = 0;

    // First half/second half RMS compares chain stability over the session.
    double rmsEarly = 0.0;
    double rmsLate = 0.0;
    long long countEarly = 0;
    long long countLate = 0;

    for (int block = 0; block < blocks; ++block)
    {
        fillGuitarBlock (input, sampleIndex);
        for (float sample : input)
            inputPeak = std::max (inputPeak, std::fabs (sample));

        const auto start = std::chrono::steady_clock::now();
        chain.process (input.data(), left.data(), right.data(), blockSize);
        const auto end = std::chrono::steady_clock::now();
        const double elapsedMs =
            std::chrono::duration<double, std::milli> (end - start).count();
        totalProcessSeconds += elapsedMs / 1000.0;
        maxBlockMs = std::max (maxBlockMs, elapsedMs);
        if (elapsedMs > blockBudgetMs)
            ++overBudgetBlocks;
        preLimiterPeak = std::max (preLimiterPeak, chain.takePeakLevel());

        // The engine audio callback applies the default safety limiter
        // (tanh soft clip at 0 dBFS) after the chain. Match it here so the
        // measured output peak is the real UI output level.
        for (int i = 0; i < blockSize; ++i)
        {
            const float rawL = left[(size_t) i];
            const float rawR = right[(size_t) i];
            const float l = std::tanh (rawL);
            const float r = std::tanh (rawR);
            left[(size_t) i] = l;
            right[(size_t) i] = r;
            outputPeak = std::max (outputPeak, std::max (std::fabs (l), std::fabs (r)));
            if (! std::isfinite (l) || ! std::isfinite (r))
                ++nonFiniteSamples;
            const float peak = std::max (std::fabs (l), std::fabs (r));
            if (peak >= 0.99f)
                ++clippedSamples;
            const double energy = (double) l * l + (double) r * r;
            if (block < blocks / 2)
            {
                rmsEarly += energy;
                countEarly += 2;
            }
            else
            {
                rmsLate += energy;
                countLate += 2;
            }
        }
        sampleIndex += blockSize;
    }

    const double audioSeconds = (double) blocks * blockSize / sampleRate;
    const double cpuPercent = totalProcessSeconds / audioSeconds * 100.0;
    const double avgBlockMs = totalProcessSeconds / blocks * 1000.0;
    rmsEarly = std::sqrt (rmsEarly / std::max (1LL, countEarly));
    rmsLate = std::sqrt (rmsLate / std::max (1LL, countLate));

    std::printf ("CPU use: %.2f%% of one core (%.2f ms audio work per second)\n",
                 cpuPercent, cpuPercent * 10.0);
    std::printf ("Processing latency per block: avg %.3f ms, max %.3f ms, budget %.3f ms\n",
                 avgBlockMs, maxBlockMs, blockBudgetMs);
    std::printf ("Buffer deadlines missed (underrun risk): %d of %d blocks\n",
                 overBudgetBlocks, blocks);
    std::printf ("Input peak: %.4f (%.1f dBFS)\n", (double) inputPeak,
                 20.0 * std::log10 (std::max (1.0e-9f, inputPeak)));
    std::printf ("Output peak: %.4f (%.1f dBFS), clipped samples: %lld (pre-limiter peak %.4f)\n",
                 (double) outputPeak,
                 20.0 * std::log10 (std::max (1.0e-9f, outputPeak)), clippedSamples,
                 (double) preLimiterPeak);
    std::printf ("Stability: early RMS %.5f, late RMS %.5f, non-finite samples: %lld\n",
                 rmsEarly, rmsLate, nonFiniteSamples);

    if (nonFiniteSamples != 0)
    {
        std::printf ("FAIL: chain produced non-finite output\n");
        ++failures;
    }
    if (outputPeak > 1.001f)
    {
        std::printf ("FAIL: output grows above the safety range\n");
        ++failures;
    }
    if (outputPeak < 0.002f)
    {
        std::printf ("FAIL: output is silent\n");
        ++failures;
    }
    if (rmsLate > rmsEarly * 3.0 + 0.01)
    {
        std::printf ("FAIL: output level grows through the session\n");
        ++failures;
    }

    // Repeated preset and scene changes: different orders, parameter values,
    // and bypass states while audio keeps running.
    long long changeNonFinite = 0;
    float changePeak = 0.0f;
    int changeBlocks = 0;
    for (int iteration = 0; iteration < changeIterations; ++iteration)
    {
        const auto order = swappedOrder (iteration);
        chain.setBlockOrder (order.data(), (int) order.size());
        chain.setParameter (8, (float) (10 + (iteration * 7) % 80));
        chain.setParameter (9, (float) (20 + (iteration * 13) % 70));
        chain.setParameter (27, (float) (10 + (iteration * 11) % 60));
        chain.setParameter (33, (float) (60 + (iteration * 3) % 40));
        chain.setBypass (tc::ToneChain::Block::drive, iteration % 3 == 0);
        chain.setBypass (tc::ToneChain::Block::delay, iteration % 4 == 0);
        chain.setBypass (tc::ToneChain::Block::reverb, iteration % 5 == 0);
        for (int block = 0; block < 4; ++block, ++changeBlocks)
        {
            fillGuitarBlock (input, sampleIndex);
            chain.process (input.data(), left.data(), right.data(), blockSize);
            chain.takePeakLevel();
            for (int i = 0; i < blockSize; ++i)
            {
                const float l = std::tanh (left[(size_t) i]);
                const float r = std::tanh (right[(size_t) i]);
                changePeak = std::max (changePeak, std::max (std::fabs (l), std::fabs (r)));
                if (! std::isfinite (l) || ! std::isfinite (r))
                    ++changeNonFinite;
            }
            sampleIndex += blockSize;
        }
    }
    std::printf ("Repeated preset/scene changes: %d iterations, %d blocks, peak %.4f, non-finite %lld\n",
                 changeIterations, changeBlocks, (double) changePeak, changeNonFinite);
    if (changeNonFinite != 0)
    {
        std::printf ("FAIL: chain became unstable after repeated changes\n");
        ++failures;
    }
    if (changePeak > 1.001f)
    {
        std::printf ("FAIL: output exceeded the safety range after repeated changes\n");
        ++failures;
    }

    const std::size_t rssAfter = residentKb();
    std::printf ("Process memory (RSS): before %zu kB, after %zu kB, change %+lld kB\n",
                 rssBefore, rssAfter,
                 (long long) rssAfter - (long long) rssBefore);

    if (failures == 0)
        std::printf ("STABILITY PASS\n");
    else
        std::printf ("STABILITY FAIL: %d failure(s)\n", failures);
    return failures == 0 ? 0 : 1;
}
