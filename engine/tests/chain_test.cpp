// Host test for the tone chain. No audio device needed.
//
// Two kinds of check:
//
// 1. The whole chain makes sound: not silent, not clipped, no NaN.
// 2. Each block changes the sound. The test renders the same tone twice, once
//    with a block and once with it bypassed, and compares the two. A block that
//    does nothing gives two identical renders, and the test fails.
//
// The gate check is the same comparison, read at one moment: with the delay and
// the reverb out of the chain, the level between notes must fall far below the
// level when the gate is bypassed. That is the gate closing.

#include "dsp/chain.h"
#include "dsp/input_select.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <thread>
#include <chrono>
#include <limits>
#include <vector>

namespace
{
    constexpr double sampleRate = 48000.0;
    constexpr int blockSize = 256;
    constexpr int blockCount = 1500; // 8 s: more than one note of the test loop
    constexpr int sampleCount = blockSize * blockCount;

    std::filesystem::path writeNamFixture(bool corrupt)
    {
        const auto unique = std::chrono::steady_clock::now().time_since_epoch().count();
        const auto path = std::filesystem::temp_directory_path()
            / ("tone_conquest_nam_" + std::to_string(unique)
               + (corrupt ? "_bad.nam" : "_linear.nam"));
        std::ofstream file(path, std::ios::binary);
        if (corrupt)
            file << "{ this is not valid NAM JSON";
        else
            file << R"({
              "version": "0.7.0",
              "architecture": "Linear",
              "config": {
                "receptive_field": 1,
                "bias": false,
                "in_channels": 1,
                "out_channels": 1,
                "implementation": "direct"
              },
              "weights": [1.0],
              "sample_rate": 48000.0
            })";
        file.close();
        return path;
    }

    bool waitForNamStatus(tc::ToneChain& chain, int expected, int timeoutMs = 5000)
    {
        const auto deadline = std::chrono::steady_clock::now()
            + std::chrono::milliseconds(timeoutMs);
        while (std::chrono::steady_clock::now() < deadline)
        {
            if (chain.namModelStatus() == expected)
                return true;
            std::this_thread::sleep_for(std::chrono::milliseconds(10));
        }
        return chain.namModelStatus() == expected;
    }

    float renderNamTestTone(tc::ToneChain& chain, int blocks)
    {
        std::vector<float> input((size_t) blockSize);
        std::vector<float> left((size_t) blockSize, 0.0f);
        std::vector<float> right((size_t) blockSize, 0.0f);
        float peak = 0.0f;
        int sample = 0;
        constexpr double pi = 3.14159265358979323846264338327950288;
        for (int block = 0; block < blocks; ++block)
        {
            for (int i = 0; i < blockSize; ++i, ++sample)
                input[(size_t) i] = 0.2f * std::sin(
                    2.0 * pi * 440.0 * (double) sample / sampleRate);

            chain.process(input.data(), left.data(), right.data(), blockSize);
            for (int i = 0; i < blockSize; ++i)
            {
                peak = std::max(peak, std::max(std::abs(left[(size_t) i]),
                                               std::abs(right[(size_t) i])));
                if (!std::isfinite(left[(size_t) i]) || !std::isfinite(right[(size_t) i]))
                    return std::numeric_limits<float>::quiet_NaN();
            }
        }
        return peak;
    }

    struct Render
    {
        std::vector<float> left;
        std::vector<float> right;
        float maxStudioGainReductionDb = 0.0f;
    };

    struct Bypass
    {
        bool gate = false;
        bool delay = false;
        bool reverb = false;
        bool compressor = false;
        bool vintageCompressor = true;
        bool studioCompressor = true;
        bool vcaCompressor = true;
        bool tubeCompressor = true;
        bool digitalCompressor = true;
        bool utilityGate = true;
        bool adaptiveGate = true;
        bool sidechainGate = true;
        bool drive = false;
    };

    Render render (const Bypass& bypass)
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        chain.setBypass (tc::ToneChain::Block::gate, bypass.gate);
        chain.setBypass (tc::ToneChain::Block::compressor, bypass.compressor);
        chain.setBypass (tc::ToneChain::Block::vintageCompressor, bypass.vintageCompressor);
        chain.setBypass (tc::ToneChain::Block::studioCompressor, bypass.studioCompressor);
        chain.setBypass (tc::ToneChain::Block::vcaCompressor, bypass.vcaCompressor);
        chain.setBypass (tc::ToneChain::Block::tubeCompressor, bypass.tubeCompressor);
        chain.setBypass (tc::ToneChain::Block::digitalCompressor, bypass.digitalCompressor);
        chain.setBypass (tc::ToneChain::Block::utilityGate, bypass.utilityGate);
        chain.setBypass (tc::ToneChain::Block::adaptiveGate, bypass.adaptiveGate);
        chain.setBypass (tc::ToneChain::Block::sidechainGate, bypass.sidechainGate);
        chain.setBypass (tc::ToneChain::Block::drive, bypass.drive);
        chain.setBypass (tc::ToneChain::Block::delay, bypass.delay);
        chain.setBypass (tc::ToneChain::Block::reverb, bypass.reverb);
        chain.reset();

        Render out;
        out.left.assign ((size_t) sampleCount, 0.0f);
        out.right.assign ((size_t) sampleCount, 0.0f);

        for (int block = 0; block < blockCount; ++block)
        {
            const size_t offset = (size_t) block * (size_t) blockSize;
            chain.process (nullptr, out.left.data() + offset, out.right.data() + offset, blockSize);
            out.maxStudioGainReductionDb = std::max (out.maxStudioGainReductionDb,
                                                     chain.takeStudioGainReductionDb());
        }

        return out;
    }

    Render renderWithParameter (int parameter, float value,
                                bool enableVintageCompressor = false,
                                bool enableStudioCompressor = false,
                                bool enableVcaCompressor = false,
                                bool enableTubeCompressor = false,
                                bool enableDigitalCompressor = false,
                                bool enableUtilityGate = false,
                                bool enableAdaptiveGate = false,
                                bool enableSidechainGate = false,
                                bool bypassSimpleGate = false)
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        chain.setParameter (parameter, value);
        chain.setBypass (tc::ToneChain::Block::vintageCompressor, ! enableVintageCompressor);
        chain.setBypass (tc::ToneChain::Block::studioCompressor, ! enableStudioCompressor);
        chain.setBypass (tc::ToneChain::Block::vcaCompressor, ! enableVcaCompressor);
        chain.setBypass (tc::ToneChain::Block::tubeCompressor, ! enableTubeCompressor);
        chain.setBypass (tc::ToneChain::Block::digitalCompressor, ! enableDigitalCompressor);
        chain.setBypass (tc::ToneChain::Block::utilityGate, ! enableUtilityGate);
        chain.setBypass (tc::ToneChain::Block::adaptiveGate, ! enableAdaptiveGate);
        chain.setBypass (tc::ToneChain::Block::sidechainGate, ! enableSidechainGate);
        chain.setBypass (tc::ToneChain::Block::gate, bypassSimpleGate);

        Render out;
        out.left.assign ((size_t) sampleCount, 0.0f);
        out.right.assign ((size_t) sampleCount, 0.0f);

        for (int block = 0; block < blockCount; ++block)
        {
            const size_t offset = (size_t) block * (size_t) blockSize;
            chain.process (nullptr, out.left.data() + offset, out.right.data() + offset, blockSize);
            out.maxStudioGainReductionDb = std::max (out.maxStudioGainReductionDb,
                                                     chain.takeStudioGainReductionDb());
        }

        return out;
    }

    Render renderWithParameterSet (const std::vector<std::pair<int, float>>& parameters)
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        for (const auto& entry : parameters)
            chain.setParameter (entry.first, entry.second);

        Render out;
        out.left.assign ((size_t) sampleCount, 0.0f);
        out.right.assign ((size_t) sampleCount, 0.0f);
        for (int block = 0; block < blockCount; ++block)
        {
            const size_t offset = (size_t) block * (size_t) blockSize;
            chain.process (nullptr, out.left.data() + offset, out.right.data() + offset, blockSize);
        }
        return out;
    }

    Render renderWithNativeBlock (tc::ToneChain::Block block,
                                  const std::vector<std::pair<int, float>>& parameters)
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        for (const auto& entry : parameters)
            chain.setParameter (entry.first, entry.second);
        chain.setBypass (block, false);

        Render out;
        out.left.assign ((size_t) sampleCount, 0.0f);
        out.right.assign ((size_t) sampleCount, 0.0f);
        for (int offset = 0; offset < sampleCount; offset += blockSize)
            chain.process (nullptr, out.left.data() + offset, out.right.data() + offset, blockSize);
        return out;
    }

    Render renderWithGate (int parameter, float value, int gateVariant)
    {
        return renderWithParameter (
            parameter, value, false, false, false, false, false,
            gateVariant == 1, gateVariant == 2, gateVariant == 3, true);
    }

    Render renderGateScenario (int parameter, float value, int gateVariant,
                               float adaptiveBaseThreshold = 55.0f)
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        // Keep each variant at the same detector baseline for every comparison.
        // The target parameter below overrides its corresponding default only
        // for the one control being varied.
        chain.setParameter (66, 90.0f);
        chain.setParameter (72, adaptiveBaseThreshold);
        chain.setParameter (78, 60.0f);
        chain.setParameter (parameter, value);

        // Keep the legacy gate and every other optional processor out of this
        // render so the selected gate is the only dynamics stage being measured.
        chain.setBypass (tc::ToneChain::Block::gate, true);
        chain.setBypass (tc::ToneChain::Block::compressor, true);
        chain.setBypass (tc::ToneChain::Block::vintageCompressor, true);
        chain.setBypass (tc::ToneChain::Block::studioCompressor, true);
        chain.setBypass (tc::ToneChain::Block::vcaCompressor, true);
        chain.setBypass (tc::ToneChain::Block::tubeCompressor, true);
        chain.setBypass (tc::ToneChain::Block::digitalCompressor, true);
        chain.setBypass (tc::ToneChain::Block::utilityGate, gateVariant != 1);
        chain.setBypass (tc::ToneChain::Block::adaptiveGate, gateVariant != 2);
        chain.setBypass (tc::ToneChain::Block::sidechainGate, gateVariant != 3);
        chain.setBypass (tc::ToneChain::Block::drive, true);
        chain.setBypass (tc::ToneChain::Block::amp, true);
        chain.setBypass (tc::ToneChain::Block::cab, true);
        chain.setBypass (tc::ToneChain::Block::eq, true);
        chain.setBypass (tc::ToneChain::Block::delay, true);
        chain.setBypass (tc::ToneChain::Block::reverb, true);

        // Deterministic plucked-string bursts over a low-level noise floor.
        // The partials extend above 4 kHz so Sidechain HPF selection is audible.
        std::vector<float> source ((size_t) sampleCount, 0.0f);
        std::uint32_t noise = 0x51deca7u;
        const double burstStarts[] = { 0.25, 2.25, 4.25, 6.25 };
        constexpr double twoPi = 6.28318530717958647692;

        for (int i = 0; i < sampleCount; ++i)
        {
            const double time = (double) i / sampleRate;
            noise = noise * 1664525u + 1013904223u;
            const float noiseSample = ((float) ((noise >> 9) & 0x7ffffu)
                / (float) 0x400000u - 1.0f) * 0.0040f;
            float guitar = 0.0f;

            for (double burstStart : burstStarts)
            {
                const double localTime = time - burstStart;
                if (localTime >= 0.0 && localTime < 0.85)
                {
                    const float attackRamp = (float) std::min (1.0, localTime * 120.0);
                    const float envelope = 0.22f * attackRamp
                        * (float) std::exp (-2.0 * localTime);
                    const double phase = twoPi * localTime;
                    const float harmonics =
                        0.10f * std::sin ((float) (phase * 110.0))
                        + 0.08f * std::sin ((float) (phase * 220.0))
                        + 0.07f * std::sin ((float) (phase * 440.0))
                        + 0.06f * std::sin ((float) (phase * 880.0))
                        + 0.05f * std::sin ((float) (phase * 1760.0))
                        + 0.045f * std::sin ((float) (phase * 3520.0))
                        + 0.04f * std::sin ((float) (phase * 5280.0));
                    guitar = envelope * harmonics;
                    break;
                }
            }

            source[(size_t) i] = guitar + noiseSample;
        }

        Render out;
        out.left.assign ((size_t) sampleCount, 0.0f);
        out.right.assign ((size_t) sampleCount, 0.0f);

        for (int block = 0; block < blockCount; ++block)
        {
            const size_t offset = (size_t) block * (size_t) blockSize;
            chain.process (source.data() + offset, out.left.data() + offset,
                           out.right.data() + offset, blockSize);
        }
        return out;
    }


    Render renderGuitarGateSignal (const std::vector<float>& source, int gateVariant)
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);

        /* Isolate the selected gate. The rest of the processing chain is
         * bypassed so the measurement is about detector/gain-cell behavior. */
        chain.setBypass (tc::ToneChain::Block::inputGain, true);
        chain.setBypass (tc::ToneChain::Block::gate, true);
        chain.setBypass (tc::ToneChain::Block::compressor, true);
        chain.setBypass (tc::ToneChain::Block::vintageCompressor, true);
        chain.setBypass (tc::ToneChain::Block::studioCompressor, true);
        chain.setBypass (tc::ToneChain::Block::vcaCompressor, true);
        chain.setBypass (tc::ToneChain::Block::tubeCompressor, true);
        chain.setBypass (tc::ToneChain::Block::digitalCompressor, true);
        chain.setBypass (tc::ToneChain::Block::utilityGate, true);
        chain.setBypass (tc::ToneChain::Block::adaptiveGate, gateVariant != 2);
        chain.setBypass (tc::ToneChain::Block::sidechainGate, gateVariant != 3);
        chain.setBypass (tc::ToneChain::Block::drive, true);
        chain.setBypass (tc::ToneChain::Block::amp, true);
        chain.setBypass (tc::ToneChain::Block::cab, true);
        chain.setBypass (tc::ToneChain::Block::eq, true);
        chain.setBypass (tc::ToneChain::Block::delay, true);
        chain.setBypass (tc::ToneChain::Block::reverb, true);

        if (gateVariant == 2)
        {
            /* A low static threshold lets the tracked room/pickup floor set
             * the working point. The gate still has a 3 dB minimum margin. */
            chain.setParameter (72, 60.0f); // -42 dB warm-up threshold
            chain.setParameter (73, 100.0f); // 3 dB noise margin
            chain.setParameter (74, 20.0f); // 4.16 ms gain attack
            chain.setParameter (75, 20.0f); // 64 ms hold
            chain.setParameter (76, 45.0f); // 230 ms release
            chain.setParameter (77, 0.0f); // -80 dB closed range
        }
        else if (gateVariant == 3)
        {
            chain.setParameter (78, 60.0f); // -42 dB threshold
            chain.setParameter (79, 35.0f); // default 220 Hz sidechain HPF
            chain.setParameter (80, 20.0f);
            chain.setParameter (81, 20.0f);
            chain.setParameter (82, 45.0f);
            chain.setParameter (83, 0.0f);
        }

        Render out;
        out.left.assign (source.size(), 0.0f);
        out.right.assign (source.size(), 0.0f);
        bool adaptiveFloorCalibrated = false;
        for (size_t offset = 0; offset < source.size(); offset += (size_t) blockSize)
        {
            /* Let the background-only signal train the floor, then lower the
             * base threshold below that noise level to exercise adaptation. */
            if (gateVariant == 2 && ! adaptiveFloorCalibrated
                && offset >= (size_t) sampleRate)
            {
                chain.setParameter (72, 42.0f); // -51 dB, below ambient noise
                adaptiveFloorCalibrated = true;
            }

            const int count = (int) std::min ((size_t) blockSize, source.size() - offset);
            chain.process (source.data() + offset, out.left.data() + offset,
                           out.right.data() + offset, count);
        }
        return out;
    }

    std::vector<float> makeLowESignal()
    {
        constexpr double durationSeconds = 4.2;
        constexpr double noteStart = 1.2;
        constexpr double noteEnd = 2.8;
        constexpr double lowEHertz = 82.41; // Standard-tuning low E
        constexpr double twoPi = 6.28318530717958647692;
        std::vector<float> source ((size_t) (durationSeconds * sampleRate), 0.0f);
        std::uint32_t noise = 0x1eaf82u;

        for (size_t i = 0; i < source.size(); ++i)
        {
            const double time = (double) i / sampleRate;
            noise = noise * 1664525u + 1013904223u;
            const float noiseSample = ((float) ((noise >> 9) & 0x7ffffu)
                / (float) 0x400000u - 1.0f) * 0.0030f;
            const float hum = 0.0015f
                * std::sin ((float) (twoPi * 60.0 * time));
            float guitar = 0.0f;

            const double localTime = time - noteStart;
            if (time >= noteStart && time < noteEnd)
            {
                const float attack = (float) std::min (1.0, localTime / 0.025);
                const float decay = (float) std::exp (-0.8 * localTime);
                const float amplitude = 0.075f * attack * decay;
                guitar = amplitude
                    * std::sin ((float) (twoPi * lowEHertz * localTime));
            }

            source[i] = noiseSample + hum + guitar;
        }
        return source;
    }

    /* Root mean square of both channels between two times, in seconds. */
    double windowRms (const Render& render, double fromSeconds, double toSeconds)
    {
        const int from = std::clamp ((int) (fromSeconds * sampleRate), 0, sampleCount);
        const int availableSamples = (int) std::min (render.left.size(), render.right.size());
        const int to = std::clamp ((int) (toSeconds * sampleRate), from, availableSamples);

        double sum = 0.0;

        for (int i = from; i < to; ++i)
            sum += (double) render.left[(size_t) i] * render.left[(size_t) i]
                 + (double) render.right[(size_t) i] * render.right[(size_t) i];

        const int values = (to - from) * 2;
        return values > 0 ? std::sqrt (sum / (double) values) : 0.0;
    }

    double wholeRms (const Render& render)
    {
        return windowRms (render, 0.0, (double) sampleCount / sampleRate);
    }

    double peakLevel (const Render& render)
    {
        double peak = 0.0;
        for (float sample : render.left)
            peak = std::max (peak, (double) std::abs (sample));
        for (float sample : render.right)
            peak = std::max (peak, (double) std::abs (sample));
        return peak;
    }

    /* Root mean square of the difference between two renders. Zero means the
     * block left the sound exactly as it was. */
    double differenceRms (const Render& a, const Render& b)
    {
        double sum = 0.0;

        for (size_t i = 0; i < a.left.size(); ++i)
        {
            const double left = (double) a.left[i] - b.left[i];
            const double right = (double) a.right[i] - b.right[i];
            sum += left * left + right * right;
        }

        return std::sqrt (sum / (double) (a.left.size() * 2));
    }
}

int main()
{
    int failures = 0;

    /* The note starts at 0 s and is plucked for 1 s; the gap runs from 1 s to
     * 2.2 s. The string is still ringing in the gap, above the gate's closing
     * point, so the gate shuts it down. With 120 ms of release it is fully
     * closed by 1.5 s. */
    constexpr double noteFrom = 0.10, noteTo = 0.45;
    constexpr double gapFrom = 1.75, gapTo = 2.10;

    const Render full = render ({});
    const double fullRms = wholeRms (full);
    const double smallestChange = fullRms * 0.01;

    float peak = 0.0f;
    int badSamples = 0;

    for (int channel = 0; channel < 2; ++channel)
    {
        const auto& data = channel == 0 ? full.left : full.right;

        for (float sample : data)
        {
            if (! std::isfinite (sample))
                ++badSamples;

            peak = std::max (peak, std::abs (sample));
        }
    }

    if (badSamples != 0)
    {
        std::printf ("FAIL: %d samples are not real numbers\n", badSamples);
        ++failures;
    }

    if (peak < 0.02f)
    {
        std::printf ("FAIL: the chain is silent or too quiet, peak %f\n", (double) peak);
        ++failures;
    }

    if (peak > 1.0f)
    {
        std::printf ("FAIL: the chain clips the output, peak %f\n", (double) peak);
        ++failures;
    }

    if (fullRms < 0.005)
    {
        std::printf ("FAIL: the chain has almost no level, rms %f\n", fullRms);
        ++failures;
    }

    std::printf ("chain: peak %.3f, rms %.4f over 8 s\n", (double) peak, fullRms);

    //==========================================================================
    /* Gate: compare the level between notes with the gate on and off. The delay
     * and the reverb are out, so the only sound in the gap is what the gate lets
     * through. */
    const Render gateOff = render ({ true, true, true });
    const Render gateOn = render ({ false, true, true });

    const double noteLevel = windowRms (gateOn, noteFrom, noteTo);
    const double gapOpen = windowRms (gateOff, gapFrom, gapTo);
    const double gapClosed = windowRms (gateOn, gapFrom, gapTo);

    std::printf ("gate: note %.4f, gap with gate %.4f, gap without gate %.4f\n",
                 noteLevel, gapClosed, gapOpen);

    if (noteLevel < 0.01)
    {
        std::printf ("FAIL: no signal during the note, so the gate cannot be checked\n");
        ++failures;
    }

    if (gapOpen < 0.003)
    {
        std::printf ("FAIL: the tone does not ring between notes, so the gate cannot be checked\n");
        ++failures;
    }

    if (gapClosed > gapOpen * 0.1)
    {
        std::printf ("FAIL: the gate does not close between notes, %.4f against %.4f\n",
                     gapClosed, gapOpen);
        ++failures;
    }

    //==========================================================================
    /* Compressor: bypassing the block must restore the uncompressed signal,
     * and the ratio / threshold controls must produce measurable changes. */
    const Render noCompressor = render ({ false, false, false, true });
    const Render highRatio = renderWithParameter (3, 100.0f);
    const Render lowThreshold = renderWithParameter (2, 15.0f);

    const double compressorDifference = differenceRms (full, noCompressor);
    const double ratioDifference = differenceRms (full, highRatio);
    const double thresholdDifference = differenceRms (full, lowThreshold);
    const double compressedPeak = peakLevel (full);
    const double uncompressedPeak = peakLevel (noCompressor);
    const double compressedNoteLevel = windowRms (full, noteFrom, noteTo);
    const double uncompressedNoteLevel = windowRms (noCompressor, noteFrom, noteTo);

    std::printf ("compressor: change %.4f, peak %.3f vs bypass %.3f; note RMS %.4f vs %.4f; ratio %.4f, threshold %.4f\n",
                 compressorDifference, compressedPeak, uncompressedPeak,
                 compressedNoteLevel, uncompressedNoteLevel, ratioDifference, thresholdDifference);

    if (compressorDifference < smallestChange)
    {
        std::printf ("FAIL: the optical compressor does not change the sound\n");
        ++failures;
    }

    if (compressedNoteLevel >= uncompressedNoteLevel * 0.98)
    {
        std::printf ("FAIL: the compressor does not reduce sustained note level\n");
        ++failures;
    }

    if (ratioDifference < smallestChange)
    {
        std::printf ("FAIL: compressor ratio parameter does not change the sound\n");
        ++failures;
    }

    if (thresholdDifference < smallestChange)
    {
        std::printf ("FAIL: compressor threshold parameter does not change the sound\n");
        ++failures;
    }

    //==========================================================================
    /* Vintage Compressor: exercise it independently of the optical model.
     * Its RMS detector, program-dependent release and saturating gain cell
     * must change the render, reduce sustained note level, and respond to
     * threshold and ratio controls. */
    const Render vintageOnly = render ({ false, true, true, true, false });
    const Render vintageBypassed = render ({ false, true, true, true, true });
    const Render vintageHighRatio = renderWithParameter (35, 100.0f, true);
    const Render vintageLowThreshold = renderWithParameter (34, 15.0f, true);

    const double vintageDifference = differenceRms (vintageOnly, vintageBypassed);
    const double vintageNoteLevel = windowRms (vintageOnly, noteFrom, noteTo);
    const double vintageDryNoteLevel = windowRms (vintageBypassed, noteFrom, noteTo);
    const double vintageRatioDifference = differenceRms (vintageOnly, vintageHighRatio);
    const double vintageThresholdDifference = differenceRms (vintageOnly, vintageLowThreshold);

    std::printf ("vintage compressor: change %.4f, note RMS %.4f vs %.4f; ratio %.4f, threshold %.4f\n",
                 vintageDifference, vintageNoteLevel, vintageDryNoteLevel,
                 vintageRatioDifference, vintageThresholdDifference);

    if (vintageDifference < smallestChange)
    {
        std::printf ("FAIL: the vintage compressor does not change the sound\n");
        ++failures;
    }

    if (vintageNoteLevel >= vintageDryNoteLevel * 0.98)
    {
        std::printf ("FAIL: the vintage compressor does not reduce sustained note level\n");
        ++failures;
    }

    if (vintageRatioDifference < smallestChange)
    {
        std::printf ("FAIL: vintage compressor ratio does not change the sound\n");
        ++failures;
    }

    if (vintageThresholdDifference < smallestChange)
    {
        std::printf ("FAIL: vintage compressor threshold does not change the sound\n");
        ++failures;
    }

    //==========================================================================
    /* Studio VCA compressor: it is tested on the post-cab stereo bus, with a
     * shared detector and a common gain cell for both output channels. */
    Bypass studioEnabled;
    studioEnabled.gate = true;
    studioEnabled.compressor = true;
    studioEnabled.vintageCompressor = true;
    studioEnabled.studioCompressor = false;
    studioEnabled.delay = true;
    studioEnabled.reverb = true;

    Bypass studioBypassed = studioEnabled;
    studioBypassed.studioCompressor = true;

    const Render studioOnly = render (studioEnabled);
    const Render studioDry = render (studioBypassed);
    const Render studioHighRatio = renderWithParameter (41, 100.0f, false, true);
    const Render studioLowThreshold = renderWithParameter (40, 15.0f, false, true);

    const double studioDifference = differenceRms (studioOnly, studioDry);
    const double studioNoteLevel = windowRms (studioOnly, noteFrom, noteTo);
    const double studioDryNoteLevel = windowRms (studioDry, noteFrom, noteTo);
    const double studioRatioDifference = differenceRms (studioOnly, studioHighRatio);
    const double studioThresholdDifference = differenceRms (studioOnly, studioLowThreshold);

    std::printf ("studio compressor: change %.4f, GR %.2f dB, note RMS %.4f vs %.4f; ratio %.4f, threshold %.4f\n",
                 studioDifference, studioOnly.maxStudioGainReductionDb,
                 studioNoteLevel, studioDryNoteLevel,
                 studioRatioDifference, studioThresholdDifference);

    if (studioDifference < smallestChange)
    {
        std::printf ("FAIL: the Studio Compressor does not change the sound\n");
        ++failures;
    }

    if (studioNoteLevel >= studioDryNoteLevel * 0.98)
    {
        std::printf ("FAIL: the Studio Compressor does not reduce sustained note level\n");
        ++failures;
    }

    if (studioOnly.maxStudioGainReductionDb < 0.1f)
    {
        std::printf ("FAIL: the Studio Compressor gain-reduction meter remains at zero\n");
        ++failures;
    }

    if (studioRatioDifference < smallestChange)
    {
        std::printf ("FAIL: Studio Compressor ratio does not change the sound\n");
        ++failures;
    }

    if (studioThresholdDifference < smallestChange)
    {
        std::printf ("FAIL: Studio Compressor threshold does not change the sound\n");
        ++failures;
    }

    //==========================================================================
    /* VCA compressor: a fast peak-controlled gain cell ahead of Drive. Run it
     * independently of the other compressor models and verify transient
     * control, threshold/ratio response, and attack-time behavior. */
    Bypass vcaEnabled;
    vcaEnabled.gate = true;
    vcaEnabled.compressor = true;
    vcaEnabled.vintageCompressor = true;
    vcaEnabled.studioCompressor = true;
    vcaEnabled.vcaCompressor = false;
    vcaEnabled.delay = true;
    vcaEnabled.reverb = true;

    Bypass vcaBypassed = vcaEnabled;
    vcaBypassed.vcaCompressor = true;

    const Render vcaOnly = render (vcaEnabled);
    const Render vcaDry = render (vcaBypassed);
    const Render vcaHighRatio = renderWithParameter (47, 100.0f, false, false, true);
    const Render vcaLowThreshold = renderWithParameter (46, 15.0f, false, false, true);
    const Render vcaSlowAttack = renderWithParameter (48, 100.0f, false, false, true);

    const double vcaDifference = differenceRms (vcaOnly, vcaDry);
    const double vcaNoteLevel = windowRms (vcaOnly, noteFrom, noteTo);
    const double vcaDryNoteLevel = windowRms (vcaDry, noteFrom, noteTo);
    const double vcaRatioDifference = differenceRms (vcaOnly, vcaHighRatio);
    const double vcaThresholdDifference = differenceRms (vcaOnly, vcaLowThreshold);
    const double vcaAttackDifference = differenceRms (vcaOnly, vcaSlowAttack);

    std::printf ("VCA compressor: change %.4f, note RMS %.4f vs %.4f; ratio %.4f, threshold %.4f, attack %.4f\n",
                 vcaDifference, vcaNoteLevel, vcaDryNoteLevel,
                 vcaRatioDifference, vcaThresholdDifference, vcaAttackDifference);

    if (vcaDifference < smallestChange)
    {
        std::printf ("FAIL: the VCA Compressor does not change the sound\n");
        ++failures;
    }

    if (vcaNoteLevel >= vcaDryNoteLevel * 0.98)
    {
        std::printf ("FAIL: the VCA Compressor does not control the sustained signal\n");
        ++failures;
    }

    if (vcaRatioDifference < smallestChange)
    {
        std::printf ("FAIL: VCA ratio does not change the sound\n");
        ++failures;
    }

    if (vcaThresholdDifference < smallestChange)
    {
        std::printf ("FAIL: VCA threshold does not change the sound\n");
        ++failures;
    }

    if (vcaAttackDifference < smallestChange)
    {
        std::printf ("FAIL: VCA attack control does not change the transient response\n");
        ++failures;
    }

    //==========================================================================
    /* Tube Compressor: the variable-ratio curve, programme-dependent recovery
     * and asymmetric tube-style saturation are exercised independently of the
     * Optical, Vintage, Studio and VCA compressor stages. */
    Bypass tubeEnabled;
    tubeEnabled.gate = true;
    tubeEnabled.compressor = true;
    tubeEnabled.vintageCompressor = true;
    tubeEnabled.studioCompressor = true;
    tubeEnabled.vcaCompressor = true;
    tubeEnabled.tubeCompressor = false;
    tubeEnabled.delay = true;
    tubeEnabled.reverb = true;

    Bypass tubeBypassed = tubeEnabled;
    tubeBypassed.tubeCompressor = true;

    const Render tubeOnly = render (tubeEnabled);
    const Render tubeDry = render (tubeBypassed);
    const Render tubeReference = renderWithParameter (53, 30.0f, false, false, false, true);
    const Render tubeHighRatio = renderWithParameter (53, 95.0f, false, false, false, true);
    const Render tubeLowThreshold = renderWithParameter (52, 15.0f, false, false, false, true);
    const Render tubeSlowAttack = renderWithParameter (54, 95.0f, false, false, false, true);
    const Render tubeHighMakeup = renderWithParameter (56, 85.0f, false, false, false, true);
    const Render tubeParallel = renderWithParameter (57, 45.0f, false, false, false, true);

    const double tubeDifference = differenceRms (tubeOnly, tubeDry);
    const double tubeNoteLevel = windowRms (tubeOnly, noteFrom, noteTo);
    const double tubeDryNoteLevel = windowRms (tubeDry, noteFrom, noteTo);
    const double tubeRatioDifference = differenceRms (tubeReference, tubeHighRatio);
    const double tubeThresholdDifference = differenceRms (tubeReference, tubeLowThreshold);
    const double tubeAttackDifference = differenceRms (tubeReference, tubeSlowAttack);
    const double tubeMakeupDifference = differenceRms (tubeReference, tubeHighMakeup);
    const double tubeMixDifference = differenceRms (tubeReference, tubeParallel);

    std::printf ("Tube compressor: change %.4f, note RMS %.4f vs %.4f; ratio %.4f, threshold %.4f, attack %.4f, makeup %.4f, mix %.4f\n",
                 tubeDifference, tubeNoteLevel, tubeDryNoteLevel,
                 tubeRatioDifference, tubeThresholdDifference, tubeAttackDifference,
                 tubeMakeupDifference, tubeMixDifference);

    if (tubeDifference < smallestChange)
    {
        std::printf ("FAIL: the Tube Compressor does not change the sound\n");
        ++failures;
    }

    if (tubeNoteLevel >= tubeDryNoteLevel * 0.99)
    {
        std::printf ("FAIL: the Tube Compressor does not reduce sustained note level\n");
        ++failures;
    }

    if (tubeRatioDifference < smallestChange)
    {
        std::printf ("FAIL: Tube ratio does not change the sound\n");
        ++failures;
    }

    if (tubeThresholdDifference < smallestChange)
    {
        std::printf ("FAIL: Tube threshold does not change the sound\n");
        ++failures;
    }

    if (tubeAttackDifference < smallestChange)
    {
        std::printf ("FAIL: Tube attack does not change the sound\n");
        ++failures;
    }

    if (tubeMakeupDifference < smallestChange)
    {
        std::printf ("FAIL: Tube makeup does not change the sound\n");
        ++failures;
    }

    if (tubeMixDifference < smallestChange)
    {
        std::printf ("FAIL: Tube parallel mix does not change the sound\n");
        ++failures;
    }

    //==========================================================================
    /* Digital Compressor: both detector modes and both knee curves are tested
     * independently, along with its six continuous controls and bypass path. */
    Bypass digitalEnabled;
    digitalEnabled.gate = true;
    digitalEnabled.compressor = true;
    digitalEnabled.vintageCompressor = true;
    digitalEnabled.studioCompressor = true;
    digitalEnabled.vcaCompressor = true;
    digitalEnabled.tubeCompressor = true;
    digitalEnabled.digitalCompressor = false;
    digitalEnabled.delay = true;
    digitalEnabled.reverb = true;

    Bypass digitalBypassed = digitalEnabled;
    digitalBypassed.digitalCompressor = true;

    const Render digitalOnly = render (digitalEnabled);
    const Render digitalDry = render (digitalBypassed);
    const Render digitalReference = renderWithParameter (59, 42.0f, false, false, false, false, true);
    const Render digitalHighRatio = renderWithParameter (59, 95.0f, false, false, false, false, true);
    const Render digitalLowThreshold = renderWithParameter (58, 18.0f, false, false, false, false, true);
    const Render digitalSlowAttack = renderWithParameter (60, 95.0f, false, false, false, false, true);
    const Render digitalLongRelease = renderWithParameter (61, 95.0f, false, false, false, false, true);
    const Render digitalHighMakeup = renderWithParameter (62, 85.0f, false, false, false, false, true);
    const Render digitalParallel = renderWithParameter (63, 45.0f, false, false, false, false, true);
    const Render digitalRms = renderWithParameter (64, 100.0f, false, false, false, false, true);
    const Render digitalHardKnee = renderWithParameter (65, 0.0f, false, false, false, false, true);

    const double digitalDifference = differenceRms (digitalOnly, digitalDry);
    const double digitalNoteLevel = windowRms (digitalOnly, noteFrom, noteTo);
    const double digitalDryNoteLevel = windowRms (digitalDry, noteFrom, noteTo);
    const double digitalRatioDifference = differenceRms (digitalReference, digitalHighRatio);
    const double digitalThresholdDifference = differenceRms (digitalReference, digitalLowThreshold);
    const double digitalAttackDifference = differenceRms (digitalReference, digitalSlowAttack);
    const double digitalReleaseDifference = differenceRms (digitalReference, digitalLongRelease);
    const double digitalMakeupDifference = differenceRms (digitalReference, digitalHighMakeup);
    const double digitalMixDifference = differenceRms (digitalReference, digitalParallel);
    const double digitalDetectorDifference = differenceRms (digitalReference, digitalRms);
    const double digitalKneeDifference = differenceRms (digitalReference, digitalHardKnee);

    std::printf ("Digital compressor: change %.4f, note RMS %.4f vs %.4f; ratio %.4f, threshold %.4f, attack %.4f, release %.4f, makeup %.4f, mix %.4f, detector %.4f, knee %.4f\n",
                 digitalDifference, digitalNoteLevel, digitalDryNoteLevel,
                 digitalRatioDifference, digitalThresholdDifference, digitalAttackDifference,
                 digitalReleaseDifference, digitalMakeupDifference, digitalMixDifference,
                 digitalDetectorDifference, digitalKneeDifference);

    if (digitalDifference < smallestChange)
    {
        std::printf ("FAIL: the Digital Compressor does not change the sound\n");
        ++failures;
    }
    if (digitalNoteLevel >= digitalDryNoteLevel * 0.99)
    {
        std::printf ("FAIL: the Digital Compressor does not reduce sustained note level\n");
        ++failures;
    }
    if (digitalRatioDifference < smallestChange || digitalThresholdDifference < smallestChange
        || digitalAttackDifference < smallestChange || digitalReleaseDifference < smallestChange
        || digitalMakeupDifference < smallestChange || digitalMixDifference < smallestChange
        || digitalDetectorDifference < smallestChange || digitalKneeDifference < smallestChange)
    {
        std::printf ("FAIL: one or more Digital Compressor controls do not change the render\n");
        ++failures;
    }

    //==========================================================================
    /* Utility Gate: threshold crossing, attack, hold, release, attenuation and hysteresis. */
    const Render utilityGateOnly = renderGateScenario (66, 90.0f, 1);
    const Render utilityGateDry = renderGateScenario (66, 90.0f, 0);
    const Render utilityThreshold = renderGateScenario (66, 100.0f, 1);
    const Render utilityAttack = renderGateScenario (67, 95.0f, 1);
    const Render utilityHold = renderGateScenario (68, 95.0f, 1);
    const Render utilityRelease = renderGateScenario (69, 95.0f, 1);
    const Render utilityRange = renderGateScenario (70, 100.0f, 1);
    const Render utilityHysteresis = renderGateScenario (71, 0.0f, 1);
    const double utilityDifference = differenceRms (utilityGateOnly, utilityGateDry);
    const double utilityThresholdChange = differenceRms (utilityGateOnly, utilityThreshold);
    const double utilityAttackChange = differenceRms (utilityGateOnly, utilityAttack);
    const double utilityHoldChange = differenceRms (utilityGateOnly, utilityHold);
    const double utilityReleaseChange = differenceRms (utilityGateOnly, utilityRelease);
    const double utilityRangeChange = differenceRms (utilityGateOnly, utilityRange);
    const double utilityHysteresisChange = differenceRms (utilityGateOnly, utilityHysteresis);
    std::printf ("Utility Gate: change %.4f; threshold %.4f, attack %.4f, hold %.4f, release %.4f, range %.4f, hysteresis %.4f\n",
                 utilityDifference, utilityThresholdChange, utilityAttackChange,
                 utilityHoldChange, utilityReleaseChange, utilityRangeChange,
                 utilityHysteresisChange);
    if (utilityDifference < smallestChange || utilityThresholdChange < smallestChange
        || utilityAttackChange < smallestChange || utilityHoldChange < smallestChange
        || utilityReleaseChange < smallestChange || utilityRangeChange < smallestChange
        || utilityHysteresisChange < smallestChange)
    {
        std::printf ("FAIL: Utility Gate or one of its controls is not affecting the render\n");
        ++failures;
    }

    //==========================================================================
    /* Adaptive Gate: a noise-floor margin and its six exposed controls. */
    const Render adaptiveGateOnly = renderGateScenario (72, 55.0f, 2, 55.0f);
    const Render adaptiveGateDry = renderGateScenario (72, 55.0f, 0, 55.0f);
    const Render adaptiveThreshold = renderGateScenario (72, 90.0f, 2, 55.0f);
    const Render adaptiveSensitivity = renderGateScenario (73, 5.0f, 2, 55.0f);
    const Render adaptiveAttack = renderGateScenario (74, 95.0f, 2, 55.0f);
    const Render adaptiveHold = renderGateScenario (75, 95.0f, 2, 55.0f);
    const Render adaptiveRelease = renderGateScenario (76, 95.0f, 2, 55.0f);
    const Render adaptiveRange = renderGateScenario (77, 100.0f, 2, 55.0f);
    const double adaptiveDifference = differenceRms (adaptiveGateOnly, adaptiveGateDry);
    const double adaptiveThresholdChange = differenceRms (adaptiveGateOnly, adaptiveThreshold);
    const double adaptiveSensitivityChange = differenceRms (adaptiveGateOnly, adaptiveSensitivity);
    const double adaptiveAttackChange = differenceRms (adaptiveGateOnly, adaptiveAttack);
    const double adaptiveHoldChange = differenceRms (adaptiveGateOnly, adaptiveHold);
    const double adaptiveReleaseChange = differenceRms (adaptiveGateOnly, adaptiveRelease);
    const double adaptiveRangeChange = differenceRms (adaptiveGateOnly, adaptiveRange);
    std::printf ("Adaptive Gate: change %.4f; threshold %.4f, sensitivity %.4f, attack %.4f, hold %.4f, release %.4f, range %.4f\n",
                 adaptiveDifference, adaptiveThresholdChange, adaptiveSensitivityChange,
                 adaptiveAttackChange, adaptiveHoldChange, adaptiveReleaseChange,
                 adaptiveRangeChange);
    if (adaptiveDifference < smallestChange || adaptiveThresholdChange < smallestChange
        || adaptiveSensitivityChange < smallestChange || adaptiveAttackChange < smallestChange
        || adaptiveHoldChange < smallestChange || adaptiveReleaseChange < smallestChange
        || adaptiveRangeChange < smallestChange)
    {
        std::printf ("FAIL: Adaptive Gate or one of its controls is not affecting the render\n");
        ++failures;
    }

    //==========================================================================
    /* Sidechain Gate: an internal HPF detector tap while the audio stays full-band. */
    const Render sidechainGateOnly = renderGateScenario (78, 60.0f, 3);
    const Render sidechainGateDry = renderGateScenario (78, 60.0f, 0);
    const Render sidechainThreshold = renderGateScenario (78, 88.0f, 3);
    const Render sidechainHpf = renderGateScenario (79, 95.0f, 3);
    const Render sidechainAttack = renderGateScenario (80, 95.0f, 3);
    const Render sidechainHold = renderGateScenario (81, 95.0f, 3);
    const Render sidechainRelease = renderGateScenario (82, 0.0f, 3);
    const Render sidechainRange = renderGateScenario (83, 100.0f, 3);
    const double sidechainDifference = differenceRms (sidechainGateOnly, sidechainGateDry);
    const double sidechainThresholdChange = differenceRms (sidechainGateOnly, sidechainThreshold);
    const double sidechainHpfChange = differenceRms (sidechainGateOnly, sidechainHpf);
    const double sidechainAttackChange = differenceRms (sidechainGateOnly, sidechainAttack);
    const double sidechainHoldChange = differenceRms (sidechainGateOnly, sidechainHold);
    const double sidechainReleaseChange = differenceRms (sidechainGateOnly, sidechainRelease);
    const double sidechainRangeChange = differenceRms (sidechainGateOnly, sidechainRange);
    std::printf ("Sidechain Gate: change %.4f; threshold %.4f, HPF %.4f, attack %.4f, hold %.4f, release %.4f, range %.4f\n",
                 sidechainDifference, sidechainThresholdChange, sidechainHpfChange,
                 sidechainAttackChange, sidechainHoldChange, sidechainReleaseChange,
                 sidechainRangeChange);
    if (sidechainDifference < smallestChange || sidechainThresholdChange < smallestChange
        || sidechainHpfChange < smallestChange || sidechainAttackChange < smallestChange
        || sidechainHoldChange < smallestChange || sidechainReleaseChange < smallestChange
        || sidechainRangeChange < smallestChange)
    {
        std::printf ("FAIL: Sidechain Gate or one of its controls is not affecting the render\n");
        ++failures;
    }

    /* Delay and reverb: each must change the sound. A bypassed block that gives
     * the same samples as the full chain is a block that does nothing. */
    const Render noDelay = render ({ false, true, false });
    const Render noReverb = render ({ false, false, true });

    const double delayDifference = differenceRms (full, noDelay);
    const double reverbDifference = differenceRms (full, noReverb);

    std::printf ("delay: change %.4f, reverb: change %.4f, smallest allowed %.4f\n",
                 delayDifference, reverbDifference, smallestChange);

    if (delayDifference < smallestChange)
    {
        std::printf ("FAIL: the delay block does not change the sound\n");
        ++failures;
    }

    if (reverbDifference < smallestChange)
    {
        std::printf ("FAIL: the reverb block does not change the sound\n");
        ++failures;
    }

    //==========================================================================
    /* The three Drive controls and bypass must all reach the native overdrive. */
    const Render moreDrive = renderWithParameter (8, 85.0f);
    const Render darkDrive = renderWithParameter (9, 0.0f);
    const Render brightDrive = renderWithParameter (9, 100.0f);
    const Render quietDrive = renderWithParameter (10, 0.0f);
    const Render louderDrive = renderWithParameter (10, 85.0f);
    const Render bassBoost = renderWithParameter (12, 85.0f);
    Bypass driveBypass;
    driveBypass.drive = true;
    const Render noDrive = render (driveBypass);

    const double driveGainChange = differenceRms (full, moreDrive);
    const double driveToneChange = differenceRms (darkDrive, brightDrive);
    const double driveLevelChange = differenceRms (full, louderDrive);
    const double driveMuteChange = differenceRms (full, quietDrive);
    const double driveBypassChange = differenceRms (full, noDrive);
    const double ampParameterChange = differenceRms (full, bassBoost);

    std::printf ("DSP controls: Drive gain %.4f, tone %.4f, level %.4f, "
                 "zero-level %.4f, bypass %.4f, amp tone %.4f; minimum %.4f\n",
                 driveGainChange, driveToneChange, driveLevelChange,
                 driveMuteChange, driveBypassChange, ampParameterChange,
                 smallestChange);

    if (driveGainChange < smallestChange)
    {
        std::printf ("FAIL: drive gain parameter does not change the sound\n");
        ++failures;
    }

    if (driveToneChange < smallestChange)
    {
        std::printf ("FAIL: drive tone parameter does not change the sound\n");
        ++failures;
    }

    if (driveLevelChange < smallestChange || driveMuteChange < smallestChange)
    {
        std::printf ("FAIL: drive level parameter does not change the sound\n");
        ++failures;
    }

    if (driveBypassChange < smallestChange)
    {
        std::printf ("FAIL: drive bypass does not remove the overdrive stage\n");
        ++failures;
    }

    if (ampParameterChange < smallestChange)
    {
        std::printf ("FAIL: amp tone parameter does not change the sound\n");
        ++failures;
    }

    //==========================================================================

    /* Input capture: with a device input the chain must use the guitar and not
     * the test tone. A silent input therefore has to give a silent output. */
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        chain.reset();

        std::vector<float> silence;
        std::vector<float> left;
        std::vector<float> right;
        silence.assign ((size_t) blockSize, 0.0f);
        left.assign ((size_t) blockSize, 0.0f);
        right.assign ((size_t) blockSize, 0.0f);

        float inputPathPeak = 0.0f;

        for (int block = 0; block < 400; ++block) // about two seconds
        {
            chain.process (silence.data(), left.data(), right.data(), blockSize);

            for (float sample : left)
                inputPathPeak = std::max (inputPathPeak, std::abs (sample));

            for (float sample : right)
                inputPathPeak = std::max (inputPathPeak, std::abs (sample));
        }

        std::printf ("input path: peak from a silent input %.5f\n", (double) inputPathPeak);

        if (inputPathPeak > 0.001f)
        {
            std::printf ("FAIL: the chain makes sound from a silent input, so it ignores the input\n");
            ++failures;
        }
    }

    //==========================================================================
    /* Guitar level. A pickup into a USB interface gives a signal of a few
     * hundred millivolts, which the converter turns into a peak near -16 dBFS.
     * The test feeds a 220 Hz sine at that level into the input and checks that
     * the chain passes it at a level you can play through. If the gate had shut
     * or a block had killed the level, the output would be near zero. */
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        chain.reset();

        constexpr double sineHertz = 220.0;
        constexpr float guitarPeak = 0.15f; // about -16 dBFS

        std::vector<float> input, left, right;
        input.assign ((size_t) blockSize, 0.0f);
        left.assign ((size_t) blockSize, 0.0f);
        right.assign ((size_t) blockSize, 0.0f);

        const double step = 2.0 * 3.14159265358979323846 * sineHertz / sampleRate;
        double phase = 0.0;

        double sumOfSquares = 0.0;
        long long values = 0;
        float outputPeak = 0.0f;
        int bad = 0;

        /* 500 blocks is about 2.7 s. The first 100 blocks are skipped, so the
         * gate has opened and the cab has settled before the measuring starts. */
        for (int block = 0; block < 500; ++block)
        {
            for (int i = 0; i < blockSize; ++i)
            {
                input[(size_t) i] = guitarPeak * (float) std::sin (phase);
                phase += step;
            }

            chain.process (input.data(), left.data(), right.data(), blockSize);

            if (block < 100)
                continue;

            for (int channel = 0; channel < 2; ++channel)
            {
                const auto& data = channel == 0 ? left : right;

                for (float sample : data)
                {
                    if (! std::isfinite (sample))
                        ++bad;

                    outputPeak = std::max (outputPeak, std::abs (sample));
                    sumOfSquares += (double) sample * (double) sample;
                    ++values;
                }
            }
        }

        const double outputRms = values > 0 ? std::sqrt (sumOfSquares / (double) values) : 0.0;
        const double outputDb = outputRms > 0.0 ? 20.0 * std::log10 (outputRms) : -200.0;

        std::printf ("guitar level: input peak %.2f (%.0f dBFS), output rms %.3f (%.1f dBFS), "
                     "output peak %.2f\n",
                     (double) guitarPeak, 20.0 * std::log10 ((double) guitarPeak),
                     outputRms, outputDb, (double) outputPeak);

        if (bad != 0)
        {
            std::printf ("FAIL: %d guitar-level samples are not real numbers\n", bad);
            ++failures;
        }

        /* Between -30 dBFS and -6 dBFS: above the level where the gate would
         * have shut it down, and below the point where the device output clips. */
        if (outputDb < -30.0)
        {
            std::printf ("FAIL: the guitar comes out too quiet, %.1f dBFS\n", outputDb);
            ++failures;
        }

        if (outputDb > -6.0)
        {
            std::printf ("FAIL: the guitar comes out too hot, %.1f dBFS\n", outputDb);
            ++failures;
        }

        if (outputPeak > 1.0f)
        {
            std::printf ("FAIL: the guitar output clips, peak %.2f\n", (double) outputPeak);
            ++failures;
        }
    }

    //==========================================================================
    /* Input choice. Some interfaces put the guitar on the second input, so the
     * selector must find it there, follow it back to the first input when the
     * player moves, and keep a pinned channel pinned. */
    {
        tc::InputSelector selector;
        selector.reset();

        constexpr int numChannels = 2;

        std::vector<float> silent, guitar;
        silent.assign ((size_t) blockSize, 0.0f);
        guitar.assign ((size_t) blockSize, 0.0f);

        const double step = 2.0 * 3.14159265358979323846 * 220.0 / sampleRate;
        double phase = 0.0;

        for (int i = 0; i < blockSize; ++i)
        {
            guitar[(size_t) i] = 0.15f * (float) std::sin (phase);
            phase += step;
        }

        const float* secondInput[numChannels] = { silent.data(), guitar.data() };
        const float* firstInput[numChannels] = { guitar.data(), silent.data() };

        int chosen = -1;

        for (int block = 0; block < 20; ++block)
            chosen = selector.select (secondInput, numChannels, blockSize);

        std::printf ("input select: guitar on the second input chose channel %d\n", chosen + 1);

        if (chosen != 1)
        {
            std::printf ("FAIL: the guitar on the second input was not chosen\n");
            ++failures;
        }

        for (int block = 0; block < 40; ++block)
            chosen = selector.select (firstInput, numChannels, blockSize);

        std::printf ("input select: guitar on the first input chose channel %d\n", chosen + 1);

        if (chosen != 0)
        {
            std::printf ("FAIL: the selector did not follow the guitar to the first input\n");
            ++failures;
        }

        selector.setChannel (1);

        for (int block = 0; block < 5; ++block)
            chosen = selector.select (firstInput, numChannels, blockSize);

        std::printf ("input select: pinned channel 2 chose channel %d\n", chosen + 1);

        if (chosen != 1)
        {
            std::printf ("FAIL: a pinned input channel was not used\n");
            ++failures;
        }

        selector.setChannel (5);
        chosen = selector.select (secondInput, numChannels, blockSize);

        if (chosen != -1)
        {
            std::printf ("FAIL: a channel the device does not have was chosen\n");
            ++failures;
        }

        selector.setChannel (-1);
    }


    //==========================================================================
    /* Gate telemetry follows the audible gain cell: open on a guitar note,
     * close after silence, and clear immediately when the stage is bypassed. */
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        chain.reset();

        std::vector<float> input ((size_t) blockSize, 0.0f);
        std::vector<float> left ((size_t) blockSize, 0.0f);
        std::vector<float> right ((size_t) blockSize, 0.0f);
        const double step = 2.0 * 3.14159265358979323846 * 110.0 / sampleRate;
        double phase = 0.0;

        for (int block = 0; block < 100; ++block)
        {
            for (int i = 0; i < blockSize; ++i)
            {
                input[(size_t) i] = 0.20f * (float) std::sin (phase);
                phase += step;
            }
            chain.process (input.data(), left.data(), right.data(), blockSize);
        }

        const float openReductionDb = chain.gateGainReductionDb();

        std::fill (input.begin(), input.end(), 0.0f);
        for (int block = 0; block < 250; ++block)
            chain.process (input.data(), left.data(), right.data(), blockSize);

        const float closedReductionDb = chain.gateGainReductionDb();

        chain.setBypass (tc::ToneChain::Block::gate, true);
        std::fill (input.begin(), input.end(), 0.20f);
        for (int block = 0; block < 2; ++block)
            chain.process (input.data(), left.data(), right.data(), blockSize);
        const float bypassedReductionDb = chain.gateGainReductionDb();

        std::printf ("gate meter: open %.1f dB, closed %.1f dB, bypassed %.1f dB\n",
                     (double) openReductionDb, (double) closedReductionDb,
                     (double) bypassedReductionDb);

        if (openReductionDb > 2.0f)
        {
            std::printf ("FAIL: gate meter does not show the note opening\n");
            ++failures;
        }
        if (closedReductionDb < 25.0f)
        {
            std::printf ("FAIL: gate meter does not show attenuation after the note\n");
            ++failures;
        }
        if (bypassedReductionDb > 0.1f)
        {
            std::printf ("FAIL: gate meter remains active after the gate is bypassed\n");
            ++failures;
        }
    }


    //==========================================================================
        /* Guitar-specific Adaptive Gate check: train on pickup/hum noise, lower
     * the fixed threshold below that noise, preserve a decaying low-E note,
     * then close cleanly when the note ends. */
    {
        const auto lowESignal = makeLowESignal();
        const Render dry = renderGuitarGateSignal (lowESignal, 0);
        const Render adaptive = renderGuitarGateSignal (lowESignal, 2);

        const double preNoiseDry = windowRms (dry, 1.05, 1.15);
        const double preNoiseGated = windowRms (adaptive, 1.05, 1.15);
        const double sustainedDry = windowRms (dry, 1.30, 2.70);
        const double sustainedGated = windowRms (adaptive, 1.30, 2.70);
        const double lateDry = windowRms (dry, 2.40, 2.70);
        const double lateGated = windowRms (adaptive, 2.40, 2.70);
        const double gapDry = windowRms (dry, 3.70, 4.10);
        const double gapGated = windowRms (adaptive, 3.70, 4.10);

        std::printf ("Adaptive low E: pre-noise %.4f vs %.4f, sustain %.4f vs %.4f, "
                     "late %.4f vs %.4f, noise gap %.4f vs %.4f\n",
                     preNoiseGated, preNoiseDry, sustainedGated, sustainedDry,
                     lateGated, lateDry, gapGated, gapDry);

        if (preNoiseGated > preNoiseDry * 0.25)
        {
            std::printf ("FAIL: Adaptive Gate opens on learned pickup noise after threshold is lowered\n");
            ++failures;
        }
        if (sustainedGated < sustainedDry * 0.85
            || lateGated < lateDry * 0.85)
        {
            std::printf ("FAIL: Adaptive Gate closes too early on a decaying low-E note\n");
            ++failures;
        }
        if (gapGated > gapDry * 0.25)
        {
            std::printf ("FAIL: Adaptive Gate does not close back down to the learned noise floor\n");
            ++failures;
        }
    }

    //==========================================================================
    /* Sidechain Gate check: its default internal HPF must still detect the
     * standard low-E fundamental while the audio path remains full-band. */
    {
        const auto lowESignal = makeLowESignal();
        const Render dry = renderGuitarGateSignal (lowESignal, 0);
        const Render sidechain = renderGuitarGateSignal (lowESignal, 3);
        const double dryNote = windowRms (dry, 1.30, 2.70);
        const double gatedNote = windowRms (sidechain, 1.30, 2.70);
        std::printf ("Sidechain low E: %.4f vs %.4f\n", gatedNote, dryNote);

        if (gatedNote < dryNote * 0.80)
        {
            std::printf ("FAIL: Sidechain detector misses or attenuates the low-E fundamental\n");
            ++failures;
        }
    }

    //==========================================================================
    /* Each model selector must reach the native processor, not just the UI label. */
    {
        const Render verdantDrive = renderWithParameter (84, 1.0f);
        const Render leadAmp = renderWithParameter (85, 3.0f);
        const Render ironStackCab = renderWithParameter (86, 2.0f);
        const Render plateReverb = renderWithParameter (88, 1.0f);
        const Render slapDelay = renderWithParameter (89, 4.0f);
        const Render vintageEq = renderWithParameterSet ({
            { 18, 82.0f }, { 20, 28.0f }, { 24, 76.0f }, { 87, 4.0f }
        });
        const Render parametricEq = renderWithParameterSet ({
            { 18, 82.0f }, { 22, 32.0f }, { 26, 76.0f }, { 87, 1.0f },
            { 101, 62.0f }, { 102, 60.0f }, { 103, 60.0f }, { 106, 50.0f }
        });
        const Render narrowParametricEq = renderWithParameterSet ({
            { 18, 82.0f }, { 22, 32.0f }, { 26, 76.0f }, { 87, 1.0f },
            { 101, 62.0f }, { 102, 60.0f }, { 103, 60.0f }, { 106, 100.0f }
        });
        const Render shiftedParametricEq = renderWithParameterSet ({
            { 18, 82.0f }, { 22, 32.0f }, { 26, 76.0f }, { 87, 1.0f },
            { 101, 90.0f }, { 102, 60.0f }, { 103, 60.0f }, { 106, 50.0f }
        });

        const double driveModelChange = differenceRms (full, verdantDrive);
        const double ampModelChange = differenceRms (full, leadAmp);
        const double cabModelChange = differenceRms (full, ironStackCab);
        const double reverbModelChange = differenceRms (full, plateReverb);
        const double delayModelChange = differenceRms (full, slapDelay);
        const double eqModelChange = differenceRms (full, vintageEq);
        const double parametricModeChange = differenceRms (full, parametricEq);
        const double parametricQChange = differenceRms (parametricEq, narrowParametricEq);
        const double parametricFrequencyChange = differenceRms (parametricEq, shiftedParametricEq);

        std::printf ("FX models: drive %.5f, amp %.5f, cab %.5f, EQ %.5f, "
                     "parametric %.5f/Q %.5f/frequency %.5f, delay %.5f, reverb %.5f\n",
                     driveModelChange, ampModelChange, cabModelChange,
                     eqModelChange, parametricModeChange, parametricQChange,
                     parametricFrequencyChange, delayModelChange, reverbModelChange);

        if (driveModelChange < smallestChange || ampModelChange < smallestChange
            || cabModelChange < smallestChange || eqModelChange < smallestChange
            || parametricModeChange < smallestChange || parametricQChange < smallestChange
            || parametricFrequencyChange < smallestChange
            || delayModelChange < smallestChange || reverbModelChange < smallestChange)
        {
            std::printf ("FAIL: one or more FX model selectors do not change the native render\n");
            ++failures;
        }
    }

    //==========================================================================
    /* Modulation, pitch and routing are separate native stages with working bypass IDs. */
    {
        const Render chorus = renderWithNativeBlock (tc::ToneChain::Block::modulation,
            { { 90, 0.0f }, { 91, 38.0f }, { 92, 82.0f }, { 93, 85.0f } });
        const Render tremolo = renderWithNativeBlock (tc::ToneChain::Block::modulation,
            { { 90, 3.0f }, { 91, 38.0f }, { 92, 82.0f }, { 93, 85.0f } });
        const Render pitchUp = renderWithNativeBlock (tc::ToneChain::Block::pitch,
            { { 94, 1.0f }, { 95, 100.0f }, { 96, 100.0f } });
        const Render stereoSplit = renderWithNativeBlock (tc::ToneChain::Block::routing,
            { { 97, 0.0f }, { 98, 50.0f }, { 99, 100.0f }, { 100, 65.0f } });
        const Render parallelBlend = renderWithNativeBlock (tc::ToneChain::Block::routing,
            { { 97, 2.0f }, { 98, 50.0f }, { 99, 50.0f }, { 100, 25.0f } });

        const double modulationChange = differenceRms (full, chorus);
        const double modulationModeChange = differenceRms (chorus, tremolo);
        const double pitchChange = differenceRms (full, pitchUp);
        const double splitChange = differenceRms (full, stereoSplit);
        const double parallelChange = differenceRms (full, parallelBlend);

        std::printf ("New stages: modulation %.5f (mode %.5f), pitch %.5f, "
                     "split %.5f, parallel %.5f\n",
                     modulationChange, modulationModeChange, pitchChange,
                     splitChange, parallelChange);

        if (modulationChange < smallestChange || modulationModeChange < smallestChange
            || pitchChange < smallestChange || splitChange < smallestChange
            || parallelChange < smallestChange)
        {
            std::printf ("FAIL: a new modulation, pitch or routing stage is inert\n");
            ++failures;
        }
    }

    //==========================================================================
    /* The fixed output limiter contains peaks after master output gain. */
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        std::vector<float> input ((size_t) blockSize, 1.4f);
        std::vector<float> left ((size_t) blockSize, 0.0f);
        std::vector<float> right ((size_t) blockSize, 0.0f);
        float maximum = 0.0f;
        for (int block = 0; block < 80; ++block)
        {
            chain.process (input.data(), left.data(), right.data(), blockSize);
            for (int i = 0; i < blockSize; ++i)
                maximum = std::max (maximum, std::max (std::abs (left[(size_t) i]),
                                                       std::abs (right[(size_t) i])));
        }
        std::printf ("Output limiter peak: %.4f (ceiling 0.8913)\n", maximum);
        if (maximum > 0.895f)
        {
            std::printf ("FAIL: output limiter exceeds its -1 dBFS ceiling\n");
            ++failures;
        }
    }

    std::printf (failures == 0 ? "CHAIN PASS\n" : "CHAIN FAIL\n");

    //==========================================================================
    /* NAM loading is asynchronous. A minimal valid Linear .nam proves file
     * parsing, model preparation and audio-thread activation; a corrupt file
     * must leave the built-in clean amp producing finite audio. */
    {
        const auto validPath = writeNamFixture(false);
        const auto corruptPath = writeNamFixture(true);

        tc::ToneChain chain;
        chain.prepare(sampleRate, blockSize);
        for (int stage = 0; stage < 20; ++stage)
            chain.setBypass(static_cast<tc::ToneChain::Block>(stage), stage != 5);
        chain.setParameter(85, 4.0f); // NAM Model amp mode
        chain.setParameter(110, 50.0f); // 0 dB input trim
        chain.setParameter(111, 50.0f); // 0 dB output trim

        if (!chain.loadNamModel(validPath.string().c_str()))
        {
            std::printf("FAIL: NAM model request was rejected\n");
            ++failures;
        }
        else if (!waitForNamStatus(chain, 2))
        {
            char error[512] {};
            chain.copyNamModelError(error, (int) sizeof(error));
            std::printf("FAIL: valid NAM model did not reach loaded status (status %d): %s\n",
                        chain.namModelStatus(), error);
            ++failures;
        }
        else
        {
            const float modelPeak = renderNamTestTone(chain, 48);
            std::printf("NAM identity model peak: %.5f\n", modelPeak);
            if (!std::isfinite(modelPeak) || modelPeak < 0.05f || modelPeak > 1.0f)
            {
                std::printf("FAIL: loaded NAM model did not render valid audio\n");
                ++failures;
            }

            if (!chain.loadNamModel(corruptPath.string().c_str())
                || !waitForNamStatus(chain, 3))
            {
                std::printf("FAIL: corrupt NAM file did not report a load error\n");
                ++failures;
            }
            else
            {
                const float fallbackPeak = renderNamTestTone(chain, 48);
                std::printf("NAM corrupt-file fallback peak: %.5f\n", fallbackPeak);
                if (!std::isfinite(fallbackPeak) || fallbackPeak < 0.01f || fallbackPeak > 1.0f)
                {
                    std::printf("FAIL: built-in amp fallback did not remain audible and finite\n");
                    ++failures;
                }
                char error[256] {};
                chain.copyNamModelError(error, (int) sizeof(error));
                if (error[0] == '\0')
                {
                    std::printf("FAIL: corrupt NAM file did not expose a diagnostic\n");
                    ++failures;
                }
            }
        }

        std::error_code ignored;
        std::filesystem::remove(validPath, ignored);
        std::filesystem::remove(corruptPath, ignored);
    }

    return failures == 0 ? 0 : 1;
}
