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
                  const std::array<int, rows>& outputs)
    {
        tc::GridRouter router;
        router.prepare (48000.0, tc::ToneChain::maxBlockSize);
        router.setGrid (slots.data(), outputs.data(), rows, columns);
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
}

int main()
{
    std::array<int, rows * columns> slots {};
    slots.fill (-1);

    const float unit = 0.25f * std::pow (10.0f, 9.0f / 20.0f);
    const std::array<int, rows> splitRoutes { 0, 1, 1, 1 };
    const Peaks split = render (slots, splitRoutes);
    assert (std::fabs (split.left - unit) < 1.0e-4f);
    assert (std::fabs (split.right - unit) < 1.0e-4f);

    const std::array<int, rows> leftRoutes { 0, 0, 0, 1 };
    const Peaks leftOnly = render (slots, leftRoutes);
    assert (std::fabs (leftOnly.left - 2.0f * unit) < 1.0e-4f);
    assert (leftOnly.right < 1.0e-4f);

    const std::array<int, rows> rightRoutes { 1, 1, 1, 1 };
    const Peaks rightOnly = render (slots, rightRoutes);
    assert (rightOnly.left < 1.0e-4f);
    assert (std::fabs (rightOnly.right - 2.0f * unit) < 1.0e-4f);

    std::array<int, rows * columns> branchSlots = slots;
    branchSlots[columns] = static_cast<int> (tc::ToneChain::Block::phaseDoctor);
    const Peaks withBranch = render (branchSlots, splitRoutes);
    assert (std::fabs (withBranch.left - unit) < 1.0e-4f);
    assert (std::fabs (withBranch.right - 2.0f * unit) < 1.0e-4f);

    std::printf ("GRID ROUTING PASS\n");
    return 0;
}
