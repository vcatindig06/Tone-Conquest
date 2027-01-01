// Host check for the loopback probe math. No audio device is needed.

#include "audio/loopback_probe.h"

#include <cmath>
#include <cstdio>
#include <vector>

namespace
{
    bool require (bool condition, const char* message)
    {
        if (! condition)
            std::fprintf (stderr, "FAIL: %s\n", message);
        return condition;
    }
}

int main()
{
    constexpr double sampleRate = 48000.0;
    tc::LoopbackProbe probe;
    tc::LoopbackProbe::fill (probe.samples, sampleRate);

    int failures = 0;
    for (const int expectedLag : { 512, 1024 })
    {
        std::vector<float> capture (24000, 0.0f);
        constexpr double twoPi = 6.28318530717958647692;

        /* Captured chirp with a small attenuated tail, like a real loopback. */
        for (int i = 0; i < tc::LoopbackProbe::length; ++i)
        {
            const int index = expectedLag + i;
            if (index < (int) capture.size())
                capture[(size_t) index] = probe.samples[(size_t) i] * 0.6f;
        }
        /* Add a little noise so the correlation is not exact. */
        for (size_t i = 0; i < capture.size(); ++i)
            capture[i] += (float) (0.001 * std::sin (twoPi * 31.0 * (double) i / sampleRate));

        int lag = 0;
        double latencyMs = 0.0;
        double confidence = 0.0;
        const bool found = tc::LoopbackProbe::measure (
            probe.samples, capture.data(), (int) capture.size(), sampleRate,
            lag, latencyMs, confidence);

        if (! require (found, "loopback probe finds a delayed chirp"))
            ++failures;
        else
        {
            if (! require (std::abs (lag - expectedLag) <= 1,
                           "loopback probe reports the expected lag"))
                ++failures;
            const double expectedMs = (double) expectedLag * 1000.0 / sampleRate;
            if (! require (std::fabs (latencyMs - expectedMs) < 0.1,
                           "loopback probe converts lag to milliseconds"))
                ++failures;
            if (! require (confidence > 0.8, "loopback probe reports strong confidence"))
                ++failures;
        }
    }

    /* Silence and noise must not look like a loopback signal. */
    {
        std::vector<float> silence (24000, 0.0f);
        int lag = 0;
        double latencyMs = 0.0;
        double confidence = 0.0;
        if (! require (! tc::LoopbackProbe::measure (
                           probe.samples, silence.data(), (int) silence.size(), sampleRate,
                           lag, latencyMs, confidence),
                       "loopback probe rejects silence"))
            ++failures;

        std::vector<float> noise (24000, 0.0f);
        unsigned int state = 0x12345678u;
        for (float& sample : noise)
        {
            state = state * 1664525u + 1013904223u;
            sample = (float) ((int) (state >> 8) / 8388608.0 - 1.0) * 0.2f;
        }
        if (! require (! tc::LoopbackProbe::measure (
                           probe.samples, noise.data(), (int) noise.size(), sampleRate,
                           lag, latencyMs, confidence),
                       "loopback probe rejects noise"))
            ++failures;
    }

    std::printf (failures == 0 ? "LOOPBACK PASS\n" : "LOOPBACK FAIL\n");
    return failures == 0 ? 0 : 1;
}
