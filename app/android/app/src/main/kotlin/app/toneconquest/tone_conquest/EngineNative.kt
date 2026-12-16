package app.toneconquest.tone_conquest

/**
 * The Kotlin side of the C++ engine.
 *
 * Every function here is a direct call into tc_api.h through libtoneconquest.so.
 * The library is loaded once, when this class is first used.
 *
 * The function names and the package of this class must match
 * engine/android/jni_bridge.cpp.
 */
object EngineNative {
    init {
        System.loadLibrary("toneconquest")
    }

    external fun nativeVersion(): String
    external fun nativeApiVersion(): Int
    external fun nativeStart(): Int
    external fun nativeStartOutputOnly(): Int
    external fun nativeStop(): Int
    external fun nativeIsRunning(): Int
    external fun nativeJuceVersion(): String
    external fun nativeAudioDeviceName(): String
    external fun nativeAudioSampleRate(): Int
    external fun nativeInputChannels(): Int
    external fun nativeInputChannel(): Int
    external fun nativeSetInputChannel(channel: Int): Int
}
