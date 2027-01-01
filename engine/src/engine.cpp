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
#include "audio/buffer_mode.h"
#include "audio/loopback_probe.h"
#include "audio/device_select.h"
#include "audio/work_queue.h"
#include "audio/backing_track.h"
#include "audio/wav_disk_thread.h"
#include "dsp/chain.h"
#include "dsp/input_select.h"
#include "dsp/ir_loader.h"
#include "dsp/ir_path_queue.h"
#include "dsp/test_tone.h"
#include "nam/nam_model.h"
#include "tools/audio_tools.h"

#include <juce_audio_devices/juce_audio_devices.h>
#include <juce_dsp/juce_dsp.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cmath>
#include <filesystem>
#include <cstdio>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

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

    /* Paths queued by the UI thread for Impulse response loading. The queue is
     * mutex-based and atom-free; the audio callback never touches it. */
    tc::IrPathQueue& irPathQueue()
    {
        static tc::IrPathQueue queue;
        return queue;
    }

    /* User device choices: -1 means automatic (prefer USB). */
    std::atomic<int>& pinnedInputDeviceId()
    {
        static std::atomic<int> id { -1 };
        return id;
    }

    std::atomic<int>& pinnedOutputDeviceId()
    {
        static std::atomic<int> id { -1 };
        return id;
    }

    /* User buffer/latency choice. Guarded by stateLock(). */
    int& requestedBufferMode()
    {
        static int mode = tc::audioBufferModeBalanced;
        return mode;
    }

    /* Explicit device buffer size in frames for latency measurement. 0 means
     * use the buffer mode above. Guarded by stateLock(). */
    int& requestedBufferFrames()
    {
        static int frames = 0;
        return frames;
    }

    /* Devices the open stream is using now. Guarded by stateLock(). */
    int& activeInputDeviceId()
    {
        static int id = -1;
        return id;
    }

    int& activeOutputDeviceId()
    {
        static int id = -1;
        return id;
    }

    std::string& activeInputDeviceName()
    {
        static std::string name;
        return name;
    }

    std::string& activeOutputDeviceName()
    {
        static std::string name;
        return name;
    }

    bool& engineHasInput()
    {
        static bool hasInput = false;
        return hasInput;
    }

    /* True when the engine was asked to open the input (tc_engine_start). It
     * stays true after an output-only fallback, so a later device plug event
     * tries the guitar input again. Guarded by stateLock(). */
    bool& engineWantsInput()
    {
        static bool wantsInput = false;
        return wantsInput;
    }

    /* Slow-side workers: level meter and file load commands on one thread,
     * WAV recording on a dedicated lock-free disk thread. Defined after the
     * callback because their command handlers use the engine. */
    tc::AudioWorkQueue& engineWorkQueue();
    tc::WavDiskThread& engineRecordingThread();

    /* The audio callback. The device block can be longer than the chain's
     * block size, so the callback cuts it into pieces of at most
     * ToneChain::maxBlockSize. Nothing here allocates or locks. */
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
            if (loopbackActive())
            {
                renderLoopback (source, outputChannelData, numOutputChannels, numSamples);
                return;
            }
            tuner.process(source, numSamples);

            /* Count input-side clipping and non-finite samples for this block. */
            if (source != nullptr)
            {
                for (int i = 0; i < numSamples; ++i)
                {
                    if (! std::isfinite (source[i]))
                        nonFiniteSampleCount.fetch_add (1, std::memory_order_relaxed);
                    if (std::fabs (source[i]) >= 0.99f)
                        inputClipCount.fetch_add (1, std::memory_order_relaxed);
                }
            }

            const bool hasRightChannel = numOutputChannels > 1 && outputChannelData[1] != nullptr;
            double leftEnergy = 0.0;
            double rightEnergy = 0.0;
            double differenceEnergy = 0.0;
            const bool muteOutput = tunerOutputMuted.load (std::memory_order_acquire)
                && tuner.isEnabled();
            backingTrack.adoptPending();
            const double deviceRate = callbackSampleRate.load (std::memory_order_relaxed) > 0.0
                ? callbackSampleRate.load (std::memory_order_relaxed) : (double) TC_SAMPLE_RATE;

            for (int done = 0; done < numSamples;)
            {
                const int chunk = juce::jmin (tc::ToneChain::maxBlockSize, numSamples - done);
                const auto blockStart = std::chrono::steady_clock::now();

                float* left = outputChannelData[0] + done;
                float* right = hasRightChannel ? outputChannelData[1] + done : rightScratch;

                /* Keep a bad driver sample out of the chain. */
                const float* chunkInput = nullptr;
                if (source != nullptr)
                {
                    const float* raw = source + done;
                    bool allFinite = true;
                    for (int i = 0; i < chunk; ++i)
                    {
                        if (! std::isfinite (raw[i]))
                        {
                            allFinite = false;
                            break;
                        }
                    }

                    if (allFinite)
                    {
                        chunkInput = raw;
                    }
                    else
                    {
                        for (int i = 0; i < chunk; ++i)
                            inputScratch[(size_t) i] = std::isfinite (raw[i]) ? raw[i] : 0.0f;
                        chunkInput = inputScratch;
                    }
                }

                if (useGrid.load (std::memory_order_acquire))
                    grid.process (chunkInput, left, right, chunk);
                else
                    chain.process (chunkInput, left, right, chunk);
                metronome.process(left, right, chunk, hasRightChannel);
                backingTrack.process(left, right, chunk, hasRightChannel);

                if (safetyLimiterEnabled.load (std::memory_order_acquire))
                {
                    for (int i = 0; i < chunk; ++i)
                    {
                        left[i] = std::tanh (left[i]);
                        if (hasRightChannel)
                            right[i] = std::tanh (right[i]);
                        else
                            rightScratch[i] = std::tanh (rightScratch[i]);
                    }
                }

                if (muteOutput)
                {
                    juce::FloatVectorOperations::clear(left, chunk);
                    if (hasRightChannel)
                        juce::FloatVectorOperations::clear(right, chunk);
                }

                /* Count output-side clipping and non-finite samples. Bad
                 * samples become silence so the device never gets NaN. */
                for (int i = 0; i < chunk; ++i)
                {
                    float& l = left[i];
                    float& r = hasRightChannel ? right[i] : rightScratch[i];
                    if (! std::isfinite (l))
                    {
                        l = 0.0f;
                        nonFiniteSampleCount.fetch_add (1, std::memory_order_relaxed);
                    }
                    if (! std::isfinite (r))
                    {
                        r = 0.0f;
                        nonFiniteSampleCount.fetch_add (1, std::memory_order_relaxed);
                    }
                    if (std::fabs (l) >= 0.99f || std::fabs (r) >= 0.99f)
                        outputClipCount.fetch_add (1, std::memory_order_relaxed);
                }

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

                /* Hand the processed block to the slow workers without waiting.
                 * The worker updates the level meter; the disk thread writes
                 * the recording when one is active. */
                engineWorkQueue().pushBlock (chunkInput, left, right, chunk);
                engineRecordingThread().pushBlock (left, right, chunk);

                const auto blockEnd = std::chrono::steady_clock::now();
                const auto elapsedUs = std::chrono::duration_cast<std::chrono::microseconds> (
                    blockEnd - blockStart).count();
                blockTimeSumUs.fetch_add (elapsedUs, std::memory_order_relaxed);
                blockTimeCount.fetch_add (1, std::memory_order_relaxed);
                long long currentMax = blockTimeMaxUs.load (std::memory_order_relaxed);
                while (elapsedUs > currentMax &&
                       ! blockTimeMaxUs.compare_exchange_weak (
                           currentMax, elapsedUs, std::memory_order_relaxed))
                {
                }
                const long long budgetUs = (long long) ((double) chunk * 1000000.0 / deviceRate);
                if (elapsedUs > budgetUs)
                    missedBlockDeadlineCount.fetch_add (1, std::memory_order_relaxed);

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
            sessionFrames.fetch_add ((long long) numSamples, std::memory_order_relaxed);
        }

        void audioDeviceAboutToStart (juce::AudioIODevice*) override
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            callbackRunning = true;
            inputClipCount.store (0, std::memory_order_relaxed);
            outputClipCount.store (0, std::memory_order_relaxed);
            nonFiniteSampleCount.store (0, std::memory_order_relaxed);
            missedBlockDeadlineCount.store (0, std::memory_order_relaxed);
            blockTimeSumUs.store (0, std::memory_order_relaxed);
            blockTimeCount.store (0, std::memory_order_relaxed);
            blockTimeMaxUs.store (0, std::memory_order_relaxed);
            sessionFrames.store (0, std::memory_order_relaxed);
        }

        void audioDeviceStopped() override
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            callbackRunning = false;
            outputChannels.store (0, std::memory_order_relaxed);
        }

        void armLoopback() noexcept
        {
            loopbackAnalyzed = false;
            loopbackResultLag = 0;
            loopbackResultMs = 0.0;
            loopbackState.store (1, std::memory_order_release);
        }

        void cancelLoopback() noexcept
        {
            loopbackState.store (0, std::memory_order_release);
        }

        int loopbackStatus() const noexcept
        {
            return loopbackState.load (std::memory_order_acquire);
        }

        int loopbackResult (double* latencyMs, int* lagSamples) noexcept
        {
            if (latencyMs != nullptr)
                *latencyMs = 0.0;
            if (lagSamples != nullptr)
                *lagSamples = 0;

            const int state = loopbackState.load (std::memory_order_acquire);
            if (state == 4)
                return 2;
            if (state != 3)
                return 1;

            if (! loopbackAnalyzed)
            {
                int lag = 0;
                double ms = 0.0;
                double confidence = 0.0;
                const bool found = tc::LoopbackProbe::measure (
                    loopbackProbe.samples,
                    loopbackCapture.data(),
                    loopbackCaptureLength,
                    (double) loopbackCaptureRate,
                    lag, ms, confidence);
                loopbackAnalyzed = true;
                if (! found)
                {
                    loopbackState.store (4, std::memory_order_release);
                    return 2;
                }
                loopbackResultLag = lag;
                loopbackResultMs = ms;
            }

            if (latencyMs != nullptr)
                *latencyMs = loopbackResultMs;
            if (lagSamples != nullptr)
                *lagSamples = loopbackResultLag;
            return 0;
        }

    private:
        static inline std::atomic<long long> inputClipCount { 0 };
        static inline std::atomic<long long> outputClipCount { 0 };
        static inline std::atomic<long long> nonFiniteSampleCount { 0 };
        static inline std::atomic<long long> missedBlockDeadlineCount { 0 };
        static inline std::atomic<long long> blockTimeSumUs { 0 };
        static inline std::atomic<long long> blockTimeCount { 0 };
        static inline std::atomic<long long> blockTimeMaxUs { 0 };
        static inline std::atomic<long long> sessionFrames { 0 };

    public:
        void prepare (double sampleRate)
        {
            chain.prepare (sampleRate, tc::ToneChain::maxBlockSize);
            grid.prepare (sampleRate, tc::ToneChain::maxBlockSize);
            testTone.prepare (sampleRate);
            tc::LoopbackProbe::fill (loopbackProbe.samples, sampleRate);
            loopbackState.store (0, std::memory_order_release);
            tuner.prepare(sampleRate);
            metronome.prepare(sampleRate);
            callbackSampleRate.store (sampleRate > 0.0 ? sampleRate : TC_SAMPLE_RATE,
                                      std::memory_order_relaxed);

            const std::lock_guard<std::mutex> lock (namControlMutex);
            namSampleRate = sampleRate > 0.0 ? sampleRate : TC_SAMPLE_RATE;
            irSampleRate = sampleRate > 0.0 ? sampleRate : TC_SAMPLE_RATE;
            backingTrackSampleRate = sampleRate > 0.0 ? sampleRate : TC_SAMPLE_RATE;
            backingTrack.onPrepare();
            if (! backingTrackPath.empty())
            {
                tc::BackingTrackAudio audio;
                if (tc::loadWavBacking (backingTrackPath, backingTrackSampleRate,
                                        tc::BackingTrackPlayer::maxDurationSeconds, audio)
                    == tc::BackingTrackLoadStatus::ok)
                {
                    auto* buffer = new tc::BackingTrackBuffer();
                    buffer->left = std::move (audio.left);
                    buffer->right = std::move (audio.right);
                    backingTrack.setPending (buffer);
                }
                else
                {
                    backingTrack.setPending (nullptr);
                }
                backingTrack.onPrepare();
                backingTrack.collectRetired();
            }
            /* No callback is attached while prepare() runs. Adopt any queued
             * swaps, then build the selected route for the actual device rate. */
            chain.activatePendingNamModel();
            grid.activatePendingNamModel();
            chain.activatePendingImpulseResponse();
            grid.activatePendingImpulseResponse();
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
            if (! irPath.empty())
            {
                const int status = useGrid.load (std::memory_order_acquire)
                    ? grid.loadImpulseResponse (irPath, irSampleRate)
                    : chain.loadImpulseResponse (irPath, irSampleRate);
                if (status == 0)
                {
                    if (useGrid.load (std::memory_order_acquire))
                        grid.activatePendingImpulseResponse();
                    else
                        chain.activatePendingImpulseResponse();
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

        void setBypassStates (const int* blocks, const int* bypassed, int count)
        {
            if (blocks == nullptr || bypassed == nullptr || count <= 0)
                return;
            for (int i = 0; i < count; ++i)
            {
                const int block = blocks[i];
                if (block < 0 || block >= TC_BLOCK_COUNT)
                    continue;
                const bool state = bypassed[i] != 0;
                const auto native = static_cast<tc::ToneChain::Block> (block);
                chain.setBypass (native, state);
                grid.setBypass (native, state);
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

        void setTunerOutputMuted(bool muted) noexcept
        {
            tunerOutputMuted.store(muted, std::memory_order_release);
        }

        void setMetronome(float bpm, float level, bool enabled)
        {
            metronome.set(bpm, level, enabled);
        }

        int metronomeBeatCount() const noexcept
        {
            return metronome.beatCount();
        }

        void applyChainOrderLocked (const int* blocks, int count, bool switchingFromGrid)
        {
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

            if (irPath.empty() && chain.isImpulseResponseLoaded())
            {
                if (switchingFromGrid || ! callbackRunning)
                    chain.activatePendingImpulseResponse();
                chain.unloadImpulseResponse();
            }
            else if (! irPath.empty())
            {
                chain.loadImpulseResponse (irPath, irSampleRate);
            }
            if (switchingFromGrid || ! callbackRunning)
                chain.activatePendingImpulseResponse();
        }

        void setChainOrder (const int* blocks, int count)
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            const bool switchingFromGrid = useGrid.load (std::memory_order_acquire);
            applyChainOrderLocked (blocks, count, switchingFromGrid);
            useGrid.store (false, std::memory_order_release);
        }

        void applyGridRoutingLocked (const int* slots, const int* outputs, bool switchingFromChain)
        {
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

            if (irPath.empty() && grid.isImpulseResponseLoaded())
            {
                if (switchingFromChain || ! callbackRunning)
                    grid.activatePendingImpulseResponse();
                grid.unloadImpulseResponse();
            }
            else if (! irPath.empty())
            {
                grid.loadImpulseResponse (irPath, irSampleRate);
            }
            if (switchingFromChain || ! callbackRunning)
                grid.activatePendingImpulseResponse();
        }

        void setGridRouting (const int* slots, const int* outputs)
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            const bool switchingFromChain = ! useGrid.load (std::memory_order_acquire);
            applyGridRoutingLocked (slots, outputs, switchingFromChain);
            useGrid.store (true, std::memory_order_release);
        }

        void setGridMixer (const float* levels, const float* pans, const int* separateB,
                           const int* phaseB, const int* mute, const float* outputLevels)
        {
            grid.setMixer (levels, pans, separateB, phaseB, mute, outputLevels,
                           TC_GRID_ROWS / 2);
            useGrid.store (true, std::memory_order_release);
        }

        void setGridSplitter (const int* splitColumns, const int* mixColumns,
                              const int* types, const int* stereo, const int* mode,
                              const int* mute, const float* balances,
                              const float* levelA, const float* levelB,
                              const float* frequencies)
        {
            grid.setSplitter (splitColumns, mixColumns, types, stereo, mode, mute,
                              balances, levelA, levelB, frequencies,
                              TC_GRID_ROWS / 2);
            useGrid.store (true, std::memory_order_release);
        }

        void applyRigState (const int* chainOrder, int chainCount,
                            const int* gridSlots, const int* gridOutputs,
                            int gridRows, int gridColumns,
                            const float* mixerLevels, const float* mixerPans,
                            const int* mixerSeparateB, const int* mixerPhaseB,
                            const int* mixerMute, const float* mixerOutputLevels,
                            int mixerPairs,
                            const int* splitColumns, const int* mixColumns,
                            const int* splitterTypes, const int* splitterStereo,
                            const int* splitterMode, const int* splitterMute,
                            const float* splitterBalances, const float* splitterLevelA,
                            const float* splitterLevelB, const float* splitterFrequency,
                            int splitterPairs,
                            const int* parameterIds, const float* parameterValues,
                            int parameterCount,
                            const int* bypassBlocks, const int* bypassFlags,
                            int bypassCount)
        {
            /* Apply routing and model handoff under the same lock, then switch
             * the active route once. This avoids the chain/grid route toggles
             * that separate calls created during preset, scene and stomp
             * changes. */
            {
                const std::lock_guard<std::mutex> lock (namControlMutex);
                const bool switchingFromGrid = useGrid.load (std::memory_order_acquire);
                applyChainOrderLocked (chainOrder, chainCount, switchingFromGrid);
                applyGridRoutingLocked (gridSlots, gridOutputs, ! switchingFromGrid);
                useGrid.store (true, std::memory_order_release);
                grid.setMixer (mixerLevels, mixerPans, mixerSeparateB, mixerPhaseB,
                               mixerMute, mixerOutputLevels, mixerPairs);
                grid.setSplitter (splitColumns, mixColumns, splitterTypes,
                                  splitterStereo, splitterMode, splitterMute,
                                  splitterBalances, splitterLevelA, splitterLevelB,
                                  splitterFrequency, splitterPairs);
            }

            for (int i = 0; i < parameterCount; ++i)
            {
                chain.setParameter (parameterIds[i], parameterValues[i]);
                grid.setParameter (parameterIds[i], parameterValues[i]);
            }

            for (int i = 0; i < bypassCount; ++i)
            {
                const int block = bypassBlocks[i];
                if (block < 0 || block >= TC_BLOCK_COUNT)
                    continue;
                const bool bypassed = bypassFlags[i] != 0;
                const auto native = static_cast<tc::ToneChain::Block> (block);
                chain.setBypass (native, bypassed);
                grid.setBypass (native, bypassed);
            }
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

        int loadImpulseResponse (const std::filesystem::path& path, double sampleRate)
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            const double rate = sampleRate > 0.0 ? sampleRate : TC_SAMPLE_RATE;
            const bool gridActive = useGrid.load (std::memory_order_acquire);
            const int status = gridActive
                ? grid.loadImpulseResponse (path, rate)
                : chain.loadImpulseResponse (path, rate);
            if (status != 0)
                return status;

            irPath = path;
            irSampleRate = rate;
            if (! callbackRunning)
            {
                if (gridActive)
                    grid.activatePendingImpulseResponse();
                else
                    chain.activatePendingImpulseResponse();
            }
            return 0;
        }

        int unloadImpulseResponse()
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            const bool gridActive = useGrid.load (std::memory_order_acquire);
            if (! callbackRunning)
            {
                if (gridActive)
                    grid.activatePendingImpulseResponse();
                else
                    chain.activatePendingImpulseResponse();
            }
            const int status = gridActive
                ? grid.unloadImpulseResponse()
                : chain.unloadImpulseResponse();
            if (status != 0)
                return status;

            irPath.clear();
            if (! callbackRunning)
            {
                if (gridActive)
                    grid.activatePendingImpulseResponse();
                else
                    chain.activatePendingImpulseResponse();
            }
            return 0;
        }

        bool impulseResponseLoaded() const
        {
            return useGrid.load (std::memory_order_acquire)
                ? grid.isImpulseResponseLoaded()
                : chain.isImpulseResponseLoaded();
        }

        int loadBackingTrack (const std::filesystem::path& path, double sampleRate)
        {
            const double rate = sampleRate > 0.0 ? sampleRate : TC_SAMPLE_RATE;
            tc::BackingTrackAudio audio;
            const auto status = tc::loadWavBacking (
                path, rate, tc::BackingTrackPlayer::maxDurationSeconds, audio);
            if (status == tc::BackingTrackLoadStatus::invalidPath)
                return 1;
            if (status != tc::BackingTrackLoadStatus::ok)
                return 2;

            const std::lock_guard<std::mutex> lock (namControlMutex);
            auto* buffer = new tc::BackingTrackBuffer();
            buffer->left = std::move (audio.left);
            buffer->right = std::move (audio.right);
            backingTrackPath = path;
            backingTrackSampleRate = rate;
            backingTrack.setPending (buffer);
            if (! callbackRunning)
            {
                backingTrack.onPrepare();
                backingTrack.collectRetired();
            }
            return 0;
        }

        int unloadBackingTrack()
        {
            const std::lock_guard<std::mutex> lock (namControlMutex);
            backingTrackPath.clear();
            backingTrack.setPending (nullptr);
            if (! callbackRunning)
            {
                backingTrack.onPrepare();
                backingTrack.collectRetired();
            }
            return 0;
        }

        bool backingTrackLoaded() const noexcept
        {
            return backingTrack.isLoaded();
        }

        void setBackingTrackPlaying (bool value) noexcept
        {
            backingTrack.setPlaying (value);
        }

        bool backingTrackPlaying() const noexcept
        {
            return backingTrack.isPlaying();
        }

        void setBackingTrackLoop (bool value) noexcept
        {
            backingTrack.setLoop (value);
        }

        bool backingTrackLoop() const noexcept
        {
            return backingTrack.isLooping();
        }

        void setBackingTrackVolume (float value) noexcept
        {
            backingTrack.setVolume (value);
        }

        float backingTrackVolume() const noexcept
        {
            return backingTrack.getVolume();
        }

        int backingTrackFrames() const noexcept
        {
            return backingTrack.frames();
        }

        int backingTrackPositionFrames() const noexcept
        {
            return backingTrack.positionFrames();
        }

        void pauseBackingTrack() noexcept
        {
            backingTrack.setPlaying (false);
        }

        void collectBackingTrackRetired() noexcept
        {
            backingTrack.collectRetired();
        }

        float takePeakLevel()
        {
            /* The worker computes this from queued output blocks. */
            return engineWorkQueue().takePeakLevel();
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

        float takeInputPeakLevel()
        {
            return engineWorkQueue().takeInputPeakLevel();
        }

        float takeFeedbackLevel()
        {
            return engineWorkQueue().takeFeedbackLevel();
        }

        int takeInputClipCount()
        {
            return (int) inputClipCount.exchange (0, std::memory_order_relaxed);
        }

        int takeOutputClipCount()
        {
            return (int) outputClipCount.exchange (0, std::memory_order_relaxed);
        }

        int takeNonFiniteSampleCount()
        {
            return (int) nonFiniteSampleCount.exchange (0, std::memory_order_relaxed);
        }

        int takeMissedBlockDeadlineCount()
        {
            return (int) missedBlockDeadlineCount.exchange (0, std::memory_order_relaxed);
        }

        double takeAvgBlockTimeMs()
        {
            const auto count = blockTimeCount.exchange (0, std::memory_order_relaxed);
            const auto sum = blockTimeSumUs.exchange (0, std::memory_order_relaxed);
            if (count == 0)
                return 0.0;
            return (sum / 1000.0) / (double) count;
        }

        double takeMaxBlockTimeMs()
        {
            return blockTimeMaxUs.exchange (0, std::memory_order_relaxed) / 1000.0;
        }

        double sessionSeconds()
        {
            const double rate = callbackSampleRate.load (std::memory_order_relaxed);
            return sessionFrames.load (std::memory_order_relaxed)
                / (rate > 0.0 ? rate : (double) TC_SAMPLE_RATE);
        }

        void setSafetyLimiter (bool enabled)
        {
            safetyLimiterEnabled.store (enabled, std::memory_order_release);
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

    private:
        tc::ToneChain chain;
        tc::GridRouter grid;
        std::atomic<bool> useGrid { false };
        std::atomic<bool> safetyLimiterEnabled { true };
        std::mutex namControlMutex;
        bool callbackRunning = false; // guarded by namControlMutex
        std::filesystem::path namModelPath;
        double namSampleRate = TC_SAMPLE_RATE;
        std::filesystem::path irPath; // guarded by namControlMutex
        double irSampleRate = TC_SAMPLE_RATE;
        tc::BackingTrackPlayer backingTrack;
        std::filesystem::path backingTrackPath; // guarded by namControlMutex
        double backingTrackSampleRate = TC_SAMPLE_RATE;
        tc::InputSelector inputSelector;
        tc::TestTone testTone;
        tc::GuitarTuner tuner;
        std::atomic<bool> tunerOutputMuted { false };
        tc::Metronome metronome;
        std::atomic<double> callbackSampleRate { TC_SAMPLE_RATE };
        float inputScratch[tc::ToneChain::maxBlockSize] {};
        float rightScratch[tc::ToneChain::maxBlockSize] {};
        std::atomic<float> outputLeftRms { 0.0f };
        std::atomic<float> outputRightRms { 0.0f };
        std::atomic<float> outputDifferenceRms { 0.0f };
        std::atomic<int> outputChannels { 0 };

        bool loopbackActive() const noexcept
        {
            const int state = loopbackState.load (std::memory_order_acquire);
            return state == 1 || state == 2;
        }

        void renderLoopback (const float* source, float* const* outputChannelData,
                             int numOutputChannels, int numSamples) noexcept
        {
            if (loopbackState.load (std::memory_order_acquire) == 1)
            {
                const int rate = std::max (1, (int) std::lround (
                    callbackSampleRate.load (std::memory_order_relaxed)));
                loopbackCaptureRate = rate;
                loopbackCaptureLength = std::min (
                    tc::LoopbackProbe::maxCaptureSamples,
                    std::max (tc::LoopbackProbe::length * 4, rate / 2));
                loopbackWrite = 0;
                loopbackProbePos = 0;
                loopbackState.store (2, std::memory_order_release);
            }

            if (loopbackState.load (std::memory_order_acquire) != 2)
                return;

            const bool hasRight = numOutputChannels > 1 && outputChannelData[1] != nullptr;
            float* left = outputChannelData[0];
            float* right = hasRight ? outputChannelData[1] : nullptr;

            for (int i = 0; i < numSamples; ++i)
            {
                if (loopbackWrite < loopbackCaptureLength)
                {
                    const float input = source != nullptr ? source[i] : 0.0f;
                    loopbackCapture[(size_t) loopbackWrite] =
                        std::isfinite (input) ? input : 0.0f;
                    ++loopbackWrite;
                }

                float value = 0.0f;
                if (loopbackProbePos < tc::LoopbackProbe::length)
                {
                    value = loopbackProbe.samples[(size_t) loopbackProbePos];
                    ++loopbackProbePos;
                }
                left[i] = value;
                if (right != nullptr)
                    right[i] = value;
            }

            outputChannels.store (hasRight ? 2 : 1, std::memory_order_relaxed);
            sessionFrames.fetch_add (numSamples, std::memory_order_relaxed);
            if (loopbackWrite >= loopbackCaptureLength)
                loopbackState.store (3, std::memory_order_release);
        }

        tc::LoopbackProbe loopbackProbe;
        std::array<float, tc::LoopbackProbe::maxCaptureSamples> loopbackCapture {};
        int loopbackCaptureLength = 0;
        int loopbackCaptureRate = TC_SAMPLE_RATE;
        int loopbackWrite = 0;
        int loopbackProbePos = 0;
        bool loopbackAnalyzed = false;
        int loopbackResultLag = 0;
        double loopbackResultMs = 0.0;
        std::atomic<int> loopbackState { 0 };
    };

    ToneChainOutput outputCallback;

    /* Drain the file path queue on the slow worker and stage the last valid
     * impulse response for the active route. Never runs on the audio thread. */
    int processQueuedIrPaths (int rate)
    {
        if (rate <= 0)
            rate = TC_SAMPLE_RATE;

        tc::IrLoadOptions options;
        options.targetSampleRate = (double) rate;
        std::filesystem::path queued;
        std::filesystem::path lastValidPath;
        int lastError = 0;
        bool processed = false;

        while (irPathQueue().pop (queued))
        {
            processed = true;
            tc::IrData data;
            const auto status = tc::loadWavImpulse (queued, options, data);
            if (status == tc::IrLoadStatus::ok)
            {
                lastValidPath = queued;
                lastError = 0;
            }
            else
            {
                lastError = status == tc::IrLoadStatus::invalidPath ? 1 : 2;
            }
        }

        if (! processed)
            return 0;
        if (lastValidPath.empty())
            return lastError != 0 ? lastError : 2;
        return outputCallback.loadImpulseResponse (lastValidPath, (double) rate);
    }

    enum EngineWorkOp : int
    {
        engineWorkProcessIrQueue = 1,
        engineWorkLoadIr = 2,
        engineWorkUnloadIr = 3,
        engineWorkLoadNam = 4,
        engineWorkUnloadNam = 5,
        engineWorkLoadBacking = 6,
        engineWorkUnloadBacking = 7,
    };

    int handleEngineWork (void*, const tc::WorkCommand& command)
    {
        switch (command.op)
        {
            case engineWorkProcessIrQueue:
                return processQueuedIrPaths ((int) command.sampleRate);
            case engineWorkLoadIr:
                return outputCallback.loadImpulseResponse (
                    command.path, command.sampleRate);
            case engineWorkUnloadIr:
                irPathQueue().clear();
                return outputCallback.unloadImpulseResponse();
            case engineWorkLoadNam:
                return outputCallback.loadNamModel (
                    command.path, command.sampleRate);
            case engineWorkUnloadNam:
                return outputCallback.unloadNamModel();
            case engineWorkLoadBacking:
                return outputCallback.loadBackingTrack (
                    command.path, command.sampleRate);
            case engineWorkUnloadBacking:
                return outputCallback.unloadBackingTrack();
            default:
                return 1;
        }
    }

    tc::AudioWorkQueue& engineWorkQueue()
    {
        static tc::AudioWorkQueue queue;
        static const bool configured = [] {
            queue.setCommandHandler (&handleEngineWork, nullptr);
            return true;
        }();
        (void) configured;
        return queue;
    }

    tc::WavDiskThread& engineRecordingThread()
    {
        static tc::WavDiskThread thread;
        return thread;
    }

    int currentAudioSampleRate()
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        return deviceSampleRate() > 0 ? deviceSampleRate() : TC_SAMPLE_RATE;
    }

    int submitEngineWork (int op, const char* path)
    {
        return engineWorkQueue().submitCustom (
            op, path, (double) currentAudioSampleRate());
    }

    struct AudioDeviceCatalog
    {
        std::vector<tc::AudioDevice> devices;
    };

    bool deviceTypeHasRealDevices (juce::AudioIODeviceType* type)
    {
        if (type == nullptr)
            return false;

        for (int direction = 0; direction < 2; ++direction)
        {
            const auto names = type->getDeviceNames (direction == 0);
            for (const auto& name : names)
                if (! name.startsWith ("System Default"))
                    return true;
        }

        return false;
    }

    /* Read the device names from the JUCE device type that opens the stream.
     * Android Oboe adds the device kind to each name ("USB device" and so on),
     * so a name lookup also gives the USB flag. */
    AudioDeviceCatalog enumerateAudioDevices()
    {
        AudioDeviceCatalog catalog;

        juce::MessageManager::getInstance();
        juce::AudioDeviceManager probe;
        auto& types = probe.getAvailableDeviceTypes();

        juce::AudioIODeviceType* chosen = nullptr;
        for (auto* type : types)
        {
            if (deviceTypeHasRealDevices (type))
            {
                chosen = type;
                break;
            }
        }

        if (chosen == nullptr)
            return catalog;

        for (int direction = 0; direction < 2; ++direction)
        {
            const bool isInput = direction == 0;
            const auto names = chosen->getDeviceNames (isInput);

            for (const auto& name : names)
            {
                if (name.startsWith ("System Default"))
                    continue;

                tc::AudioDevice device;
                device.name = name.toStdString();
                device.id = tc::audioDeviceIdFromName (device.name, isInput);
                device.isInput = isInput;
                device.isUsb = tc::isUsbAudioDeviceName (device.name);
                catalog.devices.push_back (std::move (device));
            }
        }

        return catalog;
    }

    juce::String deviceNameForId (const AudioDeviceCatalog& catalog, int id, bool isInput)
    {
        for (const auto& device : catalog.devices)
            if (device.isInput == isInput && device.id == id)
                return juce::String (device.name);

        return {};
    }

    /* Opens the device and starts the callback. Call with stateLock held.
     * wantInput asks for the two inputs the USB interface gives. */
    int startEngine (bool wantInput)
    {
        if (engineRunning())
            return 0;

        engineWantsInput() = wantInput;

        /* JUCE checks that device calls run on its message thread. The thread
         * that creates the MessageManager becomes that thread, so the UI
         * (platform channel) thread takes the part. It is created once and kept
         * for the life of the process. */
        juce::MessageManager::getInstance();
        engineWorkQueue().ensureStarted();
        engineRecordingThread().ensureStarted();

        const auto catalog = enumerateAudioDevices();
        auto choice = tc::chooseAudioDevices (
            catalog.devices,
            pinnedInputDeviceId().load (std::memory_order_relaxed),
            pinnedOutputDeviceId().load (std::memory_order_relaxed),
            true);
        juce::String selectedInputName = deviceNameForId (catalog, choice.inputId, true);
        juce::String selectedOutputName = deviceNameForId (catalog, choice.outputId, false);

        const auto tryOpen = [] (const juce::String& inputName,
                                 const juce::String& outputName,
                                 int inputChannels) -> std::unique_ptr<juce::AudioDeviceManager>
        {
            auto candidate = std::make_unique<juce::AudioDeviceManager>();
            juce::AudioDeviceManager::AudioDeviceSetup setup;
            setup.inputDeviceName = inputChannels > 0 ? inputName : juce::String();
            setup.outputDeviceName = outputName;
            const juce::String error = candidate->initialise (
                inputChannels, 2, nullptr, true, juce::String(), &setup);
            auto* candidateDevice = candidate->getCurrentAudioDevice();
            if (error.isNotEmpty() || candidateDevice == nullptr || ! candidateDevice->isOpen())
                return nullptr;
            return candidate;
        };

        std::unique_ptr<juce::AudioDeviceManager> manager;

        if (wantInput)
        {
            /* Some interfaces open with two inputs, some only with one. */
            manager = tryOpen (selectedInputName, selectedOutputName, 2);
            if (manager == nullptr)
                manager = tryOpen (selectedInputName, selectedOutputName, 1);
        }
        else
        {
            manager = tryOpen ({}, selectedOutputName, 0);
        }

        /* An input can fail to open on a device that only has outputs. The
         * output alone still opens, and the chain plays its test tone. */
        if (manager == nullptr)
            manager = tryOpen ({}, selectedOutputName, 0);

        /* A USB plug or unplug may change the list while the first open runs.
         * Enumerate again and try the new best choice once. */
        if (manager == nullptr)
        {
            const auto freshCatalog = enumerateAudioDevices();
            const auto freshChoice = tc::chooseAudioDevices (
                freshCatalog.devices,
                pinnedInputDeviceId().load (std::memory_order_relaxed),
                pinnedOutputDeviceId().load (std::memory_order_relaxed),
                true);
            const juce::String freshInputName = wantInput
                ? deviceNameForId (freshCatalog, freshChoice.inputId, true) : juce::String();
            const juce::String freshOutputName =
                deviceNameForId (freshCatalog, freshChoice.outputId, false);

            if (freshInputName != selectedInputName || freshOutputName != selectedOutputName)
            {
                choice = freshChoice;
                selectedInputName = freshInputName;
                selectedOutputName = freshOutputName;

                if (wantInput)
                {
                    manager = tryOpen (selectedInputName, selectedOutputName, 2);
                    if (manager == nullptr)
                        manager = tryOpen (selectedInputName, selectedOutputName, 1);
                }
                if (manager == nullptr)
                    manager = tryOpen ({}, selectedOutputName, 0);
            }
        }

        if (manager == nullptr)
            return 1;

        auto* device = manager->getCurrentAudioDevice();
        if (device == nullptr || ! device->isOpen())
            return 1;

        /* Request the tuned buffer size before the callback is attached. JUCE's
         * Oboe backend already opens float LowLatency streams; this sets the
         * frames per buffer to a whole number of device bursts. */
        {
            std::vector<int> available;
            for (const int size : device->getAvailableBufferSizes())
                available.push_back (size);

            const int explicitFrames = requestedBufferFrames();
            const int target = explicitFrames > 0
                ? tc::chooseBufferSizeForFrames (available, explicitFrames)
                : tc::chooseBufferSizeForMode (available, requestedBufferMode());
            if (target > 0 && target != device->getCurrentBufferSizeSamples())
            {
                auto bufferSetup = manager->getAudioDeviceSetup();
                bufferSetup.bufferSize = target;
                const auto bufferError = manager->setAudioDeviceSetup (bufferSetup, true);
                if (bufferError.isNotEmpty())
                {
                    /* A device may reject a very large request. Fall back to
                     * the device default buffer instead of failing to start. */
                    bufferSetup.bufferSize = 0;
                    manager->setAudioDeviceSetup (bufferSetup, true);
                }
                device = manager->getCurrentAudioDevice();
            }

            if (device == nullptr || ! device->isOpen())
                return 1;
        }

        deviceName() = device->getName();
        deviceSampleRate() = juce::roundToInt (device->getCurrentSampleRate());
        inputChannelCount() = device->getActiveInputChannels().countNumberOfSetBits();
        selectedInputChannel().store (-1, std::memory_order_relaxed);
        const bool hasInput = inputChannelCount() > 0;
        activeInputDeviceId() = hasInput ? choice.inputId : -1;
        activeOutputDeviceId() = choice.outputId;
        activeInputDeviceName() = hasInput ? selectedInputName.toStdString() : std::string();
        activeOutputDeviceName() = selectedOutputName.toStdString();
        engineHasInput() = hasInput;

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

    int restartAudioEngineLocked (std::unique_lock<std::mutex>& lock);

    /* Reopen the audio device when the selected devices changed. Call with
     * stateLock held. Returns 1 when reopened, 0 when unchanged, -1 on error. */
    int refreshAudioSelectionLocked (std::unique_lock<std::mutex>& lock)
    {
        if (! engineRunning())
            return 0;

        const auto catalog = enumerateAudioDevices();
        const auto choice = tc::chooseAudioDevices (
            catalog.devices,
            pinnedInputDeviceId().load (std::memory_order_relaxed),
            pinnedOutputDeviceId().load (std::memory_order_relaxed),
            true);

        if (! tc::audioSelectionChanged (choice, activeInputDeviceId(),
                                         activeOutputDeviceId(), engineWantsInput()))
            return 0;

        return restartAudioEngineLocked (lock) == 0 ? 1 : -1;
    }

    /* Close the stream outside the lock, then reopen with the current device
     * selection and buffer mode. Call with stateLock held. Returns 0 on
     * success, 1 when the reopen failed. */
    int restartAudioEngineLocked (std::unique_lock<std::mutex>& lock)
    {
        const bool wantInput = engineWantsInput();
        auto manager = std::move (deviceManager());
        engineRunning() = false;
        deviceName().clear();
        deviceSampleRate() = 0;
        inputChannelCount() = 0;
        selectedInputChannel().store (-1, std::memory_order_relaxed);
        activeInputDeviceId() = -1;
        activeOutputDeviceId() = -1;
        activeInputDeviceName().clear();
        activeOutputDeviceName().clear();
        engineHasInput() = false;

        /* An output-only start is a deliberate user choice. A fallback after
         * a failed input keeps engineWantsInput(), so the next device change
         * tries the guitar input again. */
        lock.unlock();
        if (manager != nullptr)
        {
            manager->removeAudioCallback (&outputCallback);
            manager->closeAudioDevice();
        }
        lock.lock();

        return startEngine (wantInput) == 0 ? 0 : 1;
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
        activeInputDeviceId() = -1;
        activeOutputDeviceId() = -1;
        activeInputDeviceName().clear();
        activeOutputDeviceName().clear();
        engineHasInput() = false;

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
        activeInputDeviceId() = -1;
        activeOutputDeviceId() = -1;
        activeInputDeviceName().clear();
        activeOutputDeviceName().clear();
        engineHasInput() = false;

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
            engineWantsInput() = false;
            deviceName().clear();
            deviceSampleRate() = 0;
            inputChannelCount() = 0;
            selectedInputChannel().store (-1, std::memory_order_relaxed);
            activeInputDeviceId() = -1;
            activeOutputDeviceId() = -1;
            activeInputDeviceName().clear();
            activeOutputDeviceName().clear();
            engineHasInput() = false;
        }

        /* Stop the device outside the lock. Closing it waits for the audio
         * thread to leave the callback. */
        manager->removeAudioCallback (&outputCallback);
        manager->closeAudioDevice();

        outputCallback.cancelLoopback();
        outputCallback.pauseBackingTrack();
        outputCallback.collectBackingTrackRetired();

        /* Flush and close any active recording after the stream is closed. */
        if (engineRecordingThread().isRecording())
            engineRecordingThread().stopRecording();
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

    int tc_engine_list_audio_devices (int is_input, TcAudioDeviceInfo* devices, int max_count)
    {
        if (is_input != 0 && is_input != 1)
            return -1;

        const auto catalog = enumerateAudioDevices();
        const bool wantInput = is_input == 1;

        if (devices == nullptr)
        {
            int total = 0;
            for (const auto& device : catalog.devices)
                if (device.isInput == wantInput)
                    ++total;
            return total;
        }

        if (max_count <= 0)
            return 0;

        int written = 0;
        for (const auto& device : catalog.devices)
        {
            if (device.isInput != wantInput)
                continue;
            if (written >= max_count)
                break;

            TcAudioDeviceInfo& info = devices[written];
            info.id = device.id;
            info.is_usb = device.isUsb ? 1 : 0;
            std::snprintf (info.name, sizeof (info.name), "%s", device.name.c_str());
            ++written;
        }
        return written;
    }

    int tc_engine_set_audio_device_ids (int input_id, int output_id)
    {
        std::unique_lock<std::mutex> lock (stateLock());
        const auto catalog = enumerateAudioDevices();

        const auto valid = [&catalog] (int id, bool isInput)
        {
            if (id == -1)
                return true;
            if (id < 0)
                return false;

            for (const auto& device : catalog.devices)
                if (device.isInput == isInput && device.id == id)
                    return true;

            return false;
        };

        if (! valid (input_id, true) || ! valid (output_id, false))
            return 1;

        pinnedInputDeviceId().store (input_id, std::memory_order_relaxed);
        pinnedOutputDeviceId().store (output_id, std::memory_order_relaxed);
        return refreshAudioSelectionLocked (lock) < 0 ? 1 : 0;
    }

    int tc_engine_audio_input_device_id(void)
    {
        return pinnedInputDeviceId().load (std::memory_order_relaxed);
    }

    int tc_engine_audio_output_device_id(void)
    {
        return pinnedOutputDeviceId().load (std::memory_order_relaxed);
    }

    int tc_engine_refresh_audio_devices (void)
    {
        std::unique_lock<std::mutex> lock (stateLock());
        return refreshAudioSelectionLocked (lock);
    }

    int tc_engine_audio_sample_rate(void)
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        return deviceSampleRate();
    }

    int tc_engine_set_audio_buffer_mode(int mode)
    {
        if (! tc::isValidAudioBufferMode (mode))
            return 1;

        std::unique_lock<std::mutex> lock (stateLock());
        const int previous = requestedBufferMode();
        if (previous == mode && requestedBufferFrames() == 0)
            return 0;

        const int previousFrames = requestedBufferFrames();
        requestedBufferMode() = mode;
        requestedBufferFrames() = 0;
        if (! engineRunning())
            return 0;

        if (restartAudioEngineLocked (lock) == 0)
            return 0;

        /* Keep the engine usable even if the new buffer size failed. */
        requestedBufferMode() = previous;
        requestedBufferFrames() = previousFrames;
        restartAudioEngineLocked (lock);
        return 1;
    }

    int tc_engine_set_audio_buffer_frames(int frames)
    {
        if (frames < 0 || (frames > 0 && (frames < 32 || frames > 8192)))
            return 1;

        std::unique_lock<std::mutex> lock (stateLock());
        const int previous = requestedBufferFrames();
        if (previous == frames)
            return 0;

        requestedBufferFrames() = frames;
        if (! engineRunning())
            return 0;

        if (restartAudioEngineLocked (lock) == 0)
            return 0;

        requestedBufferFrames() = previous;
        restartAudioEngineLocked (lock);
        return 1;
    }

    int tc_engine_audio_buffer_mode(void)
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        return requestedBufferMode();
    }

    int tc_engine_audio_buffer_size(void)
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        auto* manager = deviceManager().get();
        auto* device = manager != nullptr ? manager->getCurrentAudioDevice() : nullptr;
        return device != nullptr ? device->getCurrentBufferSizeSamples() : 0;
    }

    int tc_engine_fix_audio_glitches(void)
    {
        return tc_engine_set_audio_buffer_mode (tc::audioBufferModeGlitchFix);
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

    int tc_engine_set_bypass_states(const int* blocks, const int* bypassed, int count)
    {
        if (blocks == nullptr || bypassed == nullptr || count <= 0 || count > TC_BLOCK_COUNT)
            return 1;

        for (int i = 0; i < count; ++i)
        {
            if (blocks[i] < 0 || blocks[i] >= TC_BLOCK_COUNT)
                return 1;
            if (bypassed[i] != 0 && bypassed[i] != 1)
                return 1;
        }

        outputCallback.setBypassStates (blocks, bypassed, count);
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

#if TC_USE_NAM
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
        return submitEngineWork (engineWorkLoadNam, path);
    }

    int tc_engine_unload_nam_model(void)
    {
        return submitEngineWork (engineWorkUnloadNam, nullptr);
    }

    int tc_engine_nam_model_loaded(void)
    {
        return outputCallback.namModelLoaded() ? 1 : 0;
    }

    int tc_engine_load_ir(const char* path)
    {
        if (path == nullptr || path[0] == '\0')
            return 1;
        if (! irPathQueue().push (std::filesystem::path (path)))
            return 1;
        return submitEngineWork (engineWorkProcessIrQueue, nullptr);
    }

    int tc_engine_unload_ir(void)
    {
        return submitEngineWork (engineWorkUnloadIr, nullptr);
    }

    int tc_engine_ir_loaded(void)
    {
        return outputCallback.impulseResponseLoaded() ? 1 : 0;
    }

    int tc_engine_queue_ir_path(const char* path)
    {
        if (path == nullptr || path[0] == '\0')
            return 1;
        return irPathQueue().push (std::filesystem::path (path)) ? 0 : 1;
    }

    int tc_engine_process_ir_queue(void)
    {
        return submitEngineWork (engineWorkProcessIrQueue, nullptr);
    }

    int tc_engine_load_backing_track(const char* path)
    {
        if (path == nullptr || path[0] == '\0')
            return 1;
        return submitEngineWork (engineWorkLoadBacking, path);
    }

    int tc_engine_unload_backing_track(void)
    {
        return submitEngineWork (engineWorkUnloadBacking, nullptr);
    }

    int tc_engine_backing_track_loaded(void)
    {
        return outputCallback.backingTrackLoaded() ? 1 : 0;
    }

    int tc_engine_set_backing_track_playing(int playing)
    {
        if (playing != 0 && playing != 1)
            return 1;
        outputCallback.setBackingTrackPlaying (playing == 1);
        return 0;
    }

    int tc_engine_backing_track_playing(void)
    {
        return outputCallback.backingTrackPlaying() ? 1 : 0;
    }

    int tc_engine_set_backing_track_loop(int loop)
    {
        if (loop != 0 && loop != 1)
            return 1;
        outputCallback.setBackingTrackLoop (loop == 1);
        return 0;
    }

    int tc_engine_backing_track_loop(void)
    {
        return outputCallback.backingTrackLoop() ? 1 : 0;
    }

    int tc_engine_set_backing_track_volume(float volume)
    {
        if (! std::isfinite (volume) || volume < 0.0f || volume > 1.0f)
            return 1;
        outputCallback.setBackingTrackVolume (volume);
        return 0;
    }

    float tc_engine_backing_track_volume(void)
    {
        return outputCallback.backingTrackVolume();
    }

    int tc_engine_backing_track_frames(void)
    {
        return outputCallback.backingTrackFrames();
    }

    int tc_engine_backing_track_position_frames(void)
    {
        return outputCallback.backingTrackPositionFrames();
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

    int tc_engine_set_tuner_output_muted(int muted)
    {
        if (muted != 0 && muted != 1)
            return 1;
        outputCallback.setTunerOutputMuted(muted == 1);
        return 0;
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

    int tc_engine_apply_rig_state (const int* chainOrder, int chainCount,
                                  const int* gridSlots, const int* gridOutputs,
                                  int gridRows, int gridColumns,
                                  const float* mixerLevels, const float* mixerPans,
                                  const int* mixerSeparateB, const int* mixerPhaseB,
                                  const int* mixerMute, const float* mixerOutputLevels,
                                  int mixerPairs,
                                  const int* splitColumns, const int* mixColumns,
                                  const int* splitterTypes, const int* splitterStereo,
                                  const int* splitterMode, const int* splitterMute,
                                  const float* splitterBalances,
                                  const float* splitterLevelA,
                                  const float* splitterLevelB,
                                  const float* splitterFrequency,
                                  int splitterPairs,
                                  const int* parameterIds, const float* parameterValues,
                                  int parameterCount,
                                  const int* bypassBlocks, const int* bypassFlags,
                                  int bypassCount)
    {
        if (chainOrder == nullptr || chainCount != TC_BLOCK_COUNT
            || gridSlots == nullptr || gridOutputs == nullptr
            || gridRows != TC_GRID_ROWS || gridColumns != TC_GRID_COLUMNS
            || mixerLevels == nullptr || mixerPans == nullptr
            || mixerSeparateB == nullptr || mixerPhaseB == nullptr
            || mixerMute == nullptr || mixerOutputLevels == nullptr
            || mixerPairs != TC_GRID_ROWS / 2
            || splitColumns == nullptr || mixColumns == nullptr
            || splitterTypes == nullptr || splitterStereo == nullptr
            || splitterMode == nullptr || splitterMute == nullptr
            || splitterBalances == nullptr || splitterLevelA == nullptr
            || splitterLevelB == nullptr || splitterFrequency == nullptr
            || splitterPairs != TC_GRID_ROWS / 2
            || parameterCount < 0 || bypassCount < 0)
            return 1;

        bool seen[TC_BLOCK_COUNT] = {};
        for (int i = 0; i < chainCount; ++i)
        {
            const int block = chainOrder[i];
            if (block < 0 || block >= TC_BLOCK_COUNT || seen[block])
                return 1;
            seen[block] = true;
        }
        for (int i = 0; i < gridRows * gridColumns; ++i)
        {
            const int block = gridSlots[i];
            if (block < -1 || block >= TC_BLOCK_COUNT)
                return 1;
        }
        for (int row = 0; row < gridRows; ++row)
        {
            if (gridOutputs[row] != 0 && gridOutputs[row] != 1)
                return 1;
        }
        for (int row = 0; row < TC_GRID_ROWS; ++row)
        {
            if (! std::isfinite (mixerLevels[row]) || mixerLevels[row] < 0.0f || mixerLevels[row] > 100.0f)
                return 1;
            if (! std::isfinite (mixerPans[row]) || mixerPans[row] < 0.0f || mixerPans[row] > 100.0f)
                return 1;
        }
        for (int pair = 0; pair < mixerPairs; ++pair)
        {
            if (mixerSeparateB[pair] != 0 && mixerSeparateB[pair] != 1)
                return 1;
            if (mixerPhaseB[pair] != 0 && mixerPhaseB[pair] != 1)
                return 1;
            if (mixerMute[pair] != 0 && mixerMute[pair] != 1)
                return 1;
            if (! std::isfinite (mixerOutputLevels[pair])
                || mixerOutputLevels[pair] < 0.0f || mixerOutputLevels[pair] > 100.0f)
                return 1;
        }
        for (int pair = 0; pair < splitterPairs; ++pair)
        {
            if (splitColumns[pair] < 0 || splitColumns[pair] >= TC_GRID_COLUMNS)
                return 1;
            if (mixColumns[pair] < 1 || mixColumns[pair] > TC_GRID_COLUMNS)
                return 1;
            if (mixColumns[pair] <= splitColumns[pair])
                return 1;
            if (splitterTypes[pair] < 0 || splitterTypes[pair] > 2)
                return 1;
            if (splitterStereo[pair] != 0 && splitterStereo[pair] != 1)
                return 1;
            if (splitterMode[pair] != 0 && splitterMode[pair] != 1)
                return 1;
            if (splitterMute[pair] != 0 && splitterMute[pair] != 1)
                return 1;
            if (! std::isfinite (splitterBalances[pair])
                || splitterBalances[pair] < 0.0f || splitterBalances[pair] > 100.0f)
                return 1;
            if (! std::isfinite (splitterLevelA[pair])
                || splitterLevelA[pair] < 0.0f || splitterLevelA[pair] > 100.0f)
                return 1;
            if (! std::isfinite (splitterLevelB[pair])
                || splitterLevelB[pair] < 0.0f || splitterLevelB[pair] > 100.0f)
                return 1;
            if (! std::isfinite (splitterFrequency[pair])
                || splitterFrequency[pair] < 0.0f || splitterFrequency[pair] > 100.0f)
                return 1;
        }
        if (parameterCount > 0
            && (parameterIds == nullptr || parameterValues == nullptr))
            return 1;
        for (int i = 0; i < parameterCount; ++i)
        {
            if (parameterIds[i] < 0 || parameterIds[i] >= tc::ToneChain::parameterCount)
                return 1;
            if (! std::isfinite (parameterValues[i])
                || parameterValues[i] < 0.0f || parameterValues[i] > 100.0f)
                return 1;
        }
        if (bypassCount > 0
            && (bypassBlocks == nullptr || bypassFlags == nullptr))
            return 1;
        for (int i = 0; i < bypassCount; ++i)
        {
            if (bypassBlocks[i] < 0 || bypassBlocks[i] >= TC_BLOCK_COUNT)
                return 1;
            if (bypassFlags[i] != 0 && bypassFlags[i] != 1)
                return 1;
        }

        outputCallback.applyRigState (chainOrder, chainCount, gridSlots, gridOutputs,
                                      gridRows, gridColumns, mixerLevels, mixerPans,
                                      mixerSeparateB, mixerPhaseB, mixerMute,
                                      mixerOutputLevels, mixerPairs, splitColumns,
                                      mixColumns, splitterTypes, splitterStereo,
                                      splitterMode, splitterMute, splitterBalances,
                                      splitterLevelA, splitterLevelB,
                                      splitterFrequency, splitterPairs,
                                      parameterIds, parameterValues, parameterCount,
                                      bypassBlocks, bypassFlags, bypassCount);
        return 0;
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
                                  const int* separateB, const int* phaseB,
                                  const int* mute, const float* outputLevels, int pairs)
    {
        if (levels == nullptr || pans == nullptr || separateB == nullptr
            || phaseB == nullptr || mute == nullptr || outputLevels == nullptr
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
            if (phaseB[pair] != 0 && phaseB[pair] != 1)
                return 1;
            if (mute[pair] != 0 && mute[pair] != 1)
                return 1;
            if (! std::isfinite (outputLevels[pair])
                || outputLevels[pair] < 0.0f || outputLevels[pair] > 100.0f)
                return 1;
        }

        outputCallback.setGridMixer (levels, pans, separateB, phaseB, mute, outputLevels);
        return 0;
    }

    int tc_engine_set_grid_splitter (const int* splitColumns, const int* mixColumns,
                                     const int* types, const int* stereo, const int* mode,
                                     const int* mute, const float* balances,
                                     const float* levelA, const float* levelB,
                                     const float* frequencies, int pairs)
    {
        if (splitColumns == nullptr || mixColumns == nullptr || types == nullptr
            || stereo == nullptr || mode == nullptr || mute == nullptr
            || balances == nullptr || levelA == nullptr || levelB == nullptr
            || frequencies == nullptr || pairs != TC_GRID_ROWS / 2)
            return 1;
        for (int pair = 0; pair < pairs; ++pair)
        {
            if (splitColumns[pair] < 0 || splitColumns[pair] >= TC_GRID_COLUMNS)
                return 1;
            if (mixColumns[pair] <= splitColumns[pair]
                || mixColumns[pair] > TC_GRID_COLUMNS)
                return 1;
            if (types[pair] < 0 || types[pair] > 2)
                return 1;
            if (stereo[pair] != 0 && stereo[pair] != 1)
                return 1;
            if (mode[pair] != 0 && mode[pair] != 1)
                return 1;
            if (mute[pair] != 0 && mute[pair] != 1)
                return 1;
            for (const float* values : { balances, levelA, levelB, frequencies })
            {
                if (! std::isfinite (values[pair])
                    || values[pair] < 0.0f || values[pair] > 100.0f)
                    return 1;
            }
        }

        outputCallback.setGridSplitter (splitColumns, mixColumns, types, stereo, mode,
                                        mute, balances, levelA, levelB, frequencies);
        return 0;
    }

    int tc_engine_start_recording(const char* path)
    {
        if (path == nullptr || path[0] == '\0')
            return 1;

        int sampleRate = 0;
        {
            const std::lock_guard<std::mutex> lock (stateLock());
            if (! engineRunning())
                return 1;
            sampleRate = deviceSampleRate();
        }
        if (sampleRate <= 0)
            return 1;
        return engineRecordingThread().startRecording (path, (double) sampleRate);
    }

    int tc_engine_stop_recording(void)
    {
        return engineRecordingThread().stopRecording();
    }

    int tc_engine_is_recording(void)
    {
        return engineRecordingThread().isRecording() ? 1 : 0;
    }

    int tc_engine_recording_frames(void)
    {
        const auto frames = engineRecordingThread().recordingFrames();
        return frames > 0x7fffffffull ? 0x7fffffffull : (int) frames;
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

    int tc_engine_loopback_start(void)
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        if (! engineRunning() || inputChannelCount() <= 0)
            return 1;
        outputCallback.armLoopback();
        return 0;
    }

    int tc_engine_loopback_status(void)
    {
        return outputCallback.loopbackStatus();
    }

    int tc_engine_loopback_result(double* latency_ms, int* lag_samples)
    {
        const std::lock_guard<std::mutex> lock (stateLock());
        return outputCallback.loopbackResult (latency_ms, lag_samples);
    }

    int tc_engine_loopback_cancel(void)
    {
        outputCallback.cancelLoopback();
        return 0;
    }

    float tc_engine_take_input_peak_level(void)
    {
        return outputCallback.takeInputPeakLevel();
    }

    float tc_engine_take_feedback_level(void)
    {
        return outputCallback.takeFeedbackLevel();
    }

    int tc_engine_take_input_clip_count(void)
    {
        return outputCallback.takeInputClipCount();
    }

    int tc_engine_take_output_clip_count(void)
    {
        return outputCallback.takeOutputClipCount();
    }

    int tc_engine_take_non_finite_sample_count(void)
    {
        return outputCallback.takeNonFiniteSampleCount();
    }

    int tc_engine_take_missed_block_deadline_count(void)
    {
        return outputCallback.takeMissedBlockDeadlineCount();
    }

    double tc_engine_take_avg_block_time_ms(void)
    {
        return outputCallback.takeAvgBlockTimeMs();
    }

    double tc_engine_take_max_block_time_ms(void)
    {
        return outputCallback.takeMaxBlockTimeMs();
    }

    double tc_engine_session_seconds(void)
    {
        return outputCallback.sessionSeconds();
    }

    int tc_engine_set_safety_limiter(int enabled)
    {
        outputCallback.setSafetyLimiter (enabled != 0);
        return 0;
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
