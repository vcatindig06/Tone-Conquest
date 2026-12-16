import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'engine.dart';

class PresetSummary {
  const PresetSummary({
    required this.id,
    required this.name,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final DateTime updatedAt;

  factory PresetSummary.fromMap(Map<Object?, Object?> map) {
    final rawUpdatedAt = map['updatedAt'];
    return PresetSummary(
      id: map['id'] as String,
      name: map['name'] as String? ?? 'Untitled preset',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        rawUpdatedAt is num ? rawUpdatedAt.toInt() : 0,
      ),
    );
  }
}

class TonePreset {
  const TonePreset({
    required this.name,
    required this.parameters,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
  });

  final String name;
  final Map<int, double> parameters;
  final Map<String, bool> enabled;
  final DateTime createdAt;
  final DateTime updatedAt;

  static const Map<int, int> _legacyV1ParameterMap = {
    0: 0,
    1: 1,
    2: 8,
    3: 9,
    4: 10,
    5: 11,
    6: 12,
    7: 13,
    8: 14,
    9: 15,
    10: 16,
    11: 17,
    12: 18,
    13: 19,
    14: 20,
    15: 21,
    16: 22,
    17: 23,
    18: 24,
    19: 25,
    20: 26,
    21: 27,
    22: 28,
    23: 29,
    24: 30,
    25: 31,
    26: 32,
    27: 33,
  };

  factory TonePreset.fromJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Preset file must contain a JSON object.');
    }

    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! num ||
        (schemaVersion.toInt() != 1 &&
            schemaVersion.toInt() != 2 &&
            schemaVersion.toInt() != 3 &&
            schemaVersion.toInt() != 4 &&
            schemaVersion.toInt() != 5 &&
            schemaVersion.toInt() != 6 &&
            schemaVersion.toInt() != 7 &&
            schemaVersion.toInt() != 8)) {
      throw const FormatException('This preset version is not supported.');
    }
    final sourceVersion = schemaVersion.toInt();

    final parametersJson = decoded['parameters'];
    final bypassJson = decoded['bypass'];
    final parameters = <int, double>{};
    final enabled = <String, bool>{};

    if (parametersJson is Map) {
      for (final entry in parametersJson.entries) {
        final sourceId = int.tryParse(entry.key.toString());
        final value = entry.value;
        if (sourceId == null || value is! num) continue;

        // Version 1 did not contain a compressor. Preserve the old DSP
        // controls when opening presets saved before the compressor stage
        // was inserted after the gate.
        final targetId = sourceVersion == 1
            ? _legacyV1ParameterMap[sourceId]
            : sourceId;
        if (targetId != null &&
            targetId >= 0 &&
            targetId < ToneController.parameterCount) {
          parameters[targetId] = value.toDouble().clamp(0, 100).toDouble();
        }
      }
    }

    if (bypassJson is Map) {
      for (final entry in bypassJson.entries) {
        if (ToneController.nativeBlockIds.contains(entry.key.toString()) &&
            entry.value is bool) {
          enabled[entry.key.toString()] = !(entry.value as bool);
        }
      }
    }

    final created = DateTime.tryParse(decoded['createdAt']?.toString() ?? '');
    final updated = DateTime.tryParse(decoded['updatedAt']?.toString() ?? '');

    return TonePreset(
      name: (decoded['name'] as String?)?.trim().isNotEmpty == true
          ? (decoded['name'] as String).trim()
          : 'Imported preset',
      parameters: parameters,
      enabled: enabled,
      createdAt: created ?? DateTime.now(),
      updatedAt: updated ?? DateTime.now(),
    );
  }

  String toJson() {
    return jsonEncode({
      'schemaVersion': 8,
      'name': name,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'parameters': {
        for (final entry in parameters.entries)
          entry.key.toString(): entry.value,
      },
      'bypass': {
        for (final entry in enabled.entries)
          entry.key: !entry.value,
      },
    });
  }

  TonePreset copyWith({String? name, DateTime? updatedAt}) {
    return TonePreset(
      name: name ?? this.name,
      parameters: Map<int, double>.from(parameters),
      enabled: Map<String, bool>.from(enabled),
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }
}

class PresetRepository {
  static const MethodChannel _channel = MethodChannel('app.toneconquest/engine');

  Future<List<PresetSummary>> list() async {
    final rows = await _channel.invokeListMethod<Object?>('listPresets') ?? [];
    return rows
        .whereType<Map<Object?, Object?>>()
        .map(PresetSummary.fromMap)
        .toList(growable: false);
  }

  Future<String> load(String id) async {
    final raw = await _channel.invokeMethod<String>('loadPreset', {'id': id});
    if (raw == null || raw.isEmpty) {
      throw const FormatException('The selected preset is empty.');
    }
    return raw;
  }

  Future<void> save(String id, String name, String json) async {
    final saved = await _channel.invokeMethod<bool>('savePreset', {
      'id': id,
      'name': name,
      'json': json,
    });
    if (saved != true) throw StateError('Preset could not be saved.');
  }

  Future<void> rename(String id, String name) async {
    final renamed = await _channel.invokeMethod<bool>('renamePreset', {
      'id': id,
      'name': name,
    });
    if (renamed != true) throw StateError('Preset could not be renamed.');
  }

  Future<void> delete(String id) async {
    final deleted = await _channel.invokeMethod<bool>('deletePreset', {'id': id});
    if (deleted != true) throw StateError('Preset could not be deleted.');
  }

  Future<String?> importFile() {
    return _channel.invokeMethod<String>('importPreset');
  }

  Future<void> exportFile(String filename, String json) async {
    final exported = await _channel.invokeMethod<bool>('exportPreset', {
      'filename': filename,
      'json': json,
    });
    if (exported != true) throw StateError('Preset export was cancelled.');
  }

  Future<void> share(String name, String json) async {
    final shared = await _channel.invokeMethod<bool>('sharePreset', {
      'name': name,
      'json': json,
    });
    if (shared != true) throw StateError('Preset share could not be opened.');
  }
}

class ToneController extends ChangeNotifier {
  ToneController({PresetRepository? repository})
      : _repository = repository ?? PresetRepository() {
    _parameters.addAll(_defaultParameters);
    for (final id in nativeBlockIds) {
      _enabled[id] = _defaultEnabledForPresetBlock(id);
    }
    for (final id in allVisibleBlockIds) {
      _enabled.putIfAbsent(id, () => true);
    }
  }

  static const int parameterCount = 112;
  static const Set<String> _optionalBlocksDisabledWhenMissing = {
    'compressor_vintage',
    'compressor_studio',
    'compressor_vca',
    'compressor_tube',
    'compressor_digital',
    'gate_utility',
    'gate_adaptive',
    'gate_sidechain',
    'modulation',
    'pitch',
    'routing',
  };
  static const List<String> _gateBlockIds = [
    'gate',
    'gate_utility',
    'gate_adaptive',
    'gate_sidechain',
  ];

  static bool _defaultEnabledForPresetBlock(String block) =>
      !_optionalBlocksDisabledWhenMissing.contains(block);

  static Map<String, bool> _normalizeGateSelection(
    Map<String, bool> enabled,
  ) {
    final normalized = Map<String, bool>.from(enabled);
    String? selectedGate;
    for (final id in _gateBlockIds) {
      if (normalized[id] == true) {
        selectedGate = id;
        break;
      }
    }
    if (selectedGate != null) {
      for (final id in _gateBlockIds) {
        normalized[id] = id == selectedGate;
      }
    }
    return normalized;
  }

  static const Set<String> nativeBlockIds = {
    'input',
    'gate',
    'compressor',
    'compressor_vintage',
    'compressor_studio',
    'compressor_vca',
    'compressor_tube',
    'compressor_digital',
    'gate_utility',
    'gate_adaptive',
    'gate_sidechain',
    'drive',
    'amp',
    'cab',
    'eq',
    'delay',
    'reverb',
    'modulation',
    'pitch',
    'routing',
  };
  static const Set<String> allVisibleBlockIds = {
    ...nativeBlockIds,
    'output',
  };

  static const Map<int, double> _defaultParameters = {
    0: 50, // Input gain
    1: 70, // Gate threshold
    2: 45, // Compressor threshold
    3: 45, // Compressor ratio
    4: 8, // Compressor attack
    5: 35, // Compressor release
    6: 10, // Compressor makeup
    7: 100, // Compressor parallel mix
    8: 10, // Drive gain
    9: 50, // Drive tone
    10: 50, // Drive level
    11: 20, // Amp gain
    12: 50,
    13: 50,
    14: 50,
    15: 50,
    16: 65, // Amp level
    17: 65, // Cab level
    18: 50,
    19: 50,
    20: 50,
    21: 50,
    22: 50,
    23: 50,
    24: 50,
    25: 50,
    26: 50,
    27: 32, // Delay time
    28: 30,
    29: 20,
    30: 45, // Reverb room
    31: 50,
    32: 12,
    33: 100, // Master level
    34: 48, // Vintage compressor threshold
    35: 35, // Vintage compressor ratio
    36: 22, // Vintage compressor attack
    37: 36, // Vintage compressor release
    38: 10, // Vintage compressor makeup
    39: 100, // Vintage compressor parallel mix
    40: 48, // Studio compressor threshold
    41: 35, // Studio compressor ratio
    42: 30, // Studio compressor attack
    43: 34, // Studio compressor release
    44: 8, // Studio compressor makeup
    45: 100, // Studio compressor parallel mix
    46: 45, // VCA compressor threshold
    47: 25, // VCA compressor ratio
    48: 18, // VCA compressor attack
    49: 30, // VCA compressor release
    50: 6, // VCA compressor makeup
    51: 100, // VCA compressor parallel mix
    52: 48, // Tube compressor threshold
    53: 30, // Tube compressor base ratio
    54: 28, // Tube compressor attack
    55: 42, // Tube compressor release
    56: 8, // Tube compressor makeup
    57: 100, // Tube compressor parallel mix
    58: 48, // Digital compressor threshold
    59: 35, // Digital compressor ratio
    60: 18, // Digital compressor attack
    61: 24, // Digital compressor release
    62: 8, // Digital compressor makeup gain
    63: 100, // Digital compressor parallel mix
    64: 0, // Peak detector (RMS = 100)
    65: 100, // Soft knee (Hard = 0)
    66: 88, // Utility Gate threshold
    67: 20, // Utility Gate attack
    68: 18, // Utility Gate hold
    69: 38, // Utility Gate release
    70: 25, // Utility Gate range attenuation
    71: 42, // Utility Gate hysteresis
    72: 90, // Adaptive Gate base threshold
    73: 60, // Adaptive Gate sensitivity
    74: 22, // Adaptive Gate attack
    75: 18, // Adaptive Gate hold
    76: 42, // Adaptive Gate release
    77: 30, // Adaptive Gate range attenuation
    78: 60, // Sidechain Gate threshold
    79: 35, // Internal sidechain detector HPF
    80: 18, // Sidechain Gate attack
    81: 18, // Sidechain Gate hold
    82: 42, // Sidechain Gate release
    83: 25, // Sidechain Gate range attenuation
    84: 0, // Drive voicing
    85: 0, // Amp voicing
    86: 1, // Cab voicing
    87: 0, // EQ mode
    88: 0, // Reverb voicing
    89: 0, // Delay mode
    90: 0, // Modulation mode
    91: 20, // Modulation rate
    92: 25, // Modulation depth
    93: 25, // Modulation mix
    94: 0, // Pitch mode
    95: 100, // Pitch shift
    96: 100, // Pitch mix
    97: 0, // Output routing mode
    98: 50, // Stereo balance
    99: 50, // Stereo width
    100: 65, // Parallel wet return
    101: 62,
    102: 60,
    103: 60,
    104: 40, // Cabinet low cut
    105: 60, // Cabinet high cut
    106: 45, // EQ Q contour
    107: 55, // Dynamic EQ threshold
    108: 30, // Dynamic EQ range
    109: 50,
    110: 50, // NAM model input trim (0 dB)
    111: 50, // NAM model output trim (0 dB)
  };

  final PresetRepository _repository;
  final Map<int, double> _parameters = {};
  final Map<String, bool> _enabled = {};
  List<PresetSummary> _presets = [];
  EngineStatus? _status;
  String? _currentPresetId;
  String? _currentPresetName;
  double _peak = 0;
  double _studioGainReductionDb = 0;
  double _gateGainReductionDb = 0;
  Timer? _meterTimer;
  Timer? _namModelTimer;
  bool _meterReadPending = false;
  bool _namStatusReadPending = false;
  int _namModelStatus = 0;
  String _namModelName = '';
  String _namModelError = '';
  bool _busy = false;

  EngineStatus? get status => _status;
  List<PresetSummary> get presets => List.unmodifiable(_presets);
  String? get currentPresetId => _currentPresetId;
  String? get currentPresetName => _currentPresetName;
  double get peak => _peak;
  double get studioGainReductionDb => _studioGainReductionDb;
  double get gateGainReductionDb => _gateGainReductionDb;
  int get namModelStatus => _namModelStatus;
  String get namModelName => _namModelName;
  String get namModelError => _namModelError;
  bool get namModelLoading => _namModelStatus == 1;
  bool get namModelLoaded => _namModelStatus == 2;
  bool get namModelFailed => _namModelStatus == 3;
  bool get busy => _busy;
  bool get isRunning => _status?.running ?? false;

  double parameter(int id) => _parameters[id] ?? 50;
  bool enabled(String block) => _enabled[block] ?? true;

  Future<void> refreshStatus() async {
    _status = await EngineChannel.probe();
    notifyListeners();
  }

  /// Opens Android's document picker, copies the file into private storage,
  /// and queues the native worker to parse and prepare the model.
  Future<bool> importNamModel() async {
    final path = await EngineChannel.pickNamModel();
    if (path == null || path.isEmpty) return false;

    _namModelStatus = 1;
    _namModelName = '';
    _namModelError = '';
    notifyListeners();

    final accepted = await EngineChannel.loadNamModel(path);
    if (!accepted) {
      _namModelStatus = 3;
      _namModelError = 'The audio engine rejected the model load request.';
      notifyListeners();
      return false;
    }

    _startNamModelPolling();
    return true;
  }

  Future<void> unloadNamModel() async {
    _namModelTimer?.cancel();
    _namModelTimer = null;
    await EngineChannel.unloadNamModel();
    _namModelStatus = 0;
    _namModelName = '';
    _namModelError = '';
    notifyListeners();
  }

  Future<void> _refreshNamModelStatus() async {
    if (_namStatusReadPending) return;
    _namStatusReadPending = true;
    try {
      final status = await EngineChannel.namModelStatus();
      final name = await EngineChannel.namModelName();
      final error = await EngineChannel.namModelError();
      _namModelStatus = status.clamp(0, 3).toInt();
      _namModelName = name;
      _namModelError = error;
      notifyListeners();
      if (_namModelStatus != 1) {
        _namModelTimer?.cancel();
        _namModelTimer = null;
      }
    } finally {
      _namStatusReadPending = false;
    }
  }

  void _startNamModelPolling() {
    _namModelTimer?.cancel();
    _namModelTimer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _refreshNamModelStatus(),
    );
    _refreshNamModelStatus();
  }

  Future<bool> connect() async {
    if (_busy) return false;
    _busy = true;
    notifyListeners();
    try {
      final started = _status?.running == true || await EngineChannel.start();
      await refreshStatus();
      if (started && isRunning) {
        await syncControls();
        _startMeterPolling();
        return true;
      }
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> disconnect() async {
    _meterTimer?.cancel();
    _meterTimer = null;
    final stopped = await EngineChannel.stop();
    await refreshStatus();
    return stopped;
  }

  Future<void> setParameter(int id, double value) async {
    if (id < 0 || id >= parameterCount) return;
    final normalized = value.clamp(0, 100).toDouble();
    _parameters[id] = normalized;
    notifyListeners();
    await EngineChannel.setParameter(id, normalized);
  }

  Future<void> setEnabled(String block, bool value) async {
    if (!allVisibleBlockIds.contains(block)) return;
    _enabled[block] = value;
    notifyListeners();
    final nativeIndex = _nativeBlockIndex(block);
    if (nativeIndex != null) {
      await EngineChannel.setBypass(nativeIndex, !value);
    }
  }

  int? _nativeBlockIndex(String block) {
    const order = ['input', 'gate', 'compressor', 'compressor_vintage', 'drive', 'amp', 'cab', 'compressor_studio', 'eq', 'delay', 'reverb', 'compressor_vca', 'compressor_tube', 'compressor_digital', 'gate_utility', 'gate_adaptive', 'gate_sidechain', 'modulation', 'pitch', 'routing'];
    final index = order.indexOf(block);
    return index < 0 ? null : index;
  }

  Future<void> syncControls() async {
    for (final entry in _parameters.entries) {
      await EngineChannel.setParameter(entry.key, entry.value);
    }
    for (final entry in _enabled.entries) {
      final index = _nativeBlockIndex(entry.key);
      if (index != null) {
        await EngineChannel.setBypass(index, !entry.value);
      }
    }
  }

  Future<void> loadPresets() async {
    try {
      _presets = await _repository.list();
    } on MissingPluginException {
      // Keeps widget tests and non-Android preview hosts usable. The Android
      // application registers the repository methods in MainActivity.
      _presets = [];
    }
    notifyListeners();
  }

  TonePreset _currentSnapshot(String name) {
    final now = DateTime.now();
    return TonePreset(
      name: name,
      parameters: Map<int, double>.from(_parameters),
      enabled: {
        for (final id in nativeBlockIds) id: enabled(id),
      },
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> saveCurrentPreset(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 80) {
      throw ArgumentError('Preset name must be between 1 and 80 characters.');
    }
    final id = _currentPresetId ??
        'preset_${DateTime.now().microsecondsSinceEpoch}';
    final snapshot = _currentSnapshot(trimmed);
    await _repository.save(id, trimmed, snapshot.toJson());
    _currentPresetId = id;
    _currentPresetName = trimmed;
    await loadPresets();
  }

  Future<void> loadPreset(String id) async {
    final raw = await _repository.load(id);
    final preset = TonePreset.fromJson(raw);
    _parameters
      ..clear()
      ..addAll(_defaultParameters)
      ..addAll(preset.parameters);
    for (final block in nativeBlockIds) {
      // Older schemas predate one or both optional compressor stages.
      // Keep newly introduced processors bypassed when loading those presets.
      _enabled[block] =
          preset.enabled[block] ?? _defaultEnabledForPresetBlock(block);
    }
    _enabled.addAll(_normalizeGateSelection({
      for (final id in _gateBlockIds) id: _enabled[id] ?? false,
    }));
    _currentPresetId = id;
    _currentPresetName = preset.name;
    await syncControls();
    notifyListeners();
  }

  Future<void> renamePreset(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 80) {
      throw ArgumentError('Preset name must be between 1 and 80 characters.');
    }
    await _repository.rename(id, trimmed);
    if (_currentPresetId == id) _currentPresetName = trimmed;
    await loadPresets();
  }

  Future<void> deletePreset(String id) async {
    await _repository.delete(id);
    if (_currentPresetId == id) {
      _currentPresetId = null;
      _currentPresetName = null;
    }
    await loadPresets();
  }

  Future<void> importPreset() async {
    final raw = await _repository.importFile();
    if (raw == null) return;
    final imported = TonePreset.fromJson(raw);
    final id = 'import_${DateTime.now().microsecondsSinceEpoch}';
    final normalized = TonePreset(
      name: imported.name,
      parameters: {
        ..._defaultParameters,
        ...imported.parameters,
      },
      enabled: _normalizeGateSelection({
        for (final block in nativeBlockIds)
          block: imported.enabled[block] ??
              _defaultEnabledForPresetBlock(block),
      }),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await _repository.save(id, imported.name, normalized.toJson());
    await loadPresets();
  }

  Future<void> exportPreset(String id) async {
    final raw = await _repository.load(id);
    final summary = _presets.firstWhere((preset) => preset.id == id);
    final filename = summary.name
        .replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '')
        .trim()
        .replaceAll(' ', '-');
    await _repository.exportFile(
      filename.isEmpty ? 'Tone-Conquest-preset.json' : '$filename.json',
      raw,
    );
  }

  Future<void> sharePreset(String id) async {
    final raw = await _repository.load(id);
    final summary = _presets.firstWhere((preset) => preset.id == id);
    await _repository.share(summary.name, raw);
  }

  Future<void> _refreshPeak() async {
    if (_meterReadPending || !isRunning) return;
    _meterReadPending = true;
    try {
      _peak = (await EngineChannel.takePeakLevel()).clamp(0, 1).toDouble();
      _studioGainReductionDb =
          (await EngineChannel.takeStudioGainReductionDb()).clamp(0, 24).toDouble();
      _gateGainReductionDb =
          (await EngineChannel.gateGainReductionDb()).clamp(0, 80).toDouble();
      notifyListeners();
    } finally {
      _meterReadPending = false;
    }
  }

  void _startMeterPolling() {
    _meterTimer?.cancel();
    _meterTimer = Timer.periodic(
      const Duration(milliseconds: 120),
      (_) => _refreshPeak(),
    );
  }

  @override
  void dispose() {
    _meterTimer?.cancel();
    _namModelTimer?.cancel();
    super.dispose();
  }
}
