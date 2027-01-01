package app.toneconquest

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
    external fun nativeListAudioDevices(isInput: Boolean): Array<String>
    external fun nativeSetAudioDevices(inputId: Int, outputId: Int): Int
    external fun nativeAudioInputDeviceId(): Int
    external fun nativeAudioOutputDeviceId(): Int
    external fun nativeRefreshAudioDevices(): Int
    external fun nativeAudioSampleRate(): Int
    external fun nativeSetAudioBufferMode(mode: Int): Int
    external fun nativeAudioBufferMode(): Int
    external fun nativeAudioBufferSize(): Int
    external fun nativeFixAudioGlitches(): Int
    external fun nativeSetAudioBufferFrames(frames: Int): Int
    external fun nativeStartLoopback(): Int
    external fun nativeLoopbackStatus(): Int
    external fun nativeLoopbackResult(): DoubleArray
    external fun nativeInputChannels(): Int
    external fun nativeInputChannel(): Int
    external fun nativeSetInputChannel(channel: Int): Int
    external fun nativeSetBypass(block: Int, bypassed: Boolean): Int
    external fun nativeSetBypassStates(blocks: IntArray, bypassed: IntArray): Int
    external fun nativeSetParameter(parameter: Int, value: Float): Int
    external fun nativeSetTunerEnabled(enabled: Boolean): Int
    external fun nativeTunerFrequencyHz(): Float
    external fun nativeSetTunerOutputMuted(muted: Boolean): Int
    external fun nativeSetMetronome(bpm: Float, level: Float, enabled: Boolean): Int
    external fun nativeMetronomeBeatCount(): Int
    external fun nativeProbeNamModel(path: String): IntArray
    external fun nativeLoadNamModel(path: String): Int
    external fun nativeUnloadNamModel(): Int
    external fun nativeNamModelLoaded(): Int
    external fun nativeLoadIr(path: String): Int
    external fun nativeUnloadIr(): Int
    external fun nativeIrLoaded(): Int
    external fun nativeLoadBackingTrack(path: String): Int
    external fun nativeUnloadBackingTrack(): Int
    external fun nativeBackingTrackLoaded(): Int
    external fun nativeSetBackingTrackPlaying(playing: Boolean): Int
    external fun nativeBackingTrackPlaying(): Int
    external fun nativeSetBackingTrackLoop(loop: Boolean): Int
    external fun nativeBackingTrackLoop(): Int
    external fun nativeSetBackingTrackVolume(volume: Float): Int
    external fun nativeBackingTrackVolume(): Float
    external fun nativeBackingTrackFrames(): Int
    external fun nativeBackingTrackPositionFrames(): Int
    external fun nativeStartRecording(path: String): Int
    external fun nativeStopRecording(): Int
    external fun nativeIsRecording(): Int
    external fun nativeRecordingFrames(): Int
    external fun nativeSetChainOrder(blocks: IntArray): Int
    external fun nativeSetGridRouting(
        slots: IntArray,
        outputs: IntArray,
        rows: Int,
        columns: Int,
    ): Int
    external fun nativeSetGridMixer(
        levels: FloatArray,
        pans: FloatArray,
        separateB: IntArray,
        phaseB: IntArray,
        mute: IntArray,
        outputLevels: FloatArray,
        pairs: Int,
    ): Int
    external fun nativeSetGridSplitter(
        splitColumns: IntArray,
        mixColumns: IntArray,
        types: IntArray,
        stereo: IntArray,
        mode: IntArray,
        mute: IntArray,
        balances: FloatArray,
        levelA: FloatArray,
        levelB: FloatArray,
        frequencies: FloatArray,
        pairs: Int,
    ): Int
    external fun nativeApplyRigState(
        chainOrder: IntArray,
        gridSlots: IntArray,
        gridOutputs: IntArray,
        gridRows: Int,
        gridColumns: Int,
        mixerLevels: FloatArray,
        mixerPans: FloatArray,
        mixerSeparateB: IntArray,
        mixerPhaseB: IntArray,
        mixerMute: IntArray,
        mixerOutputLevels: FloatArray,
        mixerPairs: Int,
        splitColumns: IntArray,
        mixColumns: IntArray,
        splitterTypes: IntArray,
        splitterStereo: IntArray,
        splitterMode: IntArray,
        splitterMute: IntArray,
        splitterBalances: FloatArray,
        splitterLevelA: FloatArray,
        splitterLevelB: FloatArray,
        splitterFrequency: FloatArray,
        splitterPairs: Int,
        parameterIds: IntArray,
        parameterValues: FloatArray,
        parameterCount: Int,
        bypassBlocks: IntArray,
        bypassFlags: IntArray,
        bypassCount: Int,
    ): Int
    external fun nativeTakePeakLevel(): Float
    external fun nativeReadOutputMetrics(): FloatArray
    external fun nativeOutputChannelCount(): Int
    external fun nativeTakeInputPeakLevel(): Float
    external fun nativeTakeFeedbackLevel(): Float
    external fun nativeTakeInputClipCount(): Int
    external fun nativeTakeOutputClipCount(): Int
    external fun nativeTakeNonFiniteSampleCount(): Int
    external fun nativeTakeMissedBlockDeadlineCount(): Int
    external fun nativeTakeAvgBlockTimeMs(): Double
    external fun nativeTakeMaxBlockTimeMs(): Double
    external fun nativeSessionSeconds(): Double
    external fun nativeSetSafetyLimiter(enabled: Boolean): Int
    external fun nativeTakeStudioGainReductionDb(): Float
    external fun nativeTakeOpticalGainReductionDb(): Float
    external fun nativeTakeVintageGainReductionDb(): Float
    external fun nativeTakeVcaGainReductionDb(): Float
    external fun nativeTakeTubeGainReductionDb(): Float
    external fun nativeTakeDigitalGainReductionDb(): Float
    external fun nativeGateGainReductionDb(): Float
}
