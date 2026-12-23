/*
 * Tone Conquest — pending impulse response path queue.
 *
 * A fixed-capacity FIFO of file paths. It uses one mutex and no atomics: the
 * UI thread pushes paths, and a control or worker thread drains them. The
 * audio callback never touches this queue, so no lock is taken in process().
 */
#ifndef TC_IR_PATH_QUEUE_H
#define TC_IR_PATH_QUEUE_H

#include <array>
#include <filesystem>
#include <mutex>

namespace tc
{
    class IrPathQueue
    {
    public:
        static constexpr int capacity = 16;

        bool push (const std::filesystem::path& path)
        {
            if (path.empty())
                return false;

            const std::lock_guard<std::mutex> lock (queueMutex);
            if (count >= capacity)
                return false;

            entries[writeIndex] = path;
            writeIndex = (writeIndex + 1) % capacity;
            ++count;
            return true;
        }

        bool pop (std::filesystem::path& path)
        {
            const std::lock_guard<std::mutex> lock (queueMutex);
            if (count <= 0)
                return false;

            path = entries[readIndex];
            entries[readIndex].clear();
            readIndex = (readIndex + 1) % capacity;
            --count;
            return true;
        }

        int size() const
        {
            const std::lock_guard<std::mutex> lock (queueMutex);
            return count;
        }

        void clear()
        {
            const std::lock_guard<std::mutex> lock (queueMutex);
            for (auto& entry : entries)
                entry.clear();
            readIndex = 0;
            writeIndex = 0;
            count = 0;
        }

    private:
        mutable std::mutex queueMutex;
        std::array<std::filesystem::path, (size_t) capacity> entries {};
        int readIndex = 0;
        int writeIndex = 0;
        int count = 0;
    };
}

#endif /* TC_IR_PATH_QUEUE_H */
