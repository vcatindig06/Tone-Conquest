/*
 * Host tests for the lock-free audio work queue, its WAV recorder and the
 * custom command path used for file loading. No audio device is needed.
 */
#include "audio/lock_free_queue.h"
#include "audio/wav_recorder.h"
#include "audio/work_queue.h"

#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>
#include <thread>
#include <vector>

namespace
{
    struct TempDirectory
    {
        TempDirectory()
            : path (std::filesystem::temp_directory_path() / "tone-conquest-work-queue-test")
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

    std::uint16_t readU16 (const std::vector<std::uint8_t>& bytes, std::size_t offset)
    {
        return (std::uint16_t) ((std::uint16_t) bytes[offset]
                                | ((std::uint16_t) bytes[offset + 1] << 8));
    }

    std::uint32_t readU32 (const std::vector<std::uint8_t>& bytes, std::size_t offset)
    {
        return (std::uint32_t) bytes[offset]
            | ((std::uint32_t) bytes[offset + 1] << 8)
            | ((std::uint32_t) bytes[offset + 2] << 16)
            | ((std::uint32_t) bytes[offset + 3] << 24);
    }

    std::int16_t readI16 (const std::vector<std::uint8_t>& bytes, std::size_t offset)
    {
        return (std::int16_t) readU16 (bytes, offset);
    }

    bool readFile (const std::filesystem::path& path, std::vector<std::uint8_t>& bytes)
    {
        std::ifstream file (path, std::ios::binary);
        if (! file)
            return false;
        bytes.assign (std::istreambuf_iterator<char> (file),
                      std::istreambuf_iterator<char>());
        return true;
    }

    bool testQueue()
    {
        tc::LockFreeQueue<int, 4> queue;
        check (queue.empty(), "lock-free queue starts empty");
        int value = -1;
        check (! queue.pop (value), "lock-free queue pop on empty fails");

        for (int i = 0; i < 4; ++i)
            check (queue.push (i), "lock-free queue accepts item up to capacity");
        check (! queue.push (99), "lock-free queue rejects overflow");
        check (queue.size() == 4, "lock-free queue reports full size");

        for (int i = 0; i < 4; ++i)
        {
            check (queue.pop (value), "lock-free queue pop succeeds");
            check (value == i, "lock-free queue keeps FIFO order");
        }
        check (! queue.pop (value), "lock-free queue is empty after drain");
        check (queue.push (7), "lock-free queue accepts item after drain");
        check (queue.pop (value) && value == 7, "lock-free queue returns new item");
        return true;
    }

    bool testRecording()
    {
        TempDirectory temp;
        const auto file = temp.path / "take.wav";

        tc::WavRecorder recorder;
        if (! check (recorder.start (file, 48000), "wav recorder opens file"))
            return false;

        constexpr int blockFrames = 256;
        std::vector<float> left (blockFrames);
        std::vector<float> right (blockFrames);
        for (int i = 0; i < blockFrames; ++i)
        {
            left[(size_t) i] = 0.5f;
            right[(size_t) i] = -0.25f;
        }
        check (recorder.write (left.data(), right.data(), blockFrames),
               "wav recorder writes first block");
        check (recorder.write (left.data(), right.data(), blockFrames),
               "wav recorder writes second block");
        recorder.stop();
        check (! recorder.isOpen(), "wav recorder closes file");
        check (recorder.frames() == 512, "wav recorder counts frames");

        std::vector<std::uint8_t> bytes;
        if (! check (readFile (file, bytes), "wav recorder creates the file"))
            return false;
        if (! check (bytes.size() == 44 + 512 * 4, "wav file size matches frames"))
            return false;

        check (std::memcmp (bytes.data(), "RIFF", 4) == 0, "wav starts with RIFF");
        check (std::memcmp (bytes.data() + 8, "WAVE", 4) == 0, "wav has WAVE tag");
        check (readU32 (bytes, 4) == bytes.size() - 8, "RIFF size is patched");
        check (readU16 (bytes, 20) == 1, "wav format is PCM");
        check (readU16 (bytes, 22) == 2, "wav has two channels");
        check (readU32 (bytes, 24) == 48000, "wav keeps sample rate");
        check (readU16 (bytes, 34) == 16, "wav uses 16-bit samples");
        check (readU32 (bytes, 40) == 512 * 4, "data size is patched");
        check (std::abs ((int) readI16 (bytes, 44) - 16384) <= 1,
               "left sample is written");
        check (std::abs ((int) readI16 (bytes, 46) + 8192) <= 1,
               "right sample is written");
        return true;
    }

    bool testAudioWorkQueue()
    {
        TempDirectory temp;
        const auto file = temp.path / "queue-take.wav";

        tc::AudioWorkQueue queue;
        std::atomic<int> handlerCalls { 0 };
        struct Context
        {
            std::atomic<int>* calls;
            std::string lastPath;
        } context { &handlerCalls, {} };

        queue.setCommandHandler (
            [] (void* rawContext, const tc::WorkCommand& command) -> int
            {
                auto* ctx = static_cast<Context*> (rawContext);
                ctx->calls->fetch_add (1);
                ctx->lastPath = command.path;
                return command.op + 10;
            },
            &context);

        check (queue.submitCustom (5, "/tmp/cab.wav", 0.0) == 15,
               "custom command reaches the worker and returns its status");
        check (handlerCalls.load() == 1 && context.lastPath == "/tmp/cab.wav",
               "custom command carries its path and runs once");

        check (queue.startRecording (file.string().c_str(), 48000.0) == 0,
               "worker starts recording");
        check (queue.isRecording(), "worker reports recording active");
        check (queue.startRecording (file.string().c_str(), 48000.0) == 3,
               "worker rejects a second recording");

        constexpr int blockFrames = 256;
        float left[blockFrames] {};
        float right[blockFrames] {};
        float raw[blockFrames] {};
        for (int i = 0; i < blockFrames; ++i)
        {
            left[i] = i == 10 ? 0.75f : 0.25f;
            right[i] = -0.125f;
            raw[i] = 0.1f;
        }

        check (queue.pushBlock (raw, left, right, blockFrames),
               "audio thread queues the first block");
        check (queue.pushBlock (nullptr, left, right, blockFrames),
               "audio thread queues a block with no input");
        check (queue.stopRecording() == 0, "worker stops recording");
        check (! queue.isRecording(), "worker reports recording stopped");
        check (queue.recordingFrames() == 512,
               "worker writes every queued block to the recording");

        float peak = 0.0f;
        for (int attempt = 0; attempt < 500 && peak < 0.75f; ++attempt)
        {
            peak = queue.takePeakLevel();
            if (peak < 0.75f)
                std::this_thread::sleep_for (std::chrono::milliseconds (1));
        }
        check (std::abs (peak - 0.75f) < 1.0e-5f,
               "worker measures the output peak from queued blocks");

        float after = 1.0f;
        for (int attempt = 0; attempt < 500 && after > 0.0f; ++attempt)
        {
            after = queue.takePeakLevel();
            if (after > 0.0f)
                std::this_thread::sleep_for (std::chrono::milliseconds (1));
        }
        check (after == 0.0f, "peak meter clears after it is read");

        std::vector<std::uint8_t> bytes;
        if (! check (readFile (file, bytes), "worker recording file exists"))
            return false;
        if (! check (bytes.size() == 44 + 512 * 4,
                     "worker recording has the expected size"))
            return false;
        check (readU32 (bytes, 4) == bytes.size() - 8,
               "worker recording patches the RIFF size");
        check (readU32 (bytes, 40) == 512 * 4,
               "worker recording patches the data size");
        check (std::abs ((int) readI16 (bytes, 44) - 8192) <= 1,
               "worker recording writes the left channel");
        check (std::abs ((int) readI16 (bytes, 46) + 4096) <= 1,
               "worker recording writes the right channel");
        check (readI16 (bytes, 44 + 10 * 4) > 20000,
               "worker recording keeps the peak sample");
        return true;
    }
}

int main()
{
    bool ok = true;
    ok = testQueue() && ok;
    ok = testRecording() && ok;
    ok = testAudioWorkQueue() && ok;

    if (! ok || failed)
    {
        std::cerr << "Work queue test failed\n";
        return 1;
    }
    std::cout << "Work queue test passed\n";
    return 0;
}
