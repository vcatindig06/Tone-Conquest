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

#define TC_API_VERSION 4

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

/* Sample rate of the open device in Hz, or 0 when the engine is stopped. */
int tc_engine_audio_sample_rate(void);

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

/* Eight active DSP blocks, in signal order:
 * input, gate, drive, amp, cab, EQ, delay, reverb. */
int tc_engine_set_bypass(int block, int bypassed);

/* Parameter identifiers are stable across the C/JNI/Dart boundary.
 * Slider values are normalized 0..100; 50 is the neutral value for tone
 * controls and input gain maps to -24..+24 dB.
 *  0 input gain
 *  2 drive gain (0..100), 3 drive tone (0..100), 4 drive level (0..100)
 *  5 amp gain (0..100), 6 bass, 7 mid, 8 treble, 9 presence (0..100),
 * 10 amp level (0..100), 11 cab level (0..100)
 * 12..20 nine EQ bands (0..100)
 * 21 delay time (0..100), 22 delay feedback (0..100), 23 delay mix (0..100)
 * 24 reverb room, 25 reverb damping, 26 reverb mix, 27 master level
 */
int tc_engine_set_parameter(int parameter, float value);

/* Peak output level since the previous read, normalized 0..1. */
float tc_engine_take_peak_level(void);

#ifdef __cplusplus
}
#endif

#endif /* TC_API_H */
