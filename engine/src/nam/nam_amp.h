/*
 * Tone Conquest — real-time-safe holder for a stereo pair of mono NAM models.
 *
 * Model construction and destruction happen on the control thread. Audio
 * processing only reads the currently active immutable slot. A completed
 * replacement is published atomically and adopted at an audio-block boundary.
 */
#ifndef TC_NAM_AMP_H
#define TC_NAM_AMP_H

#include <filesystem>
#include <memory>

namespace tc
{
    class NamAmp final
    {
    public:
        NamAmp();
        ~NamAmp();

        NamAmp(const NamAmp&) = delete;
        NamAmp& operator=(const NamAmp&) = delete;

        /* 0 success, 1 invalid input, 2 model load failure, 3 swap still pending. */
        int load(const std::filesystem::path& path, double sampleRate, int maxBlockSize);
        int unload();

        /* Audio-thread only. Applies a pending slot and processes both channels. */
        /* inputGainDb drives the capture; remaining controls are post-capture. */
        bool process(float* left, float* right, int numFrames,
                     float inputGainDb, float bassDb, float midDb, float trebleDb,
                     float lowCutHz, float highCutHz, float volumeDb) noexcept;

        /* Control thread only, while this chain is stopped or not the active audio route. */
        void activatePending();

        bool isLoaded() const noexcept;

    private:
        struct Impl;
        std::unique_ptr<Impl> impl_;
    };
}

#endif /* TC_NAM_AMP_H */
