/*
 * Tone Conquest — 16-bit stereo WAV writer for the slow worker thread.
 *
 * start() opens the file and writes a placeholder header, write() appends
 * interleaved left/right frames, and stop() fills in the RIFF and data sizes
 * and closes the file. It is not called from the audio callback.
 */
#ifndef TC_WAV_RECORDER_H
#define TC_WAV_RECORDER_H

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <string>

namespace tc
{
    class WavRecorder
    {
    public:
        static constexpr int channels = 2;
        static constexpr int bitsPerSample = 16;
        static constexpr int maxBlockFrames = 512;

        WavRecorder() = default;
        ~WavRecorder() { stop(); }

        WavRecorder (const WavRecorder&) = delete;
        WavRecorder& operator= (const WavRecorder&) = delete;

        bool start (const std::filesystem::path& path, int sampleRate)
        {
            stop();
            if (path.empty() || sampleRate <= 0)
                return false;

            const std::string text = path.string();
            file = std::fopen (text.c_str(), "wb");
            if (file == nullptr)
                return false;

            rate = sampleRate;
            framesWritten = 0;
            if (! writeHeader (0))
            {
                stop();
                return false;
            }
            return true;
        }

        /* Appends numFrames of stereo audio. right may be null to copy left. */
        bool write (const float* left, const float* right, int numFrames)
        {
            if (file == nullptr)
                return false;
            if (left == nullptr || numFrames <= 0)
                return true;

            std::int16_t interleaved[(size_t) maxBlockFrames * channels];

            for (int done = 0; done < numFrames;)
            {
                const int chunk = std::min (maxBlockFrames, numFrames - done);
                for (int i = 0; i < chunk; ++i)
                {
                    const float l = left[done + i];
                    const float r = right != nullptr ? right[done + i] : l;
                    interleaved[(size_t) i * 2] = toPcm16 (l);
                    interleaved[(size_t) i * 2 + 1] = toPcm16 (r);
                }

                const std::size_t samples = (std::size_t) chunk * channels;
                if (std::fwrite (interleaved, sizeof (std::int16_t), samples, file) != samples)
                    return false;

                done += chunk;
                framesWritten += (std::uint64_t) chunk;
            }
            return true;
        }

        void stop()
        {
            if (file == nullptr)
                return;

            const std::uint64_t dataBytes64 = framesWritten
                * (std::uint64_t) channels * (bitsPerSample / 8);
            const auto dataBytes = (std::uint32_t) std::min<std::uint64_t> (
                dataBytes64, 0xffffffffull - 36ull);
            const auto riffBytes = (std::uint32_t) (36u + dataBytes);

            if (std::fseek (file, 4, SEEK_SET) == 0)
            {
                writeU32 (riffBytes);
                if (std::fseek (file, 40, SEEK_SET) == 0)
                    writeU32 (dataBytes);
            }
            std::fflush (file);
            std::fclose (file);
            file = nullptr;
        }

        bool isOpen() const noexcept { return file != nullptr; }
        std::uint64_t frames() const noexcept { return framesWritten; }
        int sampleRate() const noexcept { return rate; }

    private:
        static std::int16_t toPcm16 (float sample) noexcept
        {
            if (! std::isfinite (sample))
                return 0;
            const float clamped = std::clamp (sample, -1.0f, 1.0f);
            return (std::int16_t) std::lround (clamped * 32767.0f);
        }

        void writeU16 (std::uint16_t value)
        {
            const std::uint8_t bytes[2] = {
                (std::uint8_t) (value & 0xff),
                (std::uint8_t) ((value >> 8) & 0xff),
            };
            std::fwrite (bytes, 1, sizeof (bytes), file);
        }

        void writeU32 (std::uint32_t value)
        {
            const std::uint8_t bytes[4] = {
                (std::uint8_t) (value & 0xff),
                (std::uint8_t) ((value >> 8) & 0xff),
                (std::uint8_t) ((value >> 16) & 0xff),
                (std::uint8_t) ((value >> 24) & 0xff),
            };
            std::fwrite (bytes, 1, sizeof (bytes), file);
        }

        bool writeHeader (std::uint32_t dataBytes)
        {
            bool ok = true;
            const auto tag = [this, &ok] (const char* text)
            {
                ok = ok && std::fwrite (text, 1, 4, file) == 4;
            };
            const auto u16 = [this, &ok] (std::uint16_t value)
            {
                writeU16 (value);
                ok = ok && std::ferror (file) == 0;
            };
            const auto u32 = [this, &ok] (std::uint32_t value)
            {
                writeU32 (value);
                ok = ok && std::ferror (file) == 0;
            };

            const std::uint16_t blockAlign = (std::uint16_t) (channels * (bitsPerSample / 8));
            const std::uint32_t byteRate = (std::uint32_t) rate * blockAlign;

            tag ("RIFF");
            u32 (36u + dataBytes);
            tag ("WAVE");
            tag ("fmt ");
            u32 (16);
            u16 (1); // PCM
            u16 ((std::uint16_t) channels);
            u32 ((std::uint32_t) rate);
            u32 (byteRate);
            u16 (blockAlign);
            u16 ((std::uint16_t) bitsPerSample);
            tag ("data");
            u32 (dataBytes);
            return ok;
        }

        std::FILE* file = nullptr;
        int rate = 48000;
        std::uint64_t framesWritten = 0;
    };
}

#endif /* TC_WAV_RECORDER_H */
