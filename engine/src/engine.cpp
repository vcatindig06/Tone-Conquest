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
 *
 * Phase 1 adds a quiet mode (tc_engine_start_test_tone) for the offline fix
 * before a real interface or input path is in place. It opens the output device
 * at the design rate and block, plays the built-in test tone, and stops
 * cleanly. This exists only so the engine builds and runs on a host without a
 * sound card. It is not wired to the Flutter app or its tests.
 */

#include "tc_api.h"
#include "dsp/chain.h"
#include "dsp/input_select.h"
#include "dsp/test_tone.h"
#include "nam/nam_model.h"
#include "tools/audio_tools.h"

#include <juce_audio_devices/juce_audio_devices.h>
#include <juce_dsp/juce_dsp.h>

#include <array>
#include <atomic>
#include <cmath>
#include <filesystem>
#include <cstdio>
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
            tuner.process(source, numSamples);

            const bool hasRightChannel = numOutputChannels > 1 && outputChannelData[1] != nullptr;
            double leftEnergy = 0.0;
            double rightEnergy = 0.0;
            double differenceEnergy = 0.0;

            for (int done = 0; done < numSamples;)
            {
                const int chunk = juce::jmin (tc::ToneChain::maxBlockSize, numSamples - done);

                float* left = outputChannelData[0] + done;
                float* right = hasRightChannel ? outputChannelData[1] + done : rightScratch;

                if (useGrid.load (std::memory_order_acquire))
                    grid.process (source != nullptr ? source + done : nullptr, left, right, chunk);
                else
                    chain.process (source != nullptr ? source + done : nullptr, left, right, chunk);
                metronome.process(left, right, chunk, hasRightChannel);

                // Measure the exact buffers submitted to the Android audio
                // device. A mono device is reported as one channel.
                for (int i = 0; i < chunk; ++i)
                {
                    const float leftSample = left[i];
                    const float rightSample = hasRightChannel ? right[i] : 0.0f;
                    leftEnergy += (double) leftSample * leftSample;
                    rightEnergy += (double) rightSample * rightSample;
                    const double difference = (double) leftSample - rightSample;
                    differenceEnergy += difference * difference;
                }
                done += chunk;
            }

            const double inverseSampleCount = 1.0 / (double) (numSamples > 0 ? numSamples : 1);
            outputLeftRms.store ((float) std::sqrt (leftEnergy * inverseSampleCount),
                                 std::memory_order_relaxed);
            outputRightRms.store ((float) std::sqrt (rightEnergy * inverseSampleCount),
                                  std::memory_order_relaxed);
            outputDifferenceRms.store ((float) std::sqrt (differenceEnergy * inverseSampleCount),
                                       std::memory_order_relaxed);
            outputChannels.store (hasRightChannel ? 2 : 1, std::memory_order_relaxed);
        }

        void audioDeviceAboutToStart (juce::AudioIODevice*) override
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            callbackRunning = true;
        }

        void audioDeviceStopped() override
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            callbackRunning = false;
            outputChannels.store (0, std::memory_order_relaxed);
        }

        void prepare (double sampleRate)
        {
            chain.prepare (sampleRate, tc::ToneChain::maxBlockSize);
            grid.prepare (sampleRate, tc::ToneChain::maxBlockSize);
            testTone.prepare (sampleRate);
            tuner.prepare(sampleRate);
            metronome.prepare(sampleRate);

            const std::lock_guard<std::mutex> lock (namControlMutex);
            namSampleRate = sampleRate > 0.0 ? sampleRate : TC_SAMPLE_RATE;
            /* No callback is attached while prepare() runs. Adopt any queued
             * swaps, then build the selected route for the actual device rate. */
            chain.activatePendingNamModel();
            grid.activatePendingNamModel();
            if (! namModelPath.empty())
            {
                if (useGrid.load (std::memory_order_acquire))
                {
                    if (grid.loadNamModel (namModelPath, namSampleRate) == 0)
                        grid.activatePendingNamModel();
                    else
                    {
                        /* Never run a model prepared for a different device
                         * rate. Keep the model file reference for the next
                         * supported device, but return to the built-in amp. */
                        grid.unloadNamModel();
                        grid.activatePendingNamModel();
                    }
                }
                else
                {
                    if (chain.loadNamModel (namModelPath, namSampleRate) == 0)
                        chain.activatePendingNamModel();
                    else
                    {
                        chain.unloadNamModel();
                        chain.activatePendingNamModel();
                    }
                }
            }
        }

        void reset()
        {
            chain.reset();
            grid.reset();
            testTone.reset();
            inputSelector.reset();
            outputLeftRms.store (0.0f, std::memory_order_relaxed);
            outputRightRms.store (0.0f, std::memory_order_relaxed);
            outputDifferenceRms.store (0.0f, std::memory_order_relaxed);
            outputChannels.store (0, std::memory_order_relaxed);
        }

        void setBypass (int block, bool bypassed)
        {
            if (block >= 0 && block < TC_BLOCK_COUNT)
            {
                const auto native = static_cast<tc::ToneChain::Block> (block);
                chain.setBypass (native, bypassed);
                grid.setBypass (native, bypassed);
            }
        }

        void setParameter (int parameter, float value)
        {
            chain.setParameter (parameter, value);
            grid.setParameter (parameter, value);
        }

        void setTunerEnabled(bool enabled)
        {
            tuner.setEnabled(enabled);
        }

        float tunerFrequencyHz() const noexcept
        {
            return tuner.frequencyHz();
        }

        void setMetronome(float bpm, float level, bool enabled)
        {
            metronome.set(bpm, level, enabled);
        }

        int metronomeBeatCount() const noexcept
        {
            return metronome.beatCount();
        }

        void setChainOrder (const int* blocks, int count)
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            const bool switchingFromGrid = useGrid.load (std::memory_order_acquire);

            std::array<tc::ToneChain::Block, tc::ToneChain::blockCount> order {};
            for (int i = 0; i < count && i < tc::ToneChain::blockCount; ++i)
                order[(size_t) i] = static_cast<tc::ToneChain::Block> (blocks[i]);
            chain.setBlockOrder (order.data(), count);

            /* The chain is inactive when switching from the grid, so it is
             * safe to complete its model handoff before selecting it. */
            if (namModelPath.empty() && chain.isNamModelLoaded())
            {
                if (switchingFromGrid || ! callbackRunning)
                    chain.activatePendingNamModel();
                chain.unloadNamModel();
            }
            else
            {
                chain.loadNamModel (namModelPath, namSampleRate);
            }

            if (switchingFromGrid || ! callbackRunning)
                chain.activatePendingNamModel();
            useGrid.store (false, std::memory_order_release);
        }

        void setGridRouting (const int* slots, const int* outputs)
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            const bool switchingFromChain = ! useGrid.load (std::memory_order_acquire);
            grid.setGrid (slots, outputs, TC_GRID_ROWS, TC_GRID_COLUMNS);

            if (namModelPath.empty() && grid.isNamModelLoaded())
            {
                if (switchingFromChain || ! callbackRunning)
                    grid.activatePendingNamModel();
                grid.unloadNamModel();
            }
            else
            {
                grid.loadNamModel (namModelPath, namSampleRate);
            }

            /* While switching from the chain, the grid is not being processed
             * yet, so its pending model can be made active before the route
             * switch. During in-place grid edits, the callback adopts it. */
            if (switchingFromChain || ! callbackRunning)
                grid.activatePendingNamModel();
            useGrid.store (true, std::memory_order_release);
        }

        void setGridMixer (const float* levels, const float* pans, const int* separateB)
        {
            grid.setMixer (levels, pans, separateB, TC_GRID_ROWS / 2);
            useGrid.store (true, std::memory_order_release);
        }

        int loadNamModel (const std::filesystem::path& path, double sampleRate)
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            const double rate = sampleRate > 0.0 ? sampleRate : TC_SAMPLE_RATE;
            const bool gridActive = useGrid.load (std::memory_order_acquire);
            const int status = gridActive
                ? grid.loadNamModel (path, rate)
                : chain.loadNamModel (path, rate);
            if (status != 0)
                return status;

            namModelPath = path;
            namSampleRate = rate;
            if (! callbackRunning)
            {
                if (gridActive)
                    grid.activatePendingNamModel();
                else
                    chain.activatePendingNamModel();
            }
            return 0;
        }

        int unloadNamModel()
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            const bool gridActive = useGrid.load (std::memory_order_acquire);
            if (! callbackRunning)
            {
                if (gridActive)
                    grid.activatePendingNamModel();
                else
                    chain.activatePendingNamModel();
            }
            const int status = gridActive
                ? grid.unloadNamModel()
                : chain.unloadNamModel();
            if (status != 0)
                return status;

            namModelPath.clear();
            if (! callbackRunning)
            {
                if (gridActive)
                    grid.activatePendingNamModel();
                else
                    chain.activatePendingNamModel();
            }
            return 0;
        }

        bool namModelLoaded()
        {
            return useGrid.load (std::memory_order_acquire)
                ? grid.isNamModelLoaded()
                : chain.isNamModelLoaded();
        }

        float takePeakLevel()
        {
            return useGrid.load (std::memory_order_acquire)
                ? grid.takePeakLevel() : chain.takePeakLevel();
        }

        float takeStudioGainReductionDb()
        {
            return useGrid.load (std::memory_order_acquire)
                ? grid.takeStudioGainReductionDb() : chain.takeStudioGainReductionDb();
        }

        float takeOpticalGainReductionDb()
        {
            return useGrid.load (std::memory_order_acquire)
                ? grid.takeOpticalGainReductionDb() : chain.takeOpticalGainReductionDb();
        }

        float takeVintageGainReductionDb()
        {
            return useGrid.load (std::memory_order_acquire)
                ? grid.takeVintageGainReductionDb() : chain.takeVintageGainReductionDb();
        }

        float takeVcaGainReductionDb()
        {
            return useGrid.load (std::memory_order_acquire)
                ? grid.takeVcaGainReductionDb() : chain.takeVcaGainReductionDb();
        }

        float takeTubeGainReductionDb()
        {
            return useGrid.load (std::memory_order_acquire)
                ? grid.takeTubeGainReductionDb() : chain.takeTubeGainReductionDb();
        }

        float takeDigitalGainReductionDb()
        {
            return useGrid.load (std::memory_order_acquire)
                ? grid.takeDigitalGainReductionDb() : chain.takeDigitalGainReductionDb();
        }

        float gateGainReductionDb()
        {
            return useGrid.load (std::memory_order_acquire)
                ? grid.gateGainReductionDb() : chain.gateGainReductionDb();
        }

        void readOutputMetrics (float* metrics) const noexcept
        {
            if (metrics == nullptr)
                return;
            metrics[0] = outputLeftRms.load (std::memory_order_relaxed);
            metrics[1] = outputRightRms.load (std::memory_order_relaxed);
            metrics[2] = outputDifferenceRms.load (std::memory_order_relaxed);
        }

        int activeOutputChannels() const noexcept
        {
            return outputChannels.load (std::memory_order_relaxed);
        }

    private:
        tc::ToneChain chain;
        tc::GridRouter grid;
        std::atomic<bool> useGrid { false };
        std::mutex namControlMutex;
        bool callbackRunning = false; // guarded by namControlMutex
        std::filesystem::path namModelPath;
        double namSampleRate = TC_SAMPLE_RATE;
        tc::InputSelector inputSelector;
        tc::TestTone testTone;
        tc::GuitarTuner tuner;
        tc::Metronome metronome;
        float rightScratch[tc::ToneChain::maxBlockSize] {};
        std::atomic<float> outputLeftRms { 0.0f };
        std::atomic<float> outputRightRms { 0.0f };
        std::atomic<float> outputDifferenceRms { 0.0f };
        std::atomic<int> outputChannels { 0 };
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

    /* Phase 1 offline play: opens the output at the design rate and block,
     * plays the built-in test tone for a fixed time, then stops. This exists
     * so the engine compiles, links, and plays on a host without a sound card.
     * It is not wired to the Flutter app or its tests. On a host without a sound
     * card this will return 1 and report nothing; on a machine with a default
     * output it will open, play for playSeconds, and stop cleanly. */
    int startTestTonePlayback (int sampleRate, int blockSize, double playSeconds)
    {
        if (engineRunning())
            return 0;

        /* JUCE checks that device calls run on its message thread. */
        juce::MessageManager::getInstance();

        auto manager = std::make_unique<juce::AudioDeviceManager>();

        /* Pick the device whose name matches first, or fall back to the default.
         * On a host without any audio device this is likely to fail and return 1. */
        auto* device = manager->getCurrentAudioDevice();
        if (device == nullptr)
            return 1;

        deviceName() = device->getName();
        deviceSampleRate() = juce::roundToInt (device->getCurrentSampleRate());
        inputChannelCount() = device->getActiveInputChannels().countNumberOfSetBits();
        selectedInputChannel().store (-1, std::memory_order_relaxed);

        outputCallback.prepare (device->getCurrentSampleRate());
        outputCallback.reset();
        manager->addAudioCallback (&outputCallback);

        deviceManager() = std::move (manager);
        engineRunning() = true;

        /* Let the tone play for the requested time. The callback writes samples;
         * we just sleep the UI thread here. */
        const double sleepMs = playSeconds * 1000.0;
        juce::Thread::sleep (juce::roundToInt (sleepMs));

        /* Stop cleanly: remove callback, close device. */
        auto* runningManager = deviceManager().get();
        if (runningManager != nullptr)
        {
            runningManager->removeAudioCallback (&outputCallback);
            runningManager->closeAudioDevice();
        }
        deviceManager().reset();
        engineRunning() = false;
        deviceName().clear();
        deviceSampleRate() = 0;
        inputChannelCount() = 0;
        selectedInputChannel().store (-1, std::memory_order_relaxed);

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

    int tc_engine_start_test_tone(void)
    {
        /* Phase 1 offline proof only: play the built-in test tone at the design
         * rate and block for a few seconds, then stop. Not wired to the app. */
        const std::lock_guard<std::mutex> lock (stateLock());
        return startTestTonePlayback (TC_SAMPLE_RATE, TC_DEFAULT_BLOCK, 3.0);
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
        if (block < 0 || block >= TC_BLOCK_COUNT || (bypassed != 0 && bypassed != 1))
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

    int tc_engine_probe_nam_model(const char* path, TcNamModelInfo* info)
    {
        if (info == nullptr)
            return 1;

        *info = TcNamModelInfo {};
        if (path == nullptr || path[0] == '\0')
            return 1;

#if defined(TC_USE_NAM)
        const std::filesystem::path modelPath (path);
        double sampleRate = (double) TC_SAMPLE_RATE;
        {
            const std::lock_guard<std::mutex> lock (stateLock());
            if (deviceSampleRate() > 0)
                sampleRate = (double) deviceSampleRate();
        }

        try
        {
            const auto modelInfo = tc::NamModel::probe(modelPath, sampleRate);
            info->input_channels = modelInfo.inputChannels;
            info->output_channels = modelInfo.outputChannels;
            info->expected_sample_rate = (int) std::lround(modelInfo.expectedSampleRate);
            info->supports_arbitrary_sample_rate =
                modelInfo.supportsArbitrarySampleRate ? 1 : 0;
            info->compatible = modelInfo.compatible ? 1 : 0;
            return 0;
        }
        catch (...)
        {
            return 2;
        }
#else
        (void) path;
        return 4;
#endif
    }

    int tc_engine_load_nam_model(const char* path)
    {
        if (path == nullptr || path[0] == '\0')
            return 1;
        const std::filesystem::path modelPath (path);

        int sampleRate = TC_SAMPLE_RATE;
        {
            const std::lock_guard<std::mutex> lock (stateLock());
            if (deviceSampleRate() > 0)
                sampleRate = deviceSampleRate();
        }
        return outputCallback.loadNamModel (modelPath, (double) sampleRate);
    }

    int tc_engine_unload_nam_model(void)
    {
        return outputCallback.unloadNamModel();
    }

    int tc_engine_nam_model_loaded(void)
    {
        return outputCallback.namModelLoaded() ? 1 : 0;
    }

    int tc_engine_set_tuner_enabled(int enabled)
    {
        if (enabled != 0 && enabled != 1)
            return 1;
        outputCallback.setTunerEnabled(enabled == 1);
        return 0;
    }

    float tc_engine_tuner_frequency_hz(void)
    {
        return outputCallback.tunerFrequencyHz();
    }

    int tc_engine_set_metronome(float bpm, float level, int enabled)
    {
        if (!std::isfinite(bpm) || bpm < 40.0f || bpm > 240.0f ||
            !std::isfinite(level) || level < 0.0f || level > 1.0f ||
            (enabled != 0 && enabled != 1))
            return 1;
        outputCallback.setMetronome(bpm, level, enabled == 1);
        return 0;
    }

    int tc_engine_metronome_beat_count(void)
    {
        return outputCallback.metronomeBeatCount();
    }

    int tc_engine_set_chain_order(const int* blocks, int count)
    {
        if (blocks == nullptr || count != TC_BLOCK_COUNT)
            return 1;

        bool seen[TC_BLOCK_COUNT] = {};
        for (int i = 0; i < count; ++i)
        {
            const int block = blocks[i];
            if (block < 0 || block >= TC_BLOCK_COUNT || seen[block])
                return 1;
            seen[block] = true;
        }

        outputCallback.setChainOrder (blocks, count);
        return 0;
    }

    int tc_engine_set_grid_routing(const int* slots, const int* outputs,
                                   int rows, int columns)
    {
        if (slots == nullptr || outputs == nullptr
            || rows != TC_GRID_ROWS || columns != TC_GRID_COLUMNS)
            return 1;
        for (int i = 0; i < rows * columns; ++i)
        {
            const int block = slots[i];
            if (block < -1 || block >= TC_BLOCK_COUNT)
                return 1;
        }
        for (int row = 0; row < rows; ++row)
        {
            if (outputs[row] != 0 && outputs[row] != 1)
                return 1;
        }

        outputCallback.setGridRouting (slots, outputs);
        return 0;
    }

    int tc_engine_set_grid_mixer (const float* levels, const float* pans,
                                  const int* separateB, int pairs)
    {
        if (levels == nullptr || pans == nullptr || separateB == nullptr
            || pairs != TC_GRID_ROWS / 2)
            return 1;
        for (int row = 0; row < TC_GRID_ROWS; ++row)
        {
            if (! std::isfinite (levels[row]) || levels[row] < 0.0f || levels[row] > 100.0f)
                return 1;
            if (! std::isfinite (pans[row]) || pans[row] < 0.0f || pans[row] > 100.0f)
                return 1;
        }
        for (int pair = 0; pair < pairs; ++pair)
        {
            if (separateB[pair] != 0 && separateB[pair] != 1)
                return 1;
        }

        outputCallback.setGridMixer (levels, pans, separateB);
        return 0;
    }

    float tc_engine_take_peak_level(void)
    {
        return outputCallback.takePeakLevel();
    }

    int tc_engine_read_output_metrics(float* metrics, int count)
    {
        if (metrics == nullptr || count < 3)
            return 1;
        outputCallback.readOutputMetrics (metrics);
        return 0;
    }

    int tc_engine_output_channel_count(void)
    {
        return outputCallback.activeOutputChannels();
    }

    float tc_engine_take_studio_gain_reduction_db(void)
    {
        return outputCallback.takeStudioGainReductionDb();
    }

    float tc_engine_take_optical_gain_reduction_db(void)
    {
        return outputCallback.takeOpticalGainReductionDb();
    }

    float tc_engine_take_vintage_gain_reduction_db(void)
    {
        return outputCallback.takeVintageGainReductionDb();
    }

    float tc_engine_take_vca_gain_reduction_db(void)
    {
        return outputCallback.takeVcaGainReductionDb();
    }

    float tc_engine_take_tube_gain_reduction_db(void)
    {
        return outputCallback.takeTubeGainReductionDb();
    }

    float tc_engine_take_digital_gain_reduction_db(void)
    {
        return outputCallback.takeDigitalGainReductionDb();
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
