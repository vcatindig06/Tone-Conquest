/* Host test for the amp blocks and the built-in cabinet blocks.
 *
 * Each block is isolated (all other blocks bypassed) and fed the same four-tone
 * signal (100, 400, 5000 and 9000 Hz). For every exposed control the test
 * renders a low and a high setting and checks that the output changes.
 * Tone controls are also checked for the expected direction in their band.
 */

#include "dsp/chain.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <string>
#include <utility>
#include <vector>

namespace
{
    constexpr double sampleRate = 48000.0;
    constexpr int blockSize = 256;
    constexpr int renderBlocks = 200; // about 1.07 s
    constexpr int settleBlocks = 64;  // about 0.34 s
    constexpr int sampleCount = renderBlocks * blockSize;
    constexpr int settleSample = settleBlocks * blockSize;
    constexpr int toneCount = 4;
    constexpr double toneHz[toneCount] = { 100.0, 400.0, 5000.0, 9000.0 };

    const char* const toneName[toneCount] = { "low", "mid", "high", "presence" };

    struct Metrics
    {
        double rms = 0.0;
        std::array<double, toneCount> amplitude {};
    };

    struct Result
    {
        std::vector<float> left;
        Metrics metrics;
    };

    std::vector<float> makeInput()
    {
        std::vector<float> input ((size_t) sampleCount, 0.0f);
        constexpr double twoPi = 6.28318530717958647692;
        for (int i = 0; i < sampleCount; ++i)
        {
            const double t = (double) i / sampleRate;
            double value = 0.0;
            for (int tone = 0; tone < toneCount; ++tone)
                value += 0.030 * std::sin (twoPi * toneHz[tone] * t);
            input[(size_t) i] = (float) value;
        }
        return input;
    }

    double goertzelAmplitude (const std::vector<float>& samples, double frequency)
    {
        const int count = (int) samples.size() - settleSample;
        if (count <= 0)
            return 0.0;
        const double omega = 2.0 * 3.14159265358979323846 * frequency / sampleRate;
        const double coefficient = 2.0 * std::cos (omega);
        double s1 = 0.0;
        double s2 = 0.0;
        for (int i = settleSample; i < (int) samples.size(); ++i)
        {
            const double s = (double) samples[(size_t) i] + coefficient * s1 - s2;
            s2 = s1;
            s1 = s;
        }
        const double real = s1 - s2 * std::cos (omega);
        const double imag = s2 * std::sin (omega);
        return 2.0 * std::sqrt (real * real + imag * imag) / (double) count;
    }

    Metrics measure (const std::vector<float>& left)
    {
        Metrics metrics;
        double sum = 0.0;
        for (size_t i = (size_t) settleSample; i < left.size(); ++i)
            sum += (double) left[i] * (double) left[i];
        metrics.rms = std::sqrt (sum / (double) std::max<size_t> (1, left.size() - (size_t) settleSample));
        for (int tone = 0; tone < toneCount; ++tone)
            metrics.amplitude[(size_t) tone] = goertzelAmplitude (left, toneHz[tone]);
        return metrics;
    }

    Result render (tc::ToneChain::Block target,
                   const std::vector<std::pair<int, float>>& parameters,
                   const std::vector<float>& input)
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        for (int block = 0; block < tc::ToneChain::blockCount; ++block)
            chain.setBypass ((tc::ToneChain::Block) block, true);
        chain.setBypass (target, false);
        for (const auto& parameter : parameters)
            chain.setParameter (parameter.first, parameter.second);
        chain.reset();

        Result result;
        result.left.assign ((size_t) sampleCount, 0.0f);
        std::vector<float> right ((size_t) sampleCount, 0.0f);
        for (int block = 0; block < renderBlocks; ++block)
        {
            const size_t offset = (size_t) block * (size_t) blockSize;
            chain.process (input.data() + offset,
                           result.left.data() + offset,
                           right.data() + offset,
                           blockSize);
        }
        result.metrics = measure (result.left);
        return result;
    }

    double differenceRatio (const std::vector<float>& a, const std::vector<float>& b)
    {
        double sum = 0.0;
        double reference = 0.0;
        for (size_t i = 0; i < a.size(); ++i)
        {
            const double difference = (double) a[i] - (double) b[i];
            sum += difference * difference;
            reference += (double) a[i] * (double) a[i];
        }
        return std::sqrt (sum / std::max (1.0, reference));
    }

    double decibels (double ratio)
    {
        return 20.0 * std::log10 (std::max (ratio, 1.0e-9));
    }

    int failures = 0;

    struct Control
    {
        int id;
        const char* name;
        int band; // -1 total RMS only, otherwise tone band expected to rise
        bool expectRise; // for band controls
    };

    void testBlock (const char* blockName,
                    tc::ToneChain::Block block,
                    const std::vector<std::pair<int, float>>& baseParameters,
                    const std::vector<Control>& controls,
                    const std::vector<float>& input)
    {
        std::printf ("\n=== %s ===\n", blockName);
        for (const Control& control : controls)
        {
            const bool toggle = std::string (control.name) == "Bright";
            const float lowValue = toggle ? 0.0f : 20.0f;
            const float highValue = toggle ? 100.0f : 80.0f;

            auto lowParameters = baseParameters;
            auto highParameters = baseParameters;
            lowParameters.emplace_back (control.id, lowValue);
            highParameters.emplace_back (control.id, highValue);

            const Result low = render (block, lowParameters, input);
            const Result high = render (block, highParameters, input);
            const double change = differenceRatio (low.left, high.left);

            std::printf ("  %-16s %5.1f -> %5.1f : change %6.2f%%  RMS %8.5f -> %8.5f",
                         control.name, (double) lowValue, (double) highValue,
                         change * 100.0, low.metrics.rms, high.metrics.rms);

            bool failed = false;
            if (change < 0.01)
            {
                std::printf ("  [FAIL: no sound change]");
                failed = true;
            }

            const bool outputControl = control.id == 16 || control.id == 94;
            if (outputControl && high.metrics.rms <= low.metrics.rms * 1.15)
            {
                std::printf ("  [FAIL: output level did not rise]");
                failed = true;
            }

            if (control.band >= 0)
            {
                const double lowAmplitude = low.metrics.amplitude[(size_t) control.band];
                const double highAmplitude = high.metrics.amplitude[(size_t) control.band];
                const double bandDb = decibels (highAmplitude / std::max (lowAmplitude, 1.0e-12));
                const bool rose = highAmplitude > lowAmplitude * 1.02;
                const bool fell = highAmplitude < lowAmplitude / 1.02;
                const bool directionOk = control.expectRise ? rose : fell;
                std::printf ("  %s %+6.1f dB", toneName[control.band], bandDb);
                if (! directionOk)
                {
                    std::printf ("  [FAIL: expected %s]",
                                 control.expectRise ? "a rise" : "a fall");
                    failed = true;
                }
            }
            std::printf ("\n");
            if (failed)
                ++failures;
        }
    }

    void compareCabs (const std::vector<float>& input)
    {
        std::printf ("\n=== Cab model comparison ===\n");
        std::vector<std::pair<int, float>> parameters;
        for (int id = 95; id <= 133; ++id)
            parameters.emplace_back (id, 50.0f);
        for (int id = 100; id <= 107; ++id)
            parameters.emplace_back (id, 50.0f);
        // Keep output at unity for every cab.
        parameters.emplace_back (17, 65.0f);

        std::vector<std::pair<int, float>> orangeParameters = { { 17, 65.0f } };
        for (int id = 401; id <= 413; ++id)
            orangeParameters.emplace_back (id, 50.0f);

        const Result chime = render (tc::ToneChain::Block::chimeCab, parameters, input);
        const Result american = render (tc::ToneChain::Block::americanCab, parameters, input);
        const Result british = render (tc::ToneChain::Block::britishCab, parameters, input);
        const Result orange = render (tc::ToneChain::Block::orangeCab, orangeParameters, input);

        const Result* cabs[] = { &chime, &american, &british, &orange };
        const char* names[] = {
            "Vox AC30 (stage 20)", "Fender Deluxe (stage 21)",
            "Marshall 1960 (stage 22)", "Orange PPC212V (stage 67)" };
        for (int i = 0; i < 4; ++i)
        {
            std::printf ("  %-26s RMS %.5f  low %.5f  mid %.5f  high %.5f  presence %.5f\n",
                         names[i], cabs[i]->metrics.rms,
                         cabs[i]->metrics.amplitude[0], cabs[i]->metrics.amplitude[1],
                         cabs[i]->metrics.amplitude[2], cabs[i]->metrics.amplitude[3]);
            if (cabs[i]->metrics.rms < 0.005)
            {
                std::printf ("  [FAIL: cab is silent]\n");
                ++failures;
            }
        }

        for (int a = 0; a < 4; ++a)
        {
            for (int b = a + 1; b < 4; ++b)
            {
                const double difference = differenceRatio (cabs[a]->left, cabs[b]->left);
                std::printf ("  Difference %s / %s: %.2f%%\n", names[a], names[b],
                             difference * 100.0);
                if (difference < 0.01)
                {
                    std::printf ("  [FAIL: two cab models produce the same response]\n");
                    ++failures;
                }
            }
        }
    }
}

int main()
{
    const std::vector<float> input = makeInput();

    const std::vector<Control> ampCommon = {
        { 11, "Gain", -1, false },
        { 12, "Bass", 0, true },
        { 13, "Mid", 1, true },
        { 14, "Treble", 2, true },
        { 15, "Presence", 3, true },
        { 16, "Master", -1, false },
    };

    std::vector<std::pair<int, float>> cleanBase = {
        { 11, 20.0f }, { 12, 50.0f }, { 13, 50.0f }, { 14, 50.0f },
        { 15, 50.0f }, { 89, 0.0f }, { 16, 65.0f },
    };
    std::vector<Control> cleanControls = ampCommon;
    cleanControls.push_back ({ 89, "Bright", 2, true });
    testBlock ("Fender Twin Reverb (stage 5)", tc::ToneChain::Block::amp, cleanBase, cleanControls, input);

    std::vector<std::pair<int, float>> gritBase = {
        { 11, 20.0f }, { 12, 50.0f }, { 13, 50.0f }, { 14, 50.0f },
        { 15, 50.0f }, { 90, 50.0f }, { 91, 50.0f }, { 16, 65.0f },
    };
    std::vector<Control> gritControls = ampCommon;
    gritControls.push_back ({ 90, "Sag", -1, false });
    gritControls.push_back ({ 91, "Breakup", -1, false });
    testBlock ("Matchless DC-30 (stage 17)", tc::ToneChain::Block::gritAmp, gritBase, gritControls, input);

    std::vector<std::pair<int, float>> odBase = {
        { 11, 20.0f }, { 12, 50.0f }, { 13, 50.0f }, { 14, 50.0f },
        { 15, 50.0f }, { 92, 50.0f }, { 93, 50.0f }, { 16, 65.0f },
    };
    std::vector<Control> odControls = ampCommon;
    odControls.push_back ({ 92, "Resonance", 1, true });
    odControls.push_back ({ 93, "Tight", 0, false });
    testBlock ("Vox AC30 (stage 18)", tc::ToneChain::Block::odAmp, odBase, odControls, input);

    std::vector<std::pair<int, float>> leadBase = {
        { 11, 20.0f }, { 12, 50.0f }, { 13, 50.0f }, { 14, 50.0f },
        { 15, 50.0f }, { 92, 50.0f }, { 94, 50.0f }, { 16, 65.0f },
    };
    std::vector<Control> leadControls = ampCommon;
    leadControls.push_back ({ 92, "Resonance", 1, true });
    leadControls.push_back ({ 94, "Lead Boost", -1, false });
    testBlock ("Soldano SLO-100 (stage 19)", tc::ToneChain::Block::leadAmp, leadBase, leadControls, input);

    std::printf ("\n=== Amp model comparison ===\n");
    const Result twin = render (tc::ToneChain::Block::amp, cleanBase, input);
    const Result matchless = render (tc::ToneChain::Block::gritAmp, gritBase, input);
    const Result vox = render (tc::ToneChain::Block::odAmp, odBase, input);
    const Result soldano = render (tc::ToneChain::Block::leadAmp, leadBase, input);
    const Result* amps[] = { &twin, &matchless, &vox, &soldano };
    const char* ampNames[] = {
        "Fender Twin Reverb (stage 5)", "Matchless DC-30 (stage 17)",
        "Vox AC30 (stage 18)", "Soldano SLO-100 (stage 19)" };
    for (int i = 0; i < 4; ++i)
    {
        std::printf ("  %-30s RMS %.5f\n", ampNames[i], amps[i]->metrics.rms);
        if (amps[i]->metrics.rms < 0.005)
        {
            std::printf ("  [FAIL: amp is silent]\n");
            ++failures;
        }
    }
    for (int a = 0; a < 4; ++a)
    {
        for (int b = a + 1; b < 4; ++b)
        {
            const double difference = differenceRatio (amps[a]->left, amps[b]->left);
            std::printf ("  Difference %s / %s: %.2f%%\n", ampNames[a], ampNames[b],
                         difference * 100.0);
            if (difference < 0.01)
            {
                std::printf ("  [FAIL: two amp models produce the same response]\n");
                ++failures;
            }
        }
    }

    std::vector<std::pair<int, float>> chimeBase = { { 17, 65.0f } };
    for (int id = 95; id <= 107; ++id)
        chimeBase.emplace_back (id, 50.0f);
    const std::vector<Control> chimeControls = {
        { 95, "HPF", 0, false },
        { 96, "LPF", 3, true },
        { 97, "Chime", -1, false },
        { 98, "Speaker Edge", -1, false },
        { 99, "Room", -1, false },
        { 17, "Output", -1, false },
        { 100, "Mic1 Position", -1, false },
        { 101, "Mic1 Proximity", -1, false },
        { 102, "Mic1 Level", -1, false },
        { 103, "Mic1 Pan", -1, false },
        { 104, "Mic2 Position", -1, false },
        { 105, "Mic2 Proximity", -1, false },
        { 106, "Mic2 Level", -1, false },
        { 107, "Mic2 Pan", -1, false },
    };
    testBlock ("Vox AC30 2x12 (stage 20, chimeCab)",
               tc::ToneChain::Block::chimeCab, chimeBase, chimeControls, input);

    std::vector<std::pair<int, float>> americanBase = { { 17, 65.0f } };
    for (int id = 108; id <= 120; ++id)
        americanBase.emplace_back (id, 50.0f);
    const std::vector<Control> americanControls = {
        { 108, "HPF", 0, false },
        { 109, "LPF", 3, true },
        { 110, "Body", -1, false },
        { 111, "Tightness", 0, false },
        { 112, "Room", -1, false },
        { 17, "Output", -1, false },
        { 113, "Mic1 Position", -1, false },
        { 114, "Mic1 Proximity", -1, false },
        { 115, "Mic1 Level", -1, false },
        { 116, "Mic1 Pan", -1, false },
        { 117, "Mic2 Position", -1, false },
        { 118, "Mic2 Proximity", -1, false },
        { 119, "Mic2 Level", -1, false },
        { 120, "Mic2 Pan", -1, false },
    };
    testBlock ("Fender Deluxe 1x12 (stage 21, americanCab)",
               tc::ToneChain::Block::americanCab, americanBase, americanControls, input);

    std::vector<std::pair<int, float>> britishBase = { { 17, 65.0f } };
    for (int id = 121; id <= 133; ++id)
        britishBase.emplace_back (id, 50.0f);
    const std::vector<Control> britishControls = {
        { 121, "HPF", 0, false },
        { 122, "LPF", 3, true },
        { 123, "Resonance", 0, true },
        { 124, "Thump", -1, false },
        { 125, "Room", -1, false },
        { 17, "Output", -1, false },
        { 126, "Mic1 Position", -1, false },
        { 127, "Mic1 Proximity", -1, false },
        { 128, "Mic1 Level", -1, false },
        { 129, "Mic1 Pan", -1, false },
        { 130, "Mic2 Position", -1, false },
        { 131, "Mic2 Proximity", -1, false },
        { 132, "Mic2 Level", -1, false },
        { 133, "Mic2 Pan", -1, false },
    };
    testBlock ("Marshall 1960 4x12 (stage 22, britishCab)",
               tc::ToneChain::Block::britishCab, britishBase, britishControls, input);

    std::vector<std::pair<int, float>> orangeBase = { { 17, 65.0f } };
    for (int id = 401; id <= 413; ++id)
        orangeBase.emplace_back (id, 50.0f);
    const std::vector<Control> orangeControls = {
        { 401, "HPF", 0, false },
        { 402, "LPF", 3, true },
        { 403, "Colour", -1, false },
        { 404, "Speaker Edge", -1, false },
        { 405, "Room", -1, false },
        { 17, "Output", -1, false },
        { 406, "Mic1 Position", -1, false },
        { 407, "Mic1 Proximity", -1, false },
        { 408, "Mic1 Level", -1, false },
        { 409, "Mic1 Pan", -1, false },
        { 410, "Mic2 Position", -1, false },
        { 411, "Mic2 Proximity", -1, false },
        { 412, "Mic2 Level", -1, false },
        { 413, "Mic2 Pan", -1, false },
    };
    testBlock ("Orange PPC212V 2x12 (stage 67, orangeCab)",
               tc::ToneChain::Block::orangeCab, orangeBase, orangeControls, input);

    // Orange has its own parameter range (401..413) and must not react to the
    // Vox cab controls (95..107), and the Vox cab must not react to Orange's.
    {
        auto orangeWithVoxSettings = orangeBase;
        for (int id = 95; id <= 107; ++id)
            orangeWithVoxSettings.emplace_back (id, 80.0f);
        const Result orangeLow = render (tc::ToneChain::Block::orangeCab, orangeBase, input);
        const Result orangeHigh = render (tc::ToneChain::Block::orangeCab, orangeWithVoxSettings, input);
        const double change = differenceRatio (orangeLow.left, orangeHigh.left);
        std::printf ("\n=== Orange parameter isolation ===\n");
        std::printf ("  Orange response to Vox controls 95..107: %.4f%%\n", change * 100.0);
        if (change > 1.0e-6)
        {
            std::printf ("  [FAIL: Orange still reacts to Vox cab controls]\n");
            ++failures;
        }

        auto voxWithOrangeSettings = chimeBase;
        for (int id = 401; id <= 413; ++id)
            voxWithOrangeSettings.emplace_back (id, 80.0f);
        const Result voxLow = render (tc::ToneChain::Block::chimeCab, chimeBase, input);
        const Result voxHigh = render (tc::ToneChain::Block::chimeCab, voxWithOrangeSettings, input);
        const double voxChange = differenceRatio (voxLow.left, voxHigh.left);
        std::printf ("  Vox response to Orange controls 401..413: %.4f%%\n", voxChange * 100.0);
        if (voxChange > 1.0e-6)
        {
            std::printf ("  [FAIL: Vox reacts to Orange cab controls]\n");
            ++failures;
        }
    }

    compareCabs (input);

    std::printf ("\n%s (%d failures)\n", failures == 0 ? "AMP/CAB PASS" : "AMP/CAB FAIL", failures);
    return failures == 0 ? 0 : 1;
}
