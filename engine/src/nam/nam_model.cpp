#include "nam/nam_model.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include "get_dsp.h"

// AudioDSPTools' resampler expects iPlug's default block-size constant. The
// engine uses a fixed maximum block and does not link the iPlug framework.
namespace iplug
{
    inline constexpr int DEFAULT_BLOCK_SIZE = 256;
    inline constexpr double PI = 3.14159265358979323846264338327950288;
}
namespace dsp
{
    using iplug::DEFAULT_BLOCK_SIZE;
}
#include "ResamplingContainer.h"

namespace
{
    constexpr double assumedNamSampleRate = 48000.0;
    constexpr std::size_t retiredCapacity = 16;
    constexpr float minimumSampleRate = 8000.0f;
    constexpr float maximumSampleRate = 192000.0f;

    class NamProcessor;

    // A non-null command value that means "remove the current model".
    NamProcessor* const unloadCommand = reinterpret_cast<NamProcessor*>(static_cast<std::uintptr_t>(1));

    class NamProcessor
    {
    public:
        NamProcessor(const std::string& path, double hostSampleRate, int maxBlockSize)
            : model(createModel(path)),
              modelInput(static_cast<std::size_t>(std::max(1, maxBlockSize)), 0.0f),
              modelOutput(static_cast<std::size_t>(std::max(1, maxBlockSize)), 0.0f)
        {
            if (model->NumInputChannels() != 1 || model->NumOutputChannels() != 1)
                throw std::runtime_error("This guitar path currently supports mono-in/mono-out NAM models only.");

            const double reportedRate = model->GetExpectedSampleRate();
            modelSampleRate = std::isfinite(reportedRate) && reportedRate > 0.0
                ? reportedRate : assumedNamSampleRate;

            hostSampleRate = std::clamp(hostSampleRate, static_cast<double>(minimumSampleRate),
                                        static_cast<double>(maximumSampleRate));
            maxBlockSize = std::clamp(maxBlockSize, 1, 256);

            const bool modelAdaptsItsOwnRate = model->SupportsArbitrarySampleRate();
            resample = !modelAdaptsItsOwnRate && std::abs(hostSampleRate - modelSampleRate) > 0.01;

            if (resample)
            {
                resampler = std::make_unique<Resampler>(modelSampleRate);
                resampler->Reset(hostSampleRate, maxBlockSize);
                const int modelBlockSize = std::max(
                    1, static_cast<int>(std::ceil(
                        static_cast<double>(maxBlockSize) * modelSampleRate / hostSampleRate)));
                model->Reset(modelSampleRate, modelBlockSize);
            }
            else
            {
                model->Reset(hostSampleRate, maxBlockSize);
            }

            // Reset/prewarm may allocate; this constructor runs on the worker.
            model->prewarm();

            processFunction = [this](NAM_SAMPLE** input, NAM_SAMPLE** output, int frames)
            {
                model->process(input, output, frames);
            };

            modelInputPointer[0] = modelInput.data();
            modelOutputPointer[0] = modelOutput.data();
            displayName = std::filesystem::path(path).stem().string();
            if (displayName.empty())
                displayName = "NAM Model";
        }

        bool process(const float* input, float* output, int numSamples,
                     float inputTrim, float outputTrim) noexcept
        {
            if (input == nullptr || output == nullptr || numSamples <= 0
                || static_cast<std::size_t>(numSamples) > modelInput.size())
                return false;

            const float inGain = std::pow(10.0f, std::clamp(inputTrim, -24.0f, 24.0f) / 20.0f);
            const float outGain = std::pow(10.0f, std::clamp(outputTrim, -24.0f, 24.0f) / 20.0f);
            for (int i = 0; i < numSamples; ++i)
                modelInput[static_cast<std::size_t>(i)] = input[i] * inGain;

            if (resample)
                resampler->ProcessBlock(modelInputPointer, modelOutputPointer, numSamples, processFunction);
            else
                model->process(modelInputPointer, modelOutputPointer, numSamples);

            for (int i = 0; i < numSamples; ++i)
                output[i] = modelOutput[static_cast<std::size_t>(i)] * outGain;
            return true;
        }

        const std::string& name() const noexcept { return displayName; }

    private:
        using Resampler = dsp::ResamplingContainer<NAM_SAMPLE, 1, 12>;

        static std::unique_ptr<nam::DSP> createModel(const std::string& path)
        {
            nam::DspLoadOptions options;
            options.prewarm = false;
            return nam::get_dsp(std::filesystem::path(path), options);
        }

        std::unique_ptr<nam::DSP> model;
        std::unique_ptr<Resampler> resampler;
        std::vector<NAM_SAMPLE> modelInput;
        std::vector<NAM_SAMPLE> modelOutput;
        NAM_SAMPLE* modelInputPointer[1] {};
        NAM_SAMPLE* modelOutputPointer[1] {};
        std::function<void(NAM_SAMPLE**, NAM_SAMPLE**, int)> processFunction;
        double modelSampleRate = assumedNamSampleRate;
        bool resample = false;
        std::string displayName;
    };
}

struct tc::NamModelHost::Impl
{
    Impl()
        : worker([this] { workerLoop(); })
    {
    }

    ~Impl()
    {
        {
            std::lock_guard<std::mutex> lock(requestMutex);
            stopping = true;
        }
        requestCondition.notify_all();
        if (worker.joinable())
            worker.join();

        auto* waiting = pending.exchange(nullptr, std::memory_order_acq_rel);
        if (waiting != nullptr && waiting != unloadCommand)
            delete static_cast<NamProcessor*>(waiting);

        delete activeModel;
        activeModel = nullptr;
        drainRetired();
    }

    void prepare(double newSampleRate, int newMaxBlockSize)
    {
        const double safeRate = std::clamp(
            std::isfinite(newSampleRate) ? newSampleRate : assumedNamSampleRate,
            static_cast<double>(minimumSampleRate), static_cast<double>(maximumSampleRate));
        const int safeBlockSize = std::clamp(newMaxBlockSize, 1, 256);

        {
            std::lock_guard<std::mutex> lock(requestMutex);
            const bool changed = std::abs(sampleRate - safeRate) > 0.01
                || maxBlockSize != safeBlockSize;
            sampleRate = safeRate;
            maxBlockSize = safeBlockSize;
            if (changed && !requestedPath.empty())
            {
                ++requestGeneration;
                requestPending = true;
                modelStatus.store(static_cast<int>(Status::loading), std::memory_order_release);
            }
        }
        requestCondition.notify_one();
    }

    bool requestLoad(const char* path)
    {
        if (path == nullptr || path[0] == '\0')
            return false;

        const std::string requested(path);
        if (requested.size() > 4096)
            return false;

        {
            std::lock_guard<std::mutex> lock(requestMutex);
            requestedPath = requested;
            ++requestGeneration;
            requestPending = true;
        }
        {
            std::lock_guard<std::mutex> lock(metadataMutex);
            modelError.clear();
        }
        modelStatus.store(static_cast<int>(Status::loading), std::memory_order_release);
        requestCondition.notify_one();
        return true;
    }

    void requestUnload()
    {
        {
            std::lock_guard<std::mutex> lock(requestMutex);
            requestedPath.clear();
            ++requestGeneration;
            requestPending = true;
        }
        modelStatus.store(static_cast<int>(Status::loading), std::memory_order_release);
        requestCondition.notify_one();
    }

    bool hasPendingCommand() const noexcept
    {
        return pending.load(std::memory_order_acquire) != nullptr;
    }

    bool hasActiveModel() const noexcept
    {
        return activeModel != nullptr;
    }

    bool applyPendingCommand() noexcept
    {
        auto* command = pending.load(std::memory_order_acquire);
        if (command == nullptr)
            return false;

        // A model currently in use is retired by the worker. Never delete or
        // release its storage from the audio thread.
        if (activeModel != nullptr && retiredQueueFull())
            return false;

        command = pending.exchange(nullptr, std::memory_order_acq_rel);
        if (command == nullptr)
            return false;

        if (activeModel != nullptr)
        {
            pushRetired(activeModel);
            activeModel = nullptr;
        }

        if (command != unloadCommand)
            activeModel = static_cast<NamProcessor*>(command);
        return true;
    }

    bool process(const float* input, float* output, int numSamples,
                 float inputTrim, float outputTrim) noexcept
    {
        if (activeModel == nullptr)
            return false;
        return activeModel->process(input, output, numSamples, inputTrim, outputTrim);
    }

    int status() const noexcept
    {
        return modelStatus.load(std::memory_order_acquire);
    }

    void copyName(char* destination, int capacity) const noexcept
    {
        copyMetadata(destination, capacity, true);
    }

    void copyError(char* destination, int capacity) const noexcept
    {
        copyMetadata(destination, capacity, false);
    }

private:
    static constexpr std::uint32_t queueCapacity = static_cast<std::uint32_t>(retiredCapacity);

    bool retiredQueueFull() const noexcept
    {
        const auto write = retiredWrite.load(std::memory_order_relaxed);
        const auto read = retiredRead.load(std::memory_order_acquire);
        return write - read >= queueCapacity;
    }

    void pushRetired(NamProcessor* model) noexcept
    {
        const auto write = retiredWrite.load(std::memory_order_relaxed);
        retired[write % queueCapacity] = model;
        retiredWrite.store(write + 1, std::memory_order_release);
    }

    void drainRetired() noexcept
    {
        for (;;)
        {
            const auto read = retiredRead.load(std::memory_order_relaxed);
            const auto write = retiredWrite.load(std::memory_order_acquire);
            if (read == write)
                break;
            auto* model = retired[read % queueCapacity];
            retired[read % queueCapacity] = nullptr;
            retiredRead.store(read + 1, std::memory_order_release);
            delete model;
        }
    }

    void publish(NamProcessor* model) noexcept
    {
        auto* replaced = pending.exchange(model != nullptr ? model : unloadCommand,
                                          std::memory_order_acq_rel);
        if (replaced != nullptr && replaced != unloadCommand)
            delete static_cast<NamProcessor*>(replaced);
    }

    void setMetadata(const std::string& name, const std::string& error)
    {
        std::lock_guard<std::mutex> lock(metadataMutex);
        modelName = name;
        modelError = error;
    }

    void copyMetadata(char* destination, int capacity, bool name) const noexcept
    {
        if (destination == nullptr || capacity <= 0)
            return;

        std::lock_guard<std::mutex> lock(metadataMutex);
        const std::string& value = name ? modelName : modelError;
        const auto count = std::min<std::size_t>(value.size(), static_cast<std::size_t>(capacity - 1));
        std::memcpy(destination, value.data(), count);
        destination[count] = '\0';
    }

    void workerLoop()
    {
        for (;;)
        {
            drainRetired();

            std::string path;
            std::uint64_t generation = 0;
            double currentRate = assumedNamSampleRate;
            int currentBlockSize = 256;

            {
                std::unique_lock<std::mutex> lock(requestMutex);
                requestCondition.wait_for(lock, std::chrono::milliseconds(12),
                    [this] { return stopping || requestPending; });
                if (stopping)
                    break;
                if (!requestPending)
                    continue;

                path = requestedPath;
                generation = requestGeneration;
                currentRate = sampleRate;
                currentBlockSize = maxBlockSize;
                requestPending = false;
            }

            if (path.empty())
            {
                publish(nullptr);
                setMetadata("", "");
                modelStatus.store(static_cast<int>(Status::unloaded), std::memory_order_release);
                continue;
            }

            try
            {
                auto candidate = std::make_unique<NamProcessor>(path, currentRate, currentBlockSize);
                bool superseded = false;
                {
                    std::lock_guard<std::mutex> lock(requestMutex);
                    superseded = generation != requestGeneration || stopping;
                }

                if (superseded)
                    continue;

                const std::string name = candidate->name();
                publish(candidate.release());
                setMetadata(name, "");
                modelStatus.store(static_cast<int>(Status::loaded), std::memory_order_release);
            }
            catch (const std::exception& error)
            {
                bool superseded = false;
                {
                    std::lock_guard<std::mutex> lock(requestMutex);
                    superseded = generation != requestGeneration || stopping;
                }
                if (!superseded)
                {
                    publish(nullptr);
                    setMetadata("", error.what());
                    modelStatus.store(static_cast<int>(Status::error), std::memory_order_release);
                }
            }
            catch (...)
            {
                bool superseded = false;
                {
                    std::lock_guard<std::mutex> lock(requestMutex);
                    superseded = generation != requestGeneration || stopping;
                }
                if (!superseded)
                {
                    publish(nullptr);
                    setMetadata("", "The NAM model could not be loaded.");
                    modelStatus.store(static_cast<int>(Status::error), std::memory_order_release);
                }
            }
        }

        drainRetired();
    }

    mutable std::mutex metadataMutex;
    std::string modelName;
    std::string modelError;

    std::mutex requestMutex;
    std::condition_variable requestCondition;
    std::string requestedPath;
    std::uint64_t requestGeneration = 0;
    bool requestPending = false;
    bool stopping = false;
    double sampleRate = assumedNamSampleRate;
    int maxBlockSize = 256;

    std::thread worker;
    std::atomic<int> modelStatus { static_cast<int>(Status::unloaded) };
    std::atomic<NamProcessor*> pending { nullptr };
    NamProcessor* activeModel = nullptr; // Audio-thread owned.

    // Single producer: audio callback. Single consumer: model worker.
    std::array<NamProcessor*, retiredCapacity> retired {};
    std::atomic<std::uint32_t> retiredWrite { 0 };
    std::atomic<std::uint32_t> retiredRead { 0 };
};

tc::NamModelHost::NamModelHost()
    : impl(new Impl())
{
}

tc::NamModelHost::~NamModelHost()
{
    delete impl;
    impl = nullptr;
}

void tc::NamModelHost::prepare(double sampleRate, int maxBlockSize)
{
    impl->prepare(sampleRate, maxBlockSize);
}

bool tc::NamModelHost::requestLoad(const char* path)
{
    return impl->requestLoad(path);
}

void tc::NamModelHost::requestUnload()
{
    impl->requestUnload();
}

bool tc::NamModelHost::hasPendingCommand() const noexcept
{
    return impl->hasPendingCommand();
}

bool tc::NamModelHost::hasActiveModel() const noexcept
{
    return impl->hasActiveModel();
}

bool tc::NamModelHost::applyPendingCommand() noexcept
{
    return impl->applyPendingCommand();
}

bool tc::NamModelHost::process(const float* input, float* output, int numSamples,
                               float inputTrim, float outputTrim) noexcept
{
    return impl->process(input, output, numSamples, inputTrim, outputTrim);
}

int tc::NamModelHost::status() const noexcept
{
    return impl->status();
}

void tc::NamModelHost::copyName(char* destination, int capacity) const noexcept
{
    impl->copyName(destination, capacity);
}

void tc::NamModelHost::copyError(char* destination, int capacity) const noexcept
{
    impl->copyError(destination, capacity);
}
