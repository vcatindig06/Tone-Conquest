/* Tone Conquest engine — the audio callback and the chain.
 *
 * tc_engine_start() opens the default device with two inputs and two outputs,
 * prepares the tone chain, and adds one audio callback. The guitar comes in on
 * an input channel and feeds the chain: input gain, gate, drive, amp, cab, EQ,
 * delay, reverb. By default the engine follows the loudest input, so a guitar
 * on either input of a USB interface is heard.
 *
 * When the device has no input, or the app cannot open one, the engine starts
 * with the output alone (tc_engine_start_output_only) and the chain plays its
 * built-in test tone, so Start still makes sound.
 */

#include "tc_api.h"
#include "dsp/chain.h"
#include "dsp/input_select.h"

#include <juce_audio_devices/juce_audio_devices.h>
#include <juce_dsp/juce_dsp.h>

#include <atomic>
#include <cmath>
#include <cstring>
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

    int& inputChannelCount()
    {
        static int channels = 0;
        return channels;
    }

    /* -1 follows the loudest input. Set from the UI thread, read on the audio
     * thread, hence the atomic. */
    std::atomic<int>& requestedInputChannel()
    {
        static std::atomic<int> channel { -1 };
        return channel;
    }

    /* The channel the callback is playing now, published for the UI. */
    std::atomic<int>& selectedInputChannel()
    {
        static std::atomic<int> channel { -1 };
        return channel;
    }

    /* The audio callback. The device block can be longer than the chain's
     * block size, so the callback cuts it into pieces of at most
     * ToneChain::maxBlockSize. Nothing here allocates. */
    class ToneChainOutput final : public juce::AudioIODeviceCallback
    {
    public:
        void audioDeviceIOCallbackWithContext (const float* const* inputChannelData,
                                               int numInputChannels,
                                               float* const* outputChannelData,
                                               int numOutputChannels,
                                               int numSamples,
                                               const juce::AudioIODeviceCallbackContext&) override
        {
            for (int channel = 0; channel < numOutputChannels; ++channel)
                if (outputChannelData[channel] != nullptr)
                    juce::FloatVectorOperations::clear (outputChannelData[channel], numSamples);

            if (numOutputChannels < 1 || outputChannelData[0] == nullptr)
                return;

            /* Pick the guitar's channel. A device with no input gives -1 here,
             * and the chain falls back to its test tone. */
            inputSelector.setChannel (requestedInputChannel().load (std::memory_order_relaxed));
            const int chosen = inputSelector.select (inputChannelData, numInputChannels, numSamples);
            selectedInputChannel().store (chosen, std::memory_order_relaxed);

            const float* source = chosen >= 0 ? inputChannelData[chosen] : nullptr;

            const bool hasRightChannel = numOutputChannels > 1 && outputChannelData[1] != nullptr;

            for (int done = 0; done < numSamples;)
            {
                const int chunk = juce::jmin (tc::ToneChain::maxBlockSize, numSamples - done);

                float* left = outputChannelData[0] + done;
                float* right = hasRightChannel ? outputChannelData[1] + done : rightScratch;

                chain.process (source != nullptr ? source + done : nullptr, left, right, chunk);
                done += chunk;
            }
        }

        void audioDeviceAboutToStart (juce::AudioIODevice*) override {}

        void audioDeviceStopped() override {}

        void prepare (double sampleRate)
        {
            chain.prepare (sampleRate, tc::ToneChain::maxBlockSize);
        }

        void reset()
        {
            chain.reset();
            inputSelector.reset();
        }

        void setBypass (int block, bool bypassed)
        {
            if (block >= 0 && block < 20)
                chain.setBypass (static_cast<tc::ToneChain::Block> (block), bypassed);
        }

        void setParameter (int parameter, float value)
        {
            chain.setParameter (parameter, value);
        }

        float takePeakLevel()
        {
            return chain.takePeakLevel();
        }

        float takeStudioGainReductionDb()
        {
            return chain.takeStudioGainReductionDb();
        }

        float gateGainReductionDb()
        {
            return chain.gateGainReductionDb();
        }

        bool loadNamModel (const char* path)
        {
            return chain.loadNamModel (path);
        }

        void unloadNamModel()
        {
            chain.unloadNamModel();
        }

        int namModelStatus() const
        {
            return chain.namModelStatus();
        }

        void copyNamModelName (char* destination, int capacity) const
        {
            chain.copyNamModelName (destination, capacity);
        }

        void copyNamModelError (char* destination, int capacity) const
        {
            chain.copyNamModelError (destination, capacity);
        }

    private:
        tc::ToneChain chain;
        tc::InputSelector inputSelector;
        float rightScratch[tc::ToneChain::maxBlockSize] {};
    };

    ToneChainOutput outputCallback;

    /* Opens the device and starts the callback. Call with stateLock held.
     * wantInput asks for the two inputs the USB interface gives. */
    int startEngine (bool wantInput)
    {
        if (engineRunning())
            return 0;

        /* JUCE checks that device calls run on its message thread. The thread
         * that creates the MessageManager becomes that thread, so the UI
         * (platform channel) thread takes the part. It is created once and kept
         * for the life of the process. */
        juce::MessageManager::getInstance();

        auto manager = std::make_unique<juce::AudioDeviceManager>();

        /* selectDefaultDeviceOnFailure lets JUCE fall back to the device the
         * system reports as default. */
        juce::String error = manager->initialise (wantInput ? 2 : 0, 2, nullptr, true);
        auto* device = manager->getCurrentAudioDevice();

        /* An input can fail to open on a device that only has outputs. The
         * output alone still opens, and the chain plays its test tone. */
        if (wantInput && (error.isNotEmpty() || device == nullptr || ! device->isOpen()))
        {
            manager = std::make_unique<juce::AudioDeviceManager>();
            error = manager->initialise (0, 2, nullptr, true);
            device = manager->getCurrentAudioDevice();
        }

        if (error.isNotEmpty() || device == nullptr || ! device->isOpen())
            return 1;

        deviceName() = device->getName();
        deviceSampleRate() = juce::roundToInt (device->getCurrentSampleRate());
        inputChannelCount() = device->getActiveInputChannels().countNumberOfSetBits();
        selectedInputChannel().store (-1, std::memory_order_relaxed);

        /* Build every buffer and impulse before the stream starts, on this
         * thread. The audio callback then only reads and writes memory it
         * already owns. */
        outputCallback.prepare (device->getCurrentSampleRate());
        outputCallback.reset();
        manager->addAudioCallback (&outputCallback);

        deviceManager() = std::move (manager);
        engineRunning() = true;
        return 0;
    }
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
        return startEngine (true);
    }

    int tc_engine_start_output_only(void)
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        return startEngine (false);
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
            inputChannelCount() = 0;
            selectedInputChannel().store (-1, std::memory_order_relaxed);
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

    int tc_engine_input_channels(void)
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        return inputChannelCount();
    }

    int tc_engine_input_channel(void)
    {
        return selectedInputChannel().load (std::memory_order_relaxed);
    }

    int tc_engine_set_input_channel(int channel)
    {
        if (channel < -1 || channel >= tc::InputSelector::maxChannels)
            return 1;

        requestedInputChannel().store (channel, std::memory_order_relaxed);
        return 0;
    }

    int tc_engine_set_bypass(int block, int bypassed)
    {
        if (block < 0 || block >= 20 || (bypassed != 0 && bypassed != 1))
            return 1;

        outputCallback.setBypass (block, bypassed == 1);
        return 0;
    }

    int tc_engine_set_parameter(int parameter, float value)
    {
        if (parameter < 0 || parameter >= tc::ToneChain::parameterCount
            || ! std::isfinite (value) || value < 0.0f || value > 100.0f)
            return 1;

        outputCallback.setParameter (parameter, value);
        return 0;
    }

    int tc_engine_load_nam_model(const char* path)
    {
        if (path == nullptr || path[0] == '\\0' || std::strlen (path) > 4096)
            return 1;
        return outputCallback.loadNamModel (path) ? 0 : 1;
    }

    void tc_engine_unload_nam_model(void)
    {
        outputCallback.unloadNamModel();
    }

    int tc_engine_nam_model_status(void)
    {
        return outputCallback.namModelStatus();
    }

    void tc_engine_copy_nam_model_name(char* destination, int capacity)
    {
        outputCallback.copyNamModelName (destination, capacity);
    }

    void tc_engine_copy_nam_model_error(char* destination, int capacity)
    {
        outputCallback.copyNamModelError (destination, capacity);
    }

    float tc_engine_take_peak_level(void)
    {
        return outputCallback.takePeakLevel();
    }

    float tc_engine_take_studio_gain_reduction_db(void)
    {
        return outputCallback.takeStudioGainReductionDb();
    }

    float tc_engine_gate_gain_reduction_db(void)
    {
        return outputCallback.gateGainReductionDb();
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
