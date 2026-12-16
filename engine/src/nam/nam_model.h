/*
 * Tone Conquest — Neural Amp Modeler host.
 *
 * NAM Core is the MIT-licensed reference DSP implementation. Model parsing,
 * allocation, sample-rate preparation and prewarming run on a worker thread.
 * The audio thread only calls a prepared model and exchanges pointers at a
 * block boundary. Replaced models are retired through a bounded SPSC queue
 * and deleted by the worker, never by the audio callback.
 *
 * AudioDSPTools' Lanczos ResamplingContainer is used for fixed-rate models.
 * The wrapper is intentionally mono-in/mono-out, matching the current guitar
 * signal path. Unsupported channel layouts fail closed to the built-in amp.
 */

#ifndef TC_NAM_MODEL_H
#define TC_NAM_MODEL_H

#include <cstddef>

namespace tc
{
    class NamModelHost
    {
    public:
        enum class Status
        {
            unloaded = 0,
            loading = 1,
            loaded = 2,
            error = 3
        };

        NamModelHost();
        ~NamModelHost();

        NamModelHost(const NamModelHost&) = delete;
        NamModelHost& operator=(const NamModelHost&) = delete;

        // Called from prepare(), before the audio callback starts.
        void prepare(double sampleRate, int maxBlockSize);

        // Called from the UI/control thread. Loading is asynchronous.
        bool requestLoad(const char* path);
        void requestUnload();

        // Audio-thread methods. They do not allocate, lock or destroy objects.
        bool hasPendingCommand() const noexcept;
        bool hasActiveModel() const noexcept;
        bool applyPendingCommand() noexcept;
        bool process(const float* input, float* output, int numSamples,
                     float inputTrim, float outputTrim) noexcept;

        int status() const noexcept;
        void copyName(char* destination, int capacity) const noexcept;
        void copyError(char* destination, int capacity) const noexcept;

    private:
        struct Impl;
        Impl* impl;
    };
}

#endif // TC_NAM_MODEL_H
