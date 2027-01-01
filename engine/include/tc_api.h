/* Tone Conquest engine — C interface.
 *
 * This is the only surface the Flutter app talks to. It is plain C so the
 * platform channel can call it without knowing C++.
 *
 * Every function here is safe to call from the UI thread unless the comment
 * says otherwise.
 */

#ifndef TC_API_H
#define TC_API_H

#ifdef __cplusplus
extern "C" {
#endif

#define TC_API_VERSION 30

/* Engine sample rate and the frame count of one block. Fixed by design. */
#define TC_SAMPLE_RATE 48000
#define TC_DEFAULT_BLOCK 256

/* Return the engine version as "major.minor.patch". Static string, do not free. */
const char* tc_engine_version(void);

/* Return TC_API_VERSION. The app checks this at startup. */
int tc_api_version(void);

/* Start and stop the engine.
 *
 * Start opens the default output device and runs the audio callback. The
 * callback writes silence until the DSP chain arrives. Returns 0 on success,
 * non-zero on failure (for example on a machine with no audio device).
 * Start on a running engine and stop on a stopped engine also return 0. */
int tc_engine_start(void);

/* Start with the output alone, no input. The chain plays its built-in test
 * tone. Use this when the device input cannot be opened, for example when the
 * user has refused the record permission. Returns 0 on success. */
int tc_engine_start_output_only(void);

int tc_engine_stop(void);

/* 1 when the engine is running, 0 when it is not. */
int tc_engine_is_running(void);

/* Name of the open audio device, or "" when the engine is stopped.
 * Static string, do not free. It stays valid until the next start or stop. */
const char* tc_engine_audio_device_name(void);

/* One audio device in the list. id is positive and stable while the device
 * is present. name is the device name for display and for opening. */
typedef struct TcAudioDeviceInfo
{
    int id;
    int is_usb;
    char name[128];
} TcAudioDeviceInfo;

/* List audio devices for one direction: is_input 1 for inputs, 0 for outputs.
 * Writes at most max_count entries and returns how many were written. If
 * devices is null, returns the total count without writing. Returns -1 for an
 * invalid is_input. The catalog is read fresh from the platform each call, so
 * a USB device that was just plugged in appears here. */
int tc_engine_list_audio_devices(int is_input, TcAudioDeviceInfo* devices, int max_count);

/* Pin the input and output devices by id, or pass -1 for automatic selection.
 * Automatic selection prefers a USB interface, then the system default. If the
 * engine is running, it reopens the audio device when the active selection
 * changes. Returns 0 on success. Returns 1 for an unknown device id or when
 * reopening the audio device fails. */
int tc_engine_set_audio_device_ids(int input_id, int output_id);

/* The pinned device ids, or -1 when selection is automatic. */
int tc_engine_audio_input_device_id(void);
int tc_engine_audio_output_device_id(void);

/* Re-scan the device list after a plug or unplug. If the engine is running and
 * the chosen devices changed, it reopens the audio device with the new choice.
 * Returns 1 when the device was reopened, 0 when nothing changed or the engine
 * is stopped, and -1 when reopening failed. */
int tc_engine_refresh_audio_devices(void);

/* Sample rate of the open device in Hz, or 0 when the engine is stopped. */
int tc_engine_audio_sample_rate(void);

/* Audio buffer modes. JUCE's Oboe backend opens float low-latency streams and
 * clamps the request to the buffer sizes the device reports (whole bursts).
 *   0 low latency: smallest buffer (1 burst)
 *   1 balanced: 2 bursts (default)
 *   2 safe: 4 bursts
 *   3 glitch fix: largest buffer the device offers
 * Changing the mode while the engine runs reopens the audio device. Returns 0
 * on success and 1 for an invalid mode or a failed reopen. */
#define TC_AUDIO_BUFFER_LOW_LATENCY 0
#define TC_AUDIO_BUFFER_BALANCED 1
#define TC_AUDIO_BUFFER_SAFE 2
#define TC_AUDIO_BUFFER_GLITCH_FIX 3
int tc_engine_set_audio_buffer_mode(int mode);
int tc_engine_audio_buffer_mode(void);

/* Actual buffer size in frames of the open device, or 0 when stopped. */
int tc_engine_audio_buffer_size(void);

/* Request a specific device buffer size in frames for latency measurement.
 * 128 or 256 are the usual targets. The device picks the closest size it
 * offers; read tc_engine_audio_buffer_size for the actual value. Pass 0 to go
 * back to the buffer mode choice. Changing this while the engine runs reopens
 * the audio device. Returns 0 on success, 1 for an invalid request or a failed
 * reopen. */
int tc_engine_set_audio_buffer_frames(int frames);

/* Round-trip latency loopback probe for real interfaces. Wire an output back
 * to an input, start the engine with input, then arm the probe. The engine
 * plays one short chirp and captures the input for up to one second. Poll
 * tc_engine_loopback_status: 0 idle, 1 armed, 2 capturing, 3 done, 4 no signal.
 * When status is 3, tc_engine_loopback_result returns 0 and writes the lag in
 * frames and the latency in milliseconds. It returns 1 while still capturing,
 * and 2 when no loopback chirp was detected. Cancel returns the probe to idle. */
int tc_engine_loopback_start(void);
int tc_engine_loopback_status(void);
int tc_engine_loopback_result(double* latency_ms, int* lag_samples);
int tc_engine_loopback_cancel(void);

/* Switch to the largest device buffer to stop dropouts. Returns 0 on success. */
int tc_engine_fix_audio_glitches(void);

/* Number of input channels feeding the chain. 1 or more means the guitar goes
 * through the device. 0 means the device has no input, so the chain plays its
 * built-in test tone. 0 when the engine is stopped. */
int tc_engine_input_channels(void);

/* Which input channel feeds the chain, 0 and up. -1 when the engine is stopped
 * or the device has no input.
 *
 * By default the engine follows the loudest input, so a guitar on either input
 * of a USB interface is heard. */
int tc_engine_input_channel(void);

/* Pin the input channel, 0 and up, or pass -1 to follow the loudest input
 * again. A channel the device does not have leaves the chain without input.
 * Call from the UI thread. Returns 0 on success. */
int tc_engine_set_input_channel(int channel);

/* Enable tuner capture on the selected guitar input before the DSP chain.
 * Pitch analysis is performed by the caller when frequency is read. */
int tc_engine_set_tuner_enabled(int enabled);
float tc_engine_tuner_frequency_hz(void);

/* Silence the processed output while tuner capture is enabled. Pitch analysis
 * keeps running on the raw input and the audio engine stays active. muted must
 * be 0 or 1. Output returns as soon as the tuner is disabled. */
int tc_engine_set_tuner_output_muted(int muted);

/* Independent output metronome. BPM is 40..240, level is 0..1.
 * The click is mixed after the rig. enabled must be 0 or 1. */
int tc_engine_set_metronome(float bpm, float level, int enabled);
int tc_engine_metronome_beat_count(void);

/* Seventeen native bypass IDs. Existing IDs 0..13 are unchanged; IDs 14..16
 * are Utility, Adaptive, and Sidechain Gate alternatives for the Gate slot. */
int tc_engine_set_bypass(int block, int bypassed);

/* Set several native bypass IDs at once. blocks holds count native bypass IDs
 * and bypassed holds matching 0/1 flags. This is the fast path used when a
 * stomp switch toggles several effects. Returns 0 on success. */
int tc_engine_set_bypass_states(const int* blocks, const int* bypassed, int count);

/* Number of native DSP blocks in a chain order. */
#define TC_BLOCK_COUNT 68

/* Set the order in which the native blocks process audio. blocks holds
 * TC_BLOCK_COUNT block IDs (0..67), each exactly once. The order takes effect
 * on the next audio callback. Call from the UI thread. Returns 0 on success. */
int tc_engine_set_chain_order(const int* blocks, int count);

/* Number of rows and columns in the rig grid. */
#define TC_GRID_ROWS 2
#define TC_GRID_COLUMNS 8

/* Set the two-row grid routing. slots holds TC_GRID_ROWS * TC_GRID_COLUMNS
 * native block IDs, one per slot, or -1 for an empty slot. outputs holds
 * TC_GRID_ROWS route IDs: 0 selects Out 1, 1 selects Out 2. Output routes
 * choose the routing endpoint; they do not force a left/right channel.
 * Rows are processed as stereo lanes and mixed by the mixer pan. Call from
 * the UI thread. Returns 0 on success. */
int tc_engine_set_grid_routing(const int* slots, const int* outputs,
                               int rows, int columns);

/* Set the mixer controls for the two row pairs: rows 0/1 and rows 2/3.
 * levels and pans hold TC_GRID_ROWS normalized values (0..100). Pan is a true
 * stereo pan: 0 is hard left, 50 is center (equal power on both channels), and
 * 100 is hard right. It is independent of the row's Out 1/Out 2 route.
 * outputLevels holds TC_GRID_ROWS / 2 normalized pair output levels (0..100):
 * 50 is 0 dB, 100 is +6 dB, and 0 mutes the pair. separateB, phaseB and mute
 * hold TC_GRID_ROWS / 2 flags: separateB = 1 sends Path B to its own output
 * route instead of merging it into Path A; phaseB = 1 inverts the Path B
 * signal; mute = 1 silences both paths in the pair. Call from the UI thread.
 * Returns 0 on success. */
int tc_engine_set_grid_mixer(const float* levels, const float* pans,
                             const int* separateB, const int* phaseB,
                             const int* mute, const float* outputLevels, int pairs);

/* Set the splitter controls for each row pair. splitColumns holds the column
 * boundary where Path B starts (0..7); mixColumns holds the boundary where
 * Path B merges back (1..8, greater than splitColumn). types selects Balance
 * (0), A/B (1), or Crossover (2). stereo, mode and mute are 0/1 flags.
 * balances, levelA, levelB and frequencies hold normalized 0..100 values.
 * Call from the UI thread. Returns 0 on success. */
int tc_engine_set_grid_splitter(const int* splitColumns, const int* mixColumns,
                                const int* types, const int* stereo, const int* mode,
                                const int* mute, const float* balances,
                                const float* levelA, const float* levelB,
                                const float* frequencies, int pairs);

/* Apply a complete rig state in one call. chainOrder holds TC_BLOCK_COUNT
 * native block IDs. gridSlots holds TC_GRID_ROWS * TC_GRID_COLUMNS slots and
 * gridOutputs holds TC_GRID_ROWS routes. Mixer, splitter, parameter and
 * bypass arrays use the same shapes as the individual setters. This avoids
 * route toggles and many UI-thread round trips during preset, scene and stomp
 * changes. Returns 0 on success. */
int tc_engine_apply_rig_state(const int* chainOrder, int chainCount,
                              const int* gridSlots, const int* gridOutputs,
                              int gridRows, int gridColumns,
                              const float* mixerLevels, const float* mixerPans,
                              const int* mixerSeparateB, const int* mixerPhaseB,
                              const int* mixerMute, const float* mixerOutputLevels,
                              int mixerPairs,
                              const int* splitColumns, const int* mixColumns,
                              const int* splitterTypes, const int* splitterStereo,
                              const int* splitterMode, const int* splitterMute,
                              const float* splitterBalances,
                              const float* splitterLevelA,
                              const float* splitterLevelB,
                              const float* splitterFrequency,
                              int splitterPairs,
                              const int* parameterIds, const float* parameterValues,
                              int parameterCount,
                              const int* bypassBlocks, const int* bypassFlags,
                              int bypassCount);

/* Parameter identifiers are stable across the C/JNI/Dart boundary.
 * Slider values are normalized 0..100; 50 is neutral for tone controls.
 *  0 input gain, 1 gate threshold
 *  2 optical sensitivity (-42..-6 dB), 3 recovery, 4 memory (attack),
 *  5 low-end reject (HPF), 6 output trim, 7 parallel mix
 *  8 drive gain, 9 drive tone, 10 drive level
 * 11 amp gain (NAM input trim when a NAM model is loaded), 12 bass,
 * 13 mid, 14 treble, 15 presence, 16 amp level (NAM output trim when loaded)
 * 17 cab level
 * 18..26 nine EQ bands
 * 27 delay time, 28 delay feedback, 29 delay mix
 * 30 reverb room, 31 reverb damping, 32 reverb mix
 * 33 master level
 * 34 vintage sustain (threshold and ratio), 35 pick attack, 36 tone,
 * 37 color, 38 level, 39 blend
 * 40 studio threshold (-36..0 dB), 41 ratio, 42 attack, 43 release,
 * 44 knee, 45 makeup gain, 84 sidechain HPF
 * 46 VCA clamp (threshold and ratio), 47 punch (attack),
 * 48 snap (release), 49 max reduction, 50 detector HPF, 51 output
 * 52 Tube input drive, 53 bias, 54 density (ratio and attack),
 * 55 bloom (release), 56 harmonics, 57 output
 * 58 Digital reduction (threshold -48..-6 dB), 59 response (attack),
 * 60 return (release), 61 ahead (lookahead), 62 hold,
 * 63 detector (Peak 0 / RMS 100), 64 transient keep, 65 output guard
 * 66 Utility Gate threshold (-72..-22 dB), 67 attack, 68 hold,
 * 69 release, 70 range attenuation (-80..0 dB), 71 hysteresis (2..20 dB)
 * 72 Adaptive Gate base threshold (-72..-22 dB), 73 sensitivity,
 * 74 attack, 75 hold, 76 release, 77 range attenuation (-80..0 dB)
 * 78 Sidechain Gate threshold (-80..0 dBFS), 79 sidechain source (Input/External/Internal),
 * 80 detector (Peak/RMS), 81 sidechain filter (20..2000 Hz),
 * 82 attack, 83 release
 * 85 Simple Gate attack, 86 hold, 87 release, 88 depth
 * 394 NAM Gain (input trim, -12..+12 dB), 395 Bass, 396 Mid, 397 Treble
 *     (post-capture EQ, each -12..+12 dB)
 * 398 NAM Low Cut (20..500 Hz, logarithmic), 399 High Cut (2..20 kHz, logarithmic)
 * 400 NAM Volume (post-capture output, -18..+12 dB)
 * 401 Orange cab HPF, 402 Orange cab LPF, 403 Orange cab Colour,
 * 404 Orange cab Speaker Edge, 405 Orange cab Room,
 * 406..409 Orange cab Mic 1 position/proximity/level/pan,
 * 410..413 Orange cab Mic 2 position/proximity/level/pan
 * All values are normalized 0..100. NAM neutral gain/EQ is 50; Low Cut 43.1
 * is 80 Hz; High Cut 69.9 is 10 kHz; Volume 60 is 0 dB.
 */
int tc_engine_set_parameter(int parameter, float value);

/* Load or unload a .nam, .aidax or .json amp model for the dedicated NAM
 * stage. .nam files use NeuralAmpModelerCore; .aidax and .json files use the
 * RTNeural JSON loader for AIDA-X models. Loading/prewarming happens on the
 * caller thread; the callback adopts it at a block boundary. If the engine is
 * stopped, it is activated immediately. Status: 0 success, 1 invalid path,
 * 2 model load failed, 3 swap pending, 4 NAM backend was compiled out. The
 * active built-in amp remains the fallback. */
typedef struct TcNamModelInfo
{
    int input_channels;
    int output_channels;
    int expected_sample_rate;
    int supports_arbitrary_sample_rate;
    int compatible;
} TcNamModelInfo;

/* Inspect a .nam model without replacing the active model.
 * Status: 0 success, 1 invalid path, 2 model inspection failed,
 * 4 NAM backend was compiled out. */
int tc_engine_probe_nam_model(const char* path, TcNamModelInfo* info);

int tc_engine_load_nam_model(const char* path);
int tc_engine_unload_nam_model(void);
int tc_engine_nam_model_loaded(void);

/* Load a .wav impulse response for the native cab block. The file is mixed to
 * mono, trimmed of leading/trailing silence, resampled to the engine rate,
 * limited to 2 s and peak-normalised on the caller thread. The audio callback
 * adopts it at the next block boundary. Status: 0 success, 1 invalid path or
 * queue full, 2 load failed, 3 swap still pending. */
int tc_engine_load_ir(const char* path);

/* Return the cab to its built-in generated impulse response. Status: 0
 * success, 3 swap still pending. */
int tc_engine_unload_ir(void);

/* 1 when a user .wav impulse response is loaded, 0 for the built-in impulse. */
int tc_engine_ir_loaded(void);

/* Atom-free fixed-capacity file path queue for impulse response loads. Push a
 * path from the UI thread, then call tc_engine_process_ir_queue to decode and
 * stage every queued path on the calling thread; the last valid path wins.
 * Queue depth is 16. Push returns 0 on success, 1 for an invalid path or a
 * full queue. Process returns 0 for success or an empty queue, or the load
 * status of the last valid request (1 invalid, 2 failed, 3 pending). */
int tc_engine_queue_ir_path(const char* path);
int tc_engine_process_ir_queue(void);

/* Backing track loop player. Load a mono or stereo PCM/float .wav backing track
 * on the worker thread; it is resampled to the engine rate and mixed into the
 * processed stereo output after the rig and metronome. The audio callback
 * adopts a loaded track at the next block boundary. Load returns 0 on success,
 * 1 for an invalid path, 2 when the WAV cannot be loaded or is longer than
 * 10 minutes. Volume is 0..1. Playing and loop are 0/1. */
int tc_engine_load_backing_track(const char* path);
int tc_engine_unload_backing_track(void);
int tc_engine_backing_track_loaded(void);
int tc_engine_set_backing_track_playing(int playing);
int tc_engine_backing_track_playing(void);
int tc_engine_set_backing_track_loop(int loop);
int tc_engine_backing_track_loop(void);
int tc_engine_set_backing_track_volume(float volume);
float tc_engine_backing_track_volume(void);
int tc_engine_backing_track_frames(void);
int tc_engine_backing_track_position_frames(void);

/* Record the processed stereo output to a 16-bit stereo WAV file at the open
 * device sample rate. The audio callback copies each block into a lock-free
 * queue; a dedicated disk thread writes the file without blocking the audio
 * callback or the thread that updates the level meter and loads files.
 * Start returns 0 on success, 1 for an invalid path or when the engine is not
 * running, 2 when the file cannot be opened, and 3 when recording is already
 * active. Stop flushes the WAV header and closes the file; it also runs when
 * tc_engine_stop closes the audio device. */
int tc_engine_start_recording(const char* path);
int tc_engine_stop_recording(void);
int tc_engine_is_recording(void);

/* Frames written to the current or last recording. */
int tc_engine_recording_frames(void);

/* Peak output level since the previous read, normalized 0..1. The worker
 * thread computes it from queued output blocks. */
float tc_engine_take_peak_level(void);

/* Read RMS measurements from the most recent audio-device callback:
 * metrics[0] = left RMS, metrics[1] = right RMS, metrics[2] = RMS(L - R).
 * count must be at least 3. Mono output reports right RMS as zero. */
int tc_engine_read_output_metrics(float* metrics, int count);

/* Number of live output channels observed by the audio callback:
 * 0 when stopped, 1 for mono, 2 for stereo. */
int tc_engine_output_channel_count(void);

/* Peak input level since the previous read, normalized 0..1. */
float tc_engine_take_input_peak_level(void);

/* Feedback likelihood since the previous read, 0..1. Higher values mean a
 * sustained high-level tone that may be feedback. */
float tc_engine_take_feedback_level(void);

/* Counters since the previous read. Each call resets its counter. */
int tc_engine_take_input_clip_count(void);
int tc_engine_take_output_clip_count(void);
int tc_engine_take_non_finite_sample_count(void);
int tc_engine_take_missed_block_deadline_count(void);
double tc_engine_take_avg_block_time_ms(void);
double tc_engine_take_max_block_time_ms(void);

/* Audio seconds since the engine started. Not reset by reads. */
double tc_engine_session_seconds(void);

/* Enable or disable the output safety limiter. Returns 0 on success. */
int tc_engine_set_safety_limiter(int enabled);

/* Current Gate FX gain reduction in dB, from 0 to 80. */
float tc_engine_gate_gain_reduction_db(void);

/* Maximum linked Studio Compressor gain reduction in the current audio block. */
float tc_engine_take_studio_gain_reduction_db(void);

/* Maximum gain reduction in the current audio block for each compressor. */
float tc_engine_take_optical_gain_reduction_db(void);
float tc_engine_take_vintage_gain_reduction_db(void);
float tc_engine_take_vca_gain_reduction_db(void);
float tc_engine_take_tube_gain_reduction_db(void);
float tc_engine_take_digital_gain_reduction_db(void);

#ifdef __cplusplus
}
#endif

#endif /* TC_API_H */
