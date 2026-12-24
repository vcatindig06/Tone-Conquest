/*
 * Tone Conquest — real-time tuner capture and click metronome.
 *
 * The tuner observes the selected mono input before the rig chain. It stores
 * decimated samples in an atomic ring so the UI can estimate pitch without
 * blocking or locking the audio thread. The metronome mixes a short click
 * directly into the output after the rig, independently of the effect chain.
 */
#ifndef TC_AUDIO_TOOLS_H
#define TC_AUDIO_TOOLS_H

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstddef>
#include <cstdint>

namespace tc
{
    class GuitarTuner final
    {
    public:
        static constexpr int windowSize = 2048;
        static constexpr int decimation = 4;

        GuitarTuner() { reset(); }

        void prepare(double sampleRate) noexcept
        {
            const double rate = sampleRate > 0.0 ? sampleRate / decimation : 12000.0;
            analysisSampleRate_.store(static_cast<float>(rate), std::memory_order_release);
            reset();
        }

        void setEnabled(bool enabled) noexcept
        {
            enabled_.store(enabled, std::memory_order_release);
        }

        bool isEnabled() const noexcept
        {
            return enabled_.load(std::memory_order_acquire);
        }

        /* Audio thread only. A null source records silence. */
        void process(const float* source, int numFrames) noexcept
        {
            if (!enabled_.load(std::memory_order_acquire) || numFrames <= 0)
            {
                capturing_ = false;
                return;
            }

            if (!capturing_)
            {
                writeIndex_.store(0, std::memory_order_relaxed);
                decimationPhase_ = 0;
                decimationSum_ = 0.0f;
                capturing_ = true;
            }

            for (int i = 0; i < numFrames; ++i)
            {
                decimationSum_ += source != nullptr ? source[i] : 0.0f;
                if (++decimationPhase_ < decimation)
                    continue;

                const float sample = decimationSum_ * 0.25f;
                decimationSum_ = 0.0f;
                decimationPhase_ = 0;

                const std::uint64_t write = writeIndex_.load(std::memory_order_relaxed);
                ring_[static_cast<std::size_t>(write % windowSize)]
                    .store(sample, std::memory_order_relaxed);
                writeIndex_.store(write + 1, std::memory_order_release);
            }
        }

        /* UI thread, normally polled at 30 Hz. Returns 0 without a stable note. */
        float frequencyHz() const noexcept
        {
            if (!enabled_.load(std::memory_order_acquire))
                return 0.0f;

            const std::uint64_t end = writeIndex_.load(std::memory_order_acquire);
            if (end < windowSize)
                return 0.0f;

            std::array<float, windowSize> samples {};
            const std::uint64_t begin = end - windowSize;
            double mean = 0.0;
            for (int i = 0; i < windowSize; ++i)
            {
                const auto index = static_cast<std::size_t>((begin + i) % windowSize);
                samples[static_cast<std::size_t>(i)] =
                    ring_[index].load(std::memory_order_relaxed);
                mean += samples[static_cast<std::size_t>(i)];
            }
            mean /= windowSize;

            double power = 0.0;
            for (float& sample : samples)
            {
                sample = static_cast<float>(sample - mean);
                power += static_cast<double>(sample) * sample;
            }
            const double rms = std::sqrt(power / windowSize);
            if (!std::isfinite(rms) || rms < 0.0025)
                return 0.0f;

            const float rate = analysisSampleRate_.load(std::memory_order_acquire);
            if (!std::isfinite(rate) || rate < 8000.0f)
                return 0.0f;

            constexpr int maximumLagCapacity = 400;
            std::array<double, maximumLagCapacity + 1> normalizedDifference {};
            const int minimumLag = std::max(8, static_cast<int>(rate / 1200.0f));
            const int maximumLag = std::min(
                maximumLagCapacity, static_cast<int>(rate / 40.0f));
            if (minimumLag >= maximumLag)
                return 0.0f;

            double cumulativeDifference = 0.0;
            for (int lag = 1; lag <= maximumLag; ++lag)
            {
                double sum = 0.0;
                const int limit = windowSize - lag;
                for (int i = 0; i < limit; ++i)
                {
                    const double delta =
                        samples[static_cast<std::size_t>(i)] -
                        samples[static_cast<std::size_t>(i + lag)];
                    sum += delta * delta;
                }
                cumulativeDifference += sum;
                normalizedDifference[static_cast<std::size_t>(lag)] =
                    cumulativeDifference > 1.0e-15
                        ? sum * lag / cumulativeDifference
                        : 1.0;
            }

            int selectedLag = 0;
            double bestDifference = 1.0;
            int bestLag = minimumLag;
            for (int lag = minimumLag; lag <= maximumLag; ++lag)
            {
                const double value = normalizedDifference[static_cast<std::size_t>(lag)];
                if (value < bestDifference)
                {
                    bestDifference = value;
                    bestLag = lag;
                }
                if (value < 0.16)
                {
                    selectedLag = lag;
                    while (selectedLag < maximumLag &&
                           normalizedDifference[static_cast<std::size_t>(selectedLag + 1)] <
                               normalizedDifference[static_cast<std::size_t>(selectedLag)])
                    {
                        ++selectedLag;
                    }
                    break;
                }
            }

            if (selectedLag == 0)
            {
                if (bestDifference > 0.38)
                    return 0.0f;
                selectedLag = bestLag;
            }

            double refinedLag = selectedLag;
            if (selectedLag > minimumLag && selectedLag < maximumLag)
            {
                const double left = normalizedDifference[static_cast<std::size_t>(selectedLag - 1)];
                const double center = normalizedDifference[static_cast<std::size_t>(selectedLag)];
                const double right = normalizedDifference[static_cast<std::size_t>(selectedLag + 1)];
                const double denominator = left - 2.0 * center + right;
                if (std::abs(denominator) > 1.0e-12)
                    refinedLag += 0.5 * (left - right) / denominator;
            }

            if (!std::isfinite(refinedLag) || refinedLag <= 0.0)
                return 0.0f;
            const double frequency = static_cast<double>(rate) / refinedLag;
            return frequency >= 40.0 && frequency <= 1200.0
                ? static_cast<float>(frequency)
                : 0.0f;
        }

    private:
        void reset() noexcept
        {
            for (auto& sample : ring_)
                sample.store(0.0f, std::memory_order_relaxed);
            writeIndex_.store(0, std::memory_order_relaxed);
            decimationPhase_ = 0;
            decimationSum_ = 0.0f;
            capturing_ = false;
        }

        std::array<std::atomic<float>, windowSize> ring_ {};
        std::atomic<std::uint64_t> writeIndex_ { 0 };
        std::atomic<float> analysisSampleRate_ { 12000.0f };
        std::atomic<bool> enabled_ { false };
        int decimationPhase_ = 0;
        float decimationSum_ = 0.0f;
        bool capturing_ = false;
    };

    class Metronome final
    {
    public:
        void prepare(double sampleRate) noexcept
        {
            sampleRate_ = sampleRate > 0.0 ? sampleRate : 48000.0;
            samplesUntilBeat_ = 0;
            clickSamplesRemaining_ = 0;
            running_ = false;
            beatInBar_ = 0;
        }

        void set(float bpm, float level, bool enabled) noexcept
        {
            bpm_.store(bpm, std::memory_order_relaxed);
            level_.store(level, std::memory_order_relaxed);
            const bool wasEnabled = enabled_.exchange(enabled, std::memory_order_acq_rel);
            if (enabled && !wasEnabled)
                beatCount_.store(0, std::memory_order_release);
        }

        /* Audio thread only. Click is mixed after the rig. */
        void process(float* left, float* right, int numFrames, bool stereo) noexcept
        {
            if (left == nullptr || numFrames <= 0)
                return;

            if (!enabled_.load(std::memory_order_acquire))
            {
                running_ = false;
                samplesUntilBeat_ = 0;
                clickSamplesRemaining_ = 0;
                return;
            }

            const float bpm = bpm_.load(std::memory_order_relaxed);
            const float level = level_.load(std::memory_order_relaxed);
            const int interval = std::max(
                1, static_cast<int>(std::lround(sampleRate_ * 60.0 / bpm)));

            if (!running_)
            {
                running_ = true;
                samplesUntilBeat_ = 0;
                beatInBar_ = 0;
            }
            else if (std::abs(bpm - currentBpm_) > 0.01f)
            {
                samplesUntilBeat_ = std::min(samplesUntilBeat_, interval);
            }
            currentBpm_ = bpm;

            constexpr double twoPi = 6.28318530717958647692;
            for (int i = 0; i < numFrames; ++i)
            {
                if (samplesUntilBeat_ <= 0)
                {
                    clickSamplesRemaining_ = std::max(
                        1, static_cast<int>(sampleRate_ * 0.035));
                    clickAge_ = 0;
                    accentedClick_ = beatInBar_ == 0;
                    beatInBar_ = (beatInBar_ + 1) % 4;
                    beatCount_.fetch_add(1, std::memory_order_relaxed);
                    samplesUntilBeat_ = interval;
                }

                float click = 0.0f;
                if (clickSamplesRemaining_ > 0)
                {
                    const double frequency = accentedClick_ ? 1760.0 : 1320.0;
                    const double time = static_cast<double>(clickAge_) / sampleRate_;
                    const double envelope = std::exp(-time / 0.0075);
                    click = static_cast<float>(
                        std::sin(twoPi * frequency * time) * envelope * level * 0.42);
                    ++clickAge_;
                    --clickSamplesRemaining_;
                }

                left[i] = std::clamp(left[i] + click, -1.0f, 1.0f);
                if (stereo && right != nullptr)
                    right[i] = std::clamp(right[i] + click, -1.0f, 1.0f);
                --samplesUntilBeat_;
            }
        }

        int beatCount() const noexcept
        {
            return static_cast<int>(beatCount_.load(std::memory_order_acquire) & 0x7fffffffU);
        }

    private:
        std::atomic<float> bpm_ { 120.0f };
        std::atomic<float> level_ { 0.25f };
        std::atomic<bool> enabled_ { false };
        std::atomic<std::uint32_t> beatCount_ { 0 };
        double sampleRate_ = 48000.0;
        int samplesUntilBeat_ = 0;
        int clickSamplesRemaining_ = 0;
        int clickAge_ = 0;
        int beatInBar_ = 0;
        float currentBpm_ = 120.0f;
        bool accentedClick_ = false;
        bool running_ = false;
    };
}

#endif /* TC_AUDIO_TOOLS_H */
