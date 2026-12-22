#include "dsp/chain.h"

#include <algorithm>
#include <array>
#include <cassert>
#include <cmath>
#include <cstdio>
#include <vector>

namespace
{
    constexpr int rows = tc::GridRouter::rowCount;
    constexpr int columns = tc::GridRouter::columnCount;
    constexpr int blockSize = 64;

    struct Peaks
    {
        float left = 0.0f;
        float right = 0.0f;
    };

    Peaks render (const std::array<int, rows * columns>& slots,
                  const std::array<int, rows>& outputs,
                  const std::array<float, rows>& levels = { 50.0f, 50.0f, 50.0f, 50.0f },
                  const std::array<float, rows>& pans = { 50.0f, 50.0f, 50.0f, 50.0f },
                  const std::array<int, rows / 2>& separateB = { 0, 0 },
                  const std::array<int, rows / 2>& phaseB = { 0, 0 },
                  const std::array<int, rows / 2>& mute = { 0, 0 },
                  const std::array<float, rows / 2>& outputLevels = { 50.0f, 50.0f })
    {
        tc::GridRouter router;
        router.prepare (48000.0, tc::ToneChain::maxBlockSize);
        router.setGrid (slots.data(), outputs.data(), rows, columns);
        router.setMixer (levels.data(), pans.data(), separateB.data(),
                         phaseB.data(), mute.data(), outputLevels.data(), rows / 2);
        router.reset();

        std::vector<float> source ((size_t) blockSize, 0.25f);
        std::array<float, tc::ToneChain::maxBlockSize> left {};
        std::array<float, tc::ToneChain::maxBlockSize> right {};
        router.process (source.data(), left.data(), right.data(), blockSize);

        Peaks peaks;
        for (int i = 0; i < blockSize; ++i)
        {
            peaks.left = std::max (peaks.left, std::fabs (left[(size_t) i]));
            peaks.right = std::max (peaks.right, std::fabs (right[(size_t) i]));
        }
        return peaks;
    }

    struct StereoBlock
    {
        std::array<float, blockSize> left {};
        std::array<float, blockSize> right {};
    };

    StereoBlock renderStereoChorus (float pan)
    {
        tc::GridRouter router;
        router.prepare (48000.0, tc::ToneChain::maxBlockSize);

        std::array<int, rows * columns> slots {};
        slots.fill (-1);
        slots[0] = static_cast<int> (tc::ToneChain::Block::stereoChorus);

        const std::array<int, rows> routes { 0, 1, 0, 1 };
        const std::array<float, rows> levels { 50.0f, 0.0f, 0.0f, 0.0f };
        const std::array<float, rows> pans { pan, 50.0f, 50.0f, 50.0f };
        const std::array<int, rows / 2> separateB { 0, 0 };
        const std::array<int, rows / 2> phaseB { 0, 0 };
        const std::array<int, rows / 2> mute { 0, 0 };
        const std::array<float, rows / 2> outputLevels { 50.0f, 50.0f };
        router.setGrid (slots.data(), routes.data(), rows, columns);
        router.setMixer (levels.data(), pans.data(), separateB.data(),
                         phaseB.data(), mute.data(), outputLevels.data(), rows / 2);

        // Full-wet stereo chorus with different left and right delay motion.
        router.setParameter (328, 50.0f);  // Rate
        router.setParameter (329, 100.0f); // Depth
        router.setParameter (330, 50.0f);  // Delay
        router.setParameter (331, 0.0f);   // Feedback
        router.setParameter (332, 50.0f);  // Width
        router.setParameter (333, 100.0f); // Tone
        router.setParameter (334, 100.0f); // Mix
        router.setParameter (335, 0.0f);   // Sync
        router.reset();

        std::array<float, blockSize> source {};
        std::array<float, blockSize> left {};
        std::array<float, blockSize> right {};
        constexpr double twoPi = 6.28318530717958647692;
        constexpr int settleBlocks = 80;
        for (int block = 0; block < settleBlocks; ++block)
        {
            for (int i = 0; i < blockSize; ++i)
            {
                const double time = (double) (block * blockSize + i) / 48000.0;
                source[(size_t) i] = 0.25f * (float) std::sin (twoPi * 440.0 * time)
                                     + 0.12f * (float) std::sin (twoPi * 660.0 * time);
            }
            router.process (source.data(), left.data(), right.data(), blockSize);
        }

        StereoBlock out;
        out.left = left;
        out.right = right;
        return out;
    }
}

int main()
{
    std::array<int, rows * columns> slots {};
    slots.fill (-1);

    const float unit = 0.25f * std::pow (10.0f, 9.0f / 20.0f);
    const float center = 0.70710678f;
    const std::array<int, rows> splitRoutes { 0, 1, 1, 1 };
    const std::array<int, rows> leftRoutes { 0, 0, 0, 1 };
    const std::array<int, rows / 2> splitBranch { 1, 0 };
    const std::array<int, rows> rightRoutes { 1, 1, 1, 1 };

    // Pan 50 centers each row on both channels at equal power, independent of
    // its Out 1 / Out 2 route. Rows 0 and 2 are the two active main lanes.
    const Peaks centered = render (slots, splitRoutes);
    assert (std::fabs (centered.left - 2.0f * unit * center) < 1.0e-4f);
    assert (std::fabs (centered.right - 2.0f * unit * center) < 1.0e-4f);
    const Peaks centeredLeft = render (slots, leftRoutes);
    const Peaks centeredRight = render (slots, rightRoutes);
    assert (std::fabs (centeredLeft.left - centered.left) < 1.0e-4f);
    assert (std::fabs (centeredLeft.right - centered.right) < 1.0e-4f);
    assert (std::fabs (centeredRight.left - centered.left) < 1.0e-4f);
    assert (std::fabs (centeredRight.right - centered.right) < 1.0e-4f);

    std::array<int, rows * columns> branchSlots = slots;
    branchSlots[columns] = static_cast<int> (tc::ToneChain::Block::phaseDoctor);
    const Peaks withBranch = render (branchSlots, splitRoutes);
    assert (std::fabs (withBranch.left - 3.0f * unit * center) < 1.0e-4f);
    assert (std::fabs (withBranch.right - 3.0f * unit * center) < 1.0e-4f);

    // Changing a row's output endpoint does not collapse or repan its stereo
    // image; the mixer pan remains the control for left/right placement.
    const Peaks otherOutputRoute = render (branchSlots, leftRoutes);
    assert (std::fabs (otherOutputRoute.left - withBranch.left) < 1.0e-4f);
    assert (std::fabs (otherOutputRoute.right - withBranch.right) < 1.0e-4f);

    // Pair 1 is muted so only row 0 is measured.
    const std::array<float, rows> mutePair1 { 50.0f, 50.0f, 0.0f, 50.0f };
    // Level 0 mutes a row and level 100 adds 6 dB.
    const Peaks mutedA = render (slots, leftRoutes,
                                 { 0.0f, 50.0f, 50.0f, 50.0f });
    assert (std::fabs (mutedA.left - unit * center) < 1.0e-4f);
    assert (std::fabs (mutedA.right - unit * center) < 1.0e-4f);
    const float boosted = unit * std::pow (10.0f, 6.0f / 20.0f);
    const Peaks boostedA = render (slots, leftRoutes,
                                   { 100.0f, 50.0f, 0.0f, 50.0f });
    assert (std::fabs (boostedA.left - boosted * center) < 1.0e-4f);
    assert (std::fabs (boostedA.right - boosted * center) < 1.0e-4f);

    // True stereo pan: 0 is hard left, 50 is equal-power center, 100 is hard
    // right. The result is the same for Out 1 and Out 2 routes.
    const Peaks panLeft = render (slots, splitRoutes, mutePair1,
                                  { 0.0f, 50.0f, 50.0f, 50.0f });
    assert (std::fabs (panLeft.left - unit) < 1.0e-4f);
    assert (panLeft.right < 1.0e-4f);
    const Peaks panLeftOtherRoute = render (slots, rightRoutes, mutePair1,
                                            { 0.0f, 50.0f, 50.0f, 50.0f });
    assert (std::fabs (panLeftOtherRoute.left - unit) < 1.0e-4f);
    assert (panLeftOtherRoute.right < 1.0e-4f);
    const Peaks panRight = render (slots, splitRoutes, mutePair1,
                                   { 100.0f, 50.0f, 50.0f, 50.0f });
    assert (panRight.left < 1.0e-4f);
    assert (std::fabs (panRight.right - unit) < 1.0e-4f);
    const Peaks panRightOtherRoute = render (slots, leftRoutes, mutePair1,
                                             { 100.0f, 50.0f, 50.0f, 50.0f });
    assert (panRightOtherRoute.left < 1.0e-4f);
    assert (std::fabs (panRightOtherRoute.right - unit) < 1.0e-4f);
    const Peaks panMid = render (slots, splitRoutes, mutePair1,
                                 { 50.0f, 50.0f, 50.0f, 50.0f });
    assert (std::fabs (panMid.left - unit * center) < 1.0e-4f);
    assert (std::fabs (panMid.right - unit * center) < 1.0e-4f);
    const Peaks panQuarter = render (slots, splitRoutes, mutePair1,
                                     { 75.0f, 50.0f, 50.0f, 50.0f });
    assert (std::fabs (panQuarter.left - unit * 0.38268343f) < 1.0e-4f);
    assert (std::fabs (panQuarter.right - unit * 0.92387953f) < 1.0e-4f);

    // Path A hard right and Path B hard left give one unit on each side.
    const Peaks balanced = render (branchSlots, splitRoutes,
                                   { 50.0f, 50.0f, 0.0f, 50.0f },
                                   { 100.0f, 0.0f, 50.0f, 50.0f });
    assert (std::fabs (balanced.left - unit) < 1.0e-4f);
    assert (std::fabs (balanced.right - unit) < 1.0e-4f);

    // Pair output level scales both paths of the pair. 50 is 0 dB and 100 is
    // +6 dB; pair 1 is muted with level 0 so only pair 0 is measured.
    const std::array<int, rows / 2> phaseNone { 0, 0 };
    const std::array<int, rows / 2> muteNone { 0, 0 };
    const Peaks pairBoosted = render (slots, splitRoutes, mutePair1,
                                      { 50.0f, 50.0f, 50.0f, 50.0f },
                                      { 0, 0 }, phaseNone, muteNone,
                                      { 100.0f, 50.0f });
    const float boostedPair = unit * center * std::pow (10.0f, 6.0f / 20.0f);
    assert (std::fabs (pairBoosted.left - boostedPair) < 1.0e-4f);
    assert (std::fabs (pairBoosted.right - boostedPair) < 1.0e-4f);

    // Muting a pair silences both paths in that pair.
    const std::array<int, rows / 2> mutePair0 { 1, 0 };
    const Peaks pairMuted = render (slots, splitRoutes, mutePair1,
                                    { 50.0f, 50.0f, 50.0f, 50.0f },
                                    { 0, 0 }, phaseNone, mutePair0);
    assert (pairMuted.left < 1.0e-4f);
    assert (pairMuted.right < 1.0e-4f);

    // Phase B inverts only the branch path, cancelling Path A when both carry
    // the same centered signal at equal level.
    const Peaks phaseCancelled = render (branchSlots, splitRoutes, mutePair1,
                                         { 50.0f, 50.0f, 50.0f, 50.0f },
                                         splitBranch, { 1, 0 });
    assert (phaseCancelled.left < 1.0e-4f);
    assert (phaseCancelled.right < 1.0e-4f);
    const Peaks phaseNormal = render (branchSlots, splitRoutes, mutePair1,
                                      { 50.0f, 50.0f, 50.0f, 50.0f },
                                      splitBranch, phaseNone);
    assert (std::fabs (phaseNormal.left - 2.0f * unit * center) < 1.0e-4f);
    assert (std::fabs (phaseNormal.right - 2.0f * unit * center) < 1.0e-4f);

    // A branch receives the main-path signal after column 4. The +12 dB
    // main-prefix gain is present on both lanes before they diverge; the
    // branch's -12 dB volume cancels that gain. With Path B merged into Path A
    // and both paths centered, both stereo channels contain the summed signal.
    {
        tc::GridRouter router;
        router.prepare (48000.0, tc::ToneChain::maxBlockSize);
        std::array<int, rows * columns> splitSlots {};
        splitSlots.fill (-1);
        splitSlots[0] = static_cast<int> (tc::ToneChain::Block::gain);
        splitSlots[columns] = static_cast<int> (tc::ToneChain::Block::volume);
        const std::array<int, rows> routes { 0, 1, 1, 1 };
        const std::array<int, rows / 2> mergePaths { 0, 0 };
        const std::array<float, rows> levels { 50.0f, 50.0f, 0.0f, 50.0f };
        const std::array<float, rows> pans { 50.0f, 50.0f, 50.0f, 50.0f };
        const std::array<int, rows / 2> phaseB { 0, 0 };
        const std::array<int, rows / 2> mute { 0, 0 };
        const std::array<float, rows / 2> outputLevels { 50.0f, 50.0f };
        router.setGrid (splitSlots.data(), routes.data(), rows, columns);
        router.setMixer (levels.data(), pans.data(), mergePaths.data(),
                         phaseB.data(), mute.data(), outputLevels.data(), rows / 2);
        router.setParameter (383, 100.0f); // Main-lane gain: +12 dB.
        router.setParameter (382, 0.0f);   // Branch volume: -12 dB.
        router.reset();

        std::array<float, blockSize> source {};
        source.fill (0.25f);
        std::array<float, tc::ToneChain::maxBlockSize> left {};
        std::array<float, tc::ToneChain::maxBlockSize> right {};
        // Let the UI parameter smoothing settle before checking the split levels.
        for (int block = 0; block < 80; ++block)
            router.process (source.data(), left.data(), right.data(), blockSize);

        const float half = 0.70710678f;
        const float mainExpected = 0.25f * std::pow (10.0f, 12.0f / 20.0f)
                                   * std::pow (10.0f, 9.0f / 20.0f);
        const float branchExpected = 0.25f * std::pow (10.0f, 9.0f / 20.0f);
        const float mergedExpected = (mainExpected + branchExpected) * half;
        assert (std::fabs (left[blockSize - 1] - mergedExpected) < 1.0e-3f);
        assert (std::fabs (right[blockSize - 1] - mergedExpected) < 1.0e-3f);
    }

    // A main-path effect placed after the split must not feed backwards into
    // the branch. The branch sees the pre-column-4 signal; both centered paths
    // are then merged, so both stereo channels contain their summed output.
    {
        tc::GridRouter router;
        router.prepare (48000.0, tc::ToneChain::maxBlockSize);
        std::array<int, rows * columns> splitSlots {};
        splitSlots.fill (-1);
        splitSlots[4] = static_cast<int> (tc::ToneChain::Block::gain);
        splitSlots[columns] = static_cast<int> (tc::ToneChain::Block::volume);
        const std::array<int, rows> routes { 0, 1, 1, 1 };
        const std::array<int, rows / 2> mergePaths { 0, 0 };
        const std::array<float, rows> levels { 50.0f, 50.0f, 0.0f, 50.0f };
        const std::array<float, rows> pans { 50.0f, 50.0f, 50.0f, 50.0f };
        const std::array<int, rows / 2> phaseB { 0, 0 };
        const std::array<int, rows / 2> mute { 0, 0 };
        const std::array<float, rows / 2> outputLevels { 50.0f, 50.0f };
        router.setGrid (splitSlots.data(), routes.data(), rows, columns);
        router.setMixer (levels.data(), pans.data(), mergePaths.data(),
                         phaseB.data(), mute.data(), outputLevels.data(), rows / 2);
        router.setParameter (383, 100.0f); // Main-lane gain: +12 dB after the split.
        router.setParameter (382, 0.0f);   // Branch volume: -12 dB.
        router.reset();

        std::array<float, blockSize> source {};
        source.fill (0.25f);
        std::array<float, tc::ToneChain::maxBlockSize> left {};
        std::array<float, tc::ToneChain::maxBlockSize> right {};
        // Let the UI parameter smoothing settle before checking the split levels.
        for (int block = 0; block < 80; ++block)
            router.process (source.data(), left.data(), right.data(), blockSize);

        const float half = 0.70710678f;
        const float unit = 0.25f * std::pow (10.0f, 9.0f / 20.0f);
        const float mainExpected = unit * std::pow (10.0f, 12.0f / 20.0f);
        const float branchExpected = unit * std::pow (10.0f, -12.0f / 20.0f);
        const float mergedExpected = (mainExpected + branchExpected) * half;
        assert (std::fabs (left[blockSize - 1] - mergedExpected) < 1.0e-3f);
        assert (std::fabs (right[blockSize - 1] - mergedExpected) < 1.0e-3f);
    }

    // A stereo effect on a row must keep a different left and right image, and
    // panning must scale those two channels independently instead of folding
    // the row to mono first.
    {
        const StereoBlock center = renderStereoChorus (50.0f);
        const StereoBlock quarterRight = renderStereoChorus (75.0f);
        const StereoBlock hardLeft = renderStereoChorus (0.0f);
        const StereoBlock hardRight = renderStereoChorus (100.0f);

        float energy = 0.0f;
        float difference = 0.0f;
        float leftPeak = 0.0f;
        float rightPeak = 0.0f;
        for (int i = 0; i < blockSize; ++i)
        {
            const float left = center.left[(size_t) i];
            const float right = center.right[(size_t) i];
            energy += left * left + right * right;
            const float delta = left - right;
            difference += delta * delta;
            leftPeak = std::max (leftPeak, std::fabs (left));
            rightPeak = std::max (rightPeak, std::fabs (right));
        }
        assert (leftPeak > 0.01f);
        assert (rightPeak > 0.01f);
        assert (difference > energy * 0.05f);

        const float centerGain = 0.70710678f;
        const float quarterLeftScale = 0.38268343f / centerGain;
        const float quarterRightScale = 0.92387953f / centerGain;
        for (int i = 0; i < blockSize; ++i)
        {
            const float left = center.left[(size_t) i];
            const float right = center.right[(size_t) i];
            assert (std::fabs (quarterRight.left[(size_t) i]
                               - left * quarterLeftScale) < 1.0e-4f);
            assert (std::fabs (quarterRight.right[(size_t) i]
                               - right * quarterRightScale) < 1.0e-4f);
            assert (std::fabs (hardLeft.left[(size_t) i]
                               - left / centerGain) < 1.0e-4f);
            assert (std::fabs (hardLeft.right[(size_t) i]) < 1.0e-4f);
            assert (std::fabs (hardRight.left[(size_t) i]) < 1.0e-4f);
            assert (std::fabs (hardRight.right[(size_t) i]
                               - right / centerGain) < 1.0e-4f);
        }
    }

    std::printf ("GRID ROUTING PASS\n");
    return 0;
}
