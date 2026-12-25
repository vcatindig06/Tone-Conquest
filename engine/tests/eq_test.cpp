/* Host test for the four EQ pedal blocks.
 *
 * Each block is isolated and fed bursts over a low noise floor. Every control
 * must change the rendered output and every output control must raise RMS.
 * Tone controls must move their band in the right direction, and the four
 * pedal models must differ from each other.
 */

#include "dsp/chain.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <string>
#include <utility>
#include <vector>

namespace
{
    constexpr double sampleRate = 48000.0;
    constexpr int blockSize = 256;
    constexpr int renderBlocks = 750;
    constexpr int settleBlocks = 25;
    constexpr int sampleCount = renderBlocks * blockSize;
    constexpr int settleSample = settleBlocks * blockSize;

    struct Result
    {
        std::vector<float> left;
        double rms = 0.0;
        bool finite = true;
    };

    std::vector<float> makeBurstInput()
    {
        std::vector<float> input ((size_t) sampleCount, 0.0f);
        constexpr double twoPi = 6.28318530717958647692;
        const double burstStarts[] = { 0.25, 1.25, 2.25, 3.25 };
        const double tones[] = { 55.0, 80.0, 110.0, 220.0, 440.0, 880.0, 1000.0,
                                 1200.0, 1760.0, 3520.0, 4000.0, 6000.0, 8000.0 };
        std::uint32_t noise = 0x51deca7u;

        for (int i = 0; i < sampleCount; ++i)
        {
            const double time = (double) i / sampleRate;
            noise = noise * 1664525u + 1013904223u;
            const float noiseSample = ((float) ((noise >> 9) & 0x7ffffu)
                / (float) 0x400000u - 1.0f) * 0.015f;
            float guitar = 0.0f;

            for (double burstStart : burstStarts)
            {
                const double localTime = time - burstStart;
                if (localTime >= 0.0 && localTime < 0.60)
                {
                    const float attackRamp = (float) std::min (1.0, localTime * 200.0);
                    const float tail = localTime < 0.38
                        ? 1.0f : (float) std::exp (-(localTime - 0.38) / 0.045);
                    const float envelope = 0.90f * attackRamp * tail;
                    float tone = 0.0f;
                    for (double frequency : tones)
                        tone += 0.042f * std::sin ((float) (twoPi * localTime * frequency));
                    guitar = envelope * tone;
                    break;
                }
            }

            /* A quiet continuous bed keeps sound present while a burst
             * releases, so compressor-like release changes are measurable. */
            const float bed = 0.012f * std::sin ((float) (twoPi * time * 440.0))
                              + 0.012f * std::sin ((float) (twoPi * time * 1000.0));
            input[(size_t) i] = guitar + bed + noiseSample;
        }
        return input;
    }

    std::vector<float> makeSine (double frequency, float amplitude)
    {
        std::vector<float> input ((size_t) sampleCount, 0.0f);
        constexpr double twoPi = 6.28318530717958647692;
        for (int i = 0; i < sampleCount; ++i)
        {
            const double time = (double) i / sampleRate;
            input[(size_t) i] = amplitude * (float) std::sin (twoPi * frequency * time);
        }
        return input;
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

        double sum = 0.0;
        for (int i = settleSample; i < sampleCount; ++i)
        {
            const float value = result.left[(size_t) i];
            if (! std::isfinite (value))
                result.finite = false;
            sum += (double) value * (double) value;
        }
        result.rms = std::sqrt (sum / (double) std::max (1, sampleCount - settleSample));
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

    int failures = 0;
    std::vector<int> testedParameters;

    void record (int id) { testedParameters.push_back (id); }

    struct Control
    {
        int id;
        const char* name;
        bool outputControl;
    };

    void checkChange (const char* label, int id, const Result& low, const Result& high,
                      bool outputControl)
    {
        const double change = differenceRatio (low.left, high.left);
        std::printf ("  %-22s %5.1f -> %5.1f : change %6.2f%%  RMS %8.5f -> %8.5f",
                     label, 20.0, 80.0, change * 100.0, low.rms, high.rms);
        bool failed = false;
        if (! low.finite || ! high.finite)
        {
            std::printf ("  [FAIL: non-finite output]");
            failed = true;
        }
        if (change < 0.01)
        {
            std::printf ("  [FAIL: no sound change]");
            failed = true;
        }
        if (outputControl && high.rms <= low.rms * 1.15)
        {
            std::printf ("  [FAIL: output level did not rise]");
            failed = true;
        }
        std::printf ("\n");
        if (failed)
            ++failures;
    }

    void checkDirection (const char* label, const Result& low, const Result& high,
                         bool expectHighLouder)
    {
        const double ratio = low.rms > 1.0e-9 ? high.rms / low.rms : 0.0;
        const bool passed = expectHighLouder ? ratio > 1.05 : ratio < 0.95;
        std::printf ("  %-22s direction ratio %.3f  [%s]\n", label, ratio,
                     passed ? "ok" : "FAIL");
        if (! passed || ! low.finite || ! high.finite)
            ++failures;
    }

    std::vector<std::pair<int, float>> parametricFlat()
    {
        std::vector<std::pair<int, float>> parameters;
        for (int band = 0; band < 8; ++band)
        {
            const int base = 164 + band * 5;
            parameters.emplace_back (base, 0.0f);
            parameters.emplace_back (base + 1, 57.0f);
            parameters.emplace_back (base + 2, 50.0f);
            parameters.emplace_back (base + 3, 9.0f);
            parameters.emplace_back (base + 4, 100.0f);
        }
        parameters.emplace_back (204, 50.0f);
        return parameters;
    }

    void setParameter (std::vector<std::pair<int, float>>& parameters, int id, float value)
    {
        for (auto& parameter : parameters)
        {
            if (parameter.first == id)
            {
                parameter.second = value;
                return;
            }
        }
        parameters.emplace_back (id, value);
    }

    void testParametric (const std::vector<float>& input)
    {
        std::printf ("\n=== Source Audio EQ2 Programmable Equalizer (stage 8, eq) ===\n");
        const auto flat = parametricFlat();
        const Result base = render (tc::ToneChain::Block::eq, flat, input);
        if (! base.finite || base.rms < 0.001)
        {
            std::printf ("  [FAIL: pedal is silent or produces a non-finite value]\n");
            ++failures;
        }

        for (int band = 0; band < 8; ++band)
        {
            const int baseId = 164 + band * 5;
            auto active = flat;
            setParameter (active, baseId + 2, 80.0f);
            const float boost = 80.0f;
            const char* bandName = nullptr;
            char label[64];

            std::snprintf (label, sizeof (label), "Band %d Type", band + 1);
            bandName = "type";
            (void) bandName;
            {
                auto lowParameters = active;
                auto highParameters = active;
                setParameter (lowParameters, baseId, 12.5f);
                setParameter (highParameters, baseId, 100.0f);
                const Result low = render (tc::ToneChain::Block::eq, lowParameters, input);
                const Result high = render (tc::ToneChain::Block::eq, highParameters, input);
                checkChange (label, baseId, low, high, false);
                record (baseId);
            }

            std::snprintf (label, sizeof (label), "Band %d Freq", band + 1);
            {
                auto lowParameters = active;
                auto highParameters = active;
                setParameter (lowParameters, baseId, 12.5f);
                setParameter (highParameters, baseId, 12.5f);
                setParameter (lowParameters, baseId + 1, 20.0f);
                setParameter (highParameters, baseId + 1, 80.0f);
                setParameter (lowParameters, baseId + 3, 30.0f);
                setParameter (highParameters, baseId + 3, 30.0f);
                const Result low = render (tc::ToneChain::Block::eq, lowParameters, input);
                const Result high = render (tc::ToneChain::Block::eq, highParameters, input);
                checkChange (label, baseId + 1, low, high, false);
                record (baseId + 1);
            }

            std::snprintf (label, sizeof (label), "Band %d Gain", band + 1);
            {
                auto lowParameters = active;
                auto highParameters = active;
                setParameter (lowParameters, baseId, 12.5f);
                setParameter (highParameters, baseId, 12.5f);
                setParameter (lowParameters, baseId + 2, 20.0f);
                setParameter (highParameters, baseId + 2, boost);
                const Result low = render (tc::ToneChain::Block::eq, lowParameters, input);
                const Result high = render (tc::ToneChain::Block::eq, highParameters, input);
                checkChange (label, baseId + 2, low, high, false);
                record (baseId + 2);
            }

            std::snprintf (label, sizeof (label), "Band %d Q", band + 1);
            {
                auto lowParameters = active;
                auto highParameters = active;
                setParameter (lowParameters, baseId, 12.5f);
                setParameter (highParameters, baseId, 12.5f);
                setParameter (lowParameters, baseId + 3, 20.0f);
                setParameter (highParameters, baseId + 3, 80.0f);
                const Result low = render (tc::ToneChain::Block::eq, lowParameters, input);
                const Result high = render (tc::ToneChain::Block::eq, highParameters, input);
                checkChange (label, baseId + 3, low, high, false);
                record (baseId + 3);
            }

            std::snprintf (label, sizeof (label), "Band %d Bypass", band + 1);
            {
                auto lowParameters = active;
                auto highParameters = active;
                setParameter (lowParameters, baseId, 12.5f);
                setParameter (highParameters, baseId, 12.5f);
                setParameter (lowParameters, baseId + 4, 0.0f);
                setParameter (highParameters, baseId + 4, 100.0f);
                const Result low = render (tc::ToneChain::Block::eq, lowParameters, input);
                const Result high = render (tc::ToneChain::Block::eq, highParameters, input);
                checkChange (label, baseId + 4, low, high, false);
                record (baseId + 4);
            }
        }

        {
            auto lowParameters = flat;
            auto highParameters = flat;
            setParameter (lowParameters, 204, 20.0f);
            setParameter (highParameters, 204, 80.0f);
            const Result low = render (tc::ToneChain::Block::eq, lowParameters, input);
            const Result high = render (tc::ToneChain::Block::eq, highParameters, input);
            checkChange ("Output", 204, low, high, true);
            record (204);
        }

        {
            auto lowParameters = flat;
            auto highParameters = flat;
            setParameter (lowParameters, 166, 20.0f);
            setParameter (highParameters, 166, 80.0f);
            const auto tone = makeSine (1000.0, 0.12f);
            const Result low = render (tc::ToneChain::Block::eq, lowParameters, tone);
            const Result high = render (tc::ToneChain::Block::eq, highParameters, tone);
            checkDirection ("Band 1 Gain 1 kHz", low, high, true);
        }
    }

    void testPedal (const char* name, tc::ToneChain::Block block,
                    const std::vector<std::pair<int, float>>& base,
                    const std::vector<Control>& controls,
                    const std::vector<float>& input)
    {
        std::printf ("\n=== %s ===\n", name);
        const Result baseResult = render (block, base, input);
        if (! baseResult.finite || baseResult.rms < 0.001)
        {
            std::printf ("  [FAIL: pedal is silent or produces a non-finite value]\n");
            ++failures;
        }

        for (const Control& control : controls)
        {
            auto lowParameters = base;
            auto highParameters = base;
            setParameter (lowParameters, control.id, 20.0f);
            setParameter (highParameters, control.id, 80.0f);
            const Result low = render (block, lowParameters, input);
            const Result high = render (block, highParameters, input);
            checkChange (control.name, control.id, low, high, control.outputControl);
            record (control.id);
        }
    }
}

int main()
{
    const std::vector<float> input = makeBurstInput();

    testParametric (input);

    const std::vector<std::pair<int, float>> dynamicBase {
        { 205, 57.0f }, { 206, 35.0f }, { 207, 14.0f }, { 208, 52.0f },
        { 209, 60.0f }, { 210, 15.0f }, { 211, 30.0f }, { 212, 50.0f }
    };
    const std::vector<Control> dynamicControls {
        { 205, "Frequency", false }, { 206, "Gain", false }, { 207, "Q", false },
        { 208, "Threshold", false }, { 209, "Dynamic Range", false },
        { 210, "Attack", false }, { 211, "Release", false }, { 212, "Output", true }
    };
    testPedal ("Origin Effects M-EQ Driver (stage 29, dynamicEq)",
               tc::ToneChain::Block::dynamicEq, dynamicBase, dynamicControls, input);

    const std::vector<std::pair<int, float>> toneStackBase {
        { 213, 50.0f }, { 214, 50.0f }, { 215, 50.0f },
        { 216, 50.0f }, { 217, 50.0f }, { 218, 50.0f }
    };
    const std::vector<Control> toneStackControls {
        { 213, "Bass", false }, { 214, "Mid", false }, { 215, "Treble", false },
        { 216, "Presence", false }, { 217, "Depth", false }, { 218, "Output", true }
    };
    testPedal ("GFI System Enieqma tone stack (stage 30, toneStackEq)",
               tc::ToneChain::Block::toneStackEq, toneStackBase, toneStackControls, input);

    const std::vector<std::pair<int, float>> vintageBase {
        { 219, 50.0f }, { 220, 35.0f }, { 221, 25.0f }, { 222, 55.0f },
        { 223, 35.0f }, { 224, 50.0f }, { 225, 50.0f }
    };
    const std::vector<Control> vintageControls {
        { 219, "Low Frequency", false }, { 220, "Low Boost", false },
        { 221, "Low Attenuation", false }, { 222, "High Frequency", false },
        { 223, "High Boost", false }, { 224, "Bandwidth", false }, { 225, "Output", true }
    };
    testPedal ("Origin Effects EQDELUXE (stage 31, vintageEq)",
               tc::ToneChain::Block::vintageEq, vintageBase, vintageControls, input);

    std::printf ("\n=== EQ tone directions ===\n");
    {
        auto lowParameters = toneStackBase;
        auto highParameters = toneStackBase;
        setParameter (lowParameters, 213, 20.0f);
        setParameter (highParameters, 213, 80.0f);
        const auto tone = makeSine (80.0, 0.12f);
        checkDirection ("Tone-Stack Bass 80 Hz",
                        render (tc::ToneChain::Block::toneStackEq, lowParameters, tone),
                        render (tc::ToneChain::Block::toneStackEq, highParameters, tone), true);
    }
    {
        auto lowParameters = toneStackBase;
        auto highParameters = toneStackBase;
        setParameter (lowParameters, 214, 20.0f);
        setParameter (highParameters, 214, 80.0f);
        const auto tone = makeSine (750.0, 0.12f);
        checkDirection ("Tone-Stack Mid 750 Hz",
                        render (tc::ToneChain::Block::toneStackEq, lowParameters, tone),
                        render (tc::ToneChain::Block::toneStackEq, highParameters, tone), true);
    }
    {
        auto lowParameters = toneStackBase;
        auto highParameters = toneStackBase;
        setParameter (lowParameters, 215, 20.0f);
        setParameter (highParameters, 215, 80.0f);
        const auto tone = makeSine (4000.0, 0.12f);
        checkDirection ("Tone-Stack Treble 4 kHz",
                        render (tc::ToneChain::Block::toneStackEq, lowParameters, tone),
                        render (tc::ToneChain::Block::toneStackEq, highParameters, tone), true);
    }
    {
        auto lowParameters = toneStackBase;
        auto highParameters = toneStackBase;
        setParameter (lowParameters, 216, 20.0f);
        setParameter (highParameters, 216, 80.0f);
        const auto tone = makeSine (8000.0, 0.12f);
        checkDirection ("Tone-Stack Presence 8 kHz",
                        render (tc::ToneChain::Block::toneStackEq, lowParameters, tone),
                        render (tc::ToneChain::Block::toneStackEq, highParameters, tone), true);
    }
    {
        auto lowParameters = toneStackBase;
        auto highParameters = toneStackBase;
        setParameter (lowParameters, 217, 20.0f);
        setParameter (highParameters, 217, 80.0f);
        const auto tone = makeSine (60.0, 0.12f);
        checkDirection ("Tone-Stack Depth 60 Hz",
                        render (tc::ToneChain::Block::toneStackEq, lowParameters, tone),
                        render (tc::ToneChain::Block::toneStackEq, highParameters, tone), true);
    }
    {
        auto lowParameters = vintageBase;
        auto highParameters = vintageBase;
        setParameter (lowParameters, 220, 20.0f);
        setParameter (highParameters, 220, 80.0f);
        setParameter (lowParameters, 221, 0.0f);
        setParameter (highParameters, 221, 0.0f);
        const auto tone = makeSine (80.0, 0.12f);
        checkDirection ("Vintage Low Boost 80 Hz",
                        render (tc::ToneChain::Block::vintageEq, lowParameters, tone),
                        render (tc::ToneChain::Block::vintageEq, highParameters, tone), true);
    }
    {
        auto lowParameters = vintageBase;
        auto highParameters = vintageBase;
        setParameter (lowParameters, 220, 0.0f);
        setParameter (highParameters, 220, 0.0f);
        setParameter (lowParameters, 221, 20.0f);
        setParameter (highParameters, 221, 80.0f);
        const auto tone = makeSine (80.0, 0.12f);
        checkDirection ("Vintage Low Cut 80 Hz",
                        render (tc::ToneChain::Block::vintageEq, lowParameters, tone),
                        render (tc::ToneChain::Block::vintageEq, highParameters, tone), false);
    }
    {
        auto lowParameters = vintageBase;
        auto highParameters = vintageBase;
        setParameter (lowParameters, 223, 20.0f);
        setParameter (highParameters, 223, 80.0f);
        const auto tone = makeSine (8000.0, 0.12f);
        checkDirection ("Vintage High Boost 8 kHz",
                        render (tc::ToneChain::Block::vintageEq, lowParameters, tone),
                        render (tc::ToneChain::Block::vintageEq, highParameters, tone), true);
    }
    {
        auto lowParameters = dynamicBase;
        auto highParameters = dynamicBase;
        setParameter (lowParameters, 208, 100.0f);
        setParameter (highParameters, 208, 100.0f);
        setParameter (lowParameters, 209, 0.0f);
        setParameter (highParameters, 209, 0.0f);
        setParameter (lowParameters, 206, 30.0f);
        setParameter (highParameters, 206, 70.0f);
        const auto tone = makeSine (1000.0, 0.02f);
        checkDirection ("Dynamic Gain 1 kHz",
                        render (tc::ToneChain::Block::dynamicEq, lowParameters, tone),
                        render (tc::ToneChain::Block::dynamicEq, highParameters, tone), true);
    }

    std::printf ("\n=== EQ model comparison ===\n");
    auto parametricCharacter = parametricFlat();
    setParameter (parametricCharacter, 164, 37.5f);
    setParameter (parametricCharacter, 165, 30.0f);
    setParameter (parametricCharacter, 166, 70.0f);
    setParameter (parametricCharacter, 169, 0.0f);
    setParameter (parametricCharacter, 170, 60.0f);
    setParameter (parametricCharacter, 171, 60.0f);
    setParameter (parametricCharacter, 174, 62.5f);
    setParameter (parametricCharacter, 175, 80.0f);
    setParameter (parametricCharacter, 176, 70.0f);

    struct Model
    {
        const char* name;
        tc::ToneChain::Block block;
        std::vector<std::pair<int, float>> parameters;
    };
    const std::vector<Model> models {
        { "Source Audio EQ2", tc::ToneChain::Block::eq, parametricCharacter },
        { "Origin Effects M-EQ Driver", tc::ToneChain::Block::dynamicEq, dynamicBase },
        { "GFI System Enieqma", tc::ToneChain::Block::toneStackEq, toneStackBase },
        { "Origin Effects EQDELUXE", tc::ToneChain::Block::vintageEq, vintageBase }
    };
    std::vector<Result> results;
    for (const Model& model : models)
        results.push_back (render (model.block, model.parameters, input));
    for (size_t a = 0; a < models.size(); ++a)
    {
        for (size_t b = a + 1; b < models.size(); ++b)
        {
            const double difference = differenceRatio (results[a].left, results[b].left);
            std::printf ("  Difference %s / %s: %.2f%%\n",
                         models[a].name, models[b].name, difference * 100.0);
            if (difference < 0.01)
            {
                std::printf ("  [FAIL: two EQ pedals produce the same response]\n");
                ++failures;
            }
        }
    }

    std::printf ("\n=== Control coverage ===\n");
    for (int id = 164; id <= 225; ++id)
    {
        if (std::find (testedParameters.begin(), testedParameters.end(), id) == testedParameters.end())
        {
            std::printf ("  [FAIL: parameter %d was not tested]\n", id);
            ++failures;
        }
    }

    std::printf ("\n%s (%d failures)\n", failures == 0 ? "EQ PASS" : "EQ FAIL", failures);
    return failures == 0 ? 0 : 1;
}
