/*
 * Tone Conquest — AIDA-X (RTNeural JSON) model implementation.
 *
 * AIDA-X models are RTNeural JSON files. The JSON describes a sequential
 * model with in_shape, layers, and optional in_skip / in_gain / out_gain.
 * RTNeural's dynamic Model<float> parses the layers; this adapter adds the
 * AIDA-X mono input gain, skip connection and output gain semantics.
 */
#include "nam/aida_model.h"

#include <RTNeural/RTNeural.h>

#include <algorithm>
#include <array>
#include <cctype>
#include <cmath>
#include <fstream>
#include <memory>
#include <stdexcept>
#include <string>

namespace tc
{
    namespace
    {
        struct ModelMetadata
        {
            int inputSize = 0;
            int outputSize = 0;
            bool inputSkip = false;
            float inputGain = 1.0f;
            float outputGain = 1.0f;
            double expectedSampleRate = 48000.0;
        };

        bool isAidaExtension (const std::filesystem::path& path)
        {
            std::string extension = path.extension().string();
            std::transform (extension.begin(), extension.end(), extension.begin(),
                            [] (unsigned char ch) { return (char) std::tolower (ch); });
            return extension == ".aidax" || extension == ".json";
        }

        ModelMetadata readMetadata (const std::filesystem::path& path)
        {
            if (path.empty())
                throw std::invalid_argument ("AIDA-X model path is empty");
            if (! isAidaExtension (path))
                throw std::invalid_argument ("AIDA-X backend accepts .aidax or .json model files");

            std::ifstream stream (path, std::ios::binary);
            if (! stream)
                throw std::runtime_error ("could not open AIDA-X model file");

            nlohmann::json root;
            stream >> root;
            if (! root.is_object())
                throw std::runtime_error ("AIDA-X model root must be a JSON object");

            const auto shape = root.at ("in_shape");
            if (! shape.is_array() || shape.empty() || ! shape.back().is_number_integer())
                throw std::runtime_error ("AIDA-X model is missing a valid in_shape");
            ModelMetadata metadata;
            metadata.inputSize = shape.back().get<int>();

            const auto layers = root.at ("layers");
            if (! layers.is_array() || layers.empty())
                throw std::runtime_error ("AIDA-X model has no layers");

            static const char* const supportedTypes[] = {
                "dense", "time-distributed-dense", "conv1d", "conv2d",
                "gru", "lstm", "prelu", "batchnorm", "batchnorm2d", "activation"
            };
            for (const auto& layer : layers)
            {
                const auto type = layer.at ("type").get<std::string>();
                bool known = false;
                for (const char* candidate : supportedTypes)
                    if (type == candidate)
                    {
                        known = true;
                        break;
                    }
                if (! known)
                    throw std::runtime_error ("AIDA-X model uses an unsupported layer type");
            }

            const auto& lastShape = layers.back().at ("shape");
            if (! lastShape.is_array() || lastShape.empty()
                || ! lastShape.back().is_number_integer())
                throw std::runtime_error ("AIDA-X model has an invalid output shape");
            metadata.outputSize = lastShape.back().get<int>();

            if (root.contains ("in_skip") && root["in_skip"].is_number())
            {
                const int skip = root["in_skip"].get<int>();
                if (skip > 1)
                    throw std::runtime_error ("AIDA-X in_skip values above 1 are not supported");
                metadata.inputSkip = skip != 0;
            }
            if (root.contains ("in_gain") && root["in_gain"].is_number())
                metadata.inputGain = (float) std::pow (10.0, root["in_gain"].get<double>() / 20.0);
            if (root.contains ("out_gain") && root["out_gain"].is_number())
                metadata.outputGain = (float) std::pow (10.0, root["out_gain"].get<double>() / 20.0);

            if (root.contains ("metadata") && root["metadata"].is_object())
            {
                const auto& meta = root["metadata"];
                if (meta.contains ("samplerate"))
                {
                    const auto& rate = meta["samplerate"];
                    if (rate.is_number())
                        metadata.expectedSampleRate = rate.get<double>();
                    else if (rate.is_string())
                    {
                        try
                        {
                            metadata.expectedSampleRate = std::stod (rate.get<std::string>());
                        }
                        catch (...)
                        {
                        }
                    }
                }
            }
            if (! std::isfinite (metadata.expectedSampleRate) || metadata.expectedSampleRate <= 0.0)
                metadata.expectedSampleRate = 48000.0;
            if (! std::isfinite (metadata.inputGain) || metadata.inputGain <= 0.0)
                metadata.inputGain = 1.0f;
            if (! std::isfinite (metadata.outputGain) || metadata.outputGain <= 0.0)
                metadata.outputGain = 1.0f;
            return metadata;
        }
    }

    struct AidaModel::Impl
    {
        explicit Impl (const std::filesystem::path& path, ModelMetadata meta, int blockSize)
            : metadata (meta), maxBlock (blockSize)
        {
            std::ifstream stream (path, std::ios::binary);
            if (! stream)
                throw std::runtime_error ("could not open AIDA-X model file");
            nlohmann::json root;
            stream >> root;
            model = RTNeural::json_parser::parseJson<float> (root, false);
            if (! model)
                throw std::runtime_error ("RTNeural could not parse the AIDA-X model");
            if (model->getInSize() != 1 || model->getOutSize() != 1)
                throw std::runtime_error ("Tone Conquest AIDA-X models must have one input and one output");
            model->reset();
            /* Prewarm the recurrent state off the audio thread. */
            for (int i = 0; i < 2048; ++i)
            {
                const float zero = 0.0f;
                (void) model->forward (&zero);
            }
        }

        ModelMetadata metadata;
        int maxBlock = 256;
        std::unique_ptr<RTNeural::Model<float>> model;
        std::array<float, AidaModel::maxBlockSize> scratch {};
    };

    AidaModel::AidaModel (std::unique_ptr<Impl> implementation)
        : impl_ (std::move (implementation))
    {
    }

    AidaModel::~AidaModel() = default;

    AidaModel::ProbeInfo AidaModel::probe (
        const std::filesystem::path& modelPath,
        double processingSampleRate)
    {
        if (! std::isfinite (processingSampleRate) || processingSampleRate <= 0.0)
            throw std::invalid_argument ("AIDA-X processing sample rate must be finite and positive");

        const auto metadata = readMetadata (modelPath);

        ProbeInfo info;
        info.inputChannels = metadata.inputSize;
        info.outputChannels = metadata.outputSize;
        info.expectedSampleRate = metadata.expectedSampleRate;
        info.supportsArbitrarySampleRate = false;
        info.compatible = metadata.inputSize == 1 && metadata.outputSize == 1
            && std::abs (metadata.expectedSampleRate - processingSampleRate) <= 0.5;
        return info;
    }

    std::unique_ptr<AidaModel> AidaModel::load (
        const std::filesystem::path& modelPath,
        double processingSampleRate,
        int maxBlockSize)
    {
        if (maxBlockSize <= 0 || maxBlockSize > AidaModel::maxBlockSize)
            throw std::invalid_argument ("AIDA-X block size must be between 1 and 256 frames");
        if (! std::isfinite (processingSampleRate) || processingSampleRate <= 0.0)
            throw std::invalid_argument ("AIDA-X processing sample rate must be finite and positive");

        const auto metadata = readMetadata (modelPath);
        if (metadata.inputSize != 1 || metadata.outputSize != 1)
            throw std::runtime_error (
                "Tone Conquest AIDA-X amp models must be mono (one input and one output)");
        if (std::abs (metadata.expectedSampleRate - processingSampleRate) > 0.5)
            throw std::runtime_error (
                "AIDA-X model sample rate is incompatible with the engine rate; "
                "this backend requires a 48 kHz model");

        auto implementation = std::make_unique<Impl> (modelPath, metadata, maxBlockSize);
        return std::unique_ptr<AidaModel> (new AidaModel (std::move (implementation)));
    }

    bool AidaModel::process (const float* input, float* output, int numFrames) noexcept
    {
        if (! impl_ || input == nullptr || output == nullptr
            || numFrames < 0 || numFrames > impl_->maxBlock)
            return false;
        if (numFrames == 0)
            return true;

        std::copy_n (input, numFrames, impl_->scratch.data());
        const float inputGain = impl_->metadata.inputGain;
        const float outputGain = impl_->metadata.outputGain;
        for (int i = 0; i < numFrames; ++i)
        {
            float sample = impl_->scratch[(size_t) i] * inputGain;
            if (impl_->metadata.inputSkip)
                output[i] = sample + impl_->model->forward (&sample);
            else
                output[i] = impl_->model->forward (&sample);
            output[i] *= outputGain;
        }
        return true;
    }

    double AidaModel::expectedSampleRate() const noexcept
    {
        return impl_ ? impl_->metadata.expectedSampleRate : 0.0;
    }
}
