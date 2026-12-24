/*
 * Tone Conquest — AIDA-X (RTNeural JSON) mono model adapter.
 *
 * AIDA-X models are JSON files (.aidax or .json) with RTNeural layer weights.
 * Loading and probing run on the control thread; process() is real-time safe
 * after load.
 */
#ifndef TC_AIDA_MODEL_H
#define TC_AIDA_MODEL_H

#include <filesystem>
#include <memory>

namespace tc
{
    class AidaModel final
    {
    public:
        static constexpr int maxBlockSize = 256;

        struct ProbeInfo
        {
            int inputChannels = 0;
            int outputChannels = 0;
            double expectedSampleRate = 48000.0;
            bool supportsArbitrarySampleRate = false;
            bool compatible = false;
        };

        static ProbeInfo probe (
            const std::filesystem::path& modelPath,
            double processingSampleRate);

        static std::unique_ptr<AidaModel> load (
            const std::filesystem::path& modelPath,
            double processingSampleRate,
            int maxBlockSize);

        ~AidaModel();

        AidaModel (const AidaModel&) = delete;
        AidaModel& operator= (const AidaModel&) = delete;

        bool process (const float* input, float* output, int numFrames) noexcept;

        int inputChannels() const noexcept { return 1; }
        int outputChannels() const noexcept { return 1; }
        double expectedSampleRate() const noexcept;

    private:
        struct Impl;
        explicit AidaModel (std::unique_ptr<Impl> implementation);
        std::unique_ptr<Impl> impl_;
    };
}

#endif /* TC_AIDA_MODEL_H */
