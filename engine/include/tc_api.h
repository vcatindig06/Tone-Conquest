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

#define TC_API_VERSION 14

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

/* Twenty native bypass IDs. Existing IDs 0..16 are unchanged; IDs 17..19
 * are Modulation, Pitch and Routing. */

int tc_engine_set_bypass(int block, int bypassed);

/* Parameter identifiers are stable across the C/JNI/Dart boundary.
 * Slider values are normalized 0..100; 50 is neutral for tone controls.
 *  0 input gain, 1 gate threshold
 *  2 optical threshold (-42..-6 dB), 3 ratio, 4 attack, 5 release,
 *  6 makeup gain, 7 parallel mix
 *  8 drive gain, 9 drive tone, 10 drive level
 * 11 amp gain, 12 bass, 13 mid, 14 treble, 15 presence, 16 amp level
 * 17 cab level
 * 18..26 nine EQ bands
 * 27 delay time, 28 delay feedback, 29 delay mix
 * 30 reverb room, 31 reverb damping, 32 reverb mix
 * 33 master level
 * 34 vintage threshold (-42..-6 dB), 35 ratio, 36 attack, 37 release,
 * 38 vintage makeup gain, 39 vintage parallel mix
 * 40 studio threshold (-42..-6 dB), 41 ratio, 42 attack, 43 release,
 * 44 studio makeup gain, 45 studio parallel mix
 * 46 VCA threshold (-42..-6 dB), 47 ratio (1:1..20:1),
 * 48 attack (0.05..30 ms), 49 release (5..300 ms),
 * 50 VCA makeup gain, 51 VCA parallel mix
 * 52 Tube threshold (-42..-6 dB), 53 base ratio (1.25:1..4.75:1),
 * 54 attack (2..50 ms), 55 release (80..900 ms),
 * 56 makeup gain, 57 parallel mix
 * 58 Digital threshold (-48..-6 dB), 59 ratio (1:1..20:1),
 * 60 attack (0.1..50 ms), 61 release (10..1000 ms),
 * 62 makeup gain (0..18 dB), 63 parallel mix,
 * 64 detector mode (Peak 0 / RMS 100), 65 knee mode (Hard 0 / Soft 100)
 * 66 Utility Gate threshold (-72..-22 dB), 67 attack, 68 hold,
 * 69 release, 70 range attenuation (-80..0 dB), 71 hysteresis (2..20 dB)
 * 72 Adaptive Gate base threshold (-72..-22 dB), 73 sensitivity,
 * 74 attack, 75 hold, 76 release, 77 range attenuation (-80..0 dB)
 * 78 Sidechain Gate threshold (-72..-22 dB), 79 internal detector HPF (50..4000 Hz),
 * 80 attack, 81 hold (5..600 ms), 82 release (10..1000 ms), 83 range attenuation (-80..0 dB)
 * 84 Drive model (0 Soft Clip, 1 Verdant, 2 Gilded, 3 Open Circuit, 4 Redline,
 *    5 Feral Fuzz, 6 Velvet Sustain, 7 Clean Lift)
 * 85 Amp voicing (0 Fender Clean, 1 Fender Edge, 2 Vox Overdriven, 3 Marshall Lead, 4 NAM Model)
 * 86 Cab voicing (0 Silver Chime, 1 Open Stage, 2 Iron Stack)
 * 87 EQ mode (0 Graphic, 1 Parametric contour, 2 Dynamic, 3 Tone Stack, 4 Vintage)
 * 88 Reverb voicing (0 Hall, 1 Plate ST, 2 Spring ST, 3 Shimmer, 4 Cloud, 5 Blossom ST)
 * 89 Delay mode (0 Digital, 1 Analog, 2 Tape, 3 Dual, 4 Slapback)
 * 90 Modulation mode (0 Chorus, 1 Flanger, 2 Phaser, 3 Tremolo, 4 Vibrato)
 * 91 Modulation rate (0.08..8 Hz), 92 depth, 93 wet mix
 * 94 Pitch mode (0 Octave, 1 Chromatic Shift, 2 Sweep)
 * 95 Pitch shift (-12..+12 semitones), 96 wet mix
 * 97 Routing mode (0 Stereo Split, 1 Bus Mixer, 2 Parallel Blend)
 * 98 stereo balance, 99 stereo width, 100 parallel return mix
 * 101 parametric low-band center (60..600 Hz, log scale),
 * 102 parametric mid-band center (250..2500 Hz, log scale),
 * 103 parametric high-band center (1..10 kHz, log scale)
 * 104 cab low cut (25..180 Hz), 105 cab high cut (3.5..11 kHz)
 * 106 shared parametric EQ Q (0.55..5), 107 dynamic EQ threshold (-48..-6 dB),
 * 108 dynamic EQ range (0..12 dB)
 * 110 NAM model input trim (-24..+24 dB), 111 NAM model output trim (-24..+24 dB)
 */
int tc_engine_set_parameter(int parameter, float value);

/* Load a .nam file from an app-private absolute path. Parsing, sample-rate
 * setup and prewarming run asynchronously on the engine worker. The active
 * model is replaced at an audio block boundary. Returns 0 when the request
 * was accepted; query tc_engine_nam_model_status() for the final result. */
int tc_engine_load_nam_model(const char* path);

/* Request unloading the current model. The amp returns to its built-in clean
 * voicing through a short transition. */
void tc_engine_unload_nam_model(void);

/* 0 unloaded, 1 loading, 2 loaded, 3 error. */
int tc_engine_nam_model_status(void);

/* Copy the current model name or last load error to the caller's buffer.
 * Both functions null-terminate when capacity is positive. */
void tc_engine_copy_nam_model_name(char* destination, int capacity);
void tc_engine_copy_nam_model_error(char* destination, int capacity);

/* Peak output level since the previous read, normalized 0..1. */
float tc_engine_take_peak_level(void);

/* Current Gate FX gain reduction in dB, from 0 to 80. */
float tc_engine_gate_gain_reduction_db(void);

/* Maximum linked Studio Compressor gain reduction in the current audio block. */
float tc_engine_take_studio_gain_reduction_db(void);

#ifdef __cplusplus
}
#endif

#endif /* TC_API_H */
