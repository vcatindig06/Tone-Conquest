/*
 * Tone Conquest — single-producer, single-consumer lock-free queue.
 *
 * Fixed capacity (a power of two) and fixed slot storage. The producer and
 * the consumer use release/acquire counters, so push and pop never lock and
 * never allocate. Use one producer thread and one consumer thread only.
 */
#ifndef TC_LOCK_FREE_QUEUE_H
#define TC_LOCK_FREE_QUEUE_H

#include <atomic>
#include <cstdint>

namespace tc
{
    template <typename T, std::uint32_t Capacity>
    class LockFreeQueue
    {
    public:
        static_assert (Capacity > 0 && (Capacity & (Capacity - 1)) == 0,
                       "Capacity must be a power of two");

        /* Producer only. Returns false when the queue is full. */
        bool push (const T& item) noexcept
        {
            const auto write = writeCount.load (std::memory_order_relaxed);
            const auto read = readCount.load (std::memory_order_acquire);
            if (write - read >= Capacity)
                return false;

            buffer[write & (Capacity - 1)] = item;
            writeCount.store (write + 1, std::memory_order_release);
            return true;
        }

        /* Consumer only. Returns false when the queue is empty. */
        bool pop (T& item) noexcept
        {
            const auto read = readCount.load (std::memory_order_relaxed);
            const auto write = writeCount.load (std::memory_order_acquire);
            if (read == write)
                return false;

            item = buffer[read & (Capacity - 1)];
            readCount.store (read + 1, std::memory_order_release);
            return true;
        }

        bool empty() const noexcept
        {
            return readCount.load (std::memory_order_acquire)
                == writeCount.load (std::memory_order_acquire);
        }

        std::uint32_t size() const noexcept
        {
            const auto write = writeCount.load (std::memory_order_acquire);
            const auto read = readCount.load (std::memory_order_acquire);
            return write - read;
        }

    private:
        T buffer[Capacity] {};
        std::atomic<std::uint32_t> writeCount { 0 };
        std::atomic<std::uint32_t> readCount { 0 };
    };
}

#endif /* TC_LOCK_FREE_QUEUE_H */
