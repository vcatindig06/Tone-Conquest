import 'package:flutter/services.dart';

/// What the engine reports about itself.
class EngineStatus {
  const EngineStatus({
    required this.available,
    required this.version,
    required this.apiVersion,
    required this.juceVersion,
    required this.running,
    required this.deviceName,
    required this.sampleRate,
    required this.bufferSize,
    required this.bufferMode,
    required this.inputChannels,
    required this.inputChannel,
    required this.inputDeviceId,
    required this.outputDeviceId,
  });

  /// False when the native library could not be reached (for example in a
  /// widget test, or if libtoneconquest.so is missing from the APK).
  final bool available;

  /// Engine version from tc_engine_version(), for example "0.1.0".
  final String version;

  /// Interface version from tc_api_version(). The app checks this at startup.
  final int apiVersion;

  /// The JUCE version the engine was built with.
  final String juceVersion;

  /// True while tc_engine_is_running() returns 1.
  final bool running;

  /// The open output device, or empty when the engine is stopped.
  final String deviceName;

  /// Sample rate of the open device in Hz, or 0 when the engine is stopped.
  final int sampleRate;

  /// Actual buffer size in frames of the open device, or 0 when stopped.
  final int bufferSize;

  /// Latency/buffer mode: 0 low latency, 1 balanced, 2 safe, 3 glitch fix.
  final int bufferMode;

  /// Buffer latency in milliseconds, based on the open buffer and sample rate.
  double get bufferLatencyMs =>
      sampleRate > 0 && bufferSize > 0
          ? bufferSize * 1000 / sampleRate
          : 0;

  /// Input channels feeding the chain. 0 means the device has no input and the
  /// chain plays its built-in test tone.
  final int inputChannels;

  /// The input channel the chain is playing, 0 and up, or -1 when there is no
  /// input. The engine follows the loudest input until a channel is pinned.
  final int inputChannel;

  /// Pinned input device id, or -1 when the engine selects automatically.
  final int inputDeviceId;

  /// Pinned output device id, or -1 when the engine selects automatically.
  final int outputDeviceId;

  /// True when the device is open and its audio callback runs.
  bool get audioOpen => running && sampleRate > 0;

  static const EngineStatus unreachable = EngineStatus(
    available: false,
    version: '',
    apiVersion: 0,
    juceVersion: '',
    running: false,
    deviceName: '',
    sampleRate: 0,
    bufferSize: 0,
    bufferMode: 1,
    inputChannels: 0,
    inputChannel: -1,
    inputDeviceId: -1,
    outputDeviceId: -1,
  );
}

/// One audio input or output device reported by the native engine.
class AudioDevice {
  const AudioDevice({
    required this.id,
    required this.name,
    required this.isUsb,
  });

  final int id;
  final String name;
  final bool isUsb;

  String get label => isUsb ? '$name (USB)' : name;

  factory AudioDevice.fromMap(Map<Object?, Object?> map) {
    return AudioDevice(
      id: (map['id'] as num?)?.toInt() ?? -1,
      name: map['name'] as String? ?? 'Unknown device',
      isUsb: map['isUsb'] == true,
    );
  }
}

class AudioDeviceSnapshot {
  const AudioDeviceSnapshot({
    required this.inputs,
    required this.outputs,
  });

  final List<AudioDevice> inputs;
  final List<AudioDevice> outputs;

  static const AudioDeviceSnapshot empty = AudioDeviceSnapshot(
    inputs: <AudioDevice>[],
    outputs: <AudioDevice>[],
  );

  factory AudioDeviceSnapshot.fromMap(Map<Object?, Object?> map) {
    List<AudioDevice> parse(Object? value) {
      if (value is! List) return const <AudioDevice>[];
      return value
          .whereType<Map>()
          .map((item) => AudioDevice.fromMap(Map<Object?, Object?>.from(item)))
          .toList(growable: false);
    }

    return AudioDeviceSnapshot(
      inputs: parse(map['inputs']),
      outputs: parse(map['outputs']),
    );
  }
}

class NamModelCompatibility {
  const NamModelCompatibility({
    required this.expectedSampleRate,
    required this.inputChannels,
    required this.outputChannels,
    required this.supportsArbitrarySampleRate,
    required this.compatible,
  });

  final int expectedSampleRate;
  final int inputChannels;
  final int outputChannels;
  final bool supportsArbitrarySampleRate;
  final bool compatible;

  String get sampleRateLabel => expectedSampleRate > 0
      ? '${(expectedSampleRate / 1000).toStringAsFixed(expectedSampleRate % 1000 == 0 ? 0 : 1)} kHz'
      : 'Unknown sample rate';

  String get channelLabel => '${inputChannels} in → ${outputChannels} out';

  String get compatibilityLabel =>
      compatible
          ? 'Compatible with the current engine rate'
          : 'Not compatible with the current engine rate';

  factory NamModelCompatibility.fromMap(Map<Object?, Object?> map) {
    return NamModelCompatibility(
      expectedSampleRate: (map['expectedSampleRate'] as num?)?.toInt() ?? 0,
      inputChannels: (map['inputChannels'] as num?)?.toInt() ?? 0,
      outputChannels: (map['outputChannels'] as num?)?.toInt() ?? 0,
      supportsArbitrarySampleRate: map['supportsArbitrarySampleRate'] == true,
      compatible: map['compatible'] == true,
    );
  }
}

class NamModelSummary {
  const NamModelSummary({
    required this.id,
    required this.name,
    required this.sizeBytes,
    required this.updatedAt,
    required this.selected,
    this.loaded = false,
  });

  final String id;
  final String name;
  final int sizeBytes;
  final DateTime updatedAt;

  /// Persisted choice in Android preferences.
  final bool selected;

  /// True only when the native engine reports this capture loaded in its active route.
  final bool loaded;

  factory NamModelSummary.fromMap(Map<Object?, Object?> map) {
    final rawSize = map['sizeBytes'];
    final rawUpdatedAt = map['updatedAt'];
    return NamModelSummary(
      id: map['id'] as String,
      name: map['name'] as String? ?? 'Unnamed NAM capture',
      sizeBytes: rawSize is num ? rawSize.toInt() : 0,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        rawUpdatedAt is num ? rawUpdatedAt.toInt() : 0,
      ),
      selected: map['selected'] == true,
      loaded: map['loaded'] == true,
    );
  }
}

/// The platform channel to the C++ engine.
///
/// One method per tc_api.h function. MainActivity answers them from
/// libtoneconquest.so. A missing library comes back as an
/// [EngineStatus.unreachable] status, not as an exception, so the UI can always
/// draw.
class EngineChannel {
  static const MethodChannel _channel = MethodChannel('app.toneconquest/engine');
  static Future<void> Function()? onAudioDevicesChanged;
  static bool _deviceListenerInstalled = false;

  /// Listen for native hot-plug events. MainActivity calls this method on the
  /// same channel when a USB audio device is added or removed.
  static void installAudioDeviceListener(Future<void> Function() listener) {
    onAudioDevicesChanged = listener;
    if (_deviceListenerInstalled) return;
    _deviceListenerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'audioDevicesChanged') {
        await onAudioDevicesChanged?.call();
      }
      return null;
    });
  }

  static void removeAudioDeviceListener(Future<void> Function() listener) {
    if (onAudioDevicesChanged == listener) {
      onAudioDevicesChanged = null;
    }
  }

  static Future<EngineStatus> probe() async {
    try {
      final version = await _channel.invokeMethod<String>('version') ?? '';
      final apiVersion = await _channel.invokeMethod<int>('apiVersion') ?? 0;
      final juceVersion = await _channel.invokeMethod<String>('juceVersion') ?? '';
      final running = await _channel.invokeMethod<bool>('isRunning') ?? false;
      final deviceName =
          await _channel.invokeMethod<String>('audioDeviceName') ?? '';
      final sampleRate =
          await _channel.invokeMethod<int>('audioSampleRate') ?? 0;
      final bufferSize =
          await _channel.invokeMethod<int>('audioBufferSize') ?? 0;
      final bufferMode =
          await _channel.invokeMethod<int>('audioBufferMode') ?? 1;
      final inputChannels =
          await _channel.invokeMethod<int>('inputChannels') ?? 0;
      final inputChannel =
          await _channel.invokeMethod<int>('inputChannel') ?? -1;
      final inputDeviceId =
          await _channel.invokeMethod<int>('audioInputDeviceId') ?? -1;
      final outputDeviceId =
          await _channel.invokeMethod<int>('audioOutputDeviceId') ?? -1;

      return EngineStatus(
        available: true,
        version: version,
        apiVersion: apiVersion,
        juceVersion: juceVersion,
        running: running,
        deviceName: deviceName,
        sampleRate: sampleRate,
        bufferSize: bufferSize,
        bufferMode: bufferMode,
        inputChannels: inputChannels,
        inputChannel: inputChannel,
        inputDeviceId: inputDeviceId,
        outputDeviceId: outputDeviceId,
      );
    } catch (_) {
      return EngineStatus.unreachable;
    }
  }

  /// Lists input and output audio devices. Returns empty lists when the
  /// platform channel is not available.
  static Future<AudioDeviceSnapshot> listAudioDevices() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('listAudioDevices');
      if (raw is! Map) return AudioDeviceSnapshot.empty;
      return AudioDeviceSnapshot.fromMap(Map<Object?, Object?>.from(raw));
    } catch (_) {
      return AudioDeviceSnapshot.empty;
    }
  }

  /// Pins the input and output device ids. Pass -1 for automatic selection;
  /// automatic selection prefers a connected USB interface.
  static Future<bool> setAudioDevices({
    required int inputId,
    required int outputId,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('setAudioDevices', {
            'inputId': inputId,
            'outputId': outputId,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> refreshAudioDevices() async {
    try {
      return await _channel.invokeMethod<bool>('refreshAudioDevices') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Changes the latency/buffer mode and reopens the device when running.
  static Future<bool> setAudioBufferMode(int mode) async {
    try {
      return await _channel.invokeMethod<bool>('setAudioBufferMode', {
            'mode': mode,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Switches to the largest device buffer to stop dropouts.
  static Future<bool> fixAudioGlitches() async {
    try {
      return await _channel.invokeMethod<bool>('fixAudioGlitches') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Starts recording the processed stereo output to a WAV file.
  /// Returns the saved file path, or null when recording could not start.
  static Future<String?> startRecording() async {
    try {
      return await _channel.invokeMethod<String>('startRecording');
    } catch (_) {
      return null;
    }
  }

  /// Stops the active recording and returns its file path, or null on error.
  static Future<String?> stopRecording() async {
    try {
      return await _channel.invokeMethod<String>('stopRecording');
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isRecording() async {
    try {
      return await _channel.invokeMethod<bool>('isRecording') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<int> recordingFrames() async {
    try {
      return await _channel.invokeMethod<int>('recordingFrames') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Returns true when the engine started and its audio device is open.
  static Future<bool> start() async {
    try {
      return await _channel.invokeMethod<bool>('start') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// True when Android has granted the microphone permission used to open the
  /// audio input. Returns null when the host cannot report it.
  static Future<bool?> audioPermissionGranted() async {
    try {
      return await _channel.invokeMethod<bool>('audioPermissionGranted');
    } catch (_) {
      return null;
    }
  }

  /// Opens the Android document picker and imports a NAM capture.
  /// Cancellation returns null; validation and load errors propagate.
  static Future<String?> selectNamModel() {
    return _channel.invokeMethod<String>('selectNamModel');
  }

  /// Saves a NAM capture downloaded from TONE3000 into the local library.
  static Future<String?> saveNamModel(String name, Uint8List bytes) {
    return _channel.invokeMethod<String>('saveNamModel', {
      'name': name,
      'bytes': bytes,
    });
  }

  /// Opens the Android document picker for a TONE3000 upload.
  static Future<String?> pickUploadFile() {
    return _channel.invokeMethod<String>('pickUploadFile');
  }

  static Future<List<NamModelSummary>> listNamModels() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('listNamModels') ??
        const <dynamic>[];
    return raw
        .whereType<Map>()
        .map(
          (item) => NamModelSummary.fromMap(
            Map<Object?, Object?>.from(item),
          ),
        )
        .toList(growable: false);
  }

  static Future<NamModelCompatibility> probeNamModel(String id) async {
    final raw = await _channel.invokeMethod<Object?>(
      'probeNamModel',
      {'id': id},
    );
    if (raw is! Map) {
      throw const FormatException('NAM compatibility probe returned invalid data.');
    }
    return NamModelCompatibility.fromMap(Map<Object?, Object?>.from(raw));
  }

  static Future<String?> loadNamModel(String id) {
    return _channel.invokeMethod<String>('loadNamModel', {'id': id});
  }

  static Future<bool> deleteNamModel(String id) async {
    return await _channel.invokeMethod<bool>(
          'deleteNamModel',
          {'id': id},
        ) ??
        false;
  }

  /// Exports a local NAM or AIDA-X capture to a user-chosen file.
  static Future<bool> exportNamModel(String id) async {
    return await _channel.invokeMethod<bool>(
          'exportNamModel',
          {'id': id},
        ) ??
        false;
  }

  /// Opens the Android share sheet for a local NAM or AIDA-X capture.
  static Future<bool> shareNamModel(String id) async {
    return await _channel.invokeMethod<bool>(
          'shareNamModel',
          {'id': id},
        ) ??
        false;
  }

  static Future<bool> unloadNamModel() async {
    return await _channel.invokeMethod<bool>('unloadNamModel') ?? false;
  }

  static Future<bool> namModelLoaded() async {
    try {
      return await _channel.invokeMethod<bool>('namModelLoaded') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> currentNamModelName() async {
    try {
      return await _channel.invokeMethod<String>('namModelName');
    } catch (_) {
      return null;
    }
  }

  /// Opens the Android document picker and imports a .wav impulse response.
  /// Cancellation returns null; validation and load errors propagate.
  static Future<String?> selectIr() {
    return _channel.invokeMethod<String>('selectIr');
  }

  static Future<bool> unloadIr() async {
    return await _channel.invokeMethod<bool>('unloadIr') ?? false;
  }

  /// Exports the active custom impulse response to a user-chosen file.
  static Future<bool> exportIr() async {
    return await _channel.invokeMethod<bool>('exportIr') ?? false;
  }

  /// Opens the Android share sheet for the active custom impulse response.
  static Future<bool> shareIr() async {
    return await _channel.invokeMethod<bool>('shareIr') ?? false;
  }

  static Future<bool> irLoaded() async {
    try {
      return await _channel.invokeMethod<bool>('irLoaded') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> currentIrName() async {
    try {
      return await _channel.invokeMethod<String>('irName');
    } catch (_) {
      return null;
    }
  }

  /// Pins the input channel, 0 and up, or -1 to follow the loudest input.
  static Future<bool> setInputChannel(int channel) async {
    try {
      return await _channel.invokeMethod<bool>('setInputChannel', {
            'channel': channel,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Returns true when the engine stopped.
  static Future<bool> setBypass(int block, bool bypassed) async {
    try {
      return await _channel.invokeMethod<bool>('setBypass', {
            'block': block,
            'bypassed': bypassed,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setBypassStates({
    required List<int> blocks,
    required List<bool> bypassed,
  }) async {
    if (blocks.length != bypassed.length) return false;
    try {
      final applied = await _channel.invokeMethod<bool>('setBypassStates', {
            'blocks': blocks,
            'bypassed': [for (final value in bypassed) value ? 1 : 0],
          });
      if (applied != null) return applied;
    } catch (_) {
      // Fall back to the old one-call-per-block path when the native method
      // is unavailable, such as in preview or widget tests.
    }
    var allOk = true;
    for (var i = 0; i < blocks.length; i++) {
      if (!await setBypass(blocks[i], bypassed[i])) allOk = false;
    }
    return allOk;
  }

  static Future<bool> applyRigState({
    required List<int> chainOrder,
    required List<int> gridSlots,
    required List<int> gridOutputs,
    required List<double> mixerLevels,
    required List<double> mixerPans,
    required List<bool> mixerSeparateB,
    required List<bool> mixerPhaseB,
    required List<bool> mixerMute,
    required List<double> mixerOutputLevels,
    required List<int> splitColumns,
    required List<int> mixColumns,
    required List<int> splitterTypes,
    required List<bool> splitterStereo,
    required List<bool> splitterMode,
    required List<bool> splitterMute,
    required List<double> splitterBalances,
    required List<double> splitterLevelA,
    required List<double> splitterLevelB,
    required List<double> splitterFrequencies,
    required List<int> parameterIds,
    required List<double> parameterValues,
    required List<int> bypassBlocks,
    required List<bool> bypassed,
  }) async {
    try {
      final applied = await _channel.invokeMethod<bool>('applyRigState', {
            'chainOrder': chainOrder,
            'gridSlots': gridSlots,
            'gridOutputs': gridOutputs,
            'gridRows': 2,
            'gridColumns': 8,
            'mixerLevels': mixerLevels,
            'mixerPans': mixerPans,
            'mixerSeparateB': mixerSeparateB,
            'mixerPhaseB': mixerPhaseB,
            'mixerMute': mixerMute,
            'mixerOutputLevels': mixerOutputLevels,
            'mixerPairs': mixerLevels.length ~/ 2,
            'splitColumns': splitColumns,
            'mixColumns': mixColumns,
            'splitterTypes': splitterTypes,
            'splitterStereo': splitterStereo,
            'splitterMode': splitterMode,
            'splitterMute': splitterMute,
            'splitterBalances': splitterBalances,
            'splitterLevelA': splitterLevelA,
            'splitterLevelB': splitterLevelB,
            'splitterFrequencies': splitterFrequencies,
            'splitterPairs': splitColumns.length,
            'parameterIds': parameterIds,
            'parameterValues': parameterValues,
            'parameterCount': parameterIds.length,
            'bypassBlocks': bypassBlocks,
            'bypassFlags': [for (final value in bypassed) value ? 1 : 0],
            'bypassCount': bypassBlocks.length,
          });
      if (applied != null) return applied;
    } catch (_) {
      // Fall back to the individual calls used before this fast path.
    }

    await setChainOrder(chainOrder);
    await setGridRouting(slots: gridSlots, outputs: gridOutputs);
    await setGridMixer(
      levels: mixerLevels,
      pans: mixerPans,
      separateB: mixerSeparateB,
      phaseB: mixerPhaseB,
      mute: mixerMute,
      outputLevels: mixerOutputLevels,
    );
    await setGridSplitter(
      splitColumns: splitColumns,
      mixColumns: mixColumns,
      types: splitterTypes,
      stereo: splitterStereo,
      mode: splitterMode,
      mute: splitterMute,
      balances: splitterBalances,
      levelA: splitterLevelA,
      levelB: splitterLevelB,
      frequencies: splitterFrequencies,
    );
    for (var i = 0; i < parameterIds.length; i++) {
      await setParameter(parameterIds[i], parameterValues[i]);
    }
    for (var i = 0; i < bypassBlocks.length; i++) {
      await setBypass(bypassBlocks[i], bypassed[i]);
    }
    return true;
  }

  static Future<bool> setParameter(int parameter, double value) async {
    try {
      return await _channel.invokeMethod<bool>('setParameter', {
            'parameter': parameter,
            'value': value,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Sets the native DSP block order. [blocks] holds every native block index
  /// once, in signal order.
  static Future<bool> setChainOrder(List<int> blocks) async {
    try {
      return await _channel.invokeMethod<bool>('setChainOrder', {
            'blocks': blocks,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Sets the 4x8 grid layout and the output route for each row. Slots hold
  /// native block IDs, or -1 for empty slots. Output routes use 0 for Out 1
  /// and 1 for Out 2.
  static Future<bool> setGridRouting({
    required List<int> slots,
    required List<int> outputs,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('setGridRouting', {
            'slots': slots,
            'outputs': outputs,
            'rows': 2,
            'columns': 8,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Sets the mixer controls for the two row pairs: rows 1/2 and rows 3/4.
  /// [levels] and [pans] hold four values (0..100, 50 is neutral).
  /// [outputLevels] holds two pair output levels (0..100, 50 is 0 dB).
  /// [separateB], [phaseB] and [mute] hold two flags: true sends Path B to its
  /// own output route, inverts Path B, or silences the whole pair.
  static Future<bool> setGridMixer({
    required List<double> levels,
    required List<double> pans,
    required List<bool> separateB,
    required List<bool> phaseB,
    required List<bool> mute,
    required List<double> outputLevels,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('setGridMixer', {
            'levels': levels,
            'pans': pans,
            'separateB': separateB,
            'phaseB': phaseB,
            'mute': mute,
            'outputLevels': outputLevels,
            'pairs': levels.length ~/ 2,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Sets the splitter controls for the row pair. [splitColumns] and
  /// [mixColumns] hold movable column boundaries. [types] selects Balance (0),
  /// A/B (1), or Crossover (2). [balances], [levelA], [levelB] and
  /// [frequencies] hold normalized 0..100 values.
  static Future<bool> setGridSplitter({
    required List<int> splitColumns,
    required List<int> mixColumns,
    required List<int> types,
    required List<bool> stereo,
    required List<bool> mode,
    required List<bool> mute,
    required List<double> balances,
    required List<double> levelA,
    required List<double> levelB,
    required List<double> frequencies,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('setGridSplitter', {
            'splitColumns': splitColumns,
            'mixColumns': mixColumns,
            'types': types,
            'stereo': stereo,
            'mode': mode,
            'mute': mute,
            'balances': balances,
            'levelA': levelA,
            'levelB': levelB,
            'frequencies': frequencies,
            'pairs': splitColumns.length,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<double> takePeakLevel() async {
    try {
      return await _channel.invokeMethod<double>('takePeakLevel') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> takeInputPeakLevel() async {
    try {
      return await _channel.invokeMethod<double>('takeInputPeakLevel') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> takeFeedbackLevel() async {
    try {
      return await _channel.invokeMethod<double>('takeFeedbackLevel') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<int> takeInputClipCount() async {
    try {
      return await _channel.invokeMethod<int>('takeInputClipCount') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> takeOutputClipCount() async {
    try {
      return await _channel.invokeMethod<int>('takeOutputClipCount') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> takeNonFiniteSampleCount() async {
    try {
      return await _channel.invokeMethod<int>('takeNonFiniteSampleCount') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> takeMissedBlockDeadlineCount() async {
    try {
      return await _channel.invokeMethod<int>('takeMissedBlockDeadlineCount') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<double> takeAvgBlockTimeMs() async {
    try {
      return await _channel.invokeMethod<double>('takeAvgBlockTimeMs') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> takeMaxBlockTimeMs() async {
    try {
      return await _channel.invokeMethod<double>('takeMaxBlockTimeMs') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> sessionSeconds() async {
    try {
      return await _channel.invokeMethod<double>('sessionSeconds') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<String?> writeSamplerCsv(String content) async {
    try {
      return await _channel.invokeMethod<String>('writeSamplerCsv', {
        'content': content,
      });
    } catch (_) {
      return null;
    }
  }

  /// Opens the Android share sheet for a saved sampler CSV file.
  static Future<bool> shareSamplerCsv(String path) async {
    try {
      return await _channel.invokeMethod<bool>(
            'shareSamplerCsv',
            {'path': path},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<double> cpuLoadPercent() async {
    try {
      return (await _channel.invokeMethod<double>('cpuLoadPercent') ?? 0.0)
          .clamp(0, 100)
          .toDouble();
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> memoryUsagePercent() async {
    try {
      return (await _channel.invokeMethod<double>('memoryUsagePercent') ?? 0.0)
          .clamp(0, 100)
          .toDouble();
    } catch (_) {
      return 0.0;
    }
  }

  static Future<bool> setSafetyLimiter(bool enabled) async {
    try {
      return await _channel.invokeMethod<bool>('setSafetyLimiter', {
            'enabled': enabled,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<double> takeStudioGainReductionDb() async {
    try {
      return await _channel.invokeMethod<double>('takeStudioGainReductionDb') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> takeOpticalGainReductionDb() async {
    try {
      return await _channel.invokeMethod<double>('takeOpticalGainReductionDb') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> takeVintageGainReductionDb() async {
    try {
      return await _channel.invokeMethod<double>('takeVintageGainReductionDb') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> takeVcaGainReductionDb() async {
    try {
      return await _channel.invokeMethod<double>('takeVcaGainReductionDb') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> takeTubeGainReductionDb() async {
    try {
      return await _channel.invokeMethod<double>('takeTubeGainReductionDb') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> takeDigitalGainReductionDb() async {
    try {
      return await _channel.invokeMethod<double>('takeDigitalGainReductionDb') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<double> gateGainReductionDb() async {
    try {
      return await _channel.invokeMethod<double>('gateGainReductionDb') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<bool> setTunerEnabled(bool enabled) async {
    try {
      return await _channel.invokeMethod<bool>('setTunerEnabled', {
            'enabled': enabled,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<double> tunerFrequencyHz() async {
    try {
      return await _channel.invokeMethod<double>('tunerFrequencyHz') ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  static Future<bool> setTunerOutputMuted(bool muted) async {
    try {
      return await _channel.invokeMethod<bool>('setTunerOutputMuted', {
            'muted': muted,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setMetronome({
    required double bpm,
    required double level,
    required bool enabled,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('setMetronome', {
            'bpm': bpm,
            'level': level,
            'enabled': enabled,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<int> metronomeBeatCount() async {
    try {
      return await _channel.invokeMethod<int>('metronomeBeatCount') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Opens the Android document picker and imports a .wav backing track.
  /// Cancellation returns null; validation and load errors propagate.
  static Future<String?> selectBackingTrack() {
    return _channel.invokeMethod<String>('selectBackingTrack');
  }

  static Future<bool> unloadBackingTrack() async {
    return await _channel.invokeMethod<bool>('unloadBackingTrack') ?? false;
  }

  static Future<bool> backingTrackLoaded() async {
    try {
      return await _channel.invokeMethod<bool>('backingTrackLoaded') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> currentBackingTrackName() async {
    try {
      return await _channel.invokeMethod<String>('backingTrackName');
    } catch (_) {
      return null;
    }
  }

  static Future<bool> setBackingTrackPlaying(bool playing) async {
    return await _channel.invokeMethod<bool>(
          'setBackingTrackPlaying',
          {'playing': playing},
        ) ??
        false;
  }

  static Future<bool> backingTrackPlaying() async {
    try {
      return await _channel.invokeMethod<bool>('backingTrackPlaying') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setBackingTrackLoop(bool loop) async {
    return await _channel.invokeMethod<bool>(
          'setBackingTrackLoop',
          {'loop': loop},
        ) ??
        false;
  }

  static Future<bool> backingTrackLoop() async {
    try {
      return await _channel.invokeMethod<bool>('backingTrackLoop') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> setBackingTrackVolume(double volume) async {
    return await _channel.invokeMethod<bool>(
          'setBackingTrackVolume',
          {'volume': volume},
        ) ??
        false;
  }

  static Future<double> backingTrackVolume() async {
    try {
      return await _channel.invokeMethod<double>('backingTrackVolume') ?? 0.8;
    } catch (_) {
      return 0.8;
    }
  }

  static Future<int> backingTrackFrames() async {
    try {
      return await _channel.invokeMethod<int>('backingTrackFrames') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> backingTrackPositionFrames() async {
    try {
      return await _channel.invokeMethod<int>('backingTrackPositionFrames') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<bool> stop() async {
    try {
      return await _channel.invokeMethod<bool>('stop') ?? false;
    } catch (_) {
      return false;
    }
  }
}
