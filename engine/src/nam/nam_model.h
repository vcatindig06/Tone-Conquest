/*
 * Tone Conquest — NeuralAmpModelerCore mono model adapter.
 *
 * This backend isolates NAM's C++ API from the engine's C/JNI boundary.
 * Model loading and reset are control-thread operations. process() is designed
 * for the audio thread and uses fixed-size scratch storage only.
 */
#ifndef TC_NAM_MODEL_H
#define TC_NAM_MODEL_H

#include <filesystem>
#include <memory>

namespace tc
{
    class NamModel final
    {
    public:
        static constexpr int maxBlockSize = 256;

        struct ProbeInfo
        {
            int inputChannels = 0;
            int outputChannels = 0;
            double expectedSampleRate = 0.0;
            bool supportsArbitrarySampleRate = false;
            bool compatible = false;
        };

        static ProbeInfo probe(
            const std::filesystem::path& modelPath,
            double processingSampleRate);

        static std::unique_ptr<NamModel> load(
            const std::filesystem::path& modelPath,
            double processingSampleRate,
            int maxBlockSize);

        ~NamModel();

        NamModel(const NamModel&) = delete;
        NamModel& operator=(const NamModel&) = delete;

        /* Returns false for invalid pointers or a block larger than prepared. */
        bool process(const float* input, float* output, int numFrames) noexcept;

        int inputChannels() const noexcept;
        int outputChannels() const noexcept;
        double expectedSampleRate() const noexcept;

    private:
        struct Impl;
        explicit NamModel(std::unique_ptr<Impl> implementation);
        std::unique_ptr<Impl> impl_;
    };
}

#endif /* TC_NAM_MODEL_H */
