/*
 * Tone Conquest — cabinet impulse response loader.
 *
 * Reads a mono or multichannel .wav impulse response, mixes it to mono,
 * optionally trims leading and trailing silence, resamples it to the engine
 * sample rate with cubic Hermite interpolation, limits its length and
 * normalises its peak. Header only and free of JUCE types so the host tests
 * can exercise every path without an audio device.
 */
#ifndef TC_IR_LOADER_H
#define TC_IR_LOADER_H

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <string>
#include <vector>

namespace tc
{
    enum class IrLoadStatus
    {
        ok = 0,
        invalidPath = 1,
        loadFailed = 2,
    };

    struct IrLoadOptions
    {
        double targetSampleRate = 48000.0;
        /* Maximum length after resampling. 0 or less keeps the full impulse. */
        double maxLengthSeconds = 2.0;
        /* Remove leading and trailing samples below this fraction of the peak. */
        bool trim = true;
        double trimRelativeThreshold = 0.001;
        bool normalise = true;
    };

    struct IrData
    {
        std::vector<float> samples;
        double sourceSampleRate = 0.0;
        double sampleRate = 0.0; // rate of samples after resampling
        int sourceChannels = 0;
        int sourceFrames = 0;
        bool trimmed = false;
        double lengthSeconds = 0.0;
    };

    namespace ir_detail
    {
        inline std::uint16_t readU16 (const std::uint8_t* data)
        {
            return (std::uint16_t) ((std::uint16_t) data[0]
                                    | ((std::uint16_t) data[1] << 8));
        }

        inline std::uint32_t readU32 (const std::uint8_t* data)
        {
            return (std::uint32_t) data[0]
                   | ((std::uint32_t) data[1] << 8)
                   | ((std::uint32_t) data[2] << 16)
                   | ((std::uint32_t) data[3] << 24);
        }

        inline bool fourCC (const std::uint8_t* data, const char* tag)
        {
            return std::memcmp (data, tag, 4) == 0;
        }

        inline float decodeSample (const std::uint8_t* data, int tag, int bits)
        {
            if (tag == 3)
            {
                if (bits == 32)
                {
                    float value = 0.0f;
                    std::memcpy (&value, data, sizeof (value));
                    return std::isfinite (value) ? value : 0.0f;
                }
                if (bits == 64)
                {
                    double value = 0.0;
                    std::memcpy (&value, data, sizeof (value));
                    return std::isfinite (value) ? (float) value : 0.0f;
                }
                return 0.0f;
            }

            switch (bits)
            {
                case 8:
                    return ((float) data[0] - 128.0f) / 128.0f;
                case 16:
                {
                    const auto raw = (std::int16_t) readU16 (data);
                    return (float) raw / 32768.0f;
                }
                case 24:
                {
                    std::int32_t raw = (std::int32_t) data[0]
                                       | ((std::int32_t) data[1] << 8)
                                       | ((std::int32_t) data[2] << 16);
                    if ((raw & 0x800000) != 0)
                        raw |= ~0xffffff;
                    return (float) raw / 8388608.0f;
                }
                case 32:
                {
                    const auto raw = (std::int32_t) readU32 (data);
                    return (float) ((double) raw / 2147483648.0);
                }
                default:
                    return 0.0f;
            }
        }

        inline float sampleAt (const std::vector<float>& samples, long index)
        {
            if (index < 0 || index >= (long) samples.size())
                return 0.0f;
            return samples[(size_t) index];
        }

        inline std::vector<float> resample (const std::vector<float>& input,
                                            double sourceRate,
                                            double targetRate,
                                            double maxLengthSeconds)
        {
            if (input.empty() || sourceRate <= 0.0 || targetRate <= 0.0)
                return {};

            const double ratio = targetRate / sourceRate;
            long outputFrames = std::max (1L, std::lround ((double) input.size() * ratio));
            if (maxLengthSeconds > 0.0)
            {
                const long cap = std::max (1L, std::lround (maxLengthSeconds * targetRate));
                outputFrames = std::min (outputFrames, cap);
            }

            std::vector<float> output ((size_t) outputFrames, 0.0f);

            if (std::abs (ratio - 1.0) < 1.0e-9)
            {
                const long count = std::min ((long) input.size(), outputFrames);
                for (long i = 0; i < count; ++i)
                    output[(size_t) i] = input[(size_t) i];
                return output;
            }

            for (long i = 0; i < outputFrames; ++i)
            {
                const double position = (double) i / ratio;
                const long index = (long) std::floor (position);
                const float fraction = (float) (position - (double) index);

                const float p0 = sampleAt (input, index - 1);
                const float p1 = sampleAt (input, index);
                const float p2 = sampleAt (input, index + 1);
                const float p3 = sampleAt (input, index + 2);

                const float f = fraction;
                const float f2 = f * f;
                const float f3 = f2 * f;
                const float value = 0.5f * ((2.0f * p1)
                                            + (-p0 + p2) * f
                                            + (2.0f * p0 - 5.0f * p1 + 4.0f * p2 - p3) * f2
                                            + (-p0 + 3.0f * p1 - 3.0f * p2 + p3) * f3);
                output[(size_t) i] = std::isfinite (value) ? value : 0.0f;
            }

            return output;
        }
    }

    inline IrLoadStatus loadWavImpulse (const std::filesystem::path& path,
                                        const IrLoadOptions& options,
                                        IrData& out,
                                        std::string* error = nullptr)
    {
        out = IrData {};
        const auto fail = [error] (IrLoadStatus status, const char* message)
        {
            if (error != nullptr)
                *error = message;
            return status;
        };

        if (path.empty())
            return fail (IrLoadStatus::invalidPath, "impulse response path is empty");

        std::string extension = path.extension().string();
        std::transform (extension.begin(), extension.end(), extension.begin(),
                        [] (unsigned char ch) { return (char) std::tolower (ch); });
        if (extension != ".wav")
            return fail (IrLoadStatus::invalidPath, "impulse response must be a .wav file");

        if (! std::isfinite (options.targetSampleRate) || options.targetSampleRate <= 0.0)
            return fail (IrLoadStatus::loadFailed, "invalid target sample rate");

        std::ifstream file (path, std::ios::binary | std::ios::ate);
        if (! file)
            return fail (IrLoadStatus::loadFailed, "could not open impulse response file");

        const std::streamsize fileSize = file.tellg();
        if (fileSize < 12)
            return fail (IrLoadStatus::loadFailed, "file is too small to be a wav");

        file.seekg (0, std::ios::beg);
        std::vector<std::uint8_t> bytes ((size_t) fileSize);
        if (! file.read ((char*) bytes.data(), fileSize))
            return fail (IrLoadStatus::loadFailed, "could not read impulse response file");

        if (! ir_detail::fourCC (bytes.data(), "RIFF")
            || ! ir_detail::fourCC (bytes.data() + 8, "WAVE"))
            return fail (IrLoadStatus::loadFailed, "file is not a RIFF/WAVE file");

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

            offset = body + safeSize + (safeSize & 1u);
        }

        if (formatTag == 0 || channels <= 0 || sampleRate <= 0 || bitsPerSample <= 0 || dataChunk == nullptr)
            return fail (IrLoadStatus::loadFailed, "wav is missing a valid format or data chunk");

        if (formatTag != 1 && formatTag != 3)
            return fail (IrLoadStatus::loadFailed, "wav format is not PCM or IEEE float");

        if (formatTag == 1 && bitsPerSample != 8 && bitsPerSample != 16
            && bitsPerSample != 24 && bitsPerSample != 32)
            return fail (IrLoadStatus::loadFailed, "unsupported PCM bit depth");

        if (formatTag == 3 && bitsPerSample != 32 && bitsPerSample != 64)
            return fail (IrLoadStatus::loadFailed, "unsupported float bit depth");

        if (channels > 8)
            return fail (IrLoadStatus::loadFailed, "wav has too many channels");

        const int bytesPerSample = bitsPerSample / 8;
        const int frameBytes = blockAlign > 0 ? blockAlign : bytesPerSample * channels;
        if (frameBytes < bytesPerSample * channels)
            return fail (IrLoadStatus::loadFailed, "wav block alignment is invalid");

        const std::size_t frames = dataBytes / (std::size_t) frameBytes;
        if (frames == 0)
            return fail (IrLoadStatus::loadFailed, "wav data chunk is empty");

        std::vector<float> mono (frames, 0.0f);
        for (std::size_t frame = 0; frame < frames; ++frame)
        {
            const std::uint8_t* frameData = dataChunk + frame * (std::size_t) frameBytes;
            double sum = 0.0;
            for (int channel = 0; channel < channels; ++channel)
            {
                const std::uint8_t* sampleData = frameData + (std::size_t) channel * (std::size_t) bytesPerSample;
                sum += ir_detail::decodeSample (sampleData, formatTag, bitsPerSample);
            }
            const float value = (float) (sum / (double) channels);
            mono[frame] = std::isfinite (value) ? value : 0.0f;
        }

        out.sourceSampleRate = (double) sampleRate;
        out.sourceChannels = channels;
        out.sourceFrames = (int) frames;

        if (options.trim)
        {
            float peak = 0.0f;
            for (const float sample : mono)
                peak = std::max (peak, std::abs (sample));
            if (peak <= 1.0e-9f)
                return fail (IrLoadStatus::loadFailed, "impulse response is silent");

            const float threshold = peak * (float) std::clamp (options.trimRelativeThreshold, 0.0, 1.0);
            std::size_t first = 0;
            while (first < mono.size() && std::abs (mono[first]) <= threshold)
                ++first;
            std::size_t last = mono.size();
            while (last > first && std::abs (mono[last - 1]) <= threshold)
                --last;

            if (first >= last)
                return fail (IrLoadStatus::loadFailed, "impulse response has no audible samples");

            mono = std::vector<float> (mono.begin() + (std::ptrdiff_t) first,
                                       mono.begin() + (std::ptrdiff_t) last);
            out.trimmed = first > 0 || last < frames;
        }

        out.samples = ir_detail::resample (mono, out.sourceSampleRate,
                                           options.targetSampleRate,
                                           options.maxLengthSeconds);
        if (out.samples.empty())
            return fail (IrLoadStatus::loadFailed, "impulse response could not be resampled");

        if (options.normalise)
        {
            float peak = 0.0f;
            for (const float sample : out.samples)
                peak = std::max (peak, std::abs (sample));
            if (peak > 1.0e-9f)
            {
                const float gain = 1.0f / peak;
                for (float& sample : out.samples)
                    sample *= gain;
            }
        }

        out.sampleRate = options.targetSampleRate;
        out.lengthSeconds = (double) out.samples.size() / out.sampleRate;
        return IrLoadStatus::ok;
    }
}

#endif /* TC_IR_LOADER_H */
