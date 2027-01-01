/* Tone Conquest engine — audio buffer size choices.
 *
 * The Android Oboe backend reports buffer sizes in whole device bursts. These
 * modes mirror the Amp Rack ideas: a small tuned buffer for low latency, a
 * larger buffer for stability, and a maximum-buffer "glitch fix". The actual
 * sample count is picked from the device list in JUCE's audio device manager.
 */

#ifndef TC_AUDIO_BUFFER_MODE_H
#define TC_AUDIO_BUFFER_MODE_H

#include <cstdlib>
#include <vector>

namespace tc
{
    inline constexpr int audioBufferModeLowLatency = 0;
    inline constexpr int audioBufferModeBalanced = 1;
    inline constexpr int audioBufferModeSafe = 2;
    inline constexpr int audioBufferModeGlitchFix = 3;

    inline bool isValidAudioBufferMode (int mode)
    {
        return mode >= audioBufferModeLowLatency && mode <= audioBufferModeGlitchFix;
    }

    /* Pick a buffer size closest to an explicit frame request for latency
     * measurement. An exact match wins; otherwise the nearest available size
     * is used. Returns 0 for an empty list or a non-positive request. */
    inline int chooseBufferSizeForFrames (const std::vector<int>& available, int frames)
    {
        if (available.empty() || frames <= 0)
            return 0;

        int best = available.front();
        int bestDistance = std::abs (best - frames);
        for (const int size : available)
        {
            const int distance = std::abs (size - frames);
            if (distance < bestDistance || (distance == bestDistance && size < best))
            {
                best = size;
                bestDistance = distance;
            }
        }
        return best;
    }

    /* Pick a buffer size from the device list. Low latency uses one burst,
     * balanced two, safe four, and glitch fix uses the largest buffer the
     * device offers. */
    inline int chooseBufferSizeForMode (const std::vector<int>& available, int mode)
    {
        if (available.empty())
            return 0;

        const int last = static_cast<int> (available.size()) - 1;

        switch (mode)
        {
            case audioBufferModeLowLatency:
                return available.front();
            case audioBufferModeBalanced:
                return available[static_cast<size_t> (last >= 1 ? 1 : last)];
            case audioBufferModeSafe:
                return available[static_cast<size_t> (last >= 3 ? 3 : last)];
            case audioBufferModeGlitchFix:
                return available.back();
            default:
                return 0;
        }
    }
}

#endif /* TC_AUDIO_BUFFER_MODE_H */
