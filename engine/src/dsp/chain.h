/* Tone Conquest engine — the tone chain.
 *
 * The chain order is fixed by the design:
 *
 *   test tone -> input gain -> gate -> optical compressor -> vintage compressor
 *             -> VCA compressor -> Tube compressor -> Digital compressor
 *             -> Utility / Adaptive / Sidechain gate alternatives (selectable)
 *             -> optical compressor ... -> drive -> amp -> cab
 *             -> studio compressor -> EQ -> delay -> reverb -> out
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

#include <filesystem>
#include <memory>

namespace tc
{
    class ToneChain
    {
    public:
        /* The largest block the chain accepts. The engine cuts longer device
         * buffers into pieces of this size. */
        static constexpr int maxBlockSize = 256;

        /* Number of native processing blocks (one entry per Block value). */
        static constexpr int blockCount = 90;

        /* Every native processing stage has an independent bypass. The host
         * test compares renders with a stage active and bypassed. */
        enum class Block
        {
            inputGain,
            gate,
            compressor,
            vintageCompressor,
            drive,
            amp,
            cab,
            studioCompressor,
            eq,
            delay,
            reverb,
            vcaCompressor, // Appended to preserve bypass IDs 0..10.
            tubeCompressor, // Appended to preserve bypass IDs 0..11.
            digitalCompressor, // Appended to preserve bypass IDs 0..12.
            utilityGate,       // Appended to preserve bypass IDs 0..13.
            adaptiveGate,      // Appended to preserve bypass IDs 0..14.
            sidechainGate,     // Appended to preserve bypass IDs 0..15.
            gritAmp,           // Appended to preserve bypass IDs 0..16.
            odAmp,             // Appended to preserve bypass IDs 0..17.
            leadAmp,           // Appended to preserve bypass IDs 0..18.
            chimeCab,          // Appended to preserve bypass IDs 0..19.
            americanCab,       // Appended to preserve bypass IDs 0..20.
            britishCab,         // Appended to preserve bypass IDs 0..21.
            goldDrive,          // Appended to preserve bypass IDs 0..22.
            timmyDrive,         // Appended to preserve bypass IDs 0..23.
            ratDrive,           // Appended to preserve bypass IDs 0..24.
            vintageFuzzDrive,   // Appended to preserve bypass IDs 0..25.
            sustainFuzzDrive,   // Appended to preserve bypass IDs 0..26.
            cleanBoosterDrive,    // Appended to preserve bypass IDs 0..27.
            dynamicEq,            // Appended to preserve bypass IDs 0..28.
            toneStackEq,          // Appended to preserve bypass IDs 0..29.
            vintageEq,            // Appended to preserve bypass IDs 0..30.
            reverbHall,           // Appended to preserve bypass IDs 0..31.
            reverbPlate,          // Appended to preserve bypass IDs 0..32.
            reverbSpring,         // Appended to preserve bypass IDs 0..33.
            reverbShimmer,        // Appended to preserve bypass IDs 0..34.
            reverbCloud,          // Appended to preserve bypass IDs 0..35.
            reverbBloom,          // Appended to preserve bypass IDs 0..36.
            analogDelay,          // Appended to preserve bypass IDs 0..37.
            tapeDelay,            // Appended to preserve bypass IDs 0..38.
            dualDelay,            // Appended to preserve bypass IDs 0..39.
            slapbackDelay,         // Appended to preserve bypass IDs 0..40.
            stereoChorus,          // Appended to preserve bypass IDs 0..41.
            flanger,               // Appended to preserve bypass IDs 0..42.
            phaser,                // Appended to preserve bypass IDs 0..43.
            tremolo,               // Appended to preserve bypass IDs 0..44.
            vibrato,               // Appended to preserve bypass IDs 0..45.
            octaver,               // Appended to preserve bypass IDs 0..46.
            pitchShifter,          // Appended to preserve bypass IDs 0..47.
            whammy,                // Appended to preserve bypass IDs 0..48.
            output,                // Native output router.
            routeSplit,            // Native splitter.
            routeStereo,           // Native stereo mixer.
            routeParallel,         // Native parallel blend.
            routeSingle,           // Native single lane.
            routeSend,             // Native send/return loop.
            routeMulti,            // Native multi output.
            fxLoop,                // Native FX loop.
            send,                  // Native send.
            returnIn,              // Native return.
            sidechain,             // Native sidechain.
            volume,                // Native volume utility.
            gain,                  // Native gain utility.
            phaseDoctor,           // Native phase doctor.
            blend,                 // Native blend utility.
            doubler,               // Native doubler utility.
            namAmp,                 // Independent Neural Amp Modeler stage.
            orangeCab,              // Appended to preserve bypass IDs 0..66.
            cryBabyWah,             // Appended to preserve bypass IDs 0..67.
            autoWah,                // Appended to preserve bypass IDs 0..68.
            envelopeFilter,         // Appended to preserve bypass IDs 0..69.
            attackDecay,            // Appended to preserve bypass IDs 0..70.
            bluesDriver,            // Appended to preserve bypass IDs 0..71.
            bluesBreaker,           // Appended to preserve bypass IDs 0..72.
            ocdDrive,               // Appended to preserve bypass IDs 0..73.
            classicDistortion,      // Appended to preserve bypass IDs 0..74.
            ampInABox,              // Appended to preserve bypass IDs 0..75.
            gatedFuzz,              // Appended to preserve bypass IDs 0..76.
            modernUnivibe,          // Appended to preserve bypass IDs 0..77.
            dimensionChorus,        // Appended to preserve bypass IDs 0..78.
            rotarySpeaker,          // Appended to preserve bypass IDs 0..79.
            harmonicTremolo,        // Appended to preserve bypass IDs 0..80.
            dropTuning,             // Appended to preserve bypass IDs 0..81.
            polyOctave,             // Appended to preserve bypass IDs 0..82.
            reverseDelay,           // Appended to preserve bypass IDs 0..83.
            granularDelay,          // Appended to preserve bypass IDs 0..84.
            roomReverb,             // Appended to preserve bypass IDs 0..85.
            ambientSwell,           // Appended to preserve bypass IDs 0..86.
            particleReverb,         // Appended to preserve bypass IDs 0..87.
            freezeSustain           // Appended to preserve bypass IDs 0..88.
        };

        ToneChain();
        ~ToneChain();

        ToneChain (const ToneChain&) = delete;
        ToneChain& operator= (const ToneChain&) = delete;

        /* Allocates every buffer and builds the cab impulse. Call before the
         * audio callback is added, and again when the device changes. */
        void prepare (double sampleRate, int blockSize);

        void reset();

        /* UI-thread commands are published atomically and consumed by the
         * audio callback. No locks or allocations occur in process(). */
        void setBypass (Block block, bool shouldBypass);
        void setParameter (int parameter, float value);

        /* Sets the order in which the native blocks process audio. Pass each
         * block at most once; any block not in order is appended in its default
         * position. Safe to call from the UI thread while process() runs. */
        void setBlockOrder (const Block* order, int count);

        /* Grid order preserves all eight physical slots, including empty
         * positions, so split taps can occur at the exact column boundary. */
        void setGridOrder (const int* slots, int columns);

        /* Processes a grid segment in-place. The first main segment initializes
         * the audio buffer from source (or the test tone); later segments continue
         * the same buffer. Parameter smoothing and telemetry are finalized only
         * on the requested segment boundaries. */
        void processGridSegment (const float* source, float* left, float* right,
                                 int numSamples, int startColumn, int endColumn,
                                 bool initializeInput, bool updateParameters,
                                 bool publishTelemetry);

        /* Load a Neural Amp Modeler model for the dedicated NAM stage. Loading and
         * prewarming happen off the audio thread; the audio callback adopts the
         * completed model at its next block boundary. 0 means success. */
        int loadNamModel (const std::filesystem::path& path, double sampleRate);
        int unloadNamModel();
        void activatePendingNamModel();
        bool isNamModelLoaded() const;

        /* Load a .wav impulse response for the native cab block. The file is
         * mixed to mono, trimmed, resampled to sampleRate, length-limited and
         * normalised on the caller thread; the callback adopts it at its next
         * block boundary. 0 success, 1 invalid path, 2 load failure, 3 busy. */
        int loadImpulseResponse (const std::filesystem::path& path, double sampleRate);
        int unloadImpulseResponse();
        void activatePendingImpulseResponse();
        bool isImpulseResponseLoaded() const;

        static constexpr int parameterCount = 533;

        /* Processes numSamples (at most maxBlockSize).
         *
         * source is one block of the guitar input, mono. Pass nullptr when the
         * device has no input: the chain then plays its built-in test tone, so
         * Start makes sound with no guitar plugged in.
         *
         * left and right must be valid and hold numSamples floats each. */
        void process (const float* source, float* left, float* right, int numSamples);

        /* Highest sample seen since the last call, 0 to 1. */
        float takePeakLevel();

        /* Current gate gain reduction in dB, from 0 to 80. */
        float gateGainReductionDb();

        /* Current block's maximum Studio Compressor gain reduction in dB. */
        float takeStudioGainReductionDb();

        /* Current block's maximum gain reduction in dB for each compressor. */
        float takeOpticalGainReductionDb();
        float takeVintageGainReductionDb();
        float takeVcaGainReductionDb();
        float takeTubeGainReductionDb();
        float takeDigitalGainReductionDb();

    private:
        struct Impl;
        std::unique_ptr<Impl> impl;
    };

    /* Processes one split-capable signal path. Row 0 is the main lane and
     * row 1 is the parallel lane. The splitter and mixer positions are
     * movable column boundaries. Every row can choose Out 1 (0) or Out 2 (1)
     * independently. */
    class GridRouter
    {
    public:
        static constexpr int rowCount = 2;
        static constexpr int columnCount = 8;

        GridRouter();
        ~GridRouter();

        GridRouter (const GridRouter&) = delete;
        GridRouter& operator= (const GridRouter&) = delete;

        void prepare (double sampleRate, int blockSize);
        void reset();
        void setParameter (int parameter, float value);
        void setBypass (ToneChain::Block block, bool shouldBypass);

        /* slots holds rowCount * columnCount native block IDs, -1 for empty.
         * outputs holds rowCount route IDs: 0 for Out 1, 1 for Out 2. */
        void setGrid (const int* slots, const int* outputs, int rows, int columns);

        /* Mixer controls for the two row pairs: rows 0/1 and rows 2/3.
         * levels and pans hold rowCount normalized values (0..100). Pan is a
         * true stereo control: 0 is hard left, 50 is centered (equal power on
         * both channels), and 100 is hard right. It scales the row's stereo
         * signal and is independent of the row's output route. outputLevels
         * holds rowCount / 2 normalized pair output levels (50 is unity, 100 is
         * +6 dB, 0 mutes the pair). separateB, phaseB and mute hold rowCount / 2
         * flags for Path B's own output route, Path B polarity inversion, and
         * muting the whole pair. */
        void setMixer (const float* levels, const float* pans,
                       const int* separateB, const int* phaseB,
                       const int* mute, const float* outputLevels, int pairs);

        /* Splitter controls for each row pair. splitColumns holds the column
         * boundary where Path B starts (0..7); mixColumns holds the boundary
         * where Path B merges back (1..8, greater than splitColumn). types
         * selects Balance (0), A/B (1), or Crossover (2). stereo, mode and
         * mute are flags: stereo sends left to A and right to B; mode swaps
         * the crossover bands; mute silences the whole splitter path. balances,
         * levelA, levelB and frequencies hold normalized values (0..100). */
        void setSplitter (const int* splitColumns, const int* mixColumns,
                          const int* types, const int* stereo, const int* mode,
                          const int* mute, const float* balances,
                          const float* levelA, const float* levelB,
                          const float* frequencies, int pairs);

        /* Applies one NAM model independently to every grid row that contains
         * the dedicated native NAM Amp block. Rows keep independent recurrent state. */
        int loadNamModel (const std::filesystem::path& path, double sampleRate);
        int unloadNamModel();
        void activatePendingNamModel();
        bool isNamModelLoaded() const;

        int loadImpulseResponse (const std::filesystem::path& path, double sampleRate);
        int unloadImpulseResponse();
        void activatePendingImpulseResponse();
        bool isImpulseResponseLoaded() const;

        void process (const float* source, float* left, float* right, int numSamples);

        float takePeakLevel();
        float takeStudioGainReductionDb();
        float takeOpticalGainReductionDb();
        float takeVintageGainReductionDb();
        float takeVcaGainReductionDb();
        float takeTubeGainReductionDb();
        float takeDigitalGainReductionDb();
        float gateGainReductionDb();

    private:
        struct Impl;
        std::unique_ptr<Impl> impl;
    };
}

#endif /* TC_CHAIN_H */
