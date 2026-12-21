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
#include <vector>

namespace
{
    constexpr double sampleRate = 48000.0;
    constexpr int blockSize = 256;
    constexpr int blockCount = 1500; // 8 s: more than one note of the test loop
    constexpr int sampleCount = blockSize * blockCount;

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

    Render renderWithOrder (const std::vector<tc::ToneChain::Block>& order,
                            const Bypass& bypass)
    {
        tc::ToneChain chain;
        chain.prepare (sampleRate, blockSize);
        chain.setBlockOrder (order.data(), (int) order.size());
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
        chain.setParameter (66, 60.0f);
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

    /* Root mean square of both channels between two times, in seconds. */
    double windowRms (const Render& render, double fromSeconds, double toSeconds)
    {
        const int from = std::clamp ((int) (fromSeconds * sampleRate), 0, sampleCount);
        const int to = std::clamp ((int) (toSeconds * sampleRate), from, sampleCount);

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
    // Parameter 52 at 25 is the configured neutral Input Drive value.
    // Use it as the baseline, then move one labelled control at a time.
    const Render tubeReference = renderWithParameter (52, 25.0f, false, false, false, true);
    const Render tubeHighInputDrive = renderWithParameter (52, 85.0f, false, false, false, true);
    const Render tubeHighBias = renderWithParameter (53, 85.0f, false, false, false, true);
    const Render tubeHighDensity = renderWithParameter (54, 85.0f, false, false, false, true);
    const Render tubeHighBloom = renderWithParameter (55, 85.0f, false, false, false, true);
    // Harmonics is an independent saturation blend; moving it must alter
    // the waveform without changing input drive, bias, compression, or output.
    const Render tubeHighHarmonics = renderWithParameter (56, 85.0f, false, false, false, true);
    const Render tubeHighOutput = renderWithParameter (57, 85.0f, false, false, false, true);

    const double tubeDifference = differenceRms (tubeOnly, tubeDry);
    const double tubeNoteLevel = windowRms (tubeOnly, noteFrom, noteTo);
    const double tubeDryNoteLevel = windowRms (tubeDry, noteFrom, noteTo);
    const double tubeInputDriveDifference = differenceRms (tubeReference, tubeHighInputDrive);
    const double tubeBiasDifference = differenceRms (tubeReference, tubeHighBias);
    const double tubeDensityDifference = differenceRms (tubeReference, tubeHighDensity);
    const double tubeBloomDifference = differenceRms (tubeReference, tubeHighBloom);
    const double tubeHarmonicsDifference = differenceRms (tubeReference, tubeHighHarmonics);
    const double tubeOutputDifference = differenceRms (tubeReference, tubeHighOutput);

    std::printf ("Tube compressor: change %.4f, note RMS %.4f vs %.4f; input drive %.4f, bias %.4f, density %.4f, bloom %.4f, harmonics %.4f, output %.4f\n",
                 tubeDifference, tubeNoteLevel, tubeDryNoteLevel,
                 tubeInputDriveDifference, tubeBiasDifference, tubeDensityDifference,
                 tubeBloomDifference, tubeHarmonicsDifference, tubeOutputDifference);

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

    if (tubeInputDriveDifference < smallestChange
        || tubeBiasDifference < smallestChange
        || tubeDensityDifference < smallestChange
        || tubeBloomDifference < smallestChange
        || tubeHarmonicsDifference < smallestChange
        || tubeOutputDifference < smallestChange)
    {
        std::printf ("FAIL: one or more Tube Compressor controls do not change the render\n");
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
    const Render utilityThreshold = renderGateScenario (66, 50.0f, 1);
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
    const Render sidechainRelease = renderGateScenario (82, 95.0f, 3);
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
    /* The UI parameter ids must alter the actual native render. */
    const Render moreDrive = renderWithParameter (8, 85.0f);
    const Render bassBoost = renderWithParameter (12, 85.0f);
    const double driveParameterChange = differenceRms (full, moreDrive);
    const double ampParameterChange = differenceRms (full, bassBoost);

    std::printf ("DSP controls: drive %.4f, amp tone %.4f, smallest allowed %.4f\n",
                 driveParameterChange, ampParameterChange, smallestChange);

    if (driveParameterChange < smallestChange)
    {
        std::printf ("FAIL: drive gain parameter does not change the sound\n");
        ++failures;
    }

    if (ampParameterChange < smallestChange)
    {
        std::printf ("FAIL: amp tone parameter does not change the sound\n");
        ++failures;
    }

    //==========================================================================
    /* Block order: swapping two active blocks must change the render, so the
     * engine follows the saved layout rather than a fixed signal path. */
    {
        const std::vector<tc::ToneChain::Block> defaultChain = {
            tc::ToneChain::Block::inputGain,
            tc::ToneChain::Block::gate,
            tc::ToneChain::Block::compressor,
            tc::ToneChain::Block::vintageCompressor,
            tc::ToneChain::Block::vcaCompressor,
            tc::ToneChain::Block::tubeCompressor,
            tc::ToneChain::Block::digitalCompressor,
            tc::ToneChain::Block::drive,
            tc::ToneChain::Block::amp,
            tc::ToneChain::Block::cab,
            tc::ToneChain::Block::studioCompressor,
            tc::ToneChain::Block::eq,
            tc::ToneChain::Block::delay,
            tc::ToneChain::Block::reverb,
        };
        const std::vector<tc::ToneChain::Block> swapped = {
            tc::ToneChain::Block::inputGain,
            tc::ToneChain::Block::gate,
            tc::ToneChain::Block::vintageCompressor,
            tc::ToneChain::Block::vcaCompressor,
            tc::ToneChain::Block::tubeCompressor,
            tc::ToneChain::Block::digitalCompressor,
            tc::ToneChain::Block::drive,
            tc::ToneChain::Block::amp,
            tc::ToneChain::Block::cab,
            tc::ToneChain::Block::studioCompressor,
            tc::ToneChain::Block::eq,
            tc::ToneChain::Block::delay,
            tc::ToneChain::Block::reverb,
            tc::ToneChain::Block::compressor,
        };
        const Bypass orderBypass {};
        const Render defaultOrderRender = renderWithOrder (defaultChain, orderBypass);
        const Render swappedOrderRender = renderWithOrder (swapped, orderBypass);
        const double orderDifference = differenceRms (defaultOrderRender, swappedOrderRender);

        std::printf ("block order: change %.4f, smallest allowed %.4f\n",
                     orderDifference, smallestChange);

        if (orderDifference < smallestChange)
        {
            std::printf ("FAIL: moving the optical compressor after reverb does not change the render\n");
            ++failures;
        }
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
    /* Doubler delay memory belongs to one chain only. Two grid rows (or two
     * independently managed rigs) must never hear one another's delayed audio. */
    {
        tc::ToneChain sourceChain;
        tc::ToneChain silentChain;
        sourceChain.prepare (sampleRate, blockSize);
        silentChain.prepare (sampleRate, blockSize);

        const auto isolateDoubler = [] (tc::ToneChain& chain)
        {
            chain.setBypass (tc::ToneChain::Block::inputGain, true);
            chain.setBypass (tc::ToneChain::Block::gate, true);
            chain.setBypass (tc::ToneChain::Block::compressor, true);
            chain.setBypass (tc::ToneChain::Block::vintageCompressor, true);
            chain.setBypass (tc::ToneChain::Block::drive, true);
            chain.setBypass (tc::ToneChain::Block::amp, true);
            chain.setBypass (tc::ToneChain::Block::cab, true);
            chain.setBypass (tc::ToneChain::Block::studioCompressor, true);
            chain.setBypass (tc::ToneChain::Block::eq, true);
            chain.setBypass (tc::ToneChain::Block::delay, true);
            chain.setBypass (tc::ToneChain::Block::reverb, true);
            chain.setBypass (tc::ToneChain::Block::doubler, false);
        };
        isolateDoubler (sourceChain);
        isolateDoubler (silentChain);

        std::vector<float> signal ((size_t) blockSize, 0.0f);
        std::vector<float> silence ((size_t) blockSize, 0.0f);
        std::vector<float> left ((size_t) blockSize, 0.0f);
        std::vector<float> right ((size_t) blockSize, 0.0f);
        double phase = 0.0;
        const double phaseStep = 2.0 * 3.14159265358979323846 * 220.0 / sampleRate;

        for (int block = 0; block < 48; ++block)
        {
            for (int i = 0; i < blockSize; ++i)
            {
                signal[(size_t) i] = 0.15f * (float) std::sin (phase);
                phase += phaseStep;
            }
            sourceChain.process (signal.data(), left.data(), right.data(), blockSize);
        }

        float crossChainPeak = 0.0f;
        silentChain.process (silence.data(), left.data(), right.data(), blockSize);
        for (int i = 0; i < blockSize; ++i)
        {
            crossChainPeak = std::max (crossChainPeak, std::abs (left[(size_t) i]));
            crossChainPeak = std::max (crossChainPeak, std::abs (right[(size_t) i]));
        }

        std::printf ("doubler isolation: silent chain peak %.6f\n", (double) crossChainPeak);
        if (crossChainPeak > 1.0e-6f)
        {
            std::printf ("FAIL: a separate chain receives delayed audio from another chain\n");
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

    std::printf (failures == 0 ? "CHAIN PASS\n" : "CHAIN FAIL\n");
    return failures == 0 ? 0 : 1;
}
