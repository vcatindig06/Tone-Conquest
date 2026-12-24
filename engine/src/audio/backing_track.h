/*
 * Tone Conquest — backing track WAV loader and lock-free loop mixer.
 *
 * loadWavBacking() runs on the slow worker thread. It reads a mono or stereo
 * PCM/float WAV file, resamples it to the engine rate and returns stereo
 * buffers ready for the audio thread.
 *
 * BackingTrackPlayer publishes a staged track through one atomic pointer.
 * The audio callback adopts it at a block boundary and pushes the replaced
 * buffer into a lock-free retired queue; only the control thread deletes
 * retired buffers. process() never locks or allocates.
 */
#ifndef TC_BACKING_TRACK_H
#define TC_BACKING_TRACK_H

#include "lock_free_queue.h"
#include "../dsp/ir_loader.h"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <string>
#include <vector>

namespace tc
{
    enum class BackingTrackLoadStatus
    {
        ok = 0,
        invalidPath = 1,
        loadFailed = 2,
    };

    struct BackingTrackAudio
    {
        std::vector<float> left;
        std::vector<float> right;
        double sourceSampleRate = 0.0;
        double sampleRate = 48000.0;
        int sourceChannels = 0;
        double lengthSeconds = 0.0;
    };

    inline BackingTrackLoadStatus loadWavBacking (
        const std::filesystem::path& path,
        double targetSampleRate,
        double maxLengthSeconds,
        BackingTrackAudio& out,
        std::string* error = nullptr)
    {
        out = BackingTrackAudio {};
        const auto fail = [error] (BackingTrackLoadStatus status, const char* message)
        {
            if (error != nullptr)
                *error = message;
            return status;
        };

        if (path.empty())
            return fail (BackingTrackLoadStatus::invalidPath, "backing track path is empty");

        std::string extension = path.extension().string();
        std::transform (extension.begin(), extension.end(), extension.begin(),
                        [] (unsigned char ch) { return (char) std::tolower (ch); });
        if (extension != ".wav")
            return fail (BackingTrackLoadStatus::invalidPath,
                         "backing track must be a .wav file");

        if (! std::isfinite (targetSampleRate) || targetSampleRate <= 0.0
            || ! std::isfinite (maxLengthSeconds) || maxLengthSeconds <= 0.0)
            return fail (BackingTrackLoadStatus::loadFailed, "invalid target sample rate");

        std::ifstream file (path, std::ios::binary | std::ios::ate);
        if (! file)
            return fail (BackingTrackLoadStatus::loadFailed, "could not open backing track file");

        const std::streamsize fileSize = file.tellg();
        if (fileSize < 12)
            return fail (BackingTrackLoadStatus::loadFailed, "file is too small to be a wav");

        file.seekg (0, std::ios::beg);
        std::vector<std::uint8_t> bytes ((size_t) fileSize);
        if (! file.read ((char*) bytes.data(), fileSize))
            return fail (BackingTrackLoadStatus::loadFailed, "could not read backing track file");

        if (! ir_detail::fourCC (bytes.data(), "RIFF")
            || ! ir_detail::fourCC (bytes.data() + 8, "WAVE"))
            return fail (BackingTrackLoadStatus::loadFailed, "file is not a RIFF/WAVE file");

        int formatTag = 0;
        int channels = 0;
        int sampleRate = 0;
        int bitsPerSample = 0;
        int blockAlign = 0;
        const std::uint8_t* dataChunk = nullptr;
        std::size_t dataBytes = 0;

        std::size_t offset = 12;
        while (offset + 8 <= bytes.size())
        {
            const std::uint8_t* header = bytes.data() + offset;
            const std::uint32_t chunkSize = ir_detail::readU32 (header + 4);
            const std::size_t body = offset + 8;
            if (body > bytes.size())
                break;

            const std::size_t available = bytes.size() - body;
            const std::size_t safeSize = std::min ((std::size_t) chunkSize, available);

            if (ir_detail::fourCC (header, "fmt ") && safeSize >= 16)
            {
                const std::uint8_t* fmt = bytes.data() + body;
                formatTag = (int) ir_detail::readU16 (fmt);
                channels = (int) ir_detail::readU16 (fmt + 2);
                sampleRate = (int) ir_detail::readU32 (fmt + 4);
                blockAlign = (int) ir_detail::readU16 (fmt + 12);
                bitsPerSample = (int) ir_detail::readU16 (fmt + 14);

                if (formatTag == 0xFFFE && safeSize >= 40)
                {
                    const std::uint16_t subFormat = ir_detail::readU16 (fmt + 24);
                    formatTag = (int) subFormat;
                }
            }
            else if (ir_detail::fourCC (header, "data"))
            {
                dataChunk = bytes.data() + body;
                dataBytes = safeSize;
            }

            const std::size_t next = body + safeSize + (safeSize & 1u);
            if (next <= offset)
                break;
            offset = next;
        }

        if (formatTag != 1 && formatTag != 3)
            return fail (BackingTrackLoadStatus::loadFailed,
                         "backing track must be PCM or float WAV audio");
        if (channels < 1 || channels > 2)
            return fail (BackingTrackLoadStatus::loadFailed,
                         "backing track must be mono or stereo");
        if (sampleRate <= 0 || blockAlign <= 0 || dataChunk == nullptr
            || dataBytes < (std::size_t) blockAlign)
            return fail (BackingTrackLoadStatus::loadFailed, "wav header is incomplete");

        const bool validBits = formatTag == 1
            ? (bitsPerSample == 8 || bitsPerSample == 16
               || bitsPerSample == 24 || bitsPerSample == 32)
            : (bitsPerSample == 32 || bitsPerSample == 64);
        if (! validBits || blockAlign < channels * (bitsPerSample / 8))
            return fail (BackingTrackLoadStatus::loadFailed,
                         "unsupported backing track sample format");

        const auto sourceFrames = (std::uint64_t) (dataBytes / (std::size_t) blockAlign);
        const auto sourceRate = (double) sampleRate;
        const std::uint64_t maximumSourceFrames = (std::uint64_t) std::llround (
            maxLengthSeconds * sourceRate) + 1u;
        const auto framesToRead = (std::size_t) std::min (sourceFrames, maximumSourceFrames);
        const int bytesPerSample = bitsPerSample / 8;
        const std::size_t frameBytes = (std::size_t) blockAlign;

        std::vector<float> left (framesToRead, 0.0f);
        std::vector<float> right (framesToRead, 0.0f);
        for (std::size_t frame = 0; frame < framesToRead; ++frame)
        {
            const std::uint8_t* row = dataChunk + frame * frameBytes;
            left[frame] = ir_detail::decodeSample (row, formatTag, bitsPerSample);
            if (channels == 2)
                right[frame] = ir_detail::decodeSample (
                    row + (std::size_t) bytesPerSample, formatTag, bitsPerSample);
            else
                right[frame] = left[frame];
        }

        const double resampledSeconds = (double) framesToRead / sourceRate;
        const double resultSeconds = std::min (resampledSeconds, maxLengthSeconds);
        auto resampledLeft = ir_detail::resample (left, sourceRate, targetSampleRate,
                                                   maxLengthSeconds);
        auto resampledRight = ir_detail::resample (right, sourceRate, targetSampleRate,
                                                    maxLengthSeconds);
        if (resampledLeft.empty() || resampledLeft.size() != resampledRight.size())
            return fail (BackingTrackLoadStatus::loadFailed, "backing track resample failed");

        out.left = std::move (resampledLeft);
        out.right = std::move (resampledRight);
        out.sourceSampleRate = sourceRate;
        out.sampleRate = targetSampleRate;
        out.sourceChannels = channels;
        out.lengthSeconds = resultSeconds;
        return BackingTrackLoadStatus::ok;
    }

    struct BackingTrackBuffer
    {
        std::vector<float> left;
        std::vector<float> right;

        int frames() const noexcept { return (int) left.size(); }
    };

    class BackingTrackPlayer
    {
    public:
        static constexpr double maxDurationSeconds = 600.0;

        BackingTrackPlayer() = default;
        ~BackingTrackPlayer()
        {
            const auto pendingValue = pending.exchange (0, std::memory_order_acq_rel);
            if (pendingValue > 1)
                delete reinterpret_cast<BackingTrackBuffer*> (pendingValue);
            delete active.load (std::memory_order_acquire);
            collectRetired();
        }

        BackingTrackPlayer (const BackingTrackPlayer&) = delete;
        BackingTrackPlayer& operator= (const BackingTrackPlayer&) = delete;

        /* Control thread. Takes ownership of buffer, or nullptr to unload. */
        void setPending (BackingTrackBuffer* buffer) noexcept
        {
            collectRetired();
            const auto value = buffer != nullptr
                ? reinterpret_cast<std::uintptr_t> (buffer)
                : (std::uintptr_t) 1;
            const auto previous = pending.exchange (value, std::memory_order_acq_rel);
            if (previous > 1)
                delete reinterpret_cast<BackingTrackBuffer*> (previous);
        }

        /* Control thread: free buffers the audio thread no longer uses. */
        void collectRetired() noexcept
        {
            BackingTrackBuffer* old = nullptr;
            while (retired.pop (old))
                delete old;
        }

        /* Audio thread (or control thread while no callback runs): adopt a
         * staged track at a block boundary. Never frees memory. */
        void adoptPending() noexcept
        {
            const auto value = pending.exchange (0, std::memory_order_acq_rel);
            if (value == 0)
                return;
            if (value == 1)
            {
                BackingTrackBuffer* old = active.exchange (nullptr, std::memory_order_acq_rel);
                if (old != nullptr)
                    retired.push (old);
                loadedFrames.store (0, std::memory_order_release);
                loaded.store (false, std::memory_order_release);
                playing.store (false, std::memory_order_release);
                position = 0;
                positionPublished.store (0, std::memory_order_release);
                return;
            }

            auto* next = reinterpret_cast<BackingTrackBuffer*> (value);
            BackingTrackBuffer* old = active.exchange (next, std::memory_order_acq_rel);
            if (old != nullptr)
                retired.push (old);
            position = 0;
            positionPublished.store (0, std::memory_order_release);
            loadedFrames.store (next->frames(), std::memory_order_release);
            loaded.store (true, std::memory_order_release);
        }

        /* Called when the audio device prepares a new stream. */
        void onPrepare() noexcept
        {
            adoptPending();
            position = 0;
            positionPublished.store (0, std::memory_order_release);
        }

        /* Audio thread: mix the active backing track into the output. */
        void process (float* left, float* right, int frames, bool hasRight) noexcept
        {
            if (! playing.load (std::memory_order_acquire))
                return;
            BackingTrackBuffer* track = active.load (std::memory_order_acquire);
            if (track == nullptr || track->left.empty())
                return;

            const float gain = volume.load (std::memory_order_acquire);
            if (gain <= 0.0f)
                return;

            const int length = track->frames();
            const bool loop = loopEnabled.load (std::memory_order_acquire);
            if (position >= length)
                position = 0;

            for (int i = 0; i < frames; ++i)
            {
                if (position >= length)
                {
                    if (! loop)
                    {
                        playing.store (false, std::memory_order_release);
                        break;
                    }
                    position = 0;
                }
                const float l = track->left[(std::size_t) position] * gain;
                const float r = track->right[(std::size_t) position] * gain;
                left[i] += l;
                if (hasRight && right != nullptr)
                    right[i] += r;
                ++position;
            }
            if (position >= length)
            {
                if (! loop)
                {
                    playing.store (false, std::memory_order_release);
                    position = length;
                }
                else
                {
                    position = 0;
                }
            }
            positionPublished.store ((int) position, std::memory_order_release);
        }

        void setPlaying (bool value) noexcept
        {
            playing.store (value, std::memory_order_release);
        }

        bool isPlaying() const noexcept
        {
            return playing.load (std::memory_order_acquire);
        }

        void setLoop (bool value) noexcept
        {
            loopEnabled.store (value, std::memory_order_release);
        }

        bool isLooping() const noexcept
        {
            return loopEnabled.load (std::memory_order_acquire);
        }

        void setVolume (float value) noexcept
        {
            if (! std::isfinite (value))
                return;
            volume.store (std::clamp (value, 0.0f, 1.0f), std::memory_order_release);
        }

        float getVolume() const noexcept
        {
            return volume.load (std::memory_order_acquire);
        }

        bool isLoaded() const noexcept
        {
            return loaded.load (std::memory_order_acquire);
        }

        int frames() const noexcept
        {
            return loadedFrames.load (std::memory_order_acquire);
        }

        int positionFrames() const noexcept
        {
            return positionPublished.load (std::memory_order_acquire);
        }

    private:
        std::atomic<std::uintptr_t> pending { 0 };
        std::atomic<BackingTrackBuffer*> active { nullptr };
        LockFreeQueue<BackingTrackBuffer*, 16> retired;
        std::atomic<bool> playing { false };
        std::atomic<bool> loopEnabled { true };
        std::atomic<float> volume { 0.8f };
        std::atomic<bool> loaded { false };
        std::atomic<int> loadedFrames { 0 };
        std::atomic<int> positionPublished { 0 };

        int position = 0;
    };
}

#endif /* TC_BACKING_TRACK_H */
