/*
 * Host checks for the AIDA-X RTNeural JSON loader beside NAM.
 * The fixtures are tiny generated models, so no trained third-party model is
 * redistributed. They exercise the .aidax/.json extension path, probe
 * metadata, gain/skip semantics and rejection of unsupported layers.
 */
#include "nam/aida_model.h"
#include "nam/nam_model.h"

#include <cmath>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>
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

    void writeAidaModel (const std::filesystem::path& path, bool inputSkip,
                         double denseBias, double sampleRate,
                         const std::string& layerType = "lstm")
    {
        /* One recurrent layer (hidden 8) followed by a dense output layer.
         * Zero recurrent weights keep the model tiny and deterministic. */
        constexpr int hidden = 8;
        const bool isGru = layerType == "gru";
        const int gates = hidden * (isGru ? 3 : 4);
        std::ofstream file (path, std::ios::binary | std::ios::trunc);
        file << "{\"in_shape\":[null,null,1],\"in_skip\":" << (inputSkip ? 1 : 0)
             << ",\"in_gain\":0.0,\"out_gain\":0.0,\"layers\":[";
        file << "{\"type\":\"" << layerType << "\",\"activation\":\"\","
             << "\"shape\":[null,null," << hidden << "],\"weights\":[";
        file << "[[";
        for (int j = 0; j < gates; ++j)
        {
            if (j) file << ",";
            file << "0.0";
        }
        file << "]],[";
        for (int i = 0; i < hidden; ++i)
        {
            if (i) file << ",";
            file << "[";
            for (int j = 0; j < gates; ++j)
            {
                if (j) file << ",";
                file << "0.0";
            }
            file << "]";
        }
        file << "],";
        if (isGru)
        {
            file << "[";
            for (int g = 0; g < 2; ++g)
            {
                if (g) file << ",";
                file << "[";
                for (int j = 0; j < gates; ++j)
                {
                    if (j) file << ",";
                    file << "0.0";
                }
                file << "]";
            }
            file << "]";
        }
        else
        {
            file << "[";
            for (int j = 0; j < gates; ++j)
            {
                if (j) file << ",";
                file << "0.0";
            }
            file << "]";
        }
        file << "]},";
        file << "{\"type\":\"dense\",\"activation\":\"\","
             << "\"shape\":[null,null,1],\"weights\":[[";
        for (int i = 0; i < hidden; ++i)
        {
            if (i) file << ",";
            file << "[1.0]";
        }
        file << "],[" << denseBias << "]]}";
        file << "],\"metadata\":{\"name\":\"tiny-test\",\"samplerate\":\""
             << (int) sampleRate << "\"}}";
    }
}

int main()
{
    TempFile skipFixture ("tone-conquest-aida-skip.aidax");
    TempFile denseFixture ("tone-conquest-aida-dense.json");
    TempFile gruFixture ("tone-conquest-aida-gru.aidax");
    TempFile badFixture ("tone-conquest-aida-bad.aidax");
    writeAidaModel (skipFixture.path, true, 0.0, 48000.0);
    writeAidaModel (denseFixture.path, false, 1.25, 48000.0);
    writeAidaModel (gruFixture.path, true, 0.0, 48000.0, "gru");
    {
        std::ofstream bad (badFixture.path, std::ios::binary | std::ios::trunc);
        bad << R"({"in_shape":[null,null,1],"layers":[{"type":"unknown","shape":[null,null,1],"weights":[]}]})";
    }

    try
    {
        const auto probe = tc::AidaModel::probe (skipFixture.path, 48000.0);
        if (! require (probe.inputChannels == 1 && probe.outputChannels == 1,
                       "AIDA-X probe reports mono")
            || ! require (std::abs (probe.expectedSampleRate - 48000.0) < 0.5,
                          "AIDA-X probe reads metadata sample rate")
            || ! require (probe.compatible, "AIDA-X probe accepts 48 kHz model at 48 kHz")
            || ! require (! tc::AidaModel::probe (skipFixture.path, 44100.0).compatible,
                          "AIDA-X probe rejects a 48 kHz model at 44.1 kHz"))
            return 1;

        auto skipModel = tc::NamModel::load (skipFixture.path, 48000.0, 64);
        if (! require (skipModel != nullptr, "AIDA-X model loads through NamModel"))
            return 1;
        if (! require (skipModel->inputChannels() == 1 && skipModel->outputChannels() == 1,
                       "NamModel reports mono AIDA-X channels")
            || ! require (std::abs (skipModel->expectedSampleRate() - 48000.0) < 0.5,
                          "NamModel reports AIDA-X expected rate"))
            return 1;

        std::vector<float> input (64), output (64, 0.0f);
        for (size_t i = 0; i < input.size(); ++i)
            input[i] = std::sin ((float) i * 0.17f) * 0.5f;
        if (! require (skipModel->process (input.data(), output.data(), 64),
                       "AIDA-X skip model processes"))
            return 1;
        for (size_t i = 0; i < input.size(); ++i)
        {
            if (! require (std::abs (output[i] - input[i]) <= 1.0e-4f,
                           "AIDA-X input_skip keeps unity input with zero weights"))
                return 1;
        }

        auto denseModel = tc::NamModel::load (denseFixture.path, 48000.0, 64);
        if (! require (denseModel != nullptr, "AIDA-X .json model loads through NamModel"))
            return 1;
        if (! require (denseModel->process (input.data(), output.data(), 64),
                       "AIDA-X dense model processes"))
            return 1;
        for (size_t i = 0; i < output.size(); ++i)
        {
            if (! require (std::abs (output[i] - 1.25f) <= 1.0e-4f,
                           "AIDA-X non-skip model uses dense bias output"))
                return 1;
        }

        auto gruModel = tc::NamModel::load (gruFixture.path, 48000.0, 64);
        if (! require (gruModel != nullptr && gruModel->process (input.data(), output.data(), 64),
                       "AIDA-X GRU model loads and processes"))
            return 1;

        bool badRejected = false;
        try
        {
            (void) tc::NamModel::probe (badFixture.path, 48000.0);
        }
        catch (...)
        {
            badRejected = true;
        }
        if (! require (badRejected, "AIDA-X probe rejects an unsupported layer"))
            return 1;

        bool wrongRateRejected = false;
        try
        {
            (void) tc::NamModel::load (skipFixture.path, 44100.0, 64);
        }
        catch (...)
        {
            wrongRateRejected = true;
        }
        if (! require (wrongRateRejected, "AIDA-X rejects a mismatched engine rate"))
            return 1;

        bool badLoadRejected = false;
        try
        {
            (void) tc::NamModel::load (badFixture.path, 48000.0, 64);
        }
        catch (...)
        {
            badLoadRejected = true;
        }
        if (! require (badLoadRejected, "AIDA-X rejects an unsupported layer on load"))
            return 1;
    }
    catch (const std::exception& error)
    {
        std::cerr << "FAIL: unexpected exception: " << error.what() << '\n';
        return 1;
    }

    std::cout << "AIDA-X model tests passed\n";
    return 0;
}
