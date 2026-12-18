#include "nam/nam_amp.h"

#include "nam/nam_model.h"

#include <array>
#include <atomic>
#include <cmath>
#include <memory>
#include <mutex>
#include <utility>

namespace tc
{
    struct NamAmp::Impl
    {
        struct ModelPair
        {
            std::unique_ptr<NamModel> left;
            std::unique_ptr<NamModel> right;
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
        float inputGain, float outputGain) noexcept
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

        for (int i = 0; i < numFrames; ++i)
        {
            left[i] *= inputGain;
            right[i] *= inputGain;
        }

        if (!pair->left->process(left, left, numFrames)
            || !pair->right->process(right, right, numFrames))
            return false;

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
