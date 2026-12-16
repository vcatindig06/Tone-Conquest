/* Tone Conquest engine — C interface.
 *
 * This is the only surface the Flutter app talks to. It is plain C so the
 * platform channel can call it without knowing C++.
 *
 * Every function here is safe to call from the UI thread unless the comment
 * says otherwise. Nothing here starts a thread or touches the audio device yet;
 * that arrives in Phase 1.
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

/* Start and stop the engine. Phase 0: the calls only record state.
 * Returns 0 on success, non-zero on failure. */
int tc_engine_start(void);
int tc_engine_stop(void);

/* 1 when the engine is running, 0 when it is not. */
int tc_engine_is_running(void);

#ifdef __cplusplus
}
#endif

#endif /* TC_API_H */
