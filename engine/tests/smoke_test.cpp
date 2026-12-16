// Host smoke test for the engine skeleton. Phase 0 only.
// The host build is the first proof that the engine compiles and links.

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

    if (tc_engine_start() != 0 || tc_engine_is_running() != 1)
    {
        std::printf("FAIL: engine did not start\n");
        ++failures;
    }

    if (tc_engine_stop() != 0 || tc_engine_is_running() != 0)
    {
        std::printf("FAIL: engine did not stop\n");
        ++failures;
    }

    std::printf("engine %s, JUCE %s, sample rate %d\n",
                tc_engine_version(), tc_engine_juce_version(), TC_SAMPLE_RATE);

    std::printf(failures == 0 ? "SMOKE PASS\n" : "SMOKE FAIL\n");
    return failures == 0 ? 0 : 1;
}
