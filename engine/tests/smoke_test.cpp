// Host smoke test for the engine. Phase 1: the audio device path.
//
// The host build is the first proof that the engine compiles and links. It has
// no sound card on the build machines, so start may fail here. The test then
// checks that a failure leaves the engine stopped, and does not fail the run.

#include "tc_api.h"

#include <cstdio>
#include <cstring>

extern "C" const char* tc_engine_juce_version(void);

int main()
{
    int failures = 0;

    if (tc_api_version() != TC_API_VERSION)
    {
        std::printf("FAIL: api version %d, expected %d\n", tc_api_version(), TC_API_VERSION);
        ++failures;
    }

    if (std::strcmp(tc_engine_version(), "0.1.0") != 0)
    {
        std::printf("FAIL: engine version %s\n", tc_engine_version());
        ++failures;
    }

    if (tc_engine_is_running() != 0)
    {
        std::printf("FAIL: engine reports running before start\n");
        ++failures;
    }

    if (std::strlen(tc_engine_audio_device_name()) != 0)
    {
        std::printf("FAIL: engine names a device before start\n");
        ++failures;
    }

    if (tc_engine_audio_sample_rate() != 0)
    {
        std::printf("FAIL: engine reports a sample rate before start\n");
        ++failures;
    }

    if (tc_engine_input_channels() != 0)
    {
        std::printf("FAIL: engine reports %d input channels before start\n",
                    tc_engine_input_channels());
        ++failures;
    }

    if (tc_engine_set_tuner_output_muted(2) != 1)
    {
        std::printf("FAIL: tuner output mute accepts an invalid value\n");
        ++failures;
    }
    if (tc_engine_set_tuner_output_muted(1) != 0
        || tc_engine_set_tuner_output_muted(0) != 0)
    {
        std::printf("FAIL: tuner output mute cannot be turned on and off\n");
        ++failures;
    }

    {
        const int badSplit[] { 4 };
        const int badMix[] { 4 };
        const int types[] { 0 };
        const int stereo[] { 0 };
        const int mode[] { 0 };
        const int mute[] { 0 };
        const float balance[] { 50.0f };
        const float levelA[] { 50.0f };
        const float levelB[] { 50.0f };
        const float frequency[] { 50.0f };
        if (tc_engine_set_grid_splitter (badSplit, badMix, types, stereo, mode,
                                         mute, balance, levelA, levelB, frequency, 1) != 1)
        {
            std::printf("FAIL: splitter accepts a mixer boundary before the split\n");
            ++failures;
        }
        const int goodSplit[] { 4 };
        const int goodMix[] { 6 };
        if (tc_engine_set_grid_splitter (goodSplit, goodMix, types, stereo, mode,
                                         mute, balance, levelA, levelB, frequency, 1) != 0)
        {
            std::printf("FAIL: splitter rejects valid boundaries\n");
            ++failures;
        }
    }

    const int started = tc_engine_start();
    const int running = tc_engine_is_running();

    if (started == 0)
    {
        if (running != 1)
        {
            std::printf("FAIL: start reported success but the engine is stopped\n");
            ++failures;
        }

        if (std::strlen(tc_engine_audio_device_name()) == 0)
        {
            std::printf("FAIL: engine started but names no audio device\n");
            ++failures;
        }

        if (tc_engine_audio_sample_rate() <= 0)
        {
            std::printf("FAIL: engine started but reports sample rate %d\n",
                        tc_engine_audio_sample_rate());
            ++failures;
        }

        std::printf("audio device: %s at %d Hz, %d input channel(s)\n",
                    tc_engine_audio_device_name(), tc_engine_audio_sample_rate(),
                    tc_engine_input_channels());
    }
    else
    {
        if (running != 0)
        {
            std::printf("FAIL: start failed but the engine reports running\n");
            ++failures;
        }

        std::printf("audio device: none on this machine, start reported failure\n");
    }

    if (tc_engine_stop() != 0 || tc_engine_is_running() != 0)
    {
        std::printf("FAIL: engine did not stop\n");
        ++failures;
    }

    if (tc_engine_audio_sample_rate() != 0)
    {
        std::printf("FAIL: sample rate left set after stop\n");
        ++failures;
    }

    if (tc_engine_input_channels() != 0)
    {
        std::printf("FAIL: input channels left set after stop\n");
        ++failures;
    }

    std::printf("engine %s, JUCE %s, sample rate %d\n",
                tc_engine_version(), tc_engine_juce_version(), TC_SAMPLE_RATE);

    std::printf(failures == 0 ? "SMOKE PASS\n" : "SMOKE FAIL\n");
    return failures == 0 ? 0 : 1;
}
