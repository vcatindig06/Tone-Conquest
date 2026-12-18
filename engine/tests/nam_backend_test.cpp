/*
 * Host integration test for the real NeuralAmpModelerCore loader and DSP.
 * The fixture is a tiny one-tap Linear NAM model generated in the test, so
 * this test does not depend on or redistribute a third-party trained model.
 */
#include "nam/nam_model.h"
#include "dsp/chain.h"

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

        /* Exercise the real Clean Amp chain slot with the same fixture. All
         * other blocks are bypassed, so an identity NAM should pass the signal
         * through with only the engine's documented 9 dB output trim. */
        tc::ToneChain chain;
        chain.prepare(48000.0, 64);
        for (int block = 0; block < tc::ToneChain::blockCount; ++block)
            chain.setBypass(static_cast<tc::ToneChain::Block>(block), true);
        chain.setBypass(tc::ToneChain::Block::amp, false);

        if (!require(chain.loadNamModel(fixture.path, 48000.0) == 0,
                     "NAM model loaded into the Clean Amp chain stage"))
            return 1;
        chain.activatePendingNamModel();
        if (!require(chain.isNamModelLoaded(), "Clean Amp reports a loaded NAM model"))
            return 1;

        std::array<float, 64> chainLeft {};
        std::array<float, 64> chainRight {};
        chain.process(input.data(), chainLeft.data(), chainRight.data(),
                      static_cast<int>(input.size()));
        const float outputTrim = std::pow(10.0f, 9.0f / 20.0f);
        for (size_t i = 0; i < input.size(); ++i)
        {
            const float expected = input[i] * outputTrim;
            if (!std::isfinite(chainLeft[i]) || !std::isfinite(chainRight[i])
                || std::abs(chainLeft[i] - expected) > 2.0e-3f
                || std::abs(chainRight[i] - expected) > 2.0e-3f)
            {
                std::cerr << "FAIL: NAM Clean Amp chain output mismatch at frame " << i
                          << " (expected " << expected << ", got "
                          << chainLeft[i] << " / " << chainRight[i] << ")\n";
                return 1;
            }
        }

        if (!require(chain.unloadNamModel() == 0, "NAM amp unload was accepted"))
            return 1;
        chain.activatePendingNamModel();
        if (!require(!chain.isNamModelLoaded(), "Clean Amp returns to its built-in fallback"))
            return 1;
        chain.process(input.data(), chainLeft.data(), chainRight.data(),
                      static_cast<int>(input.size()));
        for (size_t i = 0; i < input.size(); ++i)
        {
            if (!std::isfinite(chainLeft[i]) || !std::isfinite(chainRight[i]))
            {
                std::cerr << "FAIL: built-in Clean Amp fallback produced non-finite audio\n";
                return 1;
            }
        }

        /* The same Clean Amp integration must work when the app uses its 4x8
         * parallel grid rather than the linear chain route. */
        tc::GridRouter grid;
        grid.prepare(48000.0, 64);
        std::array<int, tc::GridRouter::rowCount * tc::GridRouter::columnCount> slots {};
        slots.fill(-1);
        slots[0] = static_cast<int>(tc::ToneChain::Block::amp);
        const std::array<int, tc::GridRouter::rowCount> routes { 0, 1, 1, 1 };
        grid.setGrid(slots.data(), routes.data(),
                     tc::GridRouter::rowCount, tc::GridRouter::columnCount);
        for (int block = 0; block < tc::ToneChain::blockCount; ++block)
            grid.setBypass(static_cast<tc::ToneChain::Block>(block), true);
        grid.setBypass(tc::ToneChain::Block::amp, false);

        if (!require(grid.loadNamModel(fixture.path, 48000.0) == 0,
                     "NAM model loaded into the grid Clean Amp stage"))
            return 1;
        grid.activatePendingNamModel();
        if (!require(grid.isNamModelLoaded(), "grid reports its loaded NAM model"))
            return 1;

        std::array<float, 64> gridLeft {};
        std::array<float, 64> gridRight {};
        grid.process(input.data(), gridLeft.data(), gridRight.data(),
                     static_cast<int>(input.size()));
        for (size_t i = 0; i < input.size(); ++i)
        {
            const float expected = input[i] * outputTrim;
            if (!std::isfinite(gridLeft[i]) || !std::isfinite(gridRight[i])
                || std::abs(gridLeft[i] - expected) > 2.0e-3f
                || std::abs(gridRight[i] - expected) > 2.0e-3f)
            {
                std::cerr << "FAIL: NAM grid output mismatch at frame " << i
                          << " (expected " << expected << ", got "
                          << gridLeft[i] << " / " << gridRight[i] << ")\n";
                return 1;
            }
        }

        if (!require(grid.unloadNamModel() == 0, "grid NAM unload was accepted"))
            return 1;
        grid.activatePendingNamModel();
        if (!require(!grid.isNamModelLoaded(), "grid Clean Amp returns to built-in fallback"))
            return 1;

        std::cout << "PASS: NeuralAmpModelerCore loads, processes, and unloads in chain and grid amp stages\n";
        return 0;
    }
    catch (const std::exception& error)
    {
        std::cerr << "FAIL: NAM backend threw: " << error.what() << '\n';
        return 1;
    }
}
