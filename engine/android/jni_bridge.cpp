/* Tone Conquest engine — JNI bridge for the Flutter app.
 *
 * The app talks to libtoneconquest.so through a platform channel. This file is
 * the only place where a Java/Kotlin call reaches tc_api.h. It holds no state;
 * each function maps one Kotlin call to one C function.
 *
 * The names below must match the Kotlin class
 * app.toneconquest.tone_conquest.EngineNative.
 */

#include "tc_api.h"

#include <jni.h>

/* Declared in engine.cpp. Not part of tc_api.h because only the build check
 * and this bridge need it. */
extern "C" const char* tc_engine_juce_version(void);

namespace
{
    jstring toJavaString (JNIEnv* env, const char* text)
    {
        return env->NewStringUTF (text != nullptr ? text : "");
    }
}

extern "C"
{
    JNIEXPORT jstring JNICALL
    Java_app_toneconquest_tone_conquest_EngineNative_nativeVersion (JNIEnv* env, jobject)
    {
        return toJavaString (env, tc_engine_version());
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_tone_conquest_EngineNative_nativeApiVersion (JNIEnv*, jobject)
    {
        return (jint) tc_api_version();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_tone_conquest_EngineNative_nativeStart (JNIEnv*, jobject)
    {
        return (jint) tc_engine_start();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_tone_conquest_EngineNative_nativeStop (JNIEnv*, jobject)
    {
        return (jint) tc_engine_stop();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_tone_conquest_EngineNative_nativeIsRunning (JNIEnv*, jobject)
    {
        return (jint) tc_engine_is_running();
    }

    JNIEXPORT jstring JNICALL
    Java_app_toneconquest_tone_conquest_EngineNative_nativeJuceVersion (JNIEnv* env, jobject)
    {
        return toJavaString (env, tc_engine_juce_version());
    }

    JNIEXPORT jstring JNICALL
    Java_app_toneconquest_tone_conquest_EngineNative_nativeAudioDeviceName (JNIEnv* env, jobject)
    {
        return toJavaString (env, tc_engine_audio_device_name());
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_tone_conquest_EngineNative_nativeAudioSampleRate (JNIEnv*, jobject)
    {
        return (jint) tc_engine_audio_sample_rate();
    }
}
