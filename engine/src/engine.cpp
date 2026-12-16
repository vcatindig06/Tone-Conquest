/* Tone Conquest engine — Phase 0 skeleton.
 *
 * The job of this file is to prove the toolchain: JUCE 9 compiles, the static
 * library links, and the C interface exports. No audio runs here yet.
 */

#include "tc_api.h"

#include <juce_dsp/juce_dsp.h>

#include <atomic>

namespace
{
    std::atomic<bool> running { false };
}

extern "C"
{
    const char* tc_engine_version(void)
    {
        return "0.1.0";
    }

    int tc_api_version(void)
    {
        return TC_API_VERSION;
    }

    int tc_engine_start(void)
    {
        running.store(true, std::memory_order_release);
        return 0;
    }

    int tc_engine_stop(void)
    {
        running.store(false, std::memory_order_release);
        return 0;
    }

    int tc_engine_is_running(void)
    {
        return running.load(std::memory_order_acquire) ? 1 : 0;
    }
}

/* Used by the host smoke test only. It touches JUCE so the linker cannot drop
 * the module and so a real DSP type is compiled in every build. */
extern "C" const char* tc_engine_juce_version(void)
{
    /* The string is owned here, so the pointer stays valid after the call. */
    static const juce::String version (juce::SystemStats::getJUCEVersion());
    return version.toRawUTF8();
}
