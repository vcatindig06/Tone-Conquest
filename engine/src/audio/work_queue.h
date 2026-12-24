/*
 * Tone Conquest — audio work queue and slow worker thread.
 *
 * The audio callback copies each processed block into a preallocated slot and
 * pushes it into a lock-free single-producer queue. A worker thread pops the
 * blocks and does the slow work: level meter updates and WAV recording. File
 * load and unload requests travel to the same worker through a second
 * lock-free command queue.
 *
 * pushBlock() never locks, allocates, or waits. Command submission is for the
 * UI thread and waits for the worker result.
 */
#ifndef TC_AUDIO_WORK_QUEUE_H
#define TC_AUDIO_WORK_QUEUE_H

#include "lock_free_queue.h"
#include "wav_recorder.h"

#include <array>
#include <atomic>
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
        static constexpr int maxFrames = WavRecorder::maxBlockFrames;
        float raw[maxFrames] {};
        float left[maxFrames] {};
        float right[maxFrames] {};
        int frames = 0;
    };

    struct WorkCommand
    {
        enum class Type : int
        {
            custom = 0,
            startRecording = 1,
            stopRecording = 2,
        };

        Type type = Type::custom;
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

        /* 0 success, 1 invalid path, 2 file open failed, 3 already recording. */
        int startRecording (const char* path, double sampleRate)
        {
            if (path == nullptr || path[0] == '\0'
                || std::strlen (path) >= maxPathLength)
                return 1;

            WorkCommand command;
            command.type = WorkCommand::Type::startRecording;
            std::strncpy (command.path, path, maxPathLength - 1);
            command.sampleRate = sampleRate;
            return submitAndWait (command);
        }

        int stopRecording()
        {
            WorkCommand command;
            command.type = WorkCommand::Type::stopRecording;
            return submitAndWait (command);
        }

        bool isRecording() const noexcept
        {
            return recordingActive.load (std::memory_order_acquire);
        }

        std::uint64_t recordingFrames() const noexcept
        {
            return recordedFrames.load (std::memory_order_acquire);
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
            command.type = WorkCommand::Type::custom;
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

            stopRecorder();
        }

        void processBlock (const AudioBlock& block) noexcept
        {
            float peak = 0.0f;
            for (int i = 0; i < block.frames; ++i)
            {
                peak = std::max (peak, std::abs (block.left[i]));
                peak = std::max (peak, std::abs (block.right[i]));
            }

            float current = peakLevel.load (std::memory_order_relaxed);
            while (peak > current
                   && ! peakLevel.compare_exchange_weak (
                          current, peak, std::memory_order_acq_rel,
                          std::memory_order_relaxed))
            {
            }

            if (recordingActive.load (std::memory_order_acquire))
            {
                if (! recorder.write (block.left, block.right, block.frames))
                    stopRecorder();
                else
                    recordedFrames.store (recorder.frames(),
                                          std::memory_order_release);
            }
        }

        void processCommand (const WorkCommand& command)
        {
            int status = 1;
            switch (command.type)
            {
                case WorkCommand::Type::startRecording:
                    if (recordingActive.load (std::memory_order_acquire))
                    {
                        status = 3;
                    }
                    else if (command.sampleRate <= 0.0
                             || ! recorder.start (command.path,
                                                  (int) command.sampleRate))
                    {
                        status = 2;
                    }
                    else
                    {
                        recordedFrames.store (0, std::memory_order_release);
                        recordingActive.store (true, std::memory_order_release);
                        status = 0;
                    }
                    break;

                case WorkCommand::Type::stopRecording:
                    stopRecorder();
                    status = 0;
                    break;

                case WorkCommand::Type::custom:
                    status = commandHandler != nullptr
                        ? commandHandler (commandContext, command) : 1;
                    break;
            }

            {
                const std::lock_guard<std::mutex> lock (waitMutex);
                syncResult = status;
                syncDone = true;
            }
            waitCondition.notify_all();
        }

        void stopRecorder()
        {
            if (recorder.isOpen())
            {
                recordedFrames.store (recorder.frames(), std::memory_order_release);
                recorder.stop();
            }
            recordingActive.store (false, std::memory_order_release);
        }

        std::array<AudioBlock, (std::size_t) blockCapacity> blocks {};
        LockFreeQueue<AudioBlock*, blockCapacity> blockQueue;
        std::atomic<std::uint32_t> writeIndex { 0 };

        LockFreeQueue<WorkCommand, commandCapacity> commandQueue;

        std::atomic<float> peakLevel { 0.0f };
        std::atomic<std::uint64_t> droppedBlocks { 0 };

        WavRecorder recorder;
        std::atomic<bool> recordingActive { false };
        std::atomic<std::uint64_t> recordedFrames { 0 };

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
