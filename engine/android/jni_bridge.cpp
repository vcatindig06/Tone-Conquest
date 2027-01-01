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
#include <string>
#include <vector>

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

    /* Returns flat triplets: id, usb flag ("1" or "0"), name. */
    JNIEXPORT jobjectArray JNICALL
    Java_app_toneconquest_EngineNative_nativeListAudioDevices (JNIEnv* env, jobject, jboolean isInput)
    {
        constexpr int maxDevices = 32;
        TcAudioDeviceInfo devices[maxDevices] {};
        const int count = tc_engine_list_audio_devices (
            isInput == JNI_TRUE ? 1 : 0, devices, maxDevices);

        if (count <= 0)
            return env->NewObjectArray (0, env->FindClass ("java/lang/String"), nullptr);

        jclass stringClass = env->FindClass ("java/lang/String");
        jobjectArray result = env->NewObjectArray (count * 3, stringClass, nullptr);
        for (int i = 0; i < count; ++i)
        {
            const std::string id = std::to_string (devices[i].id);
            env->SetObjectArrayElement (result, i * 3, toJavaString (env, id.c_str()));
            env->SetObjectArrayElement (result, i * 3 + 1,
                                        toJavaString (env, devices[i].is_usb != 0 ? "1" : "0"));
            env->SetObjectArrayElement (result, i * 3 + 2, toJavaString (env, devices[i].name));
        }
        return result;
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetAudioDevices (JNIEnv*, jobject,
                                                              jint inputId, jint outputId)
    {
        return (jint) tc_engine_set_audio_device_ids ((int) inputId, (int) outputId);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeAudioInputDeviceId (JNIEnv*, jobject)
    {
        return (jint) tc_engine_audio_input_device_id();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeAudioOutputDeviceId (JNIEnv*, jobject)
    {
        return (jint) tc_engine_audio_output_device_id();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeRefreshAudioDevices (JNIEnv*, jobject)
    {
        return (jint) tc_engine_refresh_audio_devices();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeAudioSampleRate (JNIEnv*, jobject)
    {
        return (jint) tc_engine_audio_sample_rate();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetAudioBufferMode (JNIEnv*, jobject, jint mode)
    {
        return (jint) tc_engine_set_audio_buffer_mode ((int) mode);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeAudioBufferMode (JNIEnv*, jobject)
    {
        return (jint) tc_engine_audio_buffer_mode();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeAudioBufferSize (JNIEnv*, jobject)
    {
        return (jint) tc_engine_audio_buffer_size();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeFixAudioGlitches (JNIEnv*, jobject)
    {
        return (jint) tc_engine_fix_audio_glitches();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetAudioBufferFrames (JNIEnv*, jobject, jint frames)
    {
        return (jint) tc_engine_set_audio_buffer_frames ((int) frames);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeStartLoopback (JNIEnv*, jobject)
    {
        return (jint) tc_engine_loopback_start();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeLoopbackStatus (JNIEnv*, jobject)
    {
        return (jint) tc_engine_loopback_status();
    }

    JNIEXPORT jdoubleArray JNICALL
    Java_app_toneconquest_EngineNative_nativeLoopbackResult (JNIEnv* env, jobject)
    {
        double latencyMs = 0.0;
        int lagSamples = 0;
        const int status = tc_engine_loopback_result (&latencyMs, &lagSamples);
        jdouble values[4] {
            (jdouble) status,
            (jdouble) latencyMs,
            (jdouble) lagSamples,
            (jdouble) tc_engine_audio_sample_rate()
        };
        jdoubleArray result = env->NewDoubleArray (4);
        if (result != nullptr)
            env->SetDoubleArrayRegion (result, 0, 4, values);
        return result;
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

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetBypassStates (JNIEnv* env, jobject,
                                                               jintArray blocks,
                                                               jintArray bypassed)
    {
        if (blocks == nullptr || bypassed == nullptr)
            return 1;
        const jsize count = env->GetArrayLength (blocks);
        if (count <= 0 || env->GetArrayLength (bypassed) != count)
            return 1;

        std::vector<jint> blockValues ((size_t) count);
        std::vector<jint> bypassValues ((size_t) count);
        env->GetIntArrayRegion (blocks, 0, count, blockValues.data());
        env->GetIntArrayRegion (bypassed, 0, count, bypassValues.data());
        return (jint) tc_engine_set_bypass_states (blockValues.data(),
                                                   bypassValues.data(),
                                                   (int) count);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeLoadNamModel (JNIEnv* env, jobject, jstring path)
    {
        if (path == nullptr)
            return 1;
        const char* utfPath = env->GetStringUTFChars (path, nullptr);
        if (utfPath == nullptr)
            return 2;
        const jint result = (jint) tc_engine_load_nam_model (utfPath);
        env->ReleaseStringUTFChars (path, utfPath);
        return result;
    }

    JNIEXPORT jintArray JNICALL
    Java_app_toneconquest_EngineNative_nativeProbeNamModel (JNIEnv* env, jobject, jstring path)
    {
        jint values[6] { 2, 0, 0, 0, 0, 0 };
        if (path == nullptr)
        {
            jintArray result = env->NewIntArray(6);
            env->SetIntArrayRegion(result, 0, 6, values);
            return result;
        }

        const char* utfPath = env->GetStringUTFChars(path, nullptr);
        if (utfPath == nullptr)
        {
            jintArray result = env->NewIntArray(6);
            env->SetIntArrayRegion(result, 0, 6, values);
            return result;
        }

        TcNamModelInfo info {};
        const int status = tc_engine_probe_nam_model(utfPath, &info);
        env->ReleaseStringUTFChars(path, utfPath);

        values[0] = status;
        if (status == 0)
        {
            values[1] = info.expected_sample_rate;
            values[2] = info.input_channels;
            values[3] = info.output_channels;
            values[4] = info.supports_arbitrary_sample_rate;
            values[5] = info.compatible;
        }

        jintArray result = env->NewIntArray(6);
        env->SetIntArrayRegion(result, 0, 6, values);
        return result;
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeUnloadNamModel (JNIEnv*, jobject)
    {
        return (jint) tc_engine_unload_nam_model();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeNamModelLoaded (JNIEnv*, jobject)
    {
        return (jint) tc_engine_nam_model_loaded();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeLoadIr (JNIEnv* env, jobject, jstring path)
    {
        if (path == nullptr)
            return 1;
        const char* utfPath = env->GetStringUTFChars (path, nullptr);
        if (utfPath == nullptr)
            return 2;
        const jint result = (jint) tc_engine_load_ir (utfPath);
        env->ReleaseStringUTFChars (path, utfPath);
        return result;
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeStartRecording (JNIEnv* env, jobject, jstring path)
    {
        if (path == nullptr)
            return 1;
        const char* utfPath = env->GetStringUTFChars (path, nullptr);
        if (utfPath == nullptr)
            return 2;
        const jint result = (jint) tc_engine_start_recording (utfPath);
        env->ReleaseStringUTFChars (path, utfPath);
        return result;
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeStopRecording (JNIEnv*, jobject)
    {
        return (jint) tc_engine_stop_recording();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeIsRecording (JNIEnv*, jobject)
    {
        return (jint) tc_engine_is_recording();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeRecordingFrames (JNIEnv*, jobject)
    {
        return (jint) tc_engine_recording_frames();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeLoadBackingTrack (JNIEnv* env, jobject, jstring path)
    {
        if (path == nullptr)
            return 1;
        const char* utfPath = env->GetStringUTFChars (path, nullptr);
        if (utfPath == nullptr)
            return 2;
        const jint result = (jint) tc_engine_load_backing_track (utfPath);
        env->ReleaseStringUTFChars (path, utfPath);
        return result;
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeUnloadBackingTrack (JNIEnv*, jobject)
    {
        return (jint) tc_engine_unload_backing_track();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeBackingTrackLoaded (JNIEnv*, jobject)
    {
        return (jint) tc_engine_backing_track_loaded();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetBackingTrackPlaying (JNIEnv*, jobject, jboolean playing)
    {
        return (jint) tc_engine_set_backing_track_playing (playing == JNI_TRUE ? 1 : 0);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeBackingTrackPlaying (JNIEnv*, jobject)
    {
        return (jint) tc_engine_backing_track_playing();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetBackingTrackLoop (JNIEnv*, jobject, jboolean loop)
    {
        return (jint) tc_engine_set_backing_track_loop (loop == JNI_TRUE ? 1 : 0);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeBackingTrackLoop (JNIEnv*, jobject)
    {
        return (jint) tc_engine_backing_track_loop();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetBackingTrackVolume (JNIEnv*, jobject, jfloat volume)
    {
        return (jint) tc_engine_set_backing_track_volume ((float) volume);
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeBackingTrackVolume (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_backing_track_volume();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeBackingTrackFrames (JNIEnv*, jobject)
    {
        return (jint) tc_engine_backing_track_frames();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeBackingTrackPositionFrames (JNIEnv*, jobject)
    {
        return (jint) tc_engine_backing_track_position_frames();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeUnloadIr (JNIEnv*, jobject)
    {
        return (jint) tc_engine_unload_ir();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeIrLoaded (JNIEnv*, jobject)
    {
        return (jint) tc_engine_ir_loaded();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetTunerEnabled (JNIEnv*, jobject, jboolean enabled)
    {
        return (jint) tc_engine_set_tuner_enabled(enabled == JNI_TRUE ? 1 : 0);
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTunerFrequencyHz (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_tuner_frequency_hz();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetTunerOutputMuted (JNIEnv*, jobject, jboolean muted)
    {
        return (jint) tc_engine_set_tuner_output_muted(muted == JNI_TRUE ? 1 : 0);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetMetronome (
        JNIEnv*, jobject, jfloat bpm, jfloat level, jboolean enabled)
    {
        return (jint) tc_engine_set_metronome(
            (float) bpm, (float) level, enabled == JNI_TRUE ? 1 : 0);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeMetronomeBeatCount (JNIEnv*, jobject)
    {
        return (jint) tc_engine_metronome_beat_count();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetChainOrder (JNIEnv* env, jobject, jintArray blocks)
    {
        if (blocks == nullptr)
            return 1;

        const jsize count = env->GetArrayLength (blocks);
        if (count != TC_BLOCK_COUNT)
            return 1;

        jint values[TC_BLOCK_COUNT] {};
        env->GetIntArrayRegion (blocks, 0, count, values);
        return (jint) tc_engine_set_chain_order (values, (int) count);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetGridRouting (
        JNIEnv* env, jobject, jintArray slots, jintArray outputs, jint rows, jint columns)
    {
        if (slots == nullptr || outputs == nullptr
            || rows != TC_GRID_ROWS || columns != TC_GRID_COLUMNS)
            return 1;
        if (env->GetArrayLength (slots) != TC_GRID_ROWS * TC_GRID_COLUMNS
            || env->GetArrayLength (outputs) != TC_GRID_ROWS)
            return 1;

        jint slotValues[TC_GRID_ROWS * TC_GRID_COLUMNS] {};
        jint outputValues[TC_GRID_ROWS] {};
        env->GetIntArrayRegion (slots, 0, TC_GRID_ROWS * TC_GRID_COLUMNS, slotValues);
        env->GetIntArrayRegion (outputs, 0, TC_GRID_ROWS, outputValues);
        return (jint) tc_engine_set_grid_routing (
            slotValues, outputValues, (int) rows, (int) columns);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetGridMixer (
        JNIEnv* env, jobject, jfloatArray levels, jfloatArray pans,
        jintArray separateB, jintArray phaseB, jintArray mute,
        jfloatArray outputLevels, jint pairs)
    {
        if (levels == nullptr || pans == nullptr || separateB == nullptr
            || phaseB == nullptr || mute == nullptr || outputLevels == nullptr
            || pairs != TC_GRID_ROWS / 2)
            return 1;
        if (env->GetArrayLength (levels) != TC_GRID_ROWS
            || env->GetArrayLength (pans) != TC_GRID_ROWS
            || env->GetArrayLength (separateB) != TC_GRID_ROWS / 2
            || env->GetArrayLength (phaseB) != TC_GRID_ROWS / 2
            || env->GetArrayLength (mute) != TC_GRID_ROWS / 2
            || env->GetArrayLength (outputLevels) != TC_GRID_ROWS / 2)
            return 1;

        jfloat levelValues[TC_GRID_ROWS] {};
        jfloat panValues[TC_GRID_ROWS] {};
        jint separateValues[TC_GRID_ROWS / 2] {};
        jint phaseValues[TC_GRID_ROWS / 2] {};
        jint muteValues[TC_GRID_ROWS / 2] {};
        jfloat outputLevelValues[TC_GRID_ROWS / 2] {};
        env->GetFloatArrayRegion (levels, 0, TC_GRID_ROWS, levelValues);
        env->GetFloatArrayRegion (pans, 0, TC_GRID_ROWS, panValues);
        env->GetIntArrayRegion (separateB, 0, TC_GRID_ROWS / 2, separateValues);
        env->GetIntArrayRegion (phaseB, 0, TC_GRID_ROWS / 2, phaseValues);
        env->GetIntArrayRegion (mute, 0, TC_GRID_ROWS / 2, muteValues);
        env->GetFloatArrayRegion (outputLevels, 0, TC_GRID_ROWS / 2, outputLevelValues);
        return (jint) tc_engine_set_grid_mixer (
            levelValues, panValues, separateValues, phaseValues, muteValues,
            outputLevelValues, (int) pairs);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetGridSplitter (
        JNIEnv* env, jobject, jintArray splitColumns, jintArray mixColumns,
        jintArray types, jintArray stereo, jintArray mode, jintArray mute,
        jfloatArray balances, jfloatArray levelA, jfloatArray levelB,
        jfloatArray frequencies, jint pairs)
    {
        if (splitColumns == nullptr || mixColumns == nullptr || types == nullptr
            || stereo == nullptr || mode == nullptr || mute == nullptr
            || balances == nullptr || levelA == nullptr || levelB == nullptr
            || frequencies == nullptr || pairs != TC_GRID_ROWS / 2)
            return 1;
        const jsize pairCount = (jsize) pairs;
        if (env->GetArrayLength (splitColumns) != pairCount
            || env->GetArrayLength (mixColumns) != pairCount
            || env->GetArrayLength (types) != pairCount
            || env->GetArrayLength (stereo) != pairCount
            || env->GetArrayLength (mode) != pairCount
            || env->GetArrayLength (mute) != pairCount
            || env->GetArrayLength (balances) != pairCount
            || env->GetArrayLength (levelA) != pairCount
            || env->GetArrayLength (levelB) != pairCount
            || env->GetArrayLength (frequencies) != pairCount)
            return 1;

        jint splitValues[TC_GRID_ROWS / 2] {};
        jint mixValues[TC_GRID_ROWS / 2] {};
        jint typeValues[TC_GRID_ROWS / 2] {};
        jint stereoValues[TC_GRID_ROWS / 2] {};
        jint modeValues[TC_GRID_ROWS / 2] {};
        jint muteValues[TC_GRID_ROWS / 2] {};
        jfloat balanceValues[TC_GRID_ROWS / 2] {};
        jfloat levelAValues[TC_GRID_ROWS / 2] {};
        jfloat levelBValues[TC_GRID_ROWS / 2] {};
        jfloat frequencyValues[TC_GRID_ROWS / 2] {};
        env->GetIntArrayRegion (splitColumns, 0, pairCount, splitValues);
        env->GetIntArrayRegion (mixColumns, 0, pairCount, mixValues);
        env->GetIntArrayRegion (types, 0, pairCount, typeValues);
        env->GetIntArrayRegion (stereo, 0, pairCount, stereoValues);
        env->GetIntArrayRegion (mode, 0, pairCount, modeValues);
        env->GetIntArrayRegion (mute, 0, pairCount, muteValues);
        env->GetFloatArrayRegion (balances, 0, pairCount, balanceValues);
        env->GetFloatArrayRegion (levelA, 0, pairCount, levelAValues);
        env->GetFloatArrayRegion (levelB, 0, pairCount, levelBValues);
        env->GetFloatArrayRegion (frequencies, 0, pairCount, frequencyValues);
        return (jint) tc_engine_set_grid_splitter (
            splitValues, mixValues, typeValues, stereoValues, modeValues,
            muteValues, balanceValues, levelAValues, levelBValues,
            frequencyValues, (int) pairs);
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeApplyRigState (
        JNIEnv* env, jobject,
        jintArray chainOrder,
        jintArray gridSlots, jintArray gridOutputs, jint gridRows, jint gridColumns,
        jfloatArray mixerLevels, jfloatArray mixerPans,
        jintArray mixerSeparateB, jintArray mixerPhaseB, jintArray mixerMute,
        jfloatArray mixerOutputLevels, jint mixerPairs,
        jintArray splitColumns, jintArray mixColumns, jintArray splitterTypes,
        jintArray splitterStereo, jintArray splitterMode, jintArray splitterMute,
        jfloatArray splitterBalances, jfloatArray splitterLevelA,
        jfloatArray splitterLevelB, jfloatArray splitterFrequency, jint splitterPairs,
        jintArray parameterIds, jfloatArray parameterValues, jint parameterCount,
        jintArray bypassBlocks, jintArray bypassFlags, jint bypassCount)
    {
        if (chainOrder == nullptr || gridSlots == nullptr || gridOutputs == nullptr
            || mixerLevels == nullptr || mixerPans == nullptr
            || mixerSeparateB == nullptr || mixerPhaseB == nullptr
            || mixerMute == nullptr || mixerOutputLevels == nullptr
            || splitColumns == nullptr || mixColumns == nullptr
            || splitterTypes == nullptr || splitterStereo == nullptr
            || splitterMode == nullptr || splitterMute == nullptr
            || splitterBalances == nullptr || splitterLevelA == nullptr
            || splitterLevelB == nullptr || splitterFrequency == nullptr
            || parameterIds == nullptr || parameterValues == nullptr
            || bypassBlocks == nullptr || bypassFlags == nullptr)
            return 1;

        const jsize chainCount = env->GetArrayLength (chainOrder);
        if (chainCount != TC_BLOCK_COUNT)
            return 1;
        if (env->GetArrayLength (gridSlots) != TC_GRID_ROWS * TC_GRID_COLUMNS
            || env->GetArrayLength (gridOutputs) != TC_GRID_ROWS)
            return 1;
        if (env->GetArrayLength (mixerLevels) != TC_GRID_ROWS
            || env->GetArrayLength (mixerPans) != TC_GRID_ROWS
            || env->GetArrayLength (mixerSeparateB) != TC_GRID_ROWS / 2
            || env->GetArrayLength (mixerPhaseB) != TC_GRID_ROWS / 2
            || env->GetArrayLength (mixerMute) != TC_GRID_ROWS / 2
            || env->GetArrayLength (mixerOutputLevels) != TC_GRID_ROWS / 2)
            return 1;
        if (env->GetArrayLength (splitColumns) != TC_GRID_ROWS / 2
            || env->GetArrayLength (mixColumns) != TC_GRID_ROWS / 2
            || env->GetArrayLength (splitterTypes) != TC_GRID_ROWS / 2
            || env->GetArrayLength (splitterStereo) != TC_GRID_ROWS / 2
            || env->GetArrayLength (splitterMode) != TC_GRID_ROWS / 2
            || env->GetArrayLength (splitterMute) != TC_GRID_ROWS / 2
            || env->GetArrayLength (splitterBalances) != TC_GRID_ROWS / 2
            || env->GetArrayLength (splitterLevelA) != TC_GRID_ROWS / 2
            || env->GetArrayLength (splitterLevelB) != TC_GRID_ROWS / 2
            || env->GetArrayLength (splitterFrequency) != TC_GRID_ROWS / 2)
            return 1;
        if (env->GetArrayLength (parameterIds) != parameterCount
            || env->GetArrayLength (parameterValues) != parameterCount)
            return 1;
        if (env->GetArrayLength (bypassBlocks) != bypassCount
            || env->GetArrayLength (bypassFlags) != bypassCount)
            return 1;

        std::vector<jint> chainValues ((size_t) chainCount);
        std::vector<jint> slotValues (TC_GRID_ROWS * TC_GRID_COLUMNS);
        std::vector<jint> outputValues (TC_GRID_ROWS);
        std::vector<jfloat> levelValues (TC_GRID_ROWS);
        std::vector<jfloat> panValues (TC_GRID_ROWS);
        std::vector<jint> separateValues (TC_GRID_ROWS / 2);
        std::vector<jint> phaseValues (TC_GRID_ROWS / 2);
        std::vector<jint> muteValues (TC_GRID_ROWS / 2);
        std::vector<jfloat> outputLevelValues (TC_GRID_ROWS / 2);
        std::vector<jint> splitValues (TC_GRID_ROWS / 2);
        std::vector<jint> mixValues (TC_GRID_ROWS / 2);
        std::vector<jint> typeValues (TC_GRID_ROWS / 2);
        std::vector<jint> stereoValues (TC_GRID_ROWS / 2);
        std::vector<jint> modeValues (TC_GRID_ROWS / 2);
        std::vector<jint> splitterMuteValues (TC_GRID_ROWS / 2);
        std::vector<jfloat> balanceValues (TC_GRID_ROWS / 2);
        std::vector<jfloat> levelAValues (TC_GRID_ROWS / 2);
        std::vector<jfloat> levelBValues (TC_GRID_ROWS / 2);
        std::vector<jfloat> frequencyValues (TC_GRID_ROWS / 2);
        std::vector<jint> parameterIdValues ((size_t) parameterCount);
        std::vector<jfloat> parameterValueValues ((size_t) parameterCount);
        std::vector<jint> bypassBlockValues ((size_t) bypassCount);
        std::vector<jint> bypassFlagValues ((size_t) bypassCount);

        env->GetIntArrayRegion (chainOrder, 0, chainCount, chainValues.data());
        env->GetIntArrayRegion (gridSlots, 0, TC_GRID_ROWS * TC_GRID_COLUMNS, slotValues.data());
        env->GetIntArrayRegion (gridOutputs, 0, TC_GRID_ROWS, outputValues.data());
        env->GetFloatArrayRegion (mixerLevels, 0, TC_GRID_ROWS, levelValues.data());
        env->GetFloatArrayRegion (mixerPans, 0, TC_GRID_ROWS, panValues.data());
        env->GetIntArrayRegion (mixerSeparateB, 0, TC_GRID_ROWS / 2, separateValues.data());
        env->GetIntArrayRegion (mixerPhaseB, 0, TC_GRID_ROWS / 2, phaseValues.data());
        env->GetIntArrayRegion (mixerMute, 0, TC_GRID_ROWS / 2, muteValues.data());
        env->GetFloatArrayRegion (mixerOutputLevels, 0, TC_GRID_ROWS / 2, outputLevelValues.data());
        env->GetIntArrayRegion (splitColumns, 0, TC_GRID_ROWS / 2, splitValues.data());
        env->GetIntArrayRegion (mixColumns, 0, TC_GRID_ROWS / 2, mixValues.data());
        env->GetIntArrayRegion (splitterTypes, 0, TC_GRID_ROWS / 2, typeValues.data());
        env->GetIntArrayRegion (splitterStereo, 0, TC_GRID_ROWS / 2, stereoValues.data());
        env->GetIntArrayRegion (splitterMode, 0, TC_GRID_ROWS / 2, modeValues.data());
        env->GetIntArrayRegion (splitterMute, 0, TC_GRID_ROWS / 2, splitterMuteValues.data());
        env->GetFloatArrayRegion (splitterBalances, 0, TC_GRID_ROWS / 2, balanceValues.data());
        env->GetFloatArrayRegion (splitterLevelA, 0, TC_GRID_ROWS / 2, levelAValues.data());
        env->GetFloatArrayRegion (splitterLevelB, 0, TC_GRID_ROWS / 2, levelBValues.data());
        env->GetFloatArrayRegion (splitterFrequency, 0, TC_GRID_ROWS / 2, frequencyValues.data());
        if (parameterCount > 0)
        {
            env->GetIntArrayRegion (parameterIds, 0, parameterCount, parameterIdValues.data());
            env->GetFloatArrayRegion (parameterValues, 0, parameterCount, parameterValueValues.data());
        }
        if (bypassCount > 0)
        {
            env->GetIntArrayRegion (bypassBlocks, 0, bypassCount, bypassBlockValues.data());
            env->GetIntArrayRegion (bypassFlags, 0, bypassCount, bypassFlagValues.data());
        }

        return (jint) tc_engine_apply_rig_state (
            chainValues.data(), (int) chainCount,
            slotValues.data(), outputValues.data(),
            (int) gridRows, (int) gridColumns,
            levelValues.data(), panValues.data(),
            separateValues.data(), phaseValues.data(), muteValues.data(),
            outputLevelValues.data(), (int) mixerPairs,
            splitValues.data(), mixValues.data(), typeValues.data(),
            stereoValues.data(), modeValues.data(), splitterMuteValues.data(),
            balanceValues.data(), levelAValues.data(), levelBValues.data(),
            frequencyValues.data(), (int) splitterPairs,
            parameterIdValues.data(), parameterValueValues.data(),
            (int) parameterCount,
            bypassBlockValues.data(), bypassFlagValues.data(),
            (int) bypassCount);
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakePeakLevel (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_peak_level();
    }

    JNIEXPORT jfloatArray JNICALL
    Java_app_toneconquest_EngineNative_nativeReadOutputMetrics (JNIEnv* env, jobject)
    {
        jfloat values[3] { 0.0f, 0.0f, 0.0f };
        tc_engine_read_output_metrics (values, 3);
        jfloatArray result = env->NewFloatArray (3);
        if (result != nullptr)
            env->SetFloatArrayRegion (result, 0, 3, values);
        return result;
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeOutputChannelCount (JNIEnv*, jobject)
    {
        return (jint) tc_engine_output_channel_count();
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeInputPeakLevel (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_input_peak_level();
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeFeedbackLevel (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_feedback_level();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeInputClipCount (JNIEnv*, jobject)
    {
        return (jint) tc_engine_take_input_clip_count();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeOutputClipCount (JNIEnv*, jobject)
    {
        return (jint) tc_engine_take_output_clip_count();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeNonFiniteSampleCount (JNIEnv*, jobject)
    {
        return (jint) tc_engine_take_non_finite_sample_count();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeMissedBlockDeadlineCount (JNIEnv*, jobject)
    {
        return (jint) tc_engine_take_missed_block_deadline_count();
    }

    JNIEXPORT jdouble JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeAvgBlockTimeMs (JNIEnv*, jobject)
    {
        return (jdouble) tc_engine_take_avg_block_time_ms();
    }

    JNIEXPORT jdouble JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeMaxBlockTimeMs (JNIEnv*, jobject)
    {
        return (jdouble) tc_engine_take_max_block_time_ms();
    }

    JNIEXPORT jdouble JNICALL
    Java_app_toneconquest_EngineNative_nativeSessionSeconds (JNIEnv*, jobject)
    {
        return (jdouble) tc_engine_session_seconds();
    }

    JNIEXPORT jint JNICALL
    Java_app_toneconquest_EngineNative_nativeSetSafetyLimiter (JNIEnv*, jobject, jboolean enabled)
    {
        return (jint) tc_engine_set_safety_limiter (enabled == JNI_TRUE ? 1 : 0);
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeStudioGainReductionDb (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_studio_gain_reduction_db();
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeOpticalGainReductionDb (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_optical_gain_reduction_db();
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeVintageGainReductionDb (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_vintage_gain_reduction_db();
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeVcaGainReductionDb (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_vca_gain_reduction_db();
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeTubeGainReductionDb (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_tube_gain_reduction_db();
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeTakeDigitalGainReductionDb (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_take_digital_gain_reduction_db();
    }

    JNIEXPORT jfloat JNICALL
    Java_app_toneconquest_EngineNative_nativeGateGainReductionDb (JNIEnv*, jobject)
    {
        return (jfloat) tc_engine_gate_gain_reduction_db();
    }
}
