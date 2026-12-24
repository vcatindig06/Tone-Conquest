/*
 * Host checks for the backing track WAV loader, loop mixer and C API staging.
 */
#include "audio/backing_track.h"
#include "audio/wav_recorder.h"
#include "tc_api.h"

#include <array>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <vector>

namespace
{
    struct TempFile
    {
        explicit TempFile (const std::string& name)
            : path (std::filesystem::temp_directory_path() / name)
        {
        }
        ~TempFile()
        {
            std::error_code error;
            std::filesystem::remove (path, error);
        }
        std::filesystem::path path;
    };

    bool require (bool condition, const char* message)
    {
        if (! condition)
            std::cerr << "FAIL: " << message << '\n';
        return condition;
    }

    bool close (float actual, float expected, float tolerance = 1.0e-4f)
    {
        return std::abs (actual - expected) <= tolerance;
    }

    void writeMonoWav (const std::filesystem::path& path, int sampleRate,
                       const std::vector<std::int16_t>& samples)
    {
        std::ofstream file (path, std::ios::binary | std::ios::trunc);
        const std::uint32_t dataBytes = (std::uint32_t) (samples.size() * 2);
        const std::uint32_t riffBytes = 36 + dataBytes;
        const auto u16 = [&file] (std::uint16_t value)
        {
            const std::uint8_t bytes[2] = { (std::uint8_t) (value & 0xff),
                                            (std::uint8_t) ((value >> 8) & 0xff) };
            file.write ((const char*) bytes, 2);
        };
        const auto u32 = [&file] (std::uint32_t value)
        {
            const std::uint8_t bytes[4] = { (std::uint8_t) (value & 0xff),
                                            (std::uint8_t) ((value >> 8) & 0xff),
                                            (std::uint8_t) ((value >> 16) & 0xff),
                                            (std::uint8_t) ((value >> 24) & 0xff) };
            file.write ((const char*) bytes, 4);
        };
        file.write ("RIFF", 4);
        u32 (riffBytes);
        file.write ("WAVE", 4);
        file.write ("fmt ", 4);
        u32 (16);
        u16 (1);
        u16 (1);
        u32 ((std::uint32_t) sampleRate);
        u32 ((std::uint32_t) (sampleRate * 2));
        u16 (2);
        u16 (16);
        file.write ("data", 4);
        u32 (dataBytes);
        for (const auto sample : samples)
            u16 ((std::uint16_t) sample);
    }
}

int main()
{
    TempFile stereoFixture ("tone-conquest-backing-stereo.wav");
    TempFile monoFixture ("tone-conquest-backing-mono.wav");
    {
        tc::WavRecorder recorder;
        if (! require (recorder.start (stereoFixture.path, 48000), "write stereo fixture"))
            return 1;
        std::array<float, 4> left { 0.1f, 0.2f, 0.3f, 0.4f };
        std::array<float, 4> right { -0.1f, -0.2f, -0.3f, -0.4f };
        if (! require (recorder.write (left.data(), right.data(), 4), "write stereo samples"))
            return 1;
        recorder.stop();
    }
    writeMonoWav (monoFixture.path, 24000, { 16384, -16384, 8192, -8192 });

    tc::BackingTrackAudio audio;
    if (! require (tc::loadWavBacking (stereoFixture.path, 48000.0, 600.0, audio)
                   == tc::BackingTrackLoadStatus::ok, "stereo WAV loads")
        || ! require (audio.left.size() == 4 && audio.right.size() == 4,
                      "stereo WAV keeps its frame count")
        || ! require (audio.sourceChannels == 2, "stereo WAV reports two channels"))
        return 1;

    tc::BackingTrackAudio mono;
    if (! require (tc::loadWavBacking (monoFixture.path, 48000.0, 600.0, mono)
                   == tc::BackingTrackLoadStatus::ok, "mono 24 kHz WAV loads")
        || ! require (mono.left.size() == 8 && mono.right.size() == 8,
                      "mono 24 kHz WAV resamples to 48 kHz")
        || ! require (mono.sourceChannels == 1, "mono WAV reports one channel")
        || ! require (close (mono.left[0], 0.5f, 0.01f)
                      && close (mono.right[0], 0.5f, 0.01f),
                      "mono WAV is duplicated to both stereo channels"))
        return 1;

    if (! require (tc::loadWavBacking ("", 48000.0, 600.0, audio)
                   == tc::BackingTrackLoadStatus::invalidPath, "empty path is invalid")
        || ! require (tc::loadWavBacking (std::filesystem::temp_directory_path() / "x.txt",
                                          48000.0, 600.0, audio)
                      == tc::BackingTrackLoadStatus::invalidPath, "non-WAV extension is invalid")
        || ! require (tc::loadWavBacking (std::filesystem::temp_directory_path() / "missing.wav",
                                          48000.0, 600.0, audio)
                      == tc::BackingTrackLoadStatus::loadFailed, "missing WAV fails to load"))
        return 1;

    tc::BackingTrackPlayer player;
    auto* buffer = new tc::BackingTrackBuffer();
    buffer->left = { 0.1f, 0.2f, 0.3f, 0.4f };
    buffer->right = { -0.1f, -0.2f, -0.3f, -0.4f };
    player.setPending (buffer);
    player.adoptPending();
    if (! require (player.isLoaded() && player.frames() == 4, "player adopts staged track"))
        return 1;

    player.setVolume (0.5f);
    player.setLoop (true);
    player.setPlaying (true);
    std::array<float, 6> left {};
    std::array<float, 6> right {};
    player.process (left.data(), right.data(), 6, true);
    if (! require (close (left[0], 0.05f) && close (left[1], 0.1f)
                   && close (left[2], 0.15f) && close (left[3], 0.2f)
                   && close (left[4], 0.05f) && close (left[5], 0.1f),
                   "looping track mixes at the set volume")
        || ! require (close (right[0], -0.05f) && close (right[4], -0.05f),
                      "looping track mixes the right channel"))
        return 1;
    if (! require (player.positionFrames() == 2, "loop wraps the reported position"))
        return 1;

    player.setLoop (false);
    std::array<float, 4> tailLeft {};
    std::array<float, 4> tailRight {};
    player.process (tailLeft.data(), tailRight.data(), 4, true);
    if (! require (close (tailLeft[0], 0.15f) && close (tailLeft[1], 0.2f)
                   && close (tailLeft[2], 0.0f) && close (tailLeft[3], 0.0f),
                   "non-looping track stops at its end")
        || ! require (! player.isPlaying(), "non-looping track clears playing at the end"))
        return 1;

    player.setPending (nullptr);
    player.adoptPending();
    if (! require (! player.isLoaded() && player.frames() == 0, "unload clears the track"))
        return 1;
    player.collectRetired();

    /* C API staging works on a stopped engine (no audio device required). */
    if (! require (tc_engine_load_backing_track ("") == 1, "C API rejects an empty path")
        || ! require (tc_engine_load_backing_track (stereoFixture.path.string().c_str()) == 0,
                      "C API stages a backing track")
        || ! require (tc_engine_backing_track_loaded() == 1, "C API reports the load")
        || ! require (tc_engine_backing_track_frames() == 4, "C API reports frame count")
        || ! require (tc_engine_set_backing_track_volume (-1.0f) == 1, "C API rejects bad volume")
        || ! require (tc_engine_set_backing_track_volume (0.25f) == 0
                      && close (tc_engine_backing_track_volume(), 0.25f),
                      "C API stores volume")
        || ! require (tc_engine_set_backing_track_loop (0) == 0
                      && tc_engine_backing_track_loop() == 0,
                      "C API stores loop flag")
        || ! require (tc_engine_set_backing_track_loop (1) == 0
                      && tc_engine_backing_track_loop() == 1,
                      "C API enables loop flag")
        || ! require (tc_engine_set_backing_track_playing (1) == 0
                      && tc_engine_backing_track_playing() == 1,
                      "C API stores playing flag")
        || ! require (tc_engine_unload_backing_track() == 0
                      && tc_engine_backing_track_loaded() == 0,
                      "C API unloads the backing track"))
        return 1;

    std::cout << "backing track tests passed\n";
    return 0;
}
