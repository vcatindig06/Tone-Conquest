/* Tone Conquest engine — Phase 1: a real audio device.
 *
 * tc_engine_start() opens the default output device through JUCE's
 * AudioDeviceManager and adds one audio callback. The callback writes silence
 * for now: the default tone arrives in Phase 2. Phase 1 proves that Start opens
 * a device, the callback runs on the audio thread, and Stop closes the device.
 */

#include "tc_api.h"

#include <juce_audio_devices/juce_audio_devices.h>
#include <juce_dsp/juce_dsp.h>

#include <memory>
#include <mutex>

namespace
{
    /* One lock for every piece of state below. It is held only on the caller
     * (UI) thread, never in the audio callback. */
    std::mutex& stateLock()
    {
        static std::mutex lock;
        return lock;
    }

    std::unique_ptr<juce::AudioDeviceManager>& deviceManager()
    {
        static std::unique_ptr<juce::AudioDeviceManager> manager;
        return manager;
    }

    juce::String& deviceName()
    {
        static juce::String name;
        return name;
    }

    int& deviceSampleRate()
    {
        static int rate = 0;
        return rate;
    }

    bool& engineRunning()
    {
        static bool running = false;
        return running;
    }

    /* The audio callback. Release 1 has no DSP yet, so it writes silence. The
     * buffer is always cleared, because the device reuses it between blocks. */
    class SilentOutput final : public juce::AudioIODeviceCallback
    {
    public:
        void audioDeviceIOCallbackWithContext (const float* const* /*inputChannelData*/,
                                               int /*numInputChannels*/,
                                               float* const* outputChannelData,
                                               int numOutputChannels,
                                               int numSamples,
                                               const juce::AudioIODeviceCallbackContext&) override
        {
            for (int channel = 0; channel < numOutputChannels; ++channel)
                if (outputChannelData[channel] != nullptr)
                    juce::FloatVectorOperations::clear (outputChannelData[channel], numSamples);
        }

        void audioDeviceAboutToStart (juce::AudioIODevice*) override {}
        void audioDeviceStopped() override {}
    };

    SilentOutput outputCallback;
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
        const std::lock_guard<std::mutex> lock (stateLock());

        if (engineRunning())
            return 0;

        /* JUCE checks that device calls run on its message thread. The thread
         * that creates the MessageManager becomes that thread, so the UI
         * (platform channel) thread takes the part. It is created once and kept
         * for the life of the process. */
        juce::MessageManager::getInstance();

        auto manager = std::make_unique<juce::AudioDeviceManager>();

        /* Two output channels, no input. Release 1 plays through the USB
         * interface; capture is not part of the rig yet.
         * selectDefaultDeviceOnFailure lets JUCE fall back to the device the
         * system reports as default. */
        const juce::String error = manager->initialise (0, 2, nullptr, true);
        auto* device = manager->getCurrentAudioDevice();

        if (error.isNotEmpty() || device == nullptr || ! device->isOpen())
            return 1;

        deviceName() = device->getName();
        deviceSampleRate() = juce::roundToInt (device->getCurrentSampleRate());
        manager->addAudioCallback (&outputCallback);

        deviceManager() = std::move (manager);
        engineRunning() = true;
        return 0;
    }

    int tc_engine_stop(void)
    {
        std::unique_ptr<juce::AudioDeviceManager> manager;

        {
            const std::lock_guard<std::mutex> lock (stateLock());

            if (deviceManager() == nullptr)
            {
                engineRunning() = false;
                return 0;
            }

            manager = std::move (deviceManager());
            engineRunning() = false;
            deviceName().clear();
            deviceSampleRate() = 0;
        }

        /* Stop the device outside the lock. Closing it waits for the audio
         * thread to leave the callback. */
        manager->removeAudioCallback (&outputCallback);
        manager->closeAudioDevice();
        return 0;
    }

    int tc_engine_is_running(void)
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        return engineRunning() ? 1 : 0;
    }

    const char* tc_engine_audio_device_name(void)
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        return deviceName().toRawUTF8();
    }

    int tc_engine_audio_sample_rate(void)
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        return deviceSampleRate();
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
