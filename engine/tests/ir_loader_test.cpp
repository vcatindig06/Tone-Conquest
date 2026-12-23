/*
 * Host tests for the cabinet impulse response loader, the cab block swap and
 * the atom-free file path queue. No audio device is needed.
 */
#include "dsp/chain.h"
#include "dsp/ir_loader.h"
#include "dsp/ir_path_queue.h"
#include "tc_api.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>
#include <vector>

namespace
{
    struct TempDirectory
    {
        TempDirectory()
            : path (std::filesystem::temp_directory_path() / "tone-conquest-ir-test")
        {
            std::error_code error;
            std::filesystem::remove_all (path, error);
            std::filesystem::create_directories (path, error);
        }

        ~TempDirectory()
        {
            std::error_code error;
            std::filesystem::remove_all (path, error);
        }

        std::filesystem::path path;
    };

    bool failed = false;

    bool check (bool condition, const char* message)
    {
        if (! condition)
        {
            failed = true;
            std::cerr << "FAIL: " << message << '\n';
        }
        return condition;
    }

    void appendU16 (std::vector<std::uint8_t>& out, std::uint16_t value)
    {
        out.push_back ((std::uint8_t) (value & 0xff));
        out.push_back ((std::uint8_t) ((value >> 8) & 0xff));
    }

    void appendU32 (std::vector<std::uint8_t>& out, std::uint32_t value)
    {
        out.push_back ((std::uint8_t) (value & 0xff));
        out.push_back ((std::uint8_t) ((value >> 8) & 0xff));
        out.push_back ((std::uint8_t) ((value >> 16) & 0xff));
        out.push_back ((std::uint8_t) ((value >> 24) & 0xff));
    }

    void appendTag (std::vector<std::uint8_t>& out, const char* tag)
    {
        out.insert (out.end(), tag, tag + 4);
    }

    bool writeWav (const std::filesystem::path& path, int sampleRate, int channels,
                   int bits, bool isFloat, const std::vector<float>& interleaved)
    {
        const int bytesPerSample = bits / 8;
        const std::uint32_t dataSize =
            (std::uint32_t) (interleaved.size() * (size_t) bytesPerSample);
        const int frameBytes = bytesPerSample * channels;

        std::vector<std::uint8_t> bytes;
        appendTag (bytes, "RIFF");
        appendU32 (bytes, 36u + dataSize);
        appendTag (bytes, "WAVE");
        appendTag (bytes, "fmt ");
        appendU32 (bytes, 16);
        appendU16 (bytes, isFloat ? 3 : 1);
        appendU16 (bytes, (std::uint16_t) channels);
        appendU32 (bytes, (std::uint32_t) sampleRate);
        appendU32 (bytes, (std::uint32_t) (sampleRate * frameBytes));
        appendU16 (bytes, (std::uint16_t) frameBytes);
        appendU16 (bytes, (std::uint16_t) bits);
        appendTag (bytes, "data");
        appendU32 (bytes, dataSize);

        for (const float sample : interleaved)
        {
            if (isFloat)
            {
                std::uint32_t raw = 0;
                std::memcpy (&raw, &sample, sizeof (raw));
                appendU32 (bytes, raw);
            }
            else if (bits == 16)
            {
                const float clamped = std::clamp (sample, -1.0f, 1.0f);
                const auto value = (std::int16_t) std::lround (clamped * 32767.0f);
                appendU16 (bytes, (std::uint16_t) value);
            }
            else if (bits == 24)
            {
                const float clamped = std::clamp (sample, -1.0f, 1.0f);
                const auto value = (std::int32_t) std::lround (clamped * 8388607.0f);
                bytes.push_back ((std::uint8_t) (value & 0xff));
                bytes.push_back ((std::uint8_t) ((value >> 8) & 0xff));
                bytes.push_back ((std::uint8_t) ((value >> 16) & 0xff));
            }
        }

        std::ofstream file (path, std::ios::binary | std::ios::trunc);
        if (! file)
            return false;
        file.write ((const char*) bytes.data(), (std::streamsize) bytes.size());
        return (bool) file;
    }

    bool testTrimAndResample (const std::filesystem::path& dir)
    {
        const auto file = dir / "trim-44k.wav";
        std::vector<float> samples (4410, 0.0f);
        samples[100] = 0.5f;
        samples[101] = 0.25f;
        samples[102] = 0.1f;
        if (! check (writeWav (file, 44100, 1, 16, false, samples), "write trim fixture"))
            return false;

        tc::IrLoadOptions options;
        options.targetSampleRate = 48000.0;
        tc::IrData data;
        std::string error;
        const auto status = tc::loadWavImpulse (file, options, data, &error);
        if (! check (status == tc::IrLoadStatus::ok, "trim fixture loads"))
        {
            if (! error.empty())
                std::cerr << "  error: " << error << '\n';
            return false;
        }

        check (data.sourceSampleRate == 44100.0, "source rate recorded");
        check (data.sourceChannels == 1, "mono channel count");
        check (data.sourceFrames == 4410, "source frame count");
        check (data.trimmed, "silence trimmed");
        check (data.sampleRate == 48000.0, "output resampled to 48 kHz");
        check (data.samples.size() == 3, "trimmed impulse keeps three frames");

        float peak = 0.0f;
        for (const float sample : data.samples)
            peak = std::max (peak, std::abs (sample));
        check (std::abs (peak - 1.0f) < 1.0e-4f, "impulse peak normalised");
        return true;
    }

    bool testLengthCap (const std::filesystem::path& dir)
    {
        const auto file = dir / "long-8k.wav";
        std::vector<float> samples (16000, 0.0f);
        for (size_t i = 0; i < samples.size(); ++i)
            samples[i] = 0.5f * std::sin (0.05f * (float) i);
        if (! check (writeWav (file, 8000, 1, 16, false, samples), "write long fixture"))
            return false;

        tc::IrLoadOptions options;
        options.targetSampleRate = 48000.0;
        options.maxLengthSeconds = 0.25;
        options.trim = false;
        tc::IrData data;
        const auto status = tc::loadWavImpulse (file, options, data);
        if (! check (status == tc::IrLoadStatus::ok, "long fixture loads"))
            return false;

        check (data.samples.size() == 12000, "length cap applied after resample");
        check (std::abs (data.lengthSeconds - 0.25) < 1.0e-6, "length reports cap");
        return true;
    }

    bool testStereoFloat (const std::filesystem::path& dir)
    {
        const auto file = dir / "stereo-float.wav";
        const std::vector<float> interleaved { 0.4f, 0.8f, 0.4f, 0.8f };
        if (! check (writeWav (file, 48000, 2, 32, true, interleaved), "write float fixture"))
            return false;

        tc::IrLoadOptions options;
        options.targetSampleRate = 48000.0;
        options.trim = false;
        tc::IrData data;
        const auto status = tc::loadWavImpulse (file, options, data);
        if (! check (status == tc::IrLoadStatus::ok, "float stereo fixture loads"))
            return false;

        check (data.sourceChannels == 2, "stereo recorded");
        check (data.sourceFrames == 2, "stereo frame count");
        check (data.samples.size() == 2, "stereo stays at 48 kHz");
        check (std::abs (data.samples[0] - 1.0f) < 1.0e-4f, "stereo mixed to mono and normalised");
        return true;
    }

    bool testInvalidFiles (const std::filesystem::path& dir)
    {
        tc::IrData data;
        check (tc::loadWavImpulse (dir / "missing.wav", tc::IrLoadOptions {}, data)
                   == tc::IrLoadStatus::loadFailed,
               "missing wav fails to load");
        check (tc::loadWavImpulse (dir / "not-a-wav.txt", tc::IrLoadOptions {}, data)
                   == tc::IrLoadStatus::invalidPath,
               "non-wav extension is rejected");

        const auto broken = dir / "broken.wav";
        {
            std::ofstream file (broken, std::ios::binary | std::ios::trunc);
            const char junk[] = "RIFF\x00\x00\x00\x00WAVEjunk";
            file.write (junk, sizeof (junk) - 1);
        }
        check (tc::loadWavImpulse (broken, tc::IrLoadOptions {}, data)
                   == tc::IrLoadStatus::loadFailed,
               "broken wav fails to load");
        return true;
    }

    bool testQueue()
    {
        tc::IrPathQueue queue;
        check (queue.size() == 0, "queue starts empty");
        std::filesystem::path out;
        check (! queue.pop (out), "pop on empty queue fails");

        for (int i = 0; i < tc::IrPathQueue::capacity; ++i)
            check (queue.push (std::filesystem::path ("/tmp/ir-" + std::to_string (i) + ".wav")),
                   "queue accepts path up to capacity");
        check (! queue.push (std::filesystem::path ("/tmp/ir-overflow.wav")),
               "queue rejects overflow");
        check (queue.size() == tc::IrPathQueue::capacity, "queue reports full size");

        for (int i = 0; i < tc::IrPathQueue::capacity; ++i)
        {
            check (queue.pop (out), "queue pop succeeds");
            check (out.filename().string() == "ir-" + std::to_string (i) + ".wav",
                   "queue keeps FIFO order");
        }
        check (! queue.pop (out), "queue empty after drain");

        queue.push (std::filesystem::path ("/tmp/clear-me.wav"));
        queue.clear();
        check (queue.size() == 0 && ! queue.pop (out), "queue clear removes entries");
        return true;
    }

    struct CabRender
    {
        std::vector<float> left;
        std::vector<float> right;
    };

    CabRender renderCab (tc::ToneChain& chain, int blocks)
    {
        constexpr int blockSize = 256;
        CabRender result;
        result.left.assign ((size_t) blocks * blockSize, 0.0f);
        result.right.assign ((size_t) blocks * blockSize, 0.0f);
        for (int block = 0; block < blocks; ++block)
        {
            const size_t offset = (size_t) block * blockSize;
            chain.process (nullptr, result.left.data() + offset,
                           result.right.data() + offset, blockSize);
        }
        return result;
    }

    float maxDifference (const std::vector<float>& a, const std::vector<float>& b)
    {
        float difference = 0.0f;
        const size_t count = std::min (a.size(), b.size());
        for (size_t i = 0; i < count; ++i)
            difference = std::max (difference, std::abs (a[i] - b[i]));
        return difference;
    }

    float energy (const std::vector<float>& samples)
    {
        double total = 0.0;
        for (const float sample : samples)
            total += (double) sample * sample;
        return (float) std::sqrt (total / (double) std::max<size_t> (1, samples.size()));
    }

    bool testCabSwap (const std::filesystem::path& dir)
    {
        const auto irFile = dir / "identity-48k.wav";
        if (! check (writeWav (irFile, 48000, 1, 24, false, { 1.0f }), "write identity IR"))
            return false;

        tc::ToneChain chain;
        chain.prepare (48000.0, 256);
        chain.reset();
        check (! chain.isImpulseResponseLoaded(), "cab starts with built-in impulse");

        const auto defaultRender = renderCab (chain, 8);

        check (chain.loadImpulseResponse (dir / "missing.wav", 48000.0) == 2,
               "cab rejects a missing IR");
        check (chain.loadImpulseResponse (dir / "not-a-wav.txt", 48000.0) == 1,
               "cab rejects a non-wav path");

        const int loadStatus = chain.loadImpulseResponse (irFile, 48000.0);
        check (loadStatus == 0, "cab loads a wav IR");
        check (chain.isImpulseResponseLoaded(), "cab reports custom IR loaded");
        chain.activatePendingImpulseResponse();
        chain.reset();

        const auto customRender = renderCab (chain, 8);
        check (energy (customRender.left) > 0.0f, "custom IR still makes sound");
        check (maxDifference (defaultRender.left, customRender.left) > 0.01f
                   || maxDifference (defaultRender.right, customRender.right) > 0.01f,
               "custom IR changes the cab output");

        check (chain.unloadImpulseResponse() == 0, "cab unloads the custom IR");
        check (! chain.isImpulseResponseLoaded(), "cab reports built-in impulse after unload");
        chain.activatePendingImpulseResponse();
        chain.reset();

        tc::ToneChain fresh;
        fresh.prepare (48000.0, 256);
        fresh.reset();
        const auto freshDefault = renderCab (fresh, 8);

        const float firstDiff = std::max (
            maxDifference (freshDefault.left, defaultRender.left),
            maxDifference (freshDefault.right, defaultRender.right));
        if (firstDiff >= 1.0e-4f)
            std::cerr << "  initial default diff: " << firstDiff << '\n';

        const auto restoredRender = renderCab (chain, 8);
        check (energy (restoredRender.left) > 0.0f, "built-in impulse makes sound after unload");
        check (maxDifference (customRender.left, restoredRender.left) > 0.01f
                   || maxDifference (customRender.right, restoredRender.right) > 0.01f,
               "unload removes the custom IR from the cab");
        check (maxDifference (freshDefault.left, restoredRender.left) < 1.0e-4f
                   && maxDifference (freshDefault.right, restoredRender.right) < 1.0e-4f,
               "unload restores the built-in cab output");
        return true;
    }

    bool testEngineQueueApi (const std::filesystem::path& dir)
    {
        const auto irFile = dir / "api-48k.wav";
        if (! check (writeWav (irFile, 48000, 1, 16, false, { 0.5f, 0.25f }), "write API IR"))
            return false;

        check (tc_engine_ir_loaded() == 0, "engine starts without a custom IR");
        check (tc_engine_queue_ir_path (dir.string().c_str()) == 0,
               "engine queue accepts a path");
        // Queue the valid wav after the invalid directory path; the last valid
        // path wins and the earlier failed request does not overwrite it.
        check (tc_engine_queue_ir_path (irFile.string().c_str()) == 0,
               "engine queue accepts the wav path");
        check (tc_engine_process_ir_queue() == 0, "engine processes queued IR paths");
        check (tc_engine_ir_loaded() == 1, "engine reports loaded IR");

        check (tc_engine_load_ir (dir.string().c_str()) == 1,
               "engine load IR rejects a non-wav path");
        check (tc_engine_ir_loaded() == 1, "failed load keeps the previous IR");
        check (tc_engine_unload_ir() == 0, "engine unloads the custom IR");
        check (tc_engine_ir_loaded() == 0, "engine reports built-in IR after unload");
        return true;
    }
}

int main()
{
    TempDirectory temp;
    bool ok = true;
    ok = testTrimAndResample (temp.path) && ok;
    ok = testLengthCap (temp.path) && ok;
    ok = testStereoFloat (temp.path) && ok;
    ok = testInvalidFiles (temp.path) && ok;
    ok = testQueue() && ok;
    ok = testCabSwap (temp.path) && ok;
    ok = testEngineQueueApi (temp.path) && ok;

    if (! ok || failed)
    {
        std::cerr << "IR loader test failed\n";
        return 1;
    }
    std::cout << "IR loader test passed\n";
    return 0;
}
