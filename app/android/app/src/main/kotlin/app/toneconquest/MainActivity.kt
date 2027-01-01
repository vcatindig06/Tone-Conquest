package app.toneconquest

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.Context
import android.content.IntentFilter
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.midi.MidiDevice
import android.media.midi.MidiDeviceInfo
import android.media.midi.MidiInputPort
import android.media.midi.MidiManager
import android.media.midi.MidiOutputPort
import android.media.midi.MidiReceiver
import android.net.Uri
import android.hardware.usb.UsbManager
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.os.Bundle
import android.os.Debug
import android.os.SystemClock
import android.system.Os
import android.system.OsConstants
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.rmsl.juce.Java
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Flutter/native boundary for the audio engine and offline preset storage.
 *
 * The audio callback only receives atomic parameter/bypass commands through
 * tc_api.h. Preset document I/O runs on the Android UI thread and never on the
 * audio callback.
 */
class MainActivity : FlutterActivity() {
    private var engineChannel: MethodChannel? = null
    private var audioManager: AudioManager? = null
    private var pendingStart: MethodChannel.Result? = null
    private var pendingDocumentResult: MethodChannel.Result? = null
    private var pendingExportJson: String? = null
    private var pendingExportFile: File? = null
    private var pendingDocumentImport = false
    private var pendingNamResult: MethodChannel.Result? = null
    private var pendingUploadResult: MethodChannel.Result? = null
    private var pendingIrResult: MethodChannel.Result? = null
    private var pendingBackingResult: MethodChannel.Result? = null
    private var activeRecordingPath: String? = null
    private val namModelExecutor = Executors.newSingleThreadExecutor()
    private var lastCpuSampleTicks = 0L
    private var lastCpuSampleMs = 0L
    private var midiChannel: MethodChannel? = null
    private var midiManager: MidiManager? = null
    private var midiDevice: MidiDevice? = null
    private var midiConnectedId: Int? = null
    private var midiConnectedName: String? = null
    private val midiOutputPorts = mutableListOf<MidiOutputPort>()
    private val midiInputPorts = mutableListOf<MidiInputPort>()
    private var midiReceiverRegistered = false
    private val midiBroadcastReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            refreshMidiDevices()
        }
    }

    private val audioDeviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<AudioDeviceInfo>) {
            handleAudioDevicesChanged(addedDevices)
        }

        override fun onAudioDevicesRemoved(removedDevices: Array<AudioDeviceInfo>) {
            handleAudioDevicesChanged(removedDevices)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        Java.initialiseJUCE(this)
        super.onCreate(savedInstanceState)
    }

    private fun handleAudioDevicesChanged(devices: Array<AudioDeviceInfo>) {
        val usbChanged = devices.any { isUsbAudioType(it.type) }
        val reopened = EngineNative.nativeRefreshAudioDevices()
        if (usbChanged || reopened != 0) {
            engineChannel?.invokeMethod("audioDevicesChanged", reopened == 1)
        }
    }

    private fun isUsbAudioType(type: Int): Boolean {
        return type == AudioDeviceInfo.TYPE_USB_DEVICE ||
            type == AudioDeviceInfo.TYPE_USB_ACCESSORY ||
            type == AudioDeviceInfo.TYPE_USB_HEADSET
    }

    private fun registerAudioDeviceCallback() {
        val manager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        audioManager = manager
        manager.registerAudioDeviceCallback(audioDeviceCallback, null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerAudioDeviceCallback()
        applySavedAudioBufferMode()

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        engineChannel = channel
        val midi = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MIDI_CHANNEL)
        midiChannel = midi
        midiManager = getSystemService(Context.MIDI_SERVICE) as? MidiManager
        midi.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "listDevices" -> result.success(midiDevicesJson())
                    "refresh" -> {
                        refreshMidiDevices()
                        result.success(true)
                    }
                    "connect" -> connectMidiDevice(call.argument<Int>("id"), result)
                    "disconnect" -> {
                        disconnectMidi()
                        result.success(true)
                    }
                    "send" -> {
                        val raw = call.argument<List<Number>>("bytes") ?: emptyList()
                        result.success(sendMidi(raw.map { it.toInt() and 0xFF }))
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Throwable) {
                result.error("midi_error", error.message ?: "MIDI operation failed", null)
            }
        }
        registerMidiReceiver()
        channel.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "version" -> result.success(EngineNative.nativeVersion())
                        "apiVersion" -> result.success(EngineNative.nativeApiVersion())
                        "juceVersion" -> result.success(EngineNative.nativeJuceVersion())
                        "start" -> startWithPermission(result)
                        "stop" -> result.success(EngineNative.nativeStop() == 0)
                        "audioPermissionGranted" -> result.success(
                            checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                                PackageManager.PERMISSION_GRANTED
                        )
                        "isRunning" -> result.success(EngineNative.nativeIsRunning() == 1)
                        "audioDeviceName" -> result.success(EngineNative.nativeAudioDeviceName())
                        "audioSampleRate" -> result.success(EngineNative.nativeAudioSampleRate())
                        "audioBufferMode" -> result.success(EngineNative.nativeAudioBufferMode())
                        "audioBufferSize" -> result.success(EngineNative.nativeAudioBufferSize())
                        "setAudioBufferMode" -> {
                            val mode = call.argument<Int>("mode") ?: -1
                            val changed = EngineNative.nativeSetAudioBufferMode(mode) == 0
                            if (changed) {
                                getSharedPreferences(AUDIO_PREFERENCES, MODE_PRIVATE)
                                    .edit()
                                    .putInt(PREF_AUDIO_BUFFER_MODE, mode)
                                    .apply()
                            }
                            result.success(changed)
                        }
                        "fixAudioGlitches" -> {
                            val fixed = EngineNative.nativeFixAudioGlitches() == 0
                            if (fixed) {
                                getSharedPreferences(AUDIO_PREFERENCES, MODE_PRIVATE)
                                    .edit()
                                    .putInt(PREF_AUDIO_BUFFER_MODE, BUFFER_MODE_GLITCH_FIX)
                                    .apply()
                            }
                            result.success(fixed)
                        }
                        "listAudioDevices" -> result.success(listAudioDevices())
                        "setAudioDevices" -> {
                            val inputId = call.argument<Int>("inputId") ?: -1
                            val outputId = call.argument<Int>("outputId") ?: -1
                            val changed = EngineNative.nativeSetAudioDevices(inputId, outputId) == 0
                            if (changed) {
                                getSharedPreferences(AUDIO_PREFERENCES, MODE_PRIVATE)
                                    .edit()
                                    .putInt(PREF_AUDIO_INPUT_DEVICE, inputId)
                                    .putInt(PREF_AUDIO_OUTPUT_DEVICE, outputId)
                                    .apply()
                            }
                            result.success(changed)
                        }
                        "audioInputDeviceId" -> result.success(EngineNative.nativeAudioInputDeviceId())
                        "audioOutputDeviceId" -> result.success(EngineNative.nativeAudioOutputDeviceId())
                        "refreshAudioDevices" -> result.success(
                            EngineNative.nativeRefreshAudioDevices() >= 0
                        )
                        "inputChannels" -> result.success(EngineNative.nativeInputChannels())
                        "inputChannel" -> result.success(EngineNative.nativeInputChannel())
                        "setInputChannel" -> {
                            val channel = call.argument<Int>("channel") ?: -1
                            result.success(EngineNative.nativeSetInputChannel(channel) == 0)
                        }
                        "setBypass" -> {
                            val block = call.argument<Int>("block") ?: -1
                            val bypassed = call.argument<Boolean>("bypassed") ?: false
                            result.success(EngineNative.nativeSetBypass(block, bypassed) == 0)
                        }
                        "setBypassStates" -> {
                            val blocks = (call.argument<List<Int>>("blocks") ?: emptyList()).toIntArray()
                            val bypassed = (call.argument<List<Int>>("bypassed") ?: emptyList()).toIntArray()
                            result.success(
                                blocks.size == bypassed.size &&
                                    EngineNative.nativeSetBypassStates(blocks, bypassed) == 0,
                            )
                        }
                        "setParameter" -> {
                            val parameter = call.argument<Int>("parameter") ?: -1
                            val value = call.argument<Double>("value")?.toFloat() ?: Float.NaN
                            result.success(EngineNative.nativeSetParameter(parameter, value) == 0)
                        }
                        "setChainOrder" -> {
                            val blocks = call.argument<List<Int>>("blocks") ?: emptyList()
                            result.success(EngineNative.nativeSetChainOrder(blocks.toIntArray()) == 0)
                        }
                        "setGridRouting" -> {
                            val slots = call.argument<List<Int>>("slots") ?: emptyList()
                            val outputs = call.argument<List<Int>>("outputs") ?: emptyList()
                            val rows = call.argument<Int>("rows") ?: 0
                            val columns = call.argument<Int>("columns") ?: 0
                            result.success(
                                EngineNative.nativeSetGridRouting(
                                    slots.toIntArray(),
                                    outputs.toIntArray(),
                                    rows,
                                    columns,
                                ) == 0
                            )
                        }
                        "setGridMixer" -> {
                            val levels = (call.argument<List<Double>>("levels") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val pans = (call.argument<List<Double>>("pans") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val separateB = (call.argument<List<Boolean>>("separateB") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val phaseB = (call.argument<List<Boolean>>("phaseB") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val mute = (call.argument<List<Boolean>>("mute") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val outputLevels = (call.argument<List<Double>>("outputLevels") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val pairs = call.argument<Int>("pairs") ?: 0
                            result.success(
                                EngineNative.nativeSetGridMixer(
                                    levels,
                                    pans,
                                    separateB,
                                    phaseB,
                                    mute,
                                    outputLevels,
                                    pairs,
                                ) == 0
                            )
                        }
                        "setGridSplitter" -> {
                            val splitColumns = (call.argument<List<Int>>("splitColumns") ?: emptyList()).toIntArray()
                            val mixColumns = (call.argument<List<Int>>("mixColumns") ?: emptyList()).toIntArray()
                            val types = (call.argument<List<Int>>("types") ?: emptyList()).toIntArray()
                            val stereo = (call.argument<List<Boolean>>("stereo") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val mode = (call.argument<List<Boolean>>("mode") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val mute = (call.argument<List<Boolean>>("mute") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val balances = (call.argument<List<Double>>("balances") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val levelA = (call.argument<List<Double>>("levelA") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val levelB = (call.argument<List<Double>>("levelB") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val frequencies = (call.argument<List<Double>>("frequencies") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val pairs = call.argument<Int>("pairs") ?: 0
                            result.success(
                                EngineNative.nativeSetGridSplitter(
                                    splitColumns,
                                    mixColumns,
                                    types,
                                    stereo,
                                    mode,
                                    mute,
                                    balances,
                                    levelA,
                                    levelB,
                                    frequencies,
                                    pairs,
                                ) == 0
                            )
                        }
                        "applyRigState" -> {
                            val chainOrder = (call.argument<List<Int>>("chainOrder") ?: emptyList()).toIntArray()
                            val gridSlots = (call.argument<List<Int>>("gridSlots") ?: emptyList()).toIntArray()
                            val gridOutputs = (call.argument<List<Int>>("gridOutputs") ?: emptyList()).toIntArray()
                            val gridRows = call.argument<Int>("gridRows") ?: 0
                            val gridColumns = call.argument<Int>("gridColumns") ?: 0
                            val mixerLevels = (call.argument<List<Double>>("mixerLevels") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val mixerPans = (call.argument<List<Double>>("mixerPans") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val mixerSeparateB = (call.argument<List<Boolean>>("mixerSeparateB") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val mixerPhaseB = (call.argument<List<Boolean>>("mixerPhaseB") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val mixerMute = (call.argument<List<Boolean>>("mixerMute") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val mixerOutputLevels = (call.argument<List<Double>>("mixerOutputLevels") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val mixerPairs = call.argument<Int>("mixerPairs") ?: 0
                            val splitColumns = (call.argument<List<Int>>("splitColumns") ?: emptyList()).toIntArray()
                            val mixColumns = (call.argument<List<Int>>("mixColumns") ?: emptyList()).toIntArray()
                            val splitterTypes = (call.argument<List<Int>>("splitterTypes") ?: emptyList()).toIntArray()
                            val splitterStereo = (call.argument<List<Boolean>>("splitterStereo") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val splitterMode = (call.argument<List<Boolean>>("splitterMode") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val splitterMute = (call.argument<List<Boolean>>("splitterMute") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val splitterBalances = (call.argument<List<Double>>("splitterBalances") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val splitterLevelA = (call.argument<List<Double>>("splitterLevelA") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val splitterLevelB = (call.argument<List<Double>>("splitterLevelB") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val splitterFrequencies = (call.argument<List<Double>>("splitterFrequencies") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val splitterPairs = call.argument<Int>("splitterPairs") ?: 0
                            val parameterIds = (call.argument<List<Int>>("parameterIds") ?: emptyList()).toIntArray()
                            val parameterValues = (call.argument<List<Double>>("parameterValues") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val parameterCount = call.argument<Int>("parameterCount") ?: 0
                            val bypassBlocks = (call.argument<List<Int>>("bypassBlocks") ?: emptyList()).toIntArray()
                            val bypassFlags = (call.argument<List<Int>>("bypassFlags") ?: emptyList()).toIntArray()
                            val bypassCount = call.argument<Int>("bypassCount") ?: 0
                            result.success(
                                EngineNative.nativeApplyRigState(
                                    chainOrder,
                                    gridSlots,
                                    gridOutputs,
                                    gridRows,
                                    gridColumns,
                                    mixerLevels,
                                    mixerPans,
                                    mixerSeparateB,
                                    mixerPhaseB,
                                    mixerMute,
                                    mixerOutputLevels,
                                    mixerPairs,
                                    splitColumns,
                                    mixColumns,
                                    splitterTypes,
                                    splitterStereo,
                                    splitterMode,
                                    splitterMute,
                                    splitterBalances,
                                    splitterLevelA,
                                    splitterLevelB,
                                    splitterFrequencies,
                                    splitterPairs,
                                    parameterIds,
                                    parameterValues,
                                    parameterCount,
                                    bypassBlocks,
                                    bypassFlags,
                                    bypassCount,
                                ) == 0,
                            )
                        }
                        "selectNamModel" -> launchNamModelImport(result)
                        "saveNamModel" -> saveDownloadedNamModel(
                            call.argument<String>("name"),
                            call.argument<ByteArray>("bytes"),
                            result,
                        )
                        "pickUploadFile" -> launchUploadFilePicker(result)
                        "listNamModels" -> result.success(listNamModels())
                        "probeNamModel" -> probeNamModelById(call.argument<String>("id"), result)
                        "loadNamModel" -> loadNamModelById(call.argument<String>("id"), result)
                        "deleteNamModel" -> deleteNamModelById(call.argument<String>("id"), result)
                        "exportNamModel" -> {
                            val target = requireNamModelFile(call.argument<String>("id"))
                            val name = namModelDisplayName(target.name)
                            launchFileExport(name, target, namModelMime(target), result)
                        }
                        "shareNamModel" -> {
                            val target = requireNamModelFile(call.argument<String>("id"))
                            val name = namModelDisplayName(target.name)
                            shareStoredFile(target, namModelMime(target), name)
                            result.success(true)
                        }
                        "unloadNamModel" -> {
                            val status = EngineNative.nativeUnloadNamModel()
                            if (status == 0) {
                                getSharedPreferences(NAM_PREFERENCES, MODE_PRIVATE)
                                    .edit()
                                    .remove(PREF_ACTIVE_NAM_MODEL)
                                    .remove(PREF_ACTIVE_NAM_MODEL_NAME)
                                    .apply()
                                result.success(true)
                            } else {
                                result.error("nam_unload_pending", "NAM model swap is still pending.", status)
                            }
                        }
                        "namModelLoaded" -> result.success(EngineNative.nativeNamModelLoaded() == 1)
                        "selectIr" -> launchIrImport(result)
                        "unloadIr" -> {
                            val status = EngineNative.nativeUnloadIr()
                            if (status == 0) {
                                getSharedPreferences(IR_PREFERENCES, MODE_PRIVATE)
                                    .edit()
                                    .remove(PREF_ACTIVE_IR_PATH)
                                    .remove(PREF_ACTIVE_IR_NAME)
                                    .apply()
                                result.success(true)
                            } else {
                                result.error("ir_unload_pending", "Impulse response swap is still pending.", status)
                            }
                        }
                        "irLoaded" -> result.success(EngineNative.nativeIrLoaded() == 1)
                        "irName" -> result.success(
                            getSharedPreferences(IR_PREFERENCES, MODE_PRIVATE)
                                .getString(PREF_ACTIVE_IR_NAME, null)
                        )
                        "exportIr" -> {
                            val target = activeIrFile()
                            launchFileExport(
                                activeIrDisplayName(target),
                                target,
                                "audio/wav",
                                result,
                            )
                        }
                        "shareIr" -> {
                            val target = activeIrFile()
                            shareStoredFile(
                                target,
                                "audio/wav",
                                activeIrDisplayName(target),
                            )
                            result.success(true)
                        }
                        "selectBackingTrack" -> launchBackingTrackImport(result)
                        "unloadBackingTrack" -> {
                            val status = EngineNative.nativeUnloadBackingTrack()
                            if (status == 0) {
                                getSharedPreferences(BACKING_PREFERENCES, MODE_PRIVATE)
                                    .edit()
                                    .remove(PREF_ACTIVE_BACKING_PATH)
                                    .remove(PREF_ACTIVE_BACKING_NAME)
                                    .apply()
                                result.success(true)
                            } else {
                                result.error("backing_track_unload_failed", "Backing track could not be unloaded.", status)
                            }
                        }
                        "backingTrackLoaded" -> result.success(EngineNative.nativeBackingTrackLoaded() == 1)
                        "backingTrackName" -> result.success(
                            getSharedPreferences(BACKING_PREFERENCES, MODE_PRIVATE)
                                .getString(PREF_ACTIVE_BACKING_NAME, null)
                        )
                        "setBackingTrackPlaying" -> {
                            val playing = call.argument<Boolean>("playing") ?: false
                            result.success(EngineNative.nativeSetBackingTrackPlaying(playing) == 0)
                        }
                        "backingTrackPlaying" -> result.success(EngineNative.nativeBackingTrackPlaying() == 1)
                        "setBackingTrackLoop" -> {
                            val loop = call.argument<Boolean>("loop") ?: true
                            result.success(EngineNative.nativeSetBackingTrackLoop(loop) == 0)
                        }
                        "backingTrackLoop" -> result.success(EngineNative.nativeBackingTrackLoop() == 1)
                        "setBackingTrackVolume" -> {
                            val volume = (call.argument<Double>("volume") ?: 0.0).toFloat()
                            result.success(EngineNative.nativeSetBackingTrackVolume(volume) == 0)
                        }
                        "backingTrackVolume" -> result.success(
                            EngineNative.nativeBackingTrackVolume().toDouble()
                        )
                        "backingTrackFrames" -> result.success(EngineNative.nativeBackingTrackFrames())
                        "backingTrackPositionFrames" -> result.success(
                            EngineNative.nativeBackingTrackPositionFrames()
                        )
                        "startRecording" -> startRecording(result)
                        "stopRecording" -> stopRecording(result)
                        "isRecording" -> result.success(EngineNative.nativeIsRecording() == 1)
                        "recordingFrames" -> result.success(EngineNative.nativeRecordingFrames())
                        "recordingPath" -> result.success(activeRecordingPath)
                        "setTunerEnabled" -> {
                            val enabled = call.argument<Boolean>("enabled") ?: false
                            result.success(EngineNative.nativeSetTunerEnabled(enabled) == 0)
                        }
                        "tunerFrequencyHz" -> result.success(
                            EngineNative.nativeTunerFrequencyHz().toDouble()
                        )
                        "setTunerOutputMuted" -> {
                            val muted = call.argument<Boolean>("muted") ?: false
                            result.success(EngineNative.nativeSetTunerOutputMuted(muted) == 0)
                        }
                        "setMetronome" -> {
                            val bpm = (call.argument<Double>("bpm") ?: 120.0).toFloat()
                            val level = (call.argument<Double>("level") ?: 0.25).toFloat()
                            val enabled = call.argument<Boolean>("enabled") ?: false
                            result.success(
                                EngineNative.nativeSetMetronome(bpm, level, enabled) == 0
                            )
                        }
                        "metronomeBeatCount" -> result.success(
                            EngineNative.nativeMetronomeBeatCount()
                        )
                        "namModelName" -> result.success(
                            getSharedPreferences(NAM_PREFERENCES, MODE_PRIVATE)
                                .getString(PREF_ACTIVE_NAM_MODEL_NAME, null)
                        )
                        "takePeakLevel" -> result.success(EngineNative.nativeTakePeakLevel().toDouble())
                        "takeInputPeakLevel" -> result.success(EngineNative.nativeTakeInputPeakLevel().toDouble())
                        "takeFeedbackLevel" -> result.success(EngineNative.nativeTakeFeedbackLevel().toDouble())
                        "takeInputClipCount" -> result.success(EngineNative.nativeTakeInputClipCount())
                        "takeOutputClipCount" -> result.success(EngineNative.nativeTakeOutputClipCount())
                        "takeNonFiniteSampleCount" -> result.success(EngineNative.nativeTakeNonFiniteSampleCount())
                        "takeMissedBlockDeadlineCount" -> result.success(EngineNative.nativeTakeMissedBlockDeadlineCount())
                        "takeAvgBlockTimeMs" -> result.success(EngineNative.nativeTakeAvgBlockTimeMs())
                        "takeMaxBlockTimeMs" -> result.success(EngineNative.nativeTakeMaxBlockTimeMs())
                        "sessionSeconds" -> result.success(EngineNative.nativeSessionSeconds())
                        "writeSamplerCsv" -> {
                            val content = call.argument<String>("content").orEmpty()
                            val directory = File(filesDir, "audio-sampler").apply { if (!exists()) mkdirs() }
                            val stamp = SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US).format(Date())
                            val file = File(directory, "tone-conquest-audio-$stamp.csv")
                            file.writeText(content, Charsets.UTF_8)
                            result.success(file.absolutePath)
                        }
                        "shareSamplerCsv" -> {
                            val path = call.argument<String>("path")
                                ?: throw IllegalArgumentException("Missing sampler CSV path")
                            val directory = File(filesDir, "audio-sampler").canonicalFile
                            val file = File(path).canonicalFile
                            if (file.parentFile != directory || !file.isFile) {
                                result.success(false)
                            } else {
                                shareStoredFile(file, "text/csv", file.name)
                                result.success(true)
                            }
                        }
                        "setSafetyLimiter" -> result.success(EngineNative.nativeSetSafetyLimiter(call.argument<Boolean>("enabled") == true) == 0)
                        "takeStudioGainReductionDb" -> result.success(EngineNative.nativeTakeStudioGainReductionDb().toDouble())
                        "takeOpticalGainReductionDb" -> result.success(EngineNative.nativeTakeOpticalGainReductionDb().toDouble())
                        "takeVintageGainReductionDb" -> result.success(EngineNative.nativeTakeVintageGainReductionDb().toDouble())
                        "takeVcaGainReductionDb" -> result.success(EngineNative.nativeTakeVcaGainReductionDb().toDouble())
                        "takeTubeGainReductionDb" -> result.success(EngineNative.nativeTakeTubeGainReductionDb().toDouble())
                        "takeDigitalGainReductionDb" -> result.success(EngineNative.nativeTakeDigitalGainReductionDb().toDouble())
                        "gateGainReductionDb" -> result.success(EngineNative.nativeGateGainReductionDb().toDouble())
                        "cpuLoadPercent" -> result.success(cpuLoadPercent())
                        "memoryUsagePercent" -> result.success(memoryUsagePercent())

                        "listPresets" -> result.success(listPresets())
                        "loadPreset" -> result.success(readPreset(requirePresetId(call.argument<String>("id"))))
                        "savePreset" -> {
                            val id = call.argument<String>("id") ?: UUID.randomUUID().toString()
                            val name = call.argument<String>("name")?.trim().orEmpty()
                            val json = call.argument<String>("json").orEmpty()
                            result.success(savePreset(id, name, json))
                        }
                        "renamePreset" -> {
                            val id = requirePresetId(call.argument<String>("id"))
                            val name = call.argument<String>("name")?.trim().orEmpty()
                            result.success(renamePreset(id, name))
                        }
                        "deletePreset" -> result.success(deletePreset(requirePresetId(call.argument<String>("id"))))
                        "importPreset" -> launchPresetImport(result)
                        "exportPreset" -> {
                            val json = call.argument<String>("json").orEmpty()
                            JSONObject(json)
                            val filename = safeExportName(call.argument<String>("filename"))
                            launchPresetExport(filename, json, result)
                        }
                        "sharePreset" -> {
                            val json = call.argument<String>("json").orEmpty()
                            JSONObject(json)
                            sharePreset(json, call.argument<String>("name") ?: "Tone Conquest preset")
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Throwable) {
                    result.error("tone_conquest_error", error.message ?: "Operation failed", null)
                }
            }
    }

    private fun registerMidiReceiver() {
        if (midiReceiverRegistered) return
        try {
            val filter = IntentFilter().apply {
                addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
                addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
            }
            ContextCompat.registerReceiver(
                this,
                midiBroadcastReceiver,
                filter,
                ContextCompat.RECEIVER_NOT_EXPORTED,
            )
            midiReceiverRegistered = true
        } catch (_: Throwable) {
            midiReceiverRegistered = false
        }
    }

    private fun midiDevicesJson(): List<Map<String, Any>> {
        val manager = midiManager ?: return emptyList()
        val devices = try {
            manager.devices
        } catch (_: Throwable) {
            return emptyList()
        }
        return devices.map { info ->
            mapOf(
                "id" to info.id,
                "name" to (info.properties.getString(MidiDeviceInfo.PROPERTY_NAME)
                    ?: info.properties.getString(MidiDeviceInfo.PROPERTY_PRODUCT) 
                    ?: "MIDI device"),
                "inputPorts" to info.inputPortCount,
                "outputPorts" to info.outputPortCount,
                "connected" to (info.id == midiConnectedId),
            )
        }
    }

    private fun refreshMidiDevices() {
        val payload = midiDevicesJson()
        Handler(Looper.getMainLooper()).post {
            midiChannel?.invokeMethod("midiDevicesChanged", payload)
        }
    }

    private fun notifyMidiConnection() {
        val payload = mapOf(
            "id" to midiConnectedId,
            "name" to midiConnectedName,
            "connected" to (midiConnectedId != null),
        )
        Handler(Looper.getMainLooper()).post {
            midiChannel?.invokeMethod("midiConnectionChanged", payload)
        }
    }

    private fun connectMidiDevice(id: Int?, result: MethodChannel.Result) {
        if (id == null) {
            result.error("midi_error", "Missing MIDI device id", null)
            return
        }
        val manager = midiManager
        if (manager == null) {
            result.error("midi_error", "MIDI is not supported on this device", null)
            return
        }
        val info = manager.devices.firstOrNull { it.id == id }
        if (info == null) {
            result.error("midi_error", "MIDI device is not available", null)
            return
        }
        disconnectMidi()
        try {
            manager.openDevice(
                info,
                { device ->
                    if (device == null) {
                        val payload = mapOf(
                            "id" to id,
                            "name" to null,
                            "connected" to false,
                        )
                        Handler(Looper.getMainLooper()).post {
                            midiChannel?.invokeMethod("midiConnectionChanged", payload)
                        }
                        result.error("midi_error", "Could not open MIDI device", null)
                        return@openDevice
                    }
                    midiDevice = device
                    midiConnectedId = info.id
                    midiConnectedName = info.properties.getString(MidiDeviceInfo.PROPERTY_NAME)
                        ?: info.properties.getString(MidiDeviceInfo.PROPERTY_PRODUCT)
                        ?: "MIDI device"
                    val receiver = object : MidiReceiver() {
                        override fun onSend(msg: ByteArray, offset: Int, count: Int, timestamp: Long) {
                            if (count <= 0) return
                            val bytes = IntArray(count) { msg[offset + it].toInt() and 0xFF }.toList()
                            Handler(Looper.getMainLooper()).post {
                                midiChannel?.invokeMethod("midiMessage", bytes)
                            }
                        }
                    }
                    for (port in 0 until info.outputPortCount) {
                        try {
                            val outputPort = device.openOutputPort(port)
                            if (outputPort != null) {
                                outputPort.connect(receiver)
                                midiOutputPorts.add(outputPort)
                            }
                        } catch (_: Throwable) {
                        }
                    }
                    for (port in 0 until info.inputPortCount) {
                        try {
                            device.openInputPort(port)?.let { midiInputPorts.add(it) }
                        } catch (_: Throwable) {
                        }
                    }
                    notifyMidiConnection()
                    refreshMidiDevices()
                    result.success(true)
                },
                Handler(Looper.getMainLooper()),
            )
        } catch (error: Throwable) {
            result.error("midi_error", error.message ?: "Could not open MIDI device", null)
        }
    }

    private fun disconnectMidi() {
        for (port in midiOutputPorts) {
            try {
                port.close()
            } catch (_: Throwable) {
            }
        }
        midiOutputPorts.clear()
        for (port in midiInputPorts) {
            try {
                port.close()
            } catch (_: Throwable) {
            }
        }
        midiInputPorts.clear()
        try {
            midiDevice?.close()
        } catch (_: Throwable) {
        }
        midiDevice = null
        if (midiConnectedId != null) {
            midiConnectedId = null
            midiConnectedName = null
            notifyMidiConnection()
            refreshMidiDevices()
        }
    }

    private fun sendMidi(bytes: List<Int>): Boolean {
        if (bytes.isEmpty() || midiInputPorts.isEmpty()) return false
        val data = ByteArray(bytes.size) { bytes[it].toByte() }
        var sent = false
        for (port in midiInputPorts) {
            try {
                port.send(data, 0, data.size)
                sent = true
            } catch (_: Throwable) {
            }
        }
        return sent
    }

    /** Process CPU use as a 0..100 share of one core, sampled between calls. */
    private fun cpuLoadPercent(): Double {
        return try {
            val stat = File("/proc/self/stat").readText()
            val end = stat.lastIndexOf(')')
            if (end < 0) return 0.0
            val fields = stat.substring(end + 2).split(' ')
            val utime = fields.getOrNull(11)?.toLongOrNull() ?: return 0.0
            val stime = fields.getOrNull(12)?.toLongOrNull() ?: return 0.0
            val ticks = utime + stime
            val now = SystemClock.elapsedRealtime()
            val lastTicks = lastCpuSampleTicks
            val lastMs = lastCpuSampleMs
            lastCpuSampleTicks = ticks
            lastCpuSampleMs = now
            if (lastMs == 0L || now <= lastMs) return 0.0
            val clockTicks = Os.sysconf(OsConstants._SC_CLK_TCK).toDouble()
            if (clockTicks <= 0.0) return 0.0
            val deltaTicks = (ticks - lastTicks).coerceAtLeast(0L)
            val deltaSeconds = (now - lastMs) / 1000.0
            ((deltaTicks / clockTicks) / deltaSeconds * 100.0).coerceIn(0.0, 100.0)
        } catch (_: Throwable) {
            0.0
        }
    }

    /** App memory use (PSS) as a 0..100 share of total device memory. */
    private fun memoryUsagePercent(): Double {
        return try {
            val info = Debug.MemoryInfo()
            Debug.getMemoryInfo(info)
            val manager = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            val deviceInfo = ActivityManager.MemoryInfo()
            manager?.getMemoryInfo(deviceInfo)
            val totalKb = deviceInfo.totalMem / 1024.0
            if (totalKb <= 0.0) return 0.0
            (info.totalPss / totalKb * 100.0).coerceIn(0.0, 100.0)
        } catch (_: Throwable) {
            0.0
        }
    }

    private fun startRecording(result: MethodChannel.Result) {
        val directory = File(filesDir, "recordings").apply { if (!exists()) mkdirs() }
        val stamp = SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US).format(Date())
        val file = File(directory, "tone-conquest-$stamp.wav")
        val status = EngineNative.nativeStartRecording(file.absolutePath)
        if (status == 0) {
            activeRecordingPath = file.absolutePath
            result.success(file.absolutePath)
        } else {
            if (status != 3) file.delete()
            result.error(
                "recording_failed",
                when (status) {
                    1 -> "Start the audio engine before recording."
                    2 -> "Could not open the recording file."
                    else -> "Recording is already running."
                },
                status,
            )
        }
    }

    private fun stopRecording(result: MethodChannel.Result) {
        val status = EngineNative.nativeStopRecording()
        val path = activeRecordingPath
        activeRecordingPath = null
        if (status == 0) {
            result.success(path ?: "")
        } else {
            result.error("recording_failed", "Could not stop recording.", status)
        }
    }

    private fun startWithPermission(result: MethodChannel.Result) {
        val granted = checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

        if (granted) {
            startWithNamModelRestore(result, outputOnly = false)
            return
        }

        pendingStart = result
        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST_RECORD_AUDIO)
    }

    private fun listAudioDevices(): Map<String, Any> {
        return mapOf(
            "inputs" to parseAudioDevices(EngineNative.nativeListAudioDevices(true)),
            "outputs" to parseAudioDevices(EngineNative.nativeListAudioDevices(false)),
        )
    }

    private fun parseAudioDevices(raw: Array<String>): List<Map<String, Any>> {
        val devices = ArrayList<Map<String, Any>>()
        var index = 0
        while (index + 2 < raw.size) {
            val id = raw[index].toIntOrNull()
            if (id != null) {
                devices.add(
                    mapOf(
                        "id" to id,
                        "name" to raw[index + 2],
                        "isUsb" to (raw[index + 1] == "1"),
                    )
                )
            }
            index += 3
        }
        return devices
    }

    private fun applySavedAudioDevices() {
        val preferences = getSharedPreferences(AUDIO_PREFERENCES, MODE_PRIVATE)
        if (!preferences.contains(PREF_AUDIO_INPUT_DEVICE)) return
        val inputId = preferences.getInt(PREF_AUDIO_INPUT_DEVICE, -1)
        val outputId = preferences.getInt(PREF_AUDIO_OUTPUT_DEVICE, -1)
        if (EngineNative.nativeSetAudioDevices(inputId, outputId) == 0) return
        /* One saved device may be gone. Keep the pin that still exists and let
         * automatic USB-first selection cover the other direction. */
        if (EngineNative.nativeSetAudioDevices(-1, outputId) == 0) return
        if (EngineNative.nativeSetAudioDevices(inputId, -1) == 0) return
        EngineNative.nativeSetAudioDevices(-1, -1)
    }

    private fun applySavedAudioBufferMode() {
        val mode = getSharedPreferences(AUDIO_PREFERENCES, MODE_PRIVATE)
            .getInt(PREF_AUDIO_BUFFER_MODE, BUFFER_MODE_BALANCED)
        EngineNative.nativeSetAudioBufferMode(mode)
    }

    private fun startWithNamModelRestore(
        result: MethodChannel.Result,
        outputOnly: Boolean,
    ) {
        applySavedAudioDevices()
        applySavedAudioBufferMode()
        val modelPath = getSharedPreferences(NAM_PREFERENCES, MODE_PRIVATE)
            .getString(PREF_ACTIVE_NAM_MODEL, null)
        val modelFile = modelPath?.let(::File)
        val modelMissing = modelFile != null && !modelFile.isFile
        if (modelMissing) {
            getSharedPreferences(NAM_PREFERENCES, MODE_PRIVATE)
                .edit()
                .remove(PREF_ACTIVE_NAM_MODEL)
                .remove(PREF_ACTIVE_NAM_MODEL_NAME)
                .apply()
        }
        val modelNeedsLoad = EngineNative.nativeNamModelLoaded() != 1 &&
            modelFile != null && modelFile.isFile

        val irPath = getSharedPreferences(IR_PREFERENCES, MODE_PRIVATE)
            .getString(PREF_ACTIVE_IR_PATH, null)
        val irFile = irPath?.let(::File)
        val irMissing = irFile != null && !irFile.isFile
        if (irMissing) {
            getSharedPreferences(IR_PREFERENCES, MODE_PRIVATE)
                .edit()
                .remove(PREF_ACTIVE_IR_PATH)
                .remove(PREF_ACTIVE_IR_NAME)
                .apply()
        }
        val irNeedsLoad = EngineNative.nativeIrLoaded() != 1 &&
            irFile != null && irFile.isFile

        val backingPath = getSharedPreferences(BACKING_PREFERENCES, MODE_PRIVATE)
            .getString(PREF_ACTIVE_BACKING_PATH, null)
        val backingFile = backingPath?.let(::File)
        val backingMissing = backingFile != null && !backingFile.isFile
        if (backingMissing) {
            getSharedPreferences(BACKING_PREFERENCES, MODE_PRIVATE)
                .edit()
                .remove(PREF_ACTIVE_BACKING_PATH)
                .remove(PREF_ACTIVE_BACKING_NAME)
                .apply()
        }
        val backingNeedsLoad = EngineNative.nativeBackingTrackLoaded() != 1 &&
            backingFile != null && backingFile.isFile

        if (!modelNeedsLoad && !irNeedsLoad && !backingNeedsLoad) {
            val started = if (outputOnly) {
                EngineNative.nativeStartOutputOnly()
            } else {
                EngineNative.nativeStart()
            }
            result.success(started == 0)
            return
        }

        /* The NAM loader parses weights and prewarms the network, and the IR
         * loader decodes and resamples a .wav file. Keep that work off the UI
         * thread, then open JUCE's audio device on the UI thread where JUCE
         * expects device-manager calls. */
        namModelExecutor.execute {
            if (modelNeedsLoad) {
                val loadStatus = EngineNative.nativeLoadNamModel(modelFile.absolutePath)
                if (loadStatus != 0) {
                    getSharedPreferences(NAM_PREFERENCES, MODE_PRIVATE)
                        .edit()
                        .remove(PREF_ACTIVE_NAM_MODEL)
                        .remove(PREF_ACTIVE_NAM_MODEL_NAME)
                        .apply()
                }
            }
            if (irNeedsLoad) {
                val loadStatus = EngineNative.nativeLoadIr(irFile.absolutePath)
                if (loadStatus != 0) {
                    getSharedPreferences(IR_PREFERENCES, MODE_PRIVATE)
                        .edit()
                        .remove(PREF_ACTIVE_IR_PATH)
                        .remove(PREF_ACTIVE_IR_NAME)
                        .apply()
                }
            }
            if (backingNeedsLoad) {
                val loadStatus = EngineNative.nativeLoadBackingTrack(backingFile.absolutePath)
                if (loadStatus != 0) {
                    getSharedPreferences(BACKING_PREFERENCES, MODE_PRIVATE)
                        .edit()
                        .remove(PREF_ACTIVE_BACKING_PATH)
                        .remove(PREF_ACTIVE_BACKING_NAME)
                        .apply()
                }
            }
            runOnUiThread {
                val started = if (outputOnly) {
                    EngineNative.nativeStartOutputOnly()
                } else {
                    EngineNative.nativeStart()
                }
                result.success(started == 0)
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_RECORD_AUDIO) return

        val result = pendingStart ?: return
        pendingStart = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (granted) {
            startWithNamModelRestore(result, outputOnly = false)
        } else {
            startWithNamModelRestore(result, outputOnly = true)
        }
    }

    // ---------------------------------------------------------------------
    // Local preset repository. Files stay in the app-private sandbox.
    // ---------------------------------------------------------------------

    private fun presetsDirectory(): File {
        return File(filesDir, "presets").apply { if (!exists()) mkdirs() }
    }

    private fun requirePresetId(value: String?): String {
        val id = value?.trim().orEmpty()
        require(ID_PATTERN.matches(id)) { "Invalid preset identifier" }
        return id
    }

    private fun presetFile(id: String): File = File(presetsDirectory(), "$id.json")

    private fun listPresets(): List<Map<String, Any>> {
        return presetsDirectory().listFiles()
            ?.filter { it.isFile && it.extension.equals("json", ignoreCase = true) }
            ?.mapNotNull { file ->
                runCatching {
                    val json = JSONObject(file.readText(Charsets.UTF_8))
                    mapOf(
                        "id" to file.nameWithoutExtension,
                        "name" to json.optString("name", file.nameWithoutExtension),
                        "updatedAt" to file.lastModified(),
                    )
                }.getOrNull()
            }
            ?.sortedBy { (it["name"] as? String).orEmpty().lowercase() }
            ?: emptyList()
    }

    private fun readPreset(id: String): String {
        val file = presetFile(id)
        require(file.isFile) { "Preset not found" }
        return file.readText(Charsets.UTF_8).also { JSONObject(it) }
    }

    private fun savePreset(id: String, name: String, jsonText: String): Boolean {
        require(ID_PATTERN.matches(id)) { "Invalid preset identifier" }
        require(name.isNotBlank() && name.length <= 80) { "Preset name must be 1–80 characters" }
        val json = JSONObject(jsonText)
        json.put("name", name)
        if (!json.has("schemaVersion")) json.put("schemaVersion", 1)
        json.put("updatedAt", System.currentTimeMillis())
        writePresetFile(presetFile(id), json.toString())
        return true
    }

    private fun renamePreset(id: String, name: String): Boolean {
        require(name.isNotBlank() && name.length <= 80) { "Preset name must be 1–80 characters" }
        val json = JSONObject(readPreset(id))
        json.put("name", name)
        json.put("updatedAt", System.currentTimeMillis())
        writePresetFile(presetFile(id), json.toString())
        return true
    }

    private fun deletePreset(id: String): Boolean {
        val file = presetFile(id)
        require(file.isFile) { "Preset not found" }
        return file.delete()
    }

    private fun writePresetFile(file: File, content: String) {
        val temporary = File(file.parentFile, file.name + ".tmp")
        temporary.writeText(content, Charsets.UTF_8)
        if (!temporary.renameTo(file)) {
            file.writeText(content, Charsets.UTF_8)
            temporary.delete()
        }
    }

    // ---------------------------------------------------------------------
    // Android Storage Access Framework for portable preset JSON files.
    // ---------------------------------------------------------------------

    private fun launchPresetImport(result: MethodChannel.Result) {
        require(pendingDocumentResult == null) { "A document operation is already open" }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        pendingDocumentResult = result
        pendingDocumentImport = true
        startActivityForResult(intent, REQUEST_IMPORT_PRESET)
    }

    private fun launchPresetExport(filename: String, json: String, result: MethodChannel.Result) {
        require(pendingDocumentResult == null) { "A document operation is already open" }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_TITLE, filename)
        }
        pendingExportJson = json
        pendingExportFile = null
        pendingDocumentResult = result
        pendingDocumentImport = false
        startActivityForResult(intent, REQUEST_EXPORT_PRESET)
    }

    private fun launchFileExport(
        name: String,
        source: File,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        require(pendingDocumentResult == null) { "A document operation is already open" }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            putExtra(Intent.EXTRA_TITLE, safeExportFileName(name, source.name))
        }
        pendingExportJson = null
        pendingExportFile = source
        pendingDocumentResult = result
        pendingDocumentImport = false
        startActivityForResult(intent, REQUEST_EXPORT_FILE)
    }

    private fun namModelMime(file: File): String {
        return when (file.extension.lowercase(Locale.ROOT)) {
            "json", "aidax" -> "application/json"
            else -> "application/octet-stream"
        }
    }

    private fun activeIrFile(): File {
        val preferences = getSharedPreferences(IR_PREFERENCES, MODE_PRIVATE)
        val path = preferences.getString(PREF_ACTIVE_IR_PATH, null)?.trim().orEmpty()
        require(path.isNotEmpty()) { "No custom impulse response is loaded." }
        val directory = irFilesDirectory().canonicalFile
        val file = File(path).canonicalFile
        require(
            file.parentFile == directory && file.extension.equals("wav", ignoreCase = true)
        ) { "The active impulse response is outside local IR storage." }
        require(file.isFile) { "The active impulse response file was not found." }
        return file
    }

    private fun activeIrDisplayName(file: File): String {
        val stored = getSharedPreferences(IR_PREFERENCES, MODE_PRIVATE)
            .getString(PREF_ACTIVE_IR_NAME, null)
            ?.trim()
            .orEmpty()
        if (stored.isNotEmpty()) return stored
        return stripImportPrefix(file.name).ifBlank { "cab-impulse.wav" }
    }

    private fun stripImportPrefix(fileName: String): String {
        return if (fileName.length > 37 && fileName[36] == '-') {
            fileName.substring(37)
        } else {
            fileName
        }
    }

    private fun namModelsDirectory(): File {
        return File(filesDir, "nam-models").apply { if (!exists()) mkdirs() }
    }

    private fun namModelDisplayName(fileName: String): String {
        // Imported file names are UUID-prefixed to avoid collisions.
        val base = stripImportPrefix(fileName)
        // Keep the Library display name normalized for .nam, .aidax and .json.
        val dot = base.lastIndexOf('.')
        if (dot > 0) {
            val extension = base.substring(dot + 1).lowercase(Locale.ROOT)
            if (actualAmpModelExtensions.contains(extension)) {
                return base.substring(0, dot) + "." + extension
            }
        }
        return base
    }

    private fun requireNamModelFile(id: String?): File {
        val safeId = id?.trim().orEmpty()
        require(NAM_MODEL_ID_PATTERN.matches(safeId)) {
            "Invalid NAM model identifier."
        }
        val directory = namModelsDirectory().canonicalFile
        val file = File(directory, safeId).canonicalFile
        require(file.parentFile == directory &&
            actualAmpModelExtensions.contains(file.extension.lowercase(Locale.ROOT))) {
            "NAM model is outside the local capture library."
        }
        require(file.isFile) { "NAM capture was not found on this device." }
        return file
    }

    private fun listNamModels(): List<Map<String, Any>> {
        val preferences = getSharedPreferences(NAM_PREFERENCES, MODE_PRIVATE)
        val activePath = preferences.getString(PREF_ACTIVE_NAM_MODEL, null)
            ?.let { runCatching { File(it).canonicalPath }.getOrNull() }
        val engineModelLoaded = EngineNative.nativeNamModelLoaded() == 1

        return namModelsDirectory().listFiles()
            ?.filter { it.isFile && actualAmpModelExtensions.contains(it.extension.lowercase(Locale.ROOT)) }
            ?.sortedByDescending { it.lastModified() }
            ?.map { file ->
                val canonicalPath = runCatching { file.canonicalPath }.getOrNull()
                mapOf(
                    "id" to file.name,
                    "name" to namModelDisplayName(file.name),
                    "sizeBytes" to file.length(),
                    "updatedAt" to file.lastModified(),
                    "selected" to (canonicalPath != null && canonicalPath == activePath),
                    "loaded" to (
                        engineModelLoaded && canonicalPath != null &&
                            canonicalPath == activePath
                    ),
                )
            }
            ?: emptyList()
    }

    private fun namLoadError(status: Int): String {
        return when (status) {
            1 -> "Invalid NAM model path."
            2 -> "The NAM model could not be loaded. Check its format, channel count, and sample rate."
            3 -> "The previous NAM model swap is still being applied. Try again after audio processing resumes."
            else -> "NAM support is unavailable in this build."
        }
    }

    private fun probeNamModelById(id: String?, result: MethodChannel.Result) {
        namModelExecutor.execute {
            try {
                val target = requireNamModelFile(id)
                val values = EngineNative.nativeProbeNamModel(target.absolutePath)
                require(values.size >= 6) { "NAM compatibility probe returned invalid data." }
                val status = values[0]
                if (status != 0) {
                    runOnUiThread {
                        result.error(
                            if (status == 4) "nam_unavailable" else "nam_probe_failed",
                            if (status == 4) {
                                "NAM support is unavailable in this build."
                            } else {
                                "The NAM model could not be inspected. Check its format."
                            },
                            status,
                        )
                    }
                    return@execute
                }

                runOnUiThread {
                    result.success(
                        mapOf(
                            "expectedSampleRate" to values[1],
                            "inputChannels" to values[2],
                            "outputChannels" to values[3],
                            "supportsArbitrarySampleRate" to (values[4] == 1),
                            "compatible" to (values[5] == 1),
                        ),
                    )
                }
            } catch (error: Throwable) {
                runOnUiThread {
                    result.error(
                        "nam_probe_failed",
                        error.message ?: "NAM model inspection failed.",
                        null,
                    )
                }
            }
        }
    }

    private fun loadNamModelById(id: String?, result: MethodChannel.Result) {
        namModelExecutor.execute {
            try {
                val target = requireNamModelFile(id)
                val status = EngineNative.nativeLoadNamModel(target.absolutePath)
                if (status != 0) {
                    runOnUiThread {
                        result.error("nam_load_failed", namLoadError(status), status)
                    }
                    return@execute
                }

                val name = namModelDisplayName(target.name)
                getSharedPreferences(NAM_PREFERENCES, MODE_PRIVATE)
                    .edit()
                    .putString(PREF_ACTIVE_NAM_MODEL, target.absolutePath)
                    .putString(PREF_ACTIVE_NAM_MODEL_NAME, name)
                    .apply()
                runOnUiThread { result.success(name) }
            } catch (error: Throwable) {
                runOnUiThread {
                    result.error(
                        "nam_library_load_failed",
                        error.message ?: "NAM capture could not be loaded.",
                        null,
                    )
                }
            }
        }
    }

    private fun deleteNamModelById(id: String?, result: MethodChannel.Result) {
        namModelExecutor.execute {
            try {
                val target = requireNamModelFile(id)
                val preferences = getSharedPreferences(NAM_PREFERENCES, MODE_PRIVATE)
                val activePath = preferences.getString(PREF_ACTIVE_NAM_MODEL, null)
                    ?.let { runCatching { File(it).canonicalPath }.getOrNull() }
                val deletingActive = activePath == target.canonicalPath

                // Retire the active DSP model before unlinking its backing file.
                if (deletingActive) {
                    val status = EngineNative.nativeUnloadNamModel()
                    if (status != 0) {
                        runOnUiThread {
                            result.error(
                                "nam_unload_pending",
                                "The active capture could not be unloaded yet. Try again after audio processing resumes.",
                                status,
                            )
                        }
                        return@execute
                    }
                }

                if (!target.delete()) {
                    throw IllegalStateException("NAM capture file could not be deleted.")
                }
                if (deletingActive) {
                    preferences.edit()
                        .remove(PREF_ACTIVE_NAM_MODEL)
                        .remove(PREF_ACTIVE_NAM_MODEL_NAME)
                        .apply()
                }
                runOnUiThread { result.success(true) }
            } catch (error: Throwable) {
                runOnUiThread {
                    result.error(
                        "nam_library_delete_failed",
                        error.message ?: "NAM capture could not be deleted.",
                        null,
                    )
                }
            }
        }
    }

    private fun launchUploadFilePicker(result: MethodChannel.Result) {
        require(pendingUploadResult == null) { "A file selection is already open" }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        pendingUploadResult = result
        startActivityForResult(intent, REQUEST_PICK_UPLOAD)
    }

    private fun saveDownloadedNamModel(
        name: String?,
        bytes: ByteArray?,
        result: MethodChannel.Result,
    ) {
        if (bytes == null || bytes.isEmpty()) {
            result.error("nam_download_empty", "The downloaded file was empty.", null)
            return
        }
        if (bytes.size.toLong() > MAX_NAM_MODEL_BYTES) {
            result.error("nam_download_too_large", "The downloaded file exceeds the 512 MB limit.", null)
            return
        }
        val rawName = name?.trim().orEmpty().ifBlank { "tone3000-model.nam" }
        val dot = rawName.lastIndexOf('.')
        val extension = if (dot > 0) {
            rawName.substring(dot + 1).lowercase(Locale.ROOT)
        } else {
            "nam"
        }
        if (!actualAmpModelExtensions.contains(extension)) {
            result.error("nam_download_invalid", "The downloaded file is not a NAM capture.", null)
            return
        }
        namModelExecutor.execute {
            var temporary: File? = null
            var target: File? = null
            try {
                val stem = (if (dot > 0) rawName.substring(0, dot) else rawName)
                    .replace(Regex("[^A-Za-z0-9._ -]"), "_")
                    .take(80)
                    .ifBlank { "tone3000-model" }
                val safeName = "$stem.$extension"
                val directory = namModelsDirectory()
                target = File(directory, "${UUID.randomUUID()}-$safeName")
                temporary = File(directory, target.name + ".tmp")
                temporary.outputStream().buffered().use { it.write(bytes) }
                if (!temporary.renameTo(target)) {
                    temporary.copyTo(target, overwrite = true)
                    temporary.delete()
                }
                temporary = null
                runOnUiThread { result.success(safeName) }
            } catch (error: Throwable) {
                temporary?.delete()
                target?.delete()
                runOnUiThread {
                    result.error(
                        "nam_download_save_failed",
                        error.message ?: "Could not save the NAM download.",
                        null,
                    )
                }
            }
        }
    }

    private fun launchNamModelImport(result: MethodChannel.Result) {
        require(pendingNamResult == null) { "A NAM model selection is already open" }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        pendingNamResult = result
        startActivityForResult(intent, REQUEST_IMPORT_NAM)
    }

    private fun irFilesDirectory(): File {
        return File(filesDir, "ir-files").apply { if (!exists()) mkdirs() }
    }

    private fun irLoadError(status: Int): String {
        return when (status) {
            1 -> "Invalid impulse response path."
            2 -> "The impulse response could not be loaded. Select a PCM or float .wav file."
            3 -> "The previous impulse response swap is still being applied. Try again after audio processing resumes."
            else -> "Impulse response could not be loaded."
        }
    }

    private fun backingTracksDirectory(): File {
        return File(filesDir, "backing-tracks").apply { if (!exists()) mkdirs() }
    }

    private fun launchBackingTrackImport(result: MethodChannel.Result) {
        require(pendingBackingResult == null) { "A backing track selection is already open" }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        pendingBackingResult = result
        startActivityForResult(intent, REQUEST_IMPORT_BACKING)
    }

    private fun importBackingTrack(uri: Uri, result: MethodChannel.Result) {
        namModelExecutor.execute {
            var installedFile: File? = null
            var temporaryFile: File? = null
            try {
                val displayName = contentResolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    if (cursor.moveToFirst()) cursor.getString(0) else null
                } ?: uri.lastPathSegment?.substringAfterLast('/') ?: "backing-track.wav"

                require(displayName.endsWith(".wav", ignoreCase = true)) {
                    "Select a .wav backing track file."
                }

                val sanitizedName = displayName.replace(
                    Regex("[^A-Za-z0-9._ -]"),
                    "_",
                )
                val safeStem = sanitizedName
                    .substringBeforeLast('.', "")
                    .take(90)
                    .ifBlank { "backing-track" }
                val safeName = "$safeStem.wav"

                val directory = backingTracksDirectory()
                val target = File(directory, "${UUID.randomUUID()}-$safeName")
                val temporary = File(directory, target.name + ".tmp")
                temporaryFile = temporary
                val input = contentResolver.openInputStream(uri)
                    ?: throw IllegalStateException("Could not read the selected backing track.")

                input.use { source ->
                    temporary.outputStream().buffered().use { destination ->
                        val buffer = ByteArray(64 * 1024)
                        var totalBytes = 0L
                        while (true) {
                            val count = source.read(buffer)
                            if (count < 0) break
                            totalBytes += count
                            require(totalBytes <= MAX_BACKING_TRACK_BYTES) {
                                "Backing track is too large."
                            }
                            destination.write(buffer, 0, count)
                        }
                    }
                }

                if (!temporary.renameTo(target)) {
                    temporary.copyTo(target, overwrite = true)
                    if (!temporary.delete()) {
                        throw IllegalStateException("Temporary backing track import file could not be removed.")
                    }
                }
                temporaryFile = null
                installedFile = target

                val status = EngineNative.nativeLoadBackingTrack(target.absolutePath)
                if (status != 0) {
                    target.delete()
                    installedFile = null
                    val message = when (status) {
                        1 -> "Invalid backing track path."
                        2 -> "The backing track could not be loaded. Select a mono or stereo PCM/float .wav file up to 10 minutes long."
                        else -> "Backing track could not be loaded."
                    }
                    runOnUiThread {
                        result.error("backing_track_load_failed", message, status)
                    }
                    return@execute
                }

                val preferences = getSharedPreferences(BACKING_PREFERENCES, MODE_PRIVATE)
                val previousPath = preferences.getString(PREF_ACTIVE_BACKING_PATH, null)
                preferences.edit()
                    .putString(PREF_ACTIVE_BACKING_PATH, target.absolutePath)
                    .putString(PREF_ACTIVE_BACKING_NAME, safeName)
                    .apply()
                if (previousPath != null && previousPath != target.absolutePath) {
                    val previous = File(previousPath)
                    if (runCatching { previous.canonicalFile.parentFile }.getOrNull() ==
                        directory.canonicalFile
                    ) {
                        previous.delete()
                    }
                }
                runOnUiThread {
                    result.success(safeName)
                }
            } catch (error: Throwable) {
                temporaryFile?.delete()
                installedFile?.delete()
                runOnUiThread {
                    result.error(
                        "backing_track_import_failed",
                        error.message ?: "Backing track import failed.",
                        null,
                    )
                }
            }
        }
    }

    private fun launchIrImport(result: MethodChannel.Result) {
        require(pendingIrResult == null) { "An impulse response selection is already open" }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        pendingIrResult = result
        startActivityForResult(intent, REQUEST_IMPORT_IR)
    }

    private fun importIr(uri: Uri, result: MethodChannel.Result) {
        namModelExecutor.execute {
            var installedFile: File? = null
            var temporaryFile: File? = null
            try {
                val displayName = contentResolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    if (cursor.moveToFirst()) cursor.getString(0) else null
                } ?: uri.lastPathSegment?.substringAfterLast('/') ?: "cab-impulse.wav"

                require(displayName.endsWith(".wav", ignoreCase = true)) {
                    "Select a .wav impulse response file."
                }

                val sanitizedName = displayName.replace(
                    Regex("[^A-Za-z0-9._ -]"),
                    "_",
                )
                val safeStem = sanitizedName
                    .substringBeforeLast('.', "")
                    .take(90)
                    .ifBlank { "cab-impulse" }
                val safeName = "$safeStem.wav"

                val directory = irFilesDirectory()
                val target = File(directory, "${UUID.randomUUID()}-$safeName")
                val temporary = File(directory, target.name + ".tmp")
                temporaryFile = temporary
                val input = contentResolver.openInputStream(uri)
                    ?: throw IllegalStateException("Could not read the selected impulse response.")

                input.use { source ->
                    temporary.outputStream().buffered().use { destination ->
                        val buffer = ByteArray(64 * 1024)
                        var totalBytes = 0L
                        while (true) {
                            val count = source.read(buffer)
                            if (count < 0) break
                            totalBytes += count
                            require(totalBytes <= MAX_IR_BYTES) {
                                "Impulse response exceeds the 64 MB import limit."
                            }
                            destination.write(buffer, 0, count)
                        }
                    }
                }

                if (!temporary.renameTo(target)) {
                    temporary.copyTo(target, overwrite = true)
                    if (!temporary.delete()) {
                        throw IllegalStateException("Temporary impulse import file could not be removed.")
                    }
                }
                temporaryFile = null
                installedFile = target

                val status = EngineNative.nativeLoadIr(target.absolutePath)
                if (status != 0) {
                    target.delete()
                    installedFile = null
                    runOnUiThread {
                        result.error("ir_load_failed", irLoadError(status), status)
                    }
                    return@execute
                }

                val preferences = getSharedPreferences(IR_PREFERENCES, MODE_PRIVATE)
                val previousPath = preferences.getString(PREF_ACTIVE_IR_PATH, null)
                preferences.edit()
                    .putString(PREF_ACTIVE_IR_PATH, target.absolutePath)
                    .putString(PREF_ACTIVE_IR_NAME, safeName)
                    .apply()
                if (previousPath != null && previousPath != target.absolutePath) {
                    val previous = File(previousPath)
                    if (runCatching { previous.canonicalFile.parentFile }.getOrNull() ==
                        directory.canonicalFile
                    ) {
                        previous.delete()
                    }
                }
                runOnUiThread {
                    result.success(safeName)
                }
            } catch (error: Throwable) {
                temporaryFile?.delete()
                installedFile?.delete()
                runOnUiThread {
                    result.error("ir_import_failed", error.message ?: "Impulse response import failed.", null)
                }
            }
        }
    }

    private fun importNamModel(uri: Uri, result: MethodChannel.Result) {
        namModelExecutor.execute {
            var installedFile: File? = null
            var temporaryFile: File? = null
            try {
                val displayName = contentResolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    if (cursor.moveToFirst()) cursor.getString(0) else null
                } ?: uri.lastPathSegment?.substringAfterLast('/') ?: "amp-model.nam"

                val modelExtension = displayName.substringAfterLast('.', "").lowercase(Locale.ROOT)
                require(actualAmpModelExtensions.contains(modelExtension)) {
                    "Select a Neural Amp Modeler .nam, AIDA-X .aidax or .json file."
                }

                val sanitizedName = displayName.replace(
                    Regex("[^A-Za-z0-9._ -]"),
                    "_",
                )
                // Keep the extension intact even when the source file name is long
                // or uses an uppercase suffix.
                val safeStem = sanitizedName
                    .substringBeforeLast('.', "")
                    .take(90)
                    .ifBlank { "amp-model" }
                val safeName = "$safeStem.$modelExtension"

                val directory = namModelsDirectory()
                val target = File(directory, "${UUID.randomUUID()}-$safeName")
                val temporary = File(directory, target.name + ".tmp")
                temporaryFile = temporary
                val input = contentResolver.openInputStream(uri)
                    ?: throw IllegalStateException("Could not read the selected NAM model.")

                input.use { source ->
                    temporary.outputStream().buffered().use { destination ->
                        val buffer = ByteArray(64 * 1024)
                        var totalBytes = 0L
                        while (true) {
                            val count = source.read(buffer)
                            if (count < 0) break
                            totalBytes += count
                            require(totalBytes <= MAX_NAM_MODEL_BYTES) {
                                "NAM model exceeds the 512 MB import limit."
                            }
                            destination.write(buffer, 0, count)
                        }
                    }
                }

                if (!temporary.renameTo(target)) {
                    temporary.copyTo(target, overwrite = true)
                    if (!temporary.delete()) {
                        throw IllegalStateException("Temporary NAM import file could not be removed.")
                    }
                }
                temporaryFile = null
                installedFile = target

                val status = EngineNative.nativeLoadNamModel(target.absolutePath)
                if (status != 0) {
                    target.delete()
                    installedFile = null
                    val message = namLoadError(status)
                    runOnUiThread {
                        result.error("nam_load_failed", message, status)
                    }
                    return@execute
                }

                getSharedPreferences(NAM_PREFERENCES, MODE_PRIVATE)
                    .edit()
                    .putString(PREF_ACTIVE_NAM_MODEL, target.absolutePath)
                    .putString(PREF_ACTIVE_NAM_MODEL_NAME, safeName)
                    .apply()
                runOnUiThread {
                    result.success(safeName)
                }
            } catch (error: Throwable) {
                temporaryFile?.delete()
                installedFile?.delete()
                runOnUiThread {
                    result.error("nam_import_failed", error.message ?: "NAM model import failed.", null)
                }
            }
        }
    }

    @Deprecated("Handled for Android document picker callbacks")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_IMPORT_NAM) {
            val result = pendingNamResult ?: return
            pendingNamResult = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result.success(null)
                return
            }
            importNamModel(uri, result)
            return
        }
        if (requestCode == REQUEST_IMPORT_IR) {
            val result = pendingIrResult ?: return
            pendingIrResult = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result.success(null)
                return
            }
            importIr(uri, result)
            return
        }
        if (requestCode == REQUEST_IMPORT_BACKING) {
            val result = pendingBackingResult ?: return
            pendingBackingResult = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result.success(null)
                return
            }
            importBackingTrack(uri, result)
            return
        }
        if (requestCode == REQUEST_PICK_UPLOAD) {
            val result = pendingUploadResult ?: return
            pendingUploadResult = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result.success(null)
                return
            }
            result.success(uri.toString())
            return
        }
        if (requestCode != REQUEST_IMPORT_PRESET &&
            requestCode != REQUEST_EXPORT_PRESET &&
            requestCode != REQUEST_EXPORT_FILE
        ) return

        val result = pendingDocumentResult ?: return
        pendingDocumentResult = null
        val uri: Uri? = data?.data

        try {
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result.success(null)
                return
            }

            if (requestCode == REQUEST_IMPORT_PRESET) {
                val json = contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }
                    ?: throw IllegalStateException("Could not read the selected file")
                JSONObject(json)
                result.success(json)
            } else if (requestCode == REQUEST_EXPORT_FILE) {
                val source = pendingExportFile
                    ?: throw IllegalStateException("No file to export")
                contentResolver.openOutputStream(uri, "w")?.use { destination ->
                    source.inputStream().buffered().use { input ->
                        input.copyTo(destination, 64 * 1024)
                    }
                } ?: throw IllegalStateException("Could not write the selected destination")
                result.success(true)
            } else {
                val json = pendingExportJson ?: throw IllegalStateException("No preset to export")
                contentResolver.openOutputStream(uri, "w")?.bufferedWriter(Charsets.UTF_8)?.use { it.write(json) }
                    ?: throw IllegalStateException("Could not write the selected destination")
                result.success(true)
            }
        } catch (error: Throwable) {
            result.error("preset_document_error", error.message ?: "File operation failed", null)
        } finally {
            pendingExportJson = null
            pendingExportFile = null
        }
    }

    private fun sharePreset(json: String, name: String) {
        val directory = File(cacheDir, "share").apply {
            if (!exists()) mkdirs()
        }
        val stem = safeExportFileName(name, "Tone-Conquest-preset")
            .removeSuffix(".json")
            .ifBlank { "Tone-Conquest-preset" }
        val file = File(directory, "$stem.json")
        file.writeText(json, Charsets.UTF_8)
        shareStoredFile(file, "application/json", name)
    }

    private fun shareStoredFile(file: File, mimeType: String, title: String) {
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = mimeType
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_SUBJECT, title)
            clipData = ClipData.newRawUri(title, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(Intent.createChooser(intent, "Share $title"))
    }

    private fun safeExportName(value: String?): String {
        val clean = value?.trim().orEmpty()
            .replace(Regex("[^A-Za-z0-9._ -]"), "")
            .take(70)
            .ifBlank { "Tone-Conquest-preset" }
        return if (clean.endsWith(".json", ignoreCase = true)) clean else "$clean.json"
    }

    private fun safeExportFileName(value: String?, fallback: String): String {
        val clean = value?.trim().orEmpty()
            .replace(Regex("[^A-Za-z0-9._ -]"), "")
            .trim()
            .replace(Regex("\\s+"), "-")
            .take(90)
        if (clean.isNotEmpty()) return clean
        return fallback.trim().ifEmpty { "tone-conquest-file" }
    }

    override fun onDestroy() {
        if (midiReceiverRegistered) {
            try {
                unregisterReceiver(midiBroadcastReceiver)
            } catch (_: Throwable) {
            }
            midiReceiverRegistered = false
        }
        disconnectMidi()
        midiChannel = null
        midiManager = null
        audioManager?.unregisterAudioDeviceCallback(audioDeviceCallback)
        audioManager = null
        engineChannel = null
        namModelExecutor.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val CHANNEL = "app.toneconquest/engine"
        const val MIDI_CHANNEL = "app.toneconquest/midi"
        const val REQUEST_RECORD_AUDIO = 4001
        const val REQUEST_IMPORT_PRESET = 4002
        const val REQUEST_EXPORT_PRESET = 4003
        const val REQUEST_IMPORT_NAM = 4004
        const val REQUEST_IMPORT_IR = 4005
        const val REQUEST_IMPORT_BACKING = 4006
        const val REQUEST_EXPORT_FILE = 4007
        const val REQUEST_PICK_UPLOAD = 4008
        val actualAmpModelExtensions = setOf("nam", "aidax", "json")
        const val MAX_NAM_MODEL_BYTES = 512L * 1024L * 1024L
        const val MAX_BACKING_TRACK_BYTES = 256L * 1024L * 1024L
        const val MAX_IR_BYTES = 64L * 1024L * 1024L
        const val NAM_PREFERENCES = "tone_conquest_nam"
        const val PREF_ACTIVE_NAM_MODEL = "active_model_path"
        const val PREF_ACTIVE_NAM_MODEL_NAME = "active_model_name"
        const val IR_PREFERENCES = "tone_conquest_ir"
        const val PREF_ACTIVE_IR_PATH = "active_ir_path"
        const val PREF_ACTIVE_IR_NAME = "active_ir_name"
        const val BACKING_PREFERENCES = "tone_conquest_backing"
        const val PREF_ACTIVE_BACKING_PATH = "active_backing_path"
        const val PREF_ACTIVE_BACKING_NAME = "active_backing_name"
        const val AUDIO_PREFERENCES = "tone_conquest_audio"
        const val PREF_AUDIO_INPUT_DEVICE = "input_device_id"
        const val PREF_AUDIO_OUTPUT_DEVICE = "output_device_id"
        const val PREF_AUDIO_BUFFER_MODE = "buffer_mode"
        const val BUFFER_MODE_BALANCED = 1
        const val BUFFER_MODE_GLITCH_FIX = 3
        val NAM_MODEL_ID_PATTERN = Regex(
            """^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}-[A-Za-z0-9._ -]{1,90}\.(nam|aidax|json)$""",
            RegexOption.IGNORE_CASE,
        )
        val ID_PATTERN = Regex("^[A-Za-z0-9_-]{1,80}$")
    }
}
