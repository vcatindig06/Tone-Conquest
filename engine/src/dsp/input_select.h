/* Tone Conquest engine — which device input feeds the chain.
 *
 * Some USB interfaces put the guitar on input 2, not input 1. In auto mode the
 * selector follows the loudest input channel, so a guitar on either input is
 * heard. It switches only when another channel is clearly louder (6 dB), so two
 * inputs at a similar level do not make it jump between them.
 *
 * A fixed channel can be set instead; the settings screen will use that.
 *
 * Runs on the audio thread: no allocation, no locks.
 */

#ifndef TC_INPUT_SELECT_H
#define TC_INPUT_SELECT_H

#include <algorithm>
#include <cmath>
#include <cstddef>

namespace tc
{
    class InputSelector
    {
    public:
        static constexpr int maxChannels = 32;

        void reset()
        {
            current = -1;
            std::fill (levels, levels + maxChannels, 0.0f);
        }

        /* -1 follows the loudest input; 0 and up pin one channel. */
        void setChannel (int channel) { fixed = channel < 0 ? -1 : channel; }
        int getChannel() const        { return fixed; }

        /* The channel chosen for the last block, or -1 when there is no input. */
        int selected() const          { return current; }

        /* Returns the channel to play, or -1 when the device has no input. */
        int select (const float* const* channels, int numChannels, int numSamples)
        {
            if (channels == nullptr || numChannels <= 0)
            {
                current = -1;
                return -1;
            }

            numChannels = std::min (numChannels, maxChannels);

            /* Keep the memory time the same for every device buffer size:
             * 0.9 per 256 frames, scaled to this block. */
            const float decay = std::pow (0.9f, (float) std::max (1, numSamples) / 256.0f);

            for (int channel = 0; channel < numChannels; ++channel)
            {
                const float* data = channels[channel];
                float blockPeak = 0.0f;

                if (data != nullptr)
                    for (int i = 0; i < numSamples; ++i)
                        blockPeak = std::max (blockPeak, std::abs (data[i]));

                /* Fast up, slow down: a picked note keeps its channel chosen
                 * until the string has died away. */
                levels[channel] = blockPeak > levels[channel] ? blockPeak
                                                              : levels[channel] * decay;
            }

            if (fixed >= 0)
            {
                current = fixed < numChannels ? fixed : -1;
                return current;
            }

            int loudest = 0;

            for (int channel = 1; channel < numChannels; ++channel)
                if (levels[channel] > levels[loudest])
                    loudest = channel;

            if (current < 0 || current >= numChannels)
                current = loudest;
            else if (loudest != current && levels[loudest] > levels[current] * 2.0f)
                current = loudest;

            return current;
        }

    private:
        int fixed = -1;
        int current = -1;
        float levels[maxChannels] {};
    };
}

#endif /* TC_INPUT_SELECT_H */
