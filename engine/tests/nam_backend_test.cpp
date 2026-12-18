/*
 * Host integration test for the real NeuralAmpModelerCore loader and DSP.
 * The fixture is a tiny one-tap Linear NAM model generated in the test, so
 * this test does not depend on or redistribute a third-party trained model.
 */
#include "nam/nam_model.h"

#include <array>
#include <cmath>
#include <filesystem>
#include <fstream>
#include <iostream>

namespace
{
    struct TempModelFile
    {
        std::filesystem::path path =
            std::filesystem::temp_directory_path() / "tone-conquest-nam-backend-test.nam";

        ~TempModelFile()
        {
            std::error_code error;
            std::filesystem::remove(path, error);
        }
    };

    bool require(bool condition, const char* message)
    {
        if (!condition)
            std::cerr << "FAIL: " << message << '\n';
        return condition;
    }
}

int main()
{
    TempModelFile fixture;
    {
        std::ofstream file(fixture.path, std::ios::binary | std::ios::trunc);
        if (!file)
        {
            std::cerr << "FAIL: could not create temporary NAM fixture\n";
            return 1;
        }

        file
            << R"({"version":"0.7.0","architecture":"Linear",)"
            << R"("config":{"receptive_field":1,"bias":false,"in_channels":1,)"
            << R"("out_channels":1,"implementation":"direct"},)"
            << R"("weights":[1.0],"sample_rate":48000})";
    }

    try
    {
        auto model = tc::NamModel::load(fixture.path, 48000.0, 64);
        if (!require(model != nullptr, "NAM loader returned a model")
            || !require(model->inputChannels() == 1, "model has one input channel")
            || !require(model->outputChannels() == 1, "model has one output channel"))
            return 1;

        std::array<float, 64> input {};
        std::array<float, 64> output {};
        for (size_t i = 0; i < input.size(); ++i)
            input[i] = std::sin(static_cast<float>(i) * 0.13f) * 0.5f;

        if (!require(model->process(input.data(), output.data(), static_cast<int>(input.size())),
                     "NAM processed a 64-frame block"))
            return 1;

        for (size_t i = 0; i < input.size(); ++i)
        {
            if (!std::isfinite(output[i])
                || std::abs(output[i] - input[i]) > 1.0e-4f)
            {
                std::cerr << "FAIL: Linear identity model mismatch at frame " << i
                          << " (expected " << input[i] << ", got " << output[i] << ")\n";
                return 1;
            }
        }

        if (!require(!model->process(input.data(), output.data(), 65),
                     "oversized audio block is rejected without processing"))
            return 1;

        std::cout << "PASS: NeuralAmpModelerCore loaded and processed a mono NAM model\n";
        return 0;
    }
    catch (const std::exception& error)
    {
        std::cerr << "FAIL: NAM backend threw: " << error.what() << '\n';
        return 1;
    }
}
