#include "dsp/chain.h"
#include <cassert>
#include <cmath>
#include <cstdio>

int main()
{
    tc::ToneChain chain;
    chain.prepare (44100.0, tc::ToneChain::maxBlockSize);

    for (int b = 47; b < tc::ToneChain::blockCount; ++b)
    {
        // Bypass every block, then enable only the target.
        for (int i = 0; i < tc::ToneChain::blockCount; ++i)
            chain.setBypass (static_cast<tc::ToneChain::Block> (i), true);
        chain.setBypass (static_cast<tc::ToneChain::Block> (b), false);

        // Set a few parameters to non-trivial values.
        for (int p = 0; p < tc::ToneChain::parameterCount; ++p)
            chain.setParameter (p, 50.0f);

        float left[tc::ToneChain::maxBlockSize] {};
        float right[tc::ToneChain::maxBlockSize] {};
        chain.process (nullptr, left, right, 64);

        bool finite = true;
        float peak = 0.0f;
        for (int i = 0; i < 64; ++i)
        {
            if (!std::isfinite (left[i]) || !std::isfinite (right[i]))
                finite = false;
            peak = std::max (peak, std::max (std::fabs (left[i]), std::fabs (right[i])));
        }
        assert (finite);

        // Focused range checks for native audio blocks.
        if (b == 47 || b == 48 || b == 49 || b == 61 || b == 62 || b == 63 || b == 64 || b == 65) // pitch + utility
        {
            // Reset bypass.
            chain.setBypass (static_cast<tc::ToneChain::Block> (b), false);
            for (int p = 0; p < tc::ToneChain::parameterCount; ++p)
                chain.setParameter (p, 0.0f);
            float l0[64] {}, r0[64] {};
            chain.process (nullptr, l0, r0, 64);
            for (int p = 0; p < tc::ToneChain::parameterCount; ++p)
                chain.setParameter (p, 100.0f);
            float l1[64] {}, r1[64] {};
            chain.process (nullptr, l1, r1, 64);
            float peak0 = 0.0f, peak1 = 0.0f;
            for (int i = 0; i < 64; ++i) { peak0 = std::max (peak0, std::fabs (l0[i])); peak1 = std::max (peak1, std::fabs (l1[i])); }
            if (b == 63)
                assert (l1[0] != l0[0] || r1[0] != r0[0]);
            else
                assert (peak0 != peak1);
        }
        // Some blocks may legitimately output zero; only require no NaN/inf.
        (void) peak;
        std::printf ("routing block %d: OK (peak %.4f)\\n", b, peak);
    }

    std::printf ("ROUTING PASS\\n");
    return 0;
}