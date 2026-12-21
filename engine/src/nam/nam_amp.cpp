#include "nam/nam_amp.h"

#include "nam/nam_model.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <memory>
#include <mutex>
#include <utility>

namespace tc
{
    namespace
    {
        constexpr double pi = 3.14159265358979323846;
        constexpr double butterworthQ = 0.7071067811865476;

        /* Transposed direct-form II biquad. Coefficients are updated once per
         * audio block; filter state remains owned by the audio thread. */
        struct Biquad
        {
            float b0 = 1.0f, b1 = 0.0f, b2 = 0.0f;
            float a1 = 0.0f, a2 = 0.0f;
            float z1 = 0.0f, z2 = 0.0f;

            void set(double nb0, double nb1, double nb2,
                     double a0, double na1, double na2) noexcept
            {
                if (!std::isfinite(a0) || std::abs(a0) < 1.0e-12)
                    return;
                const double inverseA0 = 1.0 / a0;
                b0 = static_cast<float>(nb0 * inverseA0);
                b1 = static_cast<float>(nb1 * inverseA0);
                b2 = static_cast<float>(nb2 * inverseA0);
                a1 = static_cast<float>(na1 * inverseA0);
                a2 = static_cast<float>(na2 * inverseA0);
            }

            void lowPass(double sampleRate, double frequency, double q) noexcept
            {
                const double w0 = 2.0 * pi * frequency / sampleRate;
                const double cosine = std::cos(w0);
                const double alpha = std::sin(w0) / (2.0 * q);
                set((1.0 - cosine) * 0.5, 1.0 - cosine,
                    (1.0 - cosine) * 0.5, 1.0 + alpha,
                    -2.0 * cosine, 1.0 - alpha);
            }

            void highPass(double sampleRate, double frequency, double q) noexcept
            {
                const double w0 = 2.0 * pi * frequency / sampleRate;
                const double cosine = std::cos(w0);
                const double alpha = std::sin(w0) / (2.0 * q);
                set((1.0 + cosine) * 0.5, -(1.0 + cosine),
                    (1.0 + cosine) * 0.5, 1.0 + alpha,
                    -2.0 * cosine, 1.0 - alpha);
            }

            void peaking(double sampleRate, double frequency, double q,
                         double gainDb) noexcept
            {
                const double a = std::pow(10.0, gainDb / 40.0);
                const double w0 = 2.0 * pi * frequency / sampleRate;
                const double cosine = std::cos(w0);
                const double alpha = std::sin(w0) / (2.0 * q);
                set(1.0 + alpha * a, -2.0 * cosine, 1.0 - alpha * a,
                    1.0 + alpha / a, -2.0 * cosine, 1.0 - alpha / a);
            }

            void lowShelf(double sampleRate, double frequency, double gainDb) noexcept
            {
                constexpr double slope = 1.0;
                const double a = std::pow(10.0, gainDb / 40.0);
                const double w0 = 2.0 * pi * frequency / sampleRate;
                const double cosine = std::cos(w0);
                const double sine = std::sin(w0);
                const double alpha = sine * 0.5
                    * std::sqrt((a + 1.0 / a) * (1.0 / slope - 1.0) + 2.0);
                const double beta = 2.0 * std::sqrt(a) * alpha;
                set(a * ((a + 1.0) - (a - 1.0) * cosine + beta),
                    2.0 * a * ((a - 1.0) - (a + 1.0) * cosine),
                    a * ((a + 1.0) - (a - 1.0) * cosine - beta),
                    (a + 1.0) + (a - 1.0) * cosine + beta,
                    -2.0 * ((a - 1.0) + (a + 1.0) * cosine),
                    (a + 1.0) + (a - 1.0) * cosine - beta);
            }

            void highShelf(double sampleRate, double frequency, double gainDb) noexcept
            {
                constexpr double slope = 1.0;
                const double a = std::pow(10.0, gainDb / 40.0);
                const double w0 = 2.0 * pi * frequency / sampleRate;
                const double cosine = std::cos(w0);
                const double sine = std::sin(w0);
                const double alpha = sine * 0.5
                    * std::sqrt((a + 1.0 / a) * (1.0 / slope - 1.0) + 2.0);
                const double beta = 2.0 * std::sqrt(a) * alpha;
                set(a * ((a + 1.0) + (a - 1.0) * cosine + beta),
                    -2.0 * a * ((a - 1.0) + (a + 1.0) * cosine),
                    a * ((a + 1.0) + (a - 1.0) * cosine - beta),
                    (a + 1.0) - (a - 1.0) * cosine + beta,
                    2.0 * ((a - 1.0) - (a + 1.0) * cosine),
                    (a + 1.0) - (a - 1.0) * cosine - beta);
            }

            void process(float* samples, int count) noexcept
            {
                for (int i = 0; i < count; ++i)
                {
                    const float input = samples[i];
                    const float output = b0 * input + z1;
                    z1 = b1 * input - a1 * output + z2;
                    z2 = b2 * input - a2 * output;
                    samples[i] = output;
                }
            }
        };

        struct ChannelFilters
        {
            Biquad lowCut;
            Biquad bass;
            Biquad mid;
            Biquad treble;
            Biquad highCut;

            void configure(double sampleRate, double lowCutHz, double highCutHz,
                           double bassDb, double midDb, double trebleDb) noexcept
            {
                const double maximumFrequency = std::max(100.0, sampleRate * 0.45);
                const double low = std::clamp(lowCutHz, 20.0,
                                               std::min(500.0, maximumFrequency));
                const double high = std::clamp(highCutHz, 2000.0,
                                                std::min(20000.0, maximumFrequency));
                lowCut.highPass(sampleRate, low, butterworthQ);
                bass.lowShelf(sampleRate, 120.0, bassDb);
                mid.peaking(sampleRate, 800.0, 0.8, midDb);
                treble.highShelf(sampleRate, 4000.0, trebleDb);
                highCut.lowPass(sampleRate, std::max(20.0, high), butterworthQ);
            }

            void process(float* samples, int count) noexcept
            {
                lowCut.process(samples, count);
                bass.process(samples, count);
                mid.process(samples, count);
                treble.process(samples, count);
                highCut.process(samples, count);
            }
        };
    }

    struct NamAmp::Impl
    {
        struct ModelPair
        {
            std::unique_ptr<NamModel> left;
            std::unique_ptr<NamModel> right;
            double sampleRate = 48000.0;
        };

        /* Only the control thread writes the inactive slot. The audio thread
         * reads only the slot selected by activeSlot. There is one device audio
         * callback, so model replacement never allocates or destroys in process(). */
        std::array<std::unique_ptr<ModelPair>, 2> slots;
        std::atomic<int> activeSlot { 0 };
        std::atomic<int> pendingSlot { -1 };
        std::atomic<bool> loaded { false };
        std::mutex controlMutex;
        std::filesystem::path modelPath;
        double sampleRate = 0.0;
        std::array<ChannelFilters, 2> filters;
    };

    NamAmp::NamAmp() : impl_(std::make_unique<Impl>()) {}
    NamAmp::~NamAmp() = default;

    int NamAmp::load(
        const std::filesystem::path& path,
        double sampleRate,
        int maxBlockSize)
    {
        if (path.empty() || !std::isfinite(sampleRate) || sampleRate <= 0.0
            || maxBlockSize <= 0 || maxBlockSize > NamModel::maxBlockSize)
            return 1;

        const std::lock_guard<std::mutex> lock(impl_->controlMutex);

        if (impl_->loaded.load(std::memory_order_acquire)
            && impl_->modelPath == path
            && std::abs(impl_->sampleRate - sampleRate) < 0.5)
            return 0;

        if (impl_->pendingSlot.load(std::memory_order_acquire) >= 0)
            return 3;

        try
        {
            auto candidate = std::make_unique<Impl::ModelPair>();
            candidate->left = NamModel::load(path, sampleRate, maxBlockSize);
            candidate->right = NamModel::load(path, sampleRate, maxBlockSize);
            candidate->sampleRate = sampleRate;

            const int target = 1 - impl_->activeSlot.load(std::memory_order_acquire);
            /* This is the inactive slot. It is never touched by process(). */
            impl_->slots[(size_t) target] = std::move(candidate);
            impl_->modelPath = path;
            impl_->sampleRate = sampleRate;
            impl_->loaded.store(true, std::memory_order_release);
            impl_->pendingSlot.store(target, std::memory_order_release);
            return 0;
        }
        catch (...)
        {
            /* Leave the previously active model untouched on any load error. */
            return 2;
        }
    }

    int NamAmp::unload()
    {
        const std::lock_guard<std::mutex> lock(impl_->controlMutex);
        if (impl_->pendingSlot.load(std::memory_order_acquire) >= 0)
            return 3;

        if (!impl_->loaded.load(std::memory_order_acquire))
            return 0;

        const int target = 1 - impl_->activeSlot.load(std::memory_order_acquire);
        impl_->slots[(size_t) target].reset();
        impl_->modelPath.clear();
        impl_->sampleRate = 0.0;
        impl_->loaded.store(false, std::memory_order_release);
        impl_->pendingSlot.store(target, std::memory_order_release);
        return 0;
    }

    bool NamAmp::process(
        float* left, float* right, int numFrames,
        float inputGainDb, float bassDb, float midDb, float trebleDb,
        float lowCutHz, float highCutHz, float volumeDb) noexcept
    {
        if (left == nullptr || right == nullptr || numFrames <= 0)
            return false;

        const int pending = impl_->pendingSlot.load(std::memory_order_acquire);
        if (pending >= 0)
        {
            /* Publish the new slot before clearing pending. Control-thread
             * loaders treat a non-negative pending slot as a busy swap. */
            impl_->activeSlot.store(pending, std::memory_order_release);
            int expected = pending;
            impl_->pendingSlot.compare_exchange_strong(
                expected, -1, std::memory_order_acq_rel, std::memory_order_acquire);
        }

        const int active = impl_->activeSlot.load(std::memory_order_acquire);
        auto* pair = impl_->slots[(size_t) active].get();
        if (pair == nullptr || pair->left == nullptr || pair->right == nullptr)
            return false;

        const double rate = pair->sampleRate > 0.0 ? pair->sampleRate : 48000.0;
        const float inputGain = static_cast<float>(
            std::pow(10.0, std::clamp(static_cast<double>(inputGainDb), -12.0, 12.0) / 20.0));
        const float outputGain = static_cast<float>(
            std::pow(10.0, std::clamp(static_cast<double>(volumeDb), -18.0, 12.0) / 20.0));

        /* Input trim is deliberately before the capture so it changes how hard
         * the trained model is driven, rather than acting as a post gain. */
        for (int i = 0; i < numFrames; ++i)
        {
            left[i] *= inputGain;
            right[i] *= inputGain;
        }

        if (!pair->left->process(left, left, numFrames)
            || !pair->right->process(right, right, numFrames))
            return false;

        /* These are additional tone-shaping controls after the captured amp
         * and cabinet. They do not expose or infer the physical source amp,
         * cabinet, speaker, or microphone controls used for the capture. */
        for (auto& channel : impl_->filters)
            channel.configure(rate, lowCutHz, highCutHz, bassDb, midDb, trebleDb);
        impl_->filters[0].process(left, numFrames);
        impl_->filters[1].process(right, numFrames);

        for (int i = 0; i < numFrames; ++i)
        {
            left[i] *= outputGain;
            right[i] *= outputGain;
        }
        return true;
    }

    void NamAmp::activatePending()
    {
        const std::lock_guard<std::mutex> lock(impl_->controlMutex);
        const int pending = impl_->pendingSlot.exchange(-1, std::memory_order_acq_rel);
        if (pending >= 0)
            impl_->activeSlot.store(pending, std::memory_order_release);
    }

    bool NamAmp::isLoaded() const noexcept
    {
        return impl_->loaded.load(std::memory_order_acquire);
    }
}
