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
#include <string>

namespace
{
    struct TempModelFile
    {
        explicit TempModelFile(const std::string& suffix = {})
            : path(std::filesystem::temp_directory_path()
                   / ("tone-conquest-nam-backend-test" + suffix + ".nam"))
        {
        }

        std::filesystem::path path;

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

    struct ToneRms
    {
        double input = 0.0;
        double left = 0.0;
        double right = 0.0;
    };

    template <typename Processor>
    ToneRms renderSteadyTone(Processor& processor, float frequency, int blocks = 80)
    {
        constexpr int frameCount = 64;
        constexpr double sampleRate = 48000.0;
        constexpr double pi = 3.14159265358979323846;
        std::array<float, frameCount> input {};
        std::array<float, frameCount> left {};
        std::array<float, frameCount> right {};

        for (int block = 0; block < blocks; ++block)
        {
            for (int i = 0; i < frameCount; ++i)
            {
                const double sample = static_cast<double>(block * frameCount + i);
                input[(size_t) i] = 0.5f * std::sin(
                    static_cast<float>(2.0 * pi * frequency * sample / sampleRate));
            }
            processor.process(input.data(), left.data(), right.data(), frameCount);
        }

        double inputPower = 0.0, leftPower = 0.0, rightPower = 0.0;
        for (int i = 0; i < frameCount; ++i)
        {
            inputPower += static_cast<double>(input[(size_t) i]) * input[(size_t) i];
            leftPower += static_cast<double>(left[(size_t) i]) * left[(size_t) i];
            rightPower += static_cast<double>(right[(size_t) i]) * right[(size_t) i];
        }
        return {
            std::sqrt(inputPower / frameCount),
            std::sqrt(leftPower / frameCount),
            std::sqrt(rightPower / frameCount)
        };
    }

    bool closeRatio(double actual, double expected, double tolerance)
    {
        return std::isfinite(actual) && expected > 0.0
            && std::abs(actual / expected - 1.0) <= tolerance;
    }
}

int main()
{
    TempModelFile fixture;
    TempModelFile adaptiveFixture("-adaptive");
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
            << R"("weights":[1.0],"sample_rate":-1})";
    }
    {
        std::ofstream file(adaptiveFixture.path, std::ios::binary | std::ios::trunc);
        if (!file)
        {
            std::cerr << "FAIL: could not create adaptive-rate NAM fixture\n";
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

        const auto probe = tc::NamModel::probe(fixture.path, 48000.0);
        if (!require(probe.inputChannels == 1, "NAM probe reports mono input")
            || !require(probe.outputChannels == 1, "NAM probe reports mono output")
            || !require(probe.expectedSampleRate < 0.0,
                        "NAM probe preserves an unknown model training rate")
            || !require(!probe.supportsArbitrarySampleRate,
                        "NAM probe reports fixed-rate behaviour for an unknown-rate Linear model")
            || !require(probe.compatible, "NAM probe accepts the unknown-rate model at the 48 kHz engine rate"))
            return 1;

        const auto incompatibleProbe = tc::NamModel::probe(fixture.path, 44100.0);
        if (!require(!incompatibleProbe.compatible,
                     "NAM probe rejects the fixed-rate model at 44.1 kHz"))
            return 1;

        const auto adaptiveProbe = tc::NamModel::probe(adaptiveFixture.path, 44100.0);
        if (!require(std::abs(adaptiveProbe.expectedSampleRate - 48000.0) < 0.5,
                     "NAM probe reports the known 48 kHz training rate")
            || !require(adaptiveProbe.supportsArbitrarySampleRate,
                        "NAM probe recognizes a known-rate Linear model as rate-adaptive")
            || !require(adaptiveProbe.compatible,
                        "NAM probe accepts a rate-adaptive model at 44.1 kHz")
            || !require(tc::NamModel::load(adaptiveFixture.path, 44100.0, 64) != nullptr,
                        "rate-adaptive Linear model loads at 44.1 kHz"))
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

        const double outputTrim = std::pow(10.0, 9.0 / 20.0);

        /* The Clean Amp path must load the capture and preserve its expected
         * unity tone at guitar-band frequencies with the default 80 Hz / 10 kHz
         * post-capture cuts. Steady-state RMS avoids counting filter startup. */
        tc::ToneChain chain;
        chain.prepare(48000.0, 64);
        for (int block = 0; block < tc::ToneChain::blockCount; ++block)
            chain.setBypass(static_cast<tc::ToneChain::Block>(block), true);
        chain.setBypass(tc::ToneChain::Block::namAmp, false);

        if (!require(chain.loadNamModel(fixture.path, 48000.0) == 0,
                     "NAM model loaded into the dedicated NAM amp stage"))
            return 1;
        chain.activatePendingNamModel();
        if (!require(chain.isNamModelLoaded(), "NAM amp reports its loaded model"))
            return 1;

        const auto chainTone = renderSteadyTone(chain, 1000.0f);
        if (!require(closeRatio(chainTone.left / chainTone.input, outputTrim, 0.02),
                     "NAM Clean Amp applies the default 9 dB chain trim with neutral capture controls")
            || !require(closeRatio(chainTone.right / chainTone.input, outputTrim, 0.02),
                        "NAM Clean Amp processes the right channel"))
            return 1;

        /* Dedicated NAM controls: +6 dB pre-capture gain and +6 dB post-capture
         * volume produce +12 dB around this identity capture. Low/high cuts are
         * set to their limits to keep this gain-only check outside their bands. */
        tc::ToneChain parameterChain;
        parameterChain.prepare(48000.0, 64);
        for (int block = 0; block < tc::ToneChain::blockCount; ++block)
            parameterChain.setBypass(static_cast<tc::ToneChain::Block>(block), true);
        parameterChain.setBypass(tc::ToneChain::Block::namAmp, false);
        if (!require(parameterChain.loadNamModel(fixture.path, 48000.0) == 0,
                     "NAM model loaded for capture-control test"))
            return 1;
        parameterChain.activatePendingNamModel();
        parameterChain.setParameter(394, 75.0f); // +6 dB input trim
        parameterChain.setParameter(395, 50.0f);
        parameterChain.setParameter(396, 50.0f);
        parameterChain.setParameter(397, 50.0f);
        parameterChain.setParameter(398, 0.0f);   // 20 Hz low cut
        parameterChain.setParameter(399, 100.0f); // 20 kHz high cut
        parameterChain.setParameter(400, 80.0f);  // +6 dB volume
        const auto gainTone = renderSteadyTone(parameterChain, 1000.0f);
        const double expectedGain = outputTrim * std::pow(10.0, 12.0 / 20.0);
        if (!require(closeRatio(gainTone.left / gainTone.input, expectedGain, 0.02),
                     "NAM Gain is pre-capture and Volume is post-capture")
            || !require(closeRatio(gainTone.right / gainTone.input, expectedGain, 0.02),
                        "NAM gain and volume are stereo linked"))
            return 1;

        /* Each EQ band and each post-capture cut is exercised with a steady
         * sine wave in its working range. Neutral settings form the reference. */
        const auto setNam = [&parameterChain] (
            float gain, float bass, float mid, float treble, float low, float high, float volume)
        {
            parameterChain.setParameter(394, gain);
            parameterChain.setParameter(395, bass);
            parameterChain.setParameter(396, mid);
            parameterChain.setParameter(397, treble);
            parameterChain.setParameter(398, low);
            parameterChain.setParameter(399, high);
            parameterChain.setParameter(400, volume);
        };

        setNam(50, 50, 50, 50, 0, 100, 60);
        const auto bassReference = renderSteadyTone(parameterChain, 50.0f);
        setNam(50, 100, 50, 50, 0, 100, 60);
        const auto bassBoost = renderSteadyTone(parameterChain, 50.0f);
        if (!require(bassBoost.left / bassReference.left > 3.0,
                     "NAM Bass applies post-capture low-shelf boost"))
            return 1;

        setNam(50, 50, 50, 50, 0, 100, 60);
        const auto midReference = renderSteadyTone(parameterChain, 800.0f);
        setNam(50, 50, 100, 50, 0, 100, 60);
        const auto midBoost = renderSteadyTone(parameterChain, 800.0f);
        if (!require(midBoost.left / midReference.left > 3.0,
                     "NAM Mid applies post-capture presence-range EQ"))
            return 1;

        setNam(50, 50, 50, 50, 0, 100, 60);
        const auto trebleReference = renderSteadyTone(parameterChain, 12000.0f);
        setNam(50, 50, 50, 100, 0, 100, 60);
        const auto trebleBoost = renderSteadyTone(parameterChain, 12000.0f);
        if (!require(trebleBoost.left / trebleReference.left > 3.0,
                     "NAM Treble applies post-capture high-shelf boost"))
            return 1;

        setNam(50, 50, 50, 50, 0, 100, 60);
        const auto lowCutReference = renderSteadyTone(parameterChain, 100.0f);
        setNam(50, 50, 50, 50, 100, 100, 60);
        const auto lowCutResult = renderSteadyTone(parameterChain, 100.0f);
        if (!require(lowCutResult.left / lowCutReference.left < 0.2,
                     "NAM Low Cut attenuates frequencies below its corner"))
            return 1;

        setNam(50, 50, 50, 50, 0, 100, 60);
        const auto highCutReference = renderSteadyTone(parameterChain, 10000.0f);
        setNam(50, 50, 50, 50, 0, 0, 60);
        const auto highCutResult = renderSteadyTone(parameterChain, 10000.0f);
        if (!require(highCutResult.left / highCutReference.left < 0.2,
                     "NAM High Cut attenuates frequencies above its corner"))
            return 1;

        if (!require(parameterChain.unloadNamModel() == 0,
                     "NAM capture-control test model unload was accepted"))
            return 1;
        parameterChain.activatePendingNamModel();

        if (!require(chain.unloadNamModel() == 0, "NAM amp unload was accepted"))
            return 1;
        chain.activatePendingNamModel();
        if (!require(!chain.isNamModelLoaded(), "Clean Amp returns to its built-in fallback"))
            return 1;
        chain.process(input.data(), input.data(), output.data(), static_cast<int>(input.size()));
        for (size_t i = 0; i < input.size(); ++i)
        {
            if (!std::isfinite(output[i]))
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
        slots[0] = static_cast<int>(tc::ToneChain::Block::namAmp);
        const std::array<int, tc::GridRouter::rowCount> routes { 0, 1, 1, 1 };
        grid.setGrid(slots.data(), routes.data(),
                     tc::GridRouter::rowCount, tc::GridRouter::columnCount);
        // The second main row is a live input lane by default. Mute that
        // unused pair so this integration check measures only the NAM row.
        const std::array<float, tc::GridRouter::rowCount> gridLevels { 50.0f, 0.0f, 0.0f, 0.0f };
        const std::array<float, tc::GridRouter::rowCount> gridPans { 50.0f, 50.0f, 50.0f, 50.0f };
        const std::array<int, tc::GridRouter::rowCount / 2> mergedPaths { 0, 0 };
        const std::array<int, tc::GridRouter::rowCount / 2> phaseBranches { 0, 0 };
        const std::array<int, tc::GridRouter::rowCount / 2> mutedPairs { 0, 0 };
        const std::array<float, tc::GridRouter::rowCount / 2> outputLevels { 50.0f, 50.0f };
        grid.setMixer(gridLevels.data(), gridPans.data(), mergedPaths.data(),
                      phaseBranches.data(), mutedPairs.data(), outputLevels.data(),
                      tc::GridRouter::rowCount / 2);
        for (int block = 0; block < tc::ToneChain::blockCount; ++block)
            grid.setBypass(static_cast<tc::ToneChain::Block>(block), true);
        grid.setBypass(tc::ToneChain::Block::namAmp, false);

        if (!require(grid.loadNamModel(fixture.path, 48000.0) == 0,
                     "NAM model loaded into the grid NAM amp stage"))
            return 1;
        grid.activatePendingNamModel();
        if (!require(grid.isNamModelLoaded(), "grid reports its loaded NAM amp model"))
            return 1;

        const auto gridTone = renderSteadyTone(grid, 1000.0f);
        // The grid's default center pan is equal-power, so each output channel
        // carries the captured signal at -3 dB relative to the mono chain.
        const double centeredGridGain = outputTrim * 0.7071067811865476;
        if (!require(closeRatio(gridTone.left / gridTone.input, centeredGridGain, 0.02),
                     "NAM grid route applies default capture controls and center pan")
            || !require(closeRatio(gridTone.right / gridTone.input, centeredGridGain, 0.02),
                        "NAM grid route preserves the centered stereo capture output"))
            return 1;

        if (!require(grid.unloadNamModel() == 0, "grid NAM unload was accepted"))
            return 1;
        grid.activatePendingNamModel();
        if (!require(!grid.isNamModelLoaded(), "grid NAM amp model unload completes"))
            return 1;

        std::cout << "PASS: NAM amp/cab gain, EQ, cuts, volume, chain and grid integration\n";
        return 0;
    }
    catch (const std::exception& error)
    {
        std::cerr << "FAIL: NAM backend threw: " << error.what() << '\n';
        return 1;
    }
}
