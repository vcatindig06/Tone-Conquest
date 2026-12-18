#include "tools/audio_tools.h"

#include <array>
#include <cmath>
#include <cstdio>

namespace
{
    bool require(bool condition, const char* message)
    {
        if (!condition)
            std::fprintf(stderr, "FAIL: %s\n", message);
        return condition;
    }
}

int main()
{
    constexpr double sampleRate = 48000.0;
    constexpr double pi = 3.14159265358979323846;
    tc::GuitarTuner tuner;
    tuner.prepare(sampleRate);
    tuner.setEnabled(true);

    std::array<float, 256> input {};
    for (int block = 0; block < 24; ++block)
    {
        for (int i = 0; i < static_cast<int>(input.size()); ++i)
        {
            const auto sample = static_cast<double>(block * input.size() + i);
            input[static_cast<std::size_t>(i)] = 0.5f * static_cast<float>(
                std::sin(2.0 * pi * 440.0 * sample / sampleRate));
        }
        tuner.process(input.data(), static_cast<int>(input.size()));
    }

    const float detected = tuner.frequencyHz();
    if (!require(detected > 435.0f && detected < 445.0f,
                 "tuner detects a 440 Hz A4 input within five hertz"))
        return 1;

    tuner.setEnabled(false);
    if (!require(tuner.frequencyHz() == 0.0f, "disabled tuner returns no pitch"))
        return 1;

    tc::Metronome metronome;
    metronome.prepare(sampleRate);
    metronome.set(120.0f, 0.25f, true);

    constexpr int frames = 48000;
    std::array<float, frames> left {};
    std::array<float, frames> right {};
    metronome.process(left.data(), right.data(), frames, true);

    int nonZero = 0;
    bool stereoMatched = true;
    for (int i = 0; i < frames; ++i)
    {
        if (std::abs(left[static_cast<std::size_t>(i)]) > 1.0e-5f)
            ++nonZero;
        if (std::abs(left[static_cast<std::size_t>(i)] -
                     right[static_cast<std::size_t>(i)]) > 1.0e-6f)
            stereoMatched = false;
    }

    if (!require(metronome.beatCount() == 2,
                 "120 BPM produces two beats over one second")
        || !require(nonZero > 100, "metronome renders an audible click envelope")
        || !require(stereoMatched, "metronome clicks are linked in stereo"))
        return 1;

    metronome.set(120.0f, 0.25f, false);
    left.fill(0.0f);
    right.fill(0.0f);
    metronome.process(left.data(), right.data(), frames, true);
    for (int i = 0; i < frames; ++i)
    {
        if (left[static_cast<std::size_t>(i)] != 0.0f ||
            right[static_cast<std::size_t>(i)] != 0.0f)
        {
            std::fprintf(stderr, "FAIL: disabled metronome is silent\n");
            return 1;
        }
    }

    std::puts("TOOLS PASS");
    return 0;
}
