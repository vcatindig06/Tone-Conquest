/*
 * Tone Conquest — NeuralAmpModelerCore / AIDA-X model adapter.
 *
 * Verified upstream entry point:
 *   NAM/get_dsp.cpp -> nam::get_dsp(const std::filesystem::path&)
 *
 * NAM_SAMPLE_FLOAT is set consistently for this source and the pinned NAM
 * sources, so NAM's mono process() contract uses float channel buffers.
 *
 * .nam files use NeuralAmpModelerCore. .aidax and .json files use the
 * RTNeural JSON loader for AIDA-X models.
 */
#include "nam/nam_model.h"
#include "nam/aida_model.h"

#include <algorithm>
#include <array>
#include <cctype>
#include <cmath>
#include <stdexcept>
#include <string>
#include <utility>

#include "get_dsp.h"

namespace tc
{
    namespace
    {
        std::string lowerExtension (const std::filesystem::path& path)
        {
            std::string extension = path.extension().string();
            std::transform (extension.begin(), extension.end(), extension.begin(),
                [] (unsigned char ch) { return static_cast<char> (std::tolower (ch)); });
            return extension;
        }

        bool isAidaPath (const std::filesystem::path& path)
        {
            const std::string extension = lowerExtension (path);
            return extension == ".aidax" || extension == ".json";
        }

        std::unique_ptr<::nam::DSP> loadDspForInspection (
            const std::filesystem::path& modelPath)
        {
            if (modelPath.empty())
                throw std::invalid_argument ("NAM model path is empty");

            if (lowerExtension (modelPath) != ".nam")
                throw std::invalid_argument ("NAM backend accepts .nam model files only");

            auto dsp = ::nam::get_dsp (modelPath);
            if (! dsp)
                throw std::runtime_error ("NeuralAmpModelerCore returned an empty DSP model");
            return dsp;
        }

        double expectedRateFor (const ::nam::DSP& dsp) noexcept
        {
            return dsp.GetExpectedSampleRate() > 0.0
                ? dsp.GetExpectedSampleRate()
                : 48000.0;
        }
    }

    struct NamModel::Impl
    {
        explicit Impl (std::unique_ptr<::nam::DSP> model, int preparedBlockSize)
            : dsp (std::move (model)), maxBlock (preparedBlockSize)
        {
        }

        explicit Impl (std::unique_ptr<AidaModel> model, int preparedBlockSize)
            : aida (std::move (model)), maxBlock (preparedBlockSize)
        {
        }

        std::unique_ptr<::nam::DSP> dsp;
        std::unique_ptr<AidaModel> aida;
        int maxBlock;
        std::array<float, NamModel::maxBlockSize> inputScratch {};
    };

    NamModel::NamModel (std::unique_ptr<Impl> implementation)
        : impl_ (std::move (implementation))
    {
    }

    NamModel::~NamModel() = default;

    NamModel::ProbeInfo NamModel::probe (
        const std::filesystem::path& modelPath,
        double processingSampleRate)
    {
        if (! std::isfinite (processingSampleRate) || processingSampleRate <= 0.0)
            throw std::invalid_argument ("NAM processing sample rate must be finite and positive");

        if (isAidaPath (modelPath))
        {
            const auto aidaInfo = AidaModel::probe (modelPath, processingSampleRate);
            ProbeInfo info;
            info.inputChannels = aidaInfo.inputChannels;
            info.outputChannels = aidaInfo.outputChannels;
            info.expectedSampleRate = aidaInfo.expectedSampleRate;
            info.supportsArbitrarySampleRate = aidaInfo.supportsArbitrarySampleRate;
            info.compatible = aidaInfo.compatible;
            return info;
        }

        auto dsp = loadDspForInspection (modelPath);
        /* Preserve the model's actual training-rate metadata for the Library UI.
         * An unknown NAM rate is displayed as unknown, even though compatibility
         * is evaluated against the engine's 48 kHz design rate. */
        const double expectedRate = dsp->GetExpectedSampleRate();
        const double compatibilityRate = expectedRateFor (*dsp);
        const bool supportsArbitrarySampleRate = dsp->SupportsArbitrarySampleRate();
        const bool channelsSupported =
            dsp->NumInputChannels() == 1 && dsp->NumOutputChannels() == 1;
        const bool rateSupported =
            supportsArbitrarySampleRate
            || std::abs (compatibilityRate - processingSampleRate) <= 0.5;

        ProbeInfo info;
        info.inputChannels = dsp->NumInputChannels();
        info.outputChannels = dsp->NumOutputChannels();
        info.expectedSampleRate = expectedRate;
        info.supportsArbitrarySampleRate = supportsArbitrarySampleRate;
        info.compatible = channelsSupported && rateSupported;
        return info;
    }

    std::unique_ptr<NamModel> NamModel::load (
        const std::filesystem::path& modelPath,
        double processingSampleRate,
        int maxBlockSize)
    {
        if (maxBlockSize <= 0 || maxBlockSize > NamModel::maxBlockSize)
            throw std::invalid_argument ("NAM block size must be between 1 and 256 frames");

        if (! std::isfinite (processingSampleRate) || processingSampleRate <= 0.0)
            throw std::invalid_argument ("NAM processing sample rate must be finite and positive");

        if (isAidaPath (modelPath))
        {
            auto aida = AidaModel::load (modelPath, processingSampleRate, maxBlockSize);
            auto implementation = std::make_unique<Impl> (std::move (aida), maxBlockSize);
            return std::unique_ptr<NamModel> (new NamModel (std::move (implementation)));
        }

        auto dsp = loadDspForInspection (modelPath);

        if (dsp->NumInputChannels() != 1 || dsp->NumOutputChannels() != 1)
            throw std::runtime_error (
                "Tone Conquest NAM amp models must be mono (one input and one output)");

        const double expectedRate = expectedRateFor (*dsp);
        if (! dsp->SupportsArbitrarySampleRate()
            && std::abs (expectedRate - processingSampleRate) > 0.5)
        {
            throw std::runtime_error (
                "NAM model sample rate is incompatible with the engine rate; "
                "this backend requires 48 kHz or a model that supports arbitrary rates");
        }

        /* Reset allocates internal buffers and prewarms the network. It must
         * remain outside the audio callback. */
        dsp->Reset (processingSampleRate, maxBlockSize);

        auto implementation = std::make_unique<Impl> (std::move (dsp), maxBlockSize);
        return std::unique_ptr<NamModel> (new NamModel (std::move (implementation)));
    }

    bool NamModel::process (const float* input, float* output, int numFrames) noexcept
    {
        if (! impl_ || input == nullptr || output == nullptr
            || numFrames < 0 || numFrames > impl_->maxBlock)
            return false;

        if (numFrames == 0)
            return true;

        std::copy_n (input, numFrames, impl_->inputScratch.data());

        if (impl_->aida)
            return impl_->aida->process (impl_->inputScratch.data(), output, numFrames);

        float* inputChannels[1] = { impl_->inputScratch.data() };
        float* outputChannels[1] = { output };
        impl_->dsp->process (inputChannels, outputChannels, numFrames);
        return true;
    }

    int NamModel::inputChannels() const noexcept
    {
        if (! impl_)
            return 0;
        return impl_->aida ? impl_->aida->inputChannels() : impl_->dsp->NumInputChannels();
    }

    int NamModel::outputChannels() const noexcept
    {
        if (! impl_)
            return 0;
        return impl_->aida ? impl_->aida->outputChannels() : impl_->dsp->NumOutputChannels();
    }

    double NamModel::expectedSampleRate() const noexcept
    {
        if (! impl_)
            return 0.0;
        return impl_->aida ? impl_->aida->expectedSampleRate()
                           : impl_->dsp->GetExpectedSampleRate();
    }
}
