/* Tone Conquest engine — built-in test tone.
 *
 * Release 1 plays a guitar through the rig. Input capture is not wired yet, so
 * this source gives the chain something to work on: a plucked string, made with
 * the Karplus-Strong method, playing a fixed four-note loop. It is
 * deterministic: the same seed gives the same audio every run.
 *
 * The tone is a stand-in. When input capture arrives, this file stops feeding
 * the chain and the device input takes its place.
 */

#ifndef TC_TEST_TONE_H
#define TC_TEST_TONE_H

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>

namespace tc
{
    class TestTone
    {
    public:
        void prepare (double newSampleRate)
        {
            sampleRate = newSampleRate > 0.0 ? newSampleRate : 48000.0;
            line.assign (2048, 0.0f);
            reset();
        }

        void reset()
        {
            noise = 0x7c0deu;
            noteIndex = 0;
            std::fill (line.begin(), line.end(), 0.0f);
            startNote();
        }

        /* Writes numSamples of mono audio. The level is low enough to leave
         * headroom for the drive and amp stages. */
        void render (float* out, int numSamples)
        {
            const int noteLength = (int) std::lround (sampleRate * 1.0);
            const int gapLength  = (int) std::lround (sampleRate * 1.2);

            for (int i = 0; i < numSamples; ++i)
            {
                if (samplesIntoNote >= noteLength + gapLength)
                    startNote();

                const float current = line[(size_t) writePos];

                /* Mean of the current and the previous sample: a simple low
                 * pass in the feedback loop, and the damping that softens the
                 * string as it decays. The loop gain is set per note, so each
                 * note falls at the same rate: about 12 dB a second. The
                 * string is therefore still ringing in the gap after the note
                 * window closes, which is what the gate is there to stop. */
                const float fed = 0.5f * (current + lastSample) * feedback;
                lastSample = current;
                line[(size_t) writePos] = fed;

                if (++writePos >= lineLength)
                    writePos = 0;

                out[i] = current * 0.18f;
                ++samplesIntoNote;
            }
        }

    private:
        void startNote()
        {
            static const double frequencies[4] = { 110.0, 146.83, 164.81, 220.0 };

            const double frequency = frequencies[noteIndex];
            noteIndex = (noteIndex + 1) % 4;

            lineLength = std::clamp ((int) std::lround (sampleRate / frequency),
                                     2, (int) line.size());

            /* The gain each pass through the line must give to fall by the
             * decay rate above. A pass lasts one period, so the gain per pass
             * is the decay raised to the length of one period. */
            feedback = (float) std::pow (10.0, -decayDecibelsPerSecond / (20.0 * frequency));

            /* One cycle of a soft sawtooth, the shape a pluck gives the string.
             * The loop repeats it, so the note keeps the level of its own
             * fundamental instead of a thin bin of noise. A little noise on top
             * keeps the pluck from sounding like a synth. */
            for (int i = 0; i < lineLength; ++i)
            {
                noise = noise * 1664525u + 1013904223u;
                const float white = (float) ((noise >> 9) & 0x7ffffu) / (float) 0x400000u - 1.0f;
                const float phase = (float) i / (float) lineLength;
                line[(size_t) i] = (1.0f - 2.0f * phase) + 0.05f * white;
            }

            for (size_t i = (size_t) lineLength; i < line.size(); ++i)
                line[i] = 0.0f;

            writePos = 0;
            lastSample = 0.0f;
            samplesIntoNote = 0;
        }

        double sampleRate = 48000.0;
        std::vector<float> line;
        static constexpr double decayDecibelsPerSecond = 12.0;

        int lineLength = 2;
        float feedback = 0.99f;
        int writePos = 0;
        int samplesIntoNote = 0;
        int noteIndex = 0;
        float lastSample = 0.0f;
        std::uint32_t noise = 0x7c0deu;
    };
}

#endif /* TC_TEST_TONE_H */
