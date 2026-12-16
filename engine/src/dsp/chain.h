/* Tone Conquest engine — the tone chain.
 *
 * The chain order is fixed by the design:
 *
 *   test tone -> input gain -> gate -> drive -> amp -> cab -> EQ
 *             -> delay -> reverb -> out
 *
 * The test tone stands in for the guitar until input capture arrives. The
 * header holds no JUCE types, so a host test can include it without the JUCE
 * include paths.
 *
 * Prepared on the thread that opens the device; process() runs on the audio
 * thread and does not allocate.
 */

#ifndef TC_CHAIN_H
#define TC_CHAIN_H

#include <memory>

namespace tc
{
    class ToneChain
    {
    public:
        /* The largest block the chain accepts. The engine cuts longer device
         * buffers into pieces of this size. */
        static constexpr int maxBlockSize = 256;

        /* Every block has a bypass, as the design asks. The rig screen will use
         * these; the host test uses them to prove that each block changes the
         * sound, by comparing a run with the block against a run without it. */
        enum class Block
        {
            inputGain,
            gate,
            drive,
            amp,
            cab,
            eq,
            delay,
            reverb
        };

        ToneChain();
        ~ToneChain();

        ToneChain (const ToneChain&) = delete;
        ToneChain& operator= (const ToneChain&) = delete;

        /* Allocates every buffer and builds the cab impulse. Call before the
         * audio callback is added, and again when the device changes. */
        void prepare (double sampleRate, int blockSize);

        void reset();

        /* True leaves the block out of the chain, false puts it back. Call from
         * the thread that owns the chain, not from the audio callback. */
        void setBypass (Block block, bool shouldBypass);

        /* Processes numSamples (at most maxBlockSize) in place. Both pointers
         * must be valid and must hold numSamples floats. */
        void process (float* left, float* right, int numSamples);

        /* Highest sample seen since the last call, 0 to 1. */
        float takePeakLevel();

    private:
        struct Impl;
        std::unique_ptr<Impl> impl;
    };
}

#endif /* TC_CHAIN_H */
