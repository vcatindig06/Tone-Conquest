/* Tone Conquest engine — round-trip latency loopback probe.
 *
 * The probe plays one short band-limited chirp on the outputs and captures the
 * input at the same time. The input capture is searched for the chirp to find
 * the round-trip delay in frames. Nothing here allocates and the audio callback
 * only copies samples; the correlation runs on the caller thread after the
 * capture is done.
 */

#ifndef TC_LOOPBACK_PROBE_H
#define TC_LOOPBACK_PROBE_H

#include <algorithm>
#include <array>
#include <cmath>

namespace tc
{
    struct LoopbackProbe
    {
        static constexpr int length = 256;
        /* 0.5 s at 192 kHz, 1 s at 96 kHz, 2 s at 48 kHz. */
        static constexpr int maxCaptureSamples = 96000;

        std::array<float, length> samples {};

        /* Build the test chirp for the current device rate. */
        static void fill (std::array<float, length>& probe, double sampleRate)
        {
            const double rate = sampleRate > 0.0 ? sampleRate : 48000.0;
            constexpr double startHz = 400.0;
            constexpr double endHz = 4000.0;
            const double duration = (double) length / rate;
            const double chirpRate = (endHz - startHz) / duration;
            constexpr double twoPi = 6.28318530717958647692;

            probe.fill (0.0f);
            for (int i = 0; i < length; ++i)
            {
                const double t = (double) i / rate;
                const double phase = twoPi * (startHz * t + 0.5 * chirpRate * t * t);
                const double window = 0.5 - 0.5 * std::cos (twoPi * (double) i / (double) (length - 1));
                probe[(size_t) i] = (float) (0.4 * window * std::sin (phase));
            }
        }

        /* Find the captured chirp by normalized cross-correlation. Returns false
         * when the best match is weaker than the confidence threshold. */
        static bool measure (const std::array<float, length>& probe,
                             const float* capture,
                             int captureSamples,
                             double sampleRate,
                             int& lagSamples,
                             double& latencyMs,
                             double& confidence)
        {
            confidence = 0.0;
            lagSamples = 0;
            latencyMs = 0.0;

            if (capture == nullptr || captureSamples < length || sampleRate <= 0.0)
                return false;

            double probeEnergy = 0.0;
            for (const float sample : probe)
                probeEnergy += (double) sample * (double) sample;
            if (probeEnergy <= 1.0e-12)
                return false;

            double bestScore = 0.0;
            int bestLag = 0;
            const int maxLag = captureSamples - length;

            for (int lag = 0; lag <= maxLag; ++lag)
            {
                const float* block = capture + lag;
                double corr = 0.0;
                double blockEnergy = 0.0;
                for (int i = 0; i < length; ++i)
                {
                    corr += (double) probe[(size_t) i] * (double) block[i];
                    blockEnergy += (double) block[i] * (double) block[i];
                }

                if (blockEnergy <= 1.0e-12)
                    continue;

                const double score = std::fabs (corr) / std::sqrt (probeEnergy * blockEnergy);
                if (score > bestScore)
                {
                    bestScore = score;
                    bestLag = lag;
                }
            }

            confidence = bestScore;
            if (bestScore < 0.4)
                return false;

            lagSamples = bestLag;
            latencyMs = (double) bestLag * 1000.0 / sampleRate;
            return true;
        }
    };
}

#endif /* TC_LOOPBACK_PROBE_H */
