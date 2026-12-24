/*
 * Tone Conquest — audio work queue and slow worker thread.
 *
 * The audio callback copies each processed block into a preallocated slot and
 * pushes it into a lock-free single-producer queue. A worker thread pops the
 * blocks and does the slow work: level meter updates. File load and unload
 * requests travel to the same worker through a second lock-free command queue.
 * WAV recording has its own dedicated disk thread (wav_disk_thread.h), so slow
 * file work here cannot stall a recording.
 *
 * pushBlock() never locks, allocates, or waits. Command submission is for the
 * UI thread and waits for the worker result.
 */
#ifndef TC_AUDIO_WORK_QUEUE_H
#define TC_AUDIO_WORK_QUEUE_H

#include "lock_free_queue.h"

#include <array>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstring>
#include <mutex>
#include <thread>

namespace tc
{
    struct AudioBlock
    {
        static constexpr int maxFrames = 256;
        float raw[maxFrames] {};
        float left[maxFrames] {};
        float right[maxFrames] {};
        int frames = 0;
    };

    struct WorkCommand
    {
        int op = 0;
        char path[1024] {};
        double sampleRate = 0.0;
    };

    class AudioWorkQueue
    {
    public:
        static constexpr int blockCapacity = 128;
        static constexpr int commandCapacity = 32;
        static constexpr std::size_t maxPathLength = sizeof (WorkCommand::path);

        using CommandHandler = int (*) (void* context, const WorkCommand& command);

        AudioWorkQueue() = default;
        ~AudioWorkQueue() { stopThread(); }

        AudioWorkQueue (const AudioWorkQueue&) = delete;
        AudioWorkQueue& operator= (const AudioWorkQueue&) = delete;

        /* Call before the worker starts to receive custom file work commands. */
        void setCommandHandler (CommandHandler handler, void* context) noexcept
        {
            commandHandler = handler;
            commandContext = context;
        }

        /* Starts the worker thread once. Call from the UI thread. */
        void ensureStarted()
        {
            const std::lock_guard<std::mutex> lock (threadMutex);
            if (started)
                return;

            quit.store (false, std::memory_order_release);
            worker = std::thread (&AudioWorkQueue::run, this);
            started = true;
            running.store (true, std::memory_order_release);
        }

        /* Audio thread only. Copies one block and queues it. When the queue is
         * full the block is dropped and counted, never blocking the callback. */
        bool pushBlock (const float* raw, const float* left, const float* right,
                        int frames) noexcept
        {
            if (! running.load (std::memory_order_acquire) || frames <= 0
                || left == nullptr || right == nullptr)
                return false;

            frames = frames < AudioBlock::maxFrames ? frames : AudioBlock::maxFrames;
            if (blockQueue.size() >= (std::uint32_t) blockCapacity)
            {
                droppedBlocks.fetch_add (1, std::memory_order_relaxed);
                return false;
            }

            const auto index = writeIndex.load (std::memory_order_relaxed);
            AudioBlock* slot = &blocks[(std::size_t) (index & (blockCapacity - 1))];
            for (int i = 0; i < frames; ++i)
            {
                slot->raw[i] = raw != nullptr ? raw[i] : 0.0f;
                slot->left[i] = left[i];
                slot->right[i] = right[i];
            }
            slot->frames = frames;

            if (! blockQueue.push (slot))
            {
                droppedBlocks.fetch_add (1, std::memory_order_relaxed);
                return false;
            }
            writeIndex.store (index + 1, std::memory_order_relaxed);
            return true;
        }

        /* Peak level of processed output since the previous call on the worker. */
        float takePeakLevel() noexcept
        {
            return peakLevel.exchange (0.0f, std::memory_order_acq_rel);
        }

        /* Peak input level since the previous call on the worker. */
        float takeInputPeakLevel() noexcept
        {
            return inputPeakLevel.exchange (0.0f, std::memory_order_acq_rel);
        }

        /* Feedback likelihood since the previous call on the worker, 0..1. */
        float takeFeedbackLevel() noexcept
        {
            return feedbackLevel.exchange (0.0f, std::memory_order_acq_rel);
        }

        std::uint64_t droppedBlockCount() const noexcept
        {
            return droppedBlocks.load (std::memory_order_relaxed);
        }

        /* UI thread. Queues a command and waits for the worker's status. */
        int submitAndWait (const WorkCommand& command)
        {
            const std::lock_guard<std::mutex> submitLock (submitMutex);
            ensureStarted();

            {
                const std::lock_guard<std::mutex> lock (waitMutex);
                syncResult = -1;
                syncDone = false;
            }

            bool queued = false;
            for (int attempt = 0; attempt < 2000; ++attempt)
            {
                if (commandQueue.push (command))
                {
                    queued = true;
                    break;
                }
                std::this_thread::sleep_for (std::chrono::milliseconds (1));
            }
            if (! queued)
                return 1;

            std::unique_lock<std::mutex> lock (waitMutex);
            waitCondition.wait (lock, [this] { return syncDone; });
            return syncResult;
        }

        int submitCustom (int op, const char* path, double sampleRate)
        {
            WorkCommand command;
            command.op = op;
            command.sampleRate = sampleRate;
            if (path != nullptr)
            {
                if (std::strlen (path) >= maxPathLength)
                    return 1;
                std::strncpy (command.path, path, maxPathLength - 1);
            }
            return submitAndWait (command);
        }

    private:
        void stopThread()
        {
            std::thread threadToJoin;
            {
                const std::lock_guard<std::mutex> lock (threadMutex);
                if (! started)
                    return;
                quit.store (true, std::memory_order_release);
                threadToJoin = std::move (worker);
                started = false;
                running.store (false, std::memory_order_release);
            }
            if (threadToJoin.joinable())
                threadToJoin.join();
        }

        void run()
        {
            while (! quit.load (std::memory_order_acquire))
            {
                bool didWork = false;

                AudioBlock* block = nullptr;
                for (int i = 0; i < blockCapacity && blockQueue.pop (block); ++i)
                {
                    processBlock (*block);
                    didWork = true;
                }

                WorkCommand command;
                while (commandQueue.pop (command))
                {
                    processCommand (command);
                    didWork = true;
                }

                if (! didWork)
                    std::this_thread::sleep_for (std::chrono::milliseconds (1));
            }
        }

        void processBlock (const AudioBlock& block) noexcept
        {
            float peak = 0.0f;
            float sumSquares = 0.0f;
            float inputPeak = 0.0f;
            for (int i = 0; i < block.frames; ++i)
            {
                peak = std::max (peak, std::abs (block.left[i]));
                peak = std::max (peak, std::abs (block.right[i]));
                sumSquares += block.left[i] * block.left[i];
                sumSquares += block.right[i] * block.right[i];
                inputPeak = std::max (inputPeak, std::abs (block.raw[i]));
            }
            const float rms = std::sqrt (sumSquares / std::max (1, block.frames * 2));
            const float crestFactor = peak / std::max (rms, 1.0e-6f);

            float current = peakLevel.load (std::memory_order_relaxed);
            while (peak > current
                   && ! peakLevel.compare_exchange_weak (
                          current, peak, std::memory_order_acq_rel,
                          std::memory_order_relaxed))
            {
            }

            float currentInput = inputPeakLevel.load (std::memory_order_relaxed);
            while (inputPeak > currentInput
                   && ! inputPeakLevel.compare_exchange_weak (
                          currentInput, inputPeak, std::memory_order_acq_rel,
                          std::memory_order_relaxed))
            {
            }

            /* Feedback is a sustained, low-crest tone. Normal playing has
             * transients and a much higher peak-to-RMS ratio, so it does not
             * keep this streak alive. */
            const float previousPeak = lastFeedbackPeak.load (std::memory_order_relaxed);
            const bool stablePeak = previousPeak <= 1.0e-6f
                || std::abs (peak - previousPeak) / std::max (previousPeak, 1.0e-6f) <= 0.20f;
            lastFeedbackPeak.store (peak, std::memory_order_relaxed);

            const bool feedbackCandidate = peak >= 0.75f
                && crestFactor <= 2.2f
                && stablePeak;

            int streak = feedbackStreak.load (std::memory_order_relaxed);
            if (feedbackCandidate)
            {
                if (streak < 100) ++streak;
            }
            else if (peak < 0.5f || crestFactor > 3.0f)
            {
                if (streak > 0) --streak;
            }
            feedbackStreak.store (streak, std::memory_order_relaxed);
            const float feedback = std::min (1.0f, feedbackStreak.load (std::memory_order_relaxed) / 20.0f);
            float currentFeedback = feedbackLevel.load (std::memory_order_relaxed);
            while (feedback > currentFeedback
                   && ! feedbackLevel.compare_exchange_weak (
                          currentFeedback, feedback, std::memory_order_acq_rel,
                          std::memory_order_relaxed))
            {
            }
        }

        void processCommand (const WorkCommand& command)
        {
            const int status = commandHandler != nullptr
                ? commandHandler (commandContext, command) : 1;

            {
                const std::lock_guard<std::mutex> lock (waitMutex);
                syncResult = status;
                syncDone = true;
            }
            waitCondition.notify_all();
        }

        std::array<AudioBlock, (std::size_t) blockCapacity> blocks {};
        LockFreeQueue<AudioBlock*, blockCapacity> blockQueue;
        std::atomic<std::uint32_t> writeIndex { 0 };

        LockFreeQueue<WorkCommand, commandCapacity> commandQueue;

        std::atomic<float> peakLevel { 0.0f };
        std::atomic<float> inputPeakLevel { 0.0f };
        std::atomic<float> feedbackLevel { 0.0f };
        std::atomic<int> feedbackStreak { 0 };
        std::atomic<float> lastFeedbackPeak { 0.0f };
        std::atomic<std::uint64_t> droppedBlocks { 0 };

        CommandHandler commandHandler = nullptr;
        void* commandContext = nullptr;

        std::mutex threadMutex;
        std::thread worker;
        bool started = false;
        std::atomic<bool> running { false };
        std::atomic<bool> quit { false };

        std::mutex submitMutex;
        std::mutex waitMutex;
        std::condition_variable waitCondition;
        int syncResult = -1;
        bool syncDone = false;
    };
}

#endif /* TC_AUDIO_WORK_QUEUE_H */
