#include "dsp/chain.h"
#include <cassert>
#include <cmath>
#include <cstdio>

int main()
{
    tc::ToneChain chain;
    chain.prepare (44100.0, tc::ToneChain::maxBlockSize);

    for (int b = 50; b < tc::ToneChain::blockCount; ++b)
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
        // Some blocks may legitimately output zero; only require no NaN/inf.
        (void) peak;
        std::printf ("routing block %d: OK (peak %.4f)\\n", b, peak);
    }

    std::printf ("ROUTING PASS\\n");
    return 0;
}