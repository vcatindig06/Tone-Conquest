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

#define TC_API_VERSION 1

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
int tc_engine_stop(void);

/* 1 when the engine is running, 0 when it is not. */
int tc_engine_is_running(void);

/* Name of the open audio device, or "" when the engine is stopped.
 * Static string, do not free. It stays valid until the next start or stop. */
const char* tc_engine_audio_device_name(void);

/* Sample rate of the open device in Hz, or 0 when the engine is stopped. */
int tc_engine_audio_sample_rate(void);

#ifdef __cplusplus
}
#endif

#endif /* TC_API_H */
