/*
 * Tone Conquest — lock-free WAV recording disk thread.
 *
 * The audio callback copies processed stereo output into a preallocated slot
 * and pushes it into a lock-free single-producer queue only while recording is
 * active. A dedicated disk thread pops the blocks and writes a 16-bit stereo
 * WAV file. This thread does only disk writing, so file loading and meter work
 * on the main worker can never stall a recording.
 *
 * pushBlock() never locks, allocates, or waits. Start and stop come from the
 * UI thread and wait for the disk thread result.
 */
#ifndef TC_WAV_DISK_THREAD_H
#define TC_WAV_DISK_THREAD_H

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
    struct DiskBlock
    {
        static constexpr int maxFrames = WavRecorder::maxBlockFrames;
        float left[maxFrames] {};
        float right[maxFrames] {};
        int frames = 0;
    };

    class WavDiskThread
    {
    public:
        static constexpr int blockCapacity = 256;
        static constexpr int commandCapacity = 8;
        static constexpr std::size_t maxPathLength = 1024;

        WavDiskThread() = default;
        ~WavDiskThread() { stopThread(); }

        WavDiskThread (const WavDiskThread&) = delete;
        WavDiskThread& operator= (const WavDiskThread&) = delete;

        /* Starts the disk thread once. Call from the UI thread. */
        void ensureStarted()
        {
            const std::lock_guard<std::mutex> lock (threadMutex);
            if (started)
                return;

            quit.store (false, std::memory_order_release);
            worker = std::thread (&WavDiskThread::run, this);
            started = true;
            running.store (true, std::memory_order_release);
        }

        /* Audio thread only. Copies one stereo block when recording is active.
         * A full queue drops the block and counts it; the callback never waits. */
        bool pushBlock (const float* left, const float* right, int frames) noexcept
        {
            if (! recordingActive.load (std::memory_order_acquire)
                || ! running.load (std::memory_order_acquire)
                || left == nullptr || frames <= 0)
                return false;

            frames = frames < DiskBlock::maxFrames ? frames : DiskBlock::maxFrames;
            if (blockQueue.size() >= (std::uint32_t) blockCapacity)
            {
                droppedBlocks.fetch_add (1, std::memory_order_relaxed);
                return false;
            }

            const auto index = writeIndex.load (std::memory_order_relaxed);
            DiskBlock* slot = &blocks[(std::size_t) (index & (blockCapacity - 1))];
            for (int i = 0; i < frames; ++i)
            {
                slot->left[i] = left[i];
                slot->right[i] = right != nullptr ? right[i] : left[i];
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

        /* 0 success, 1 invalid path, 2 file open failed, 3 already recording. */
        int startRecording (const char* path, double sampleRate)
        {
            if (path == nullptr || path[0] == '\0'
                || std::strlen (path) >= maxPathLength)
                return 1;

            Command command;
            command.stop = false;
            controlSampleRate = sampleRate;
            std::strncpy (command.path, path, maxPathLength - 1);
            return submitAndWait (command);
        }

        int stopRecording()
        {
            Command command;
            command.stop = true;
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

    private:
        struct Command
        {
            bool stop = false;
            char path[maxPathLength] {};
        };

        int submitAndWait (const Command& command)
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

                DiskBlock* block = nullptr;
                for (int i = 0; i < blockCapacity && blockQueue.pop (block); ++i)
                {
                    if (recordingActive.load (std::memory_order_acquire))
                    {
                        if (! recorder.write (block->left, block->right, block->frames))
                        {
                            recorder.stop();
                            recordingActive.store (false, std::memory_order_release);
                        }
                        else
                        {
                            recordedFrames.store (recorder.frames(),
                                                  std::memory_order_release);
                        }
                    }
                    didWork = true;
                }

                Command command;
                while (commandQueue.pop (command))
                {
                    processCommand (command);
                    didWork = true;
                }

                if (! didWork)
                    std::this_thread::sleep_for (std::chrono::milliseconds (1));
            }

            if (recorder.isOpen())
            {
                recordedFrames.store (recorder.frames(), std::memory_order_release);
                recorder.stop();
            }
        }

        void processCommand (const Command& command)
        {
            int status = 0;
            if (command.stop)
            {
                if (recorder.isOpen())
                {
                    recordedFrames.store (recorder.frames(), std::memory_order_release);
                    recorder.stop();
                }
                recordingActive.store (false, std::memory_order_release);
            }
            else if (recordingActive.load (std::memory_order_acquire))
            {
                status = 3;
            }
            else if (controlSampleRate <= 0.0
                     || ! recorder.start (command.path, (int) controlSampleRate))
            {
                status = 2;
            }
            else
            {
                recordedFrames.store (0, std::memory_order_release);
                recordingActive.store (true, std::memory_order_release);
                status = 0;
            }

            {
                const std::lock_guard<std::mutex> lock (waitMutex);
                syncResult = status;
                syncDone = true;
            }
            waitCondition.notify_all();
        }

        std::array<DiskBlock, (std::size_t) blockCapacity> blocks {};
        LockFreeQueue<DiskBlock*, blockCapacity> blockQueue;
        std::atomic<std::uint32_t> writeIndex { 0 };

        LockFreeQueue<Command, commandCapacity> commandQueue;
        double controlSampleRate = 48000.0;

        WavRecorder recorder;
        std::atomic<bool> recordingActive { false };
        std::atomic<std::uint64_t> recordedFrames { 0 };
        std::atomic<std::uint64_t> droppedBlocks { 0 };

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

#endif /* TC_WAV_DISK_THREAD_H */
