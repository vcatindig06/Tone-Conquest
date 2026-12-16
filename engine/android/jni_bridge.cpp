/* Tone Conquest engine — JNI bridge for the Flutter app.
 *
 * The app talks to libtoneconquest.so through a platform channel. This file is
 * the only place where a Java/Kotlin call reaches tc_api.h. It holds no state;
 * each function maps one Kotlin call to one C function.
 *
 * The names below must match the Kotlin class
 * app.toneconquest.EngineNative.
 */

#include "tc_api.h"

#include <jni.h>

#if defined (__ANDROID__)
 #include <android/log.h>
 #define TC_LOG(...) __android_log_print (ANDROID_LOG_INFO, "ToneConquest", __VA_ARGS__)
#else
 #define TC_LOG(...) ((void) 0)
#endif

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
    Java_app_toneconquest_EngineNative_nativeVersion (JNIEnv* env, jobject)
    {
        return toJavaString (env, tc_engine_version());
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeApiVersion (JNIEnv*, jobject)
    {
        return (jint) tc_api_version();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeStart (JNIEnv*, jobject)
    {
        const jint result = (jint) tc_engine_start();
        TC_LOG ("engine start with input: %d", (int) result);
        return result;
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeStartOutputOnly (JNIEnv*, jobject)
    {
        const jint result = (jint) tc_engine_start_output_only();
        TC_LOG ("engine start output only: %d", (int) result);
        return result;
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeStop (JNIEnv*, jobject)
    {
        return (jint) tc_engine_stop();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeIsRunning (JNIEnv*, jobject)
    {
        return (jint) tc_engine_is_running();
    }

    JNIEXPORT jstring JNICALL
    Java_app_toneconquest_EngineNative_nativeJuceVersion (JNIEnv* env, jobject)
    {
        return toJavaString (env, tc_engine_juce_version());
    }

    JNIEXPORT jstring JNICALL
    Java_app_toneconquest_EngineNative_nativeAudioDeviceName (JNIEnv* env, jobject)
    {
        return toJavaString (env, tc_engine_audio_device_name());
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeAudioSampleRate (JNIEnv*, jobject)
    {
        return (jint) tc_engine_audio_sample_rate();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeInputChannels (JNIEnv*, jobject)
    {
        return (jint) tc_engine_input_channels();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeInputChannel (JNIEnv*, jobject)
    {
        return (jint) tc_engine_input_channel();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetInputChannel (JNIEnv*, jobject, jint channel)
    {
        return (jint) tc_engine_set_input_channel ((int) channel);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetBypass (JNIEnv*, jobject, jint block, jboolean bypassed)
    {
        return (jint) tc_engine_set_bypass ((int) block, bypassed == JNI_TRUE ? 1 : 0);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetParameter (JNIEnv*, jobject, jint parameter, jfloat value)
    {
        return (jint) tc_engine_set_parameter ((int) parameter, (float) value);
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakePeakLevel (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_peak_level();
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeStudioGainReductionDb (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_studio_gain_reduction_db();
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeGateGainReductionDb (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_gate_gain_reduction_db();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeLoadNamModel (JNIEnv* env, jobject, jstring path)
    {
        if (path == nullptr)
            return 1;
        const char* characters = env->GetStringUTFChars (path, nullptr);
        if (characters == nullptr)
            return 1;
        const jint result = (jint) tc_engine_load_nam_model (characters);
        env->ReleaseStringUTFChars (path, characters);
        return result;
    }

    JNIEXPORT void JNICALL
    Java_app_toneconquest_EngineNative_nativeUnloadNamModel (JNIEnv*, jobject)
    {
        tc_engine_unload_nam_model();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeNamModelStatus (JNIEnv*, jobject)
    {
        return (jint) tc_engine_nam_model_status();
    }

    JNIEXPORT jstring JNICALL
    Java_app_toneconquest_EngineNative_nativeNamModelName (JNIEnv* env, jobject)
    {
        char name[512] {};
        tc_engine_copy_nam_model_name (name, (int) sizeof (name));
        return toJavaString (env, name);
    }

    JNIEXPORT jstring JNICALL
    Java_app_toneconquest_EngineNative_nativeNamModelError (JNIEnv* env, jobject)
    {
        char message[1024] {};
        tc_engine_copy_nam_model_error (message, (int) sizeof (message));
        return toJavaString (env, message);
    }
}
