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

  factory TonePreset.fromJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Preset file must contain a JSON object.');
    }

    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! num || schemaVersion.toInt() != 1) {
      throw const FormatException('This preset version is not supported.');
    }

    final parametersJson = decoded['parameters'];
    final bypassJson = decoded['bypass'];
    final parameters = <int, double>{};
    final enabled = <String, bool>{};

    if (parametersJson is Map) {
      for (final entry in parametersJson.entries) {
        final id = int.tryParse(entry.key.toString());
        final value = entry.value;
        if (id != null && id >= 0 && id < ToneController.parameterCount && value is num) {
          parameters[id] = value.toDouble().clamp(0, 100).toDouble();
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
      'schemaVersion': 1,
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
      _enabled[id] = true;
    }
    for (final id in allVisibleBlockIds) {
      _enabled.putIfAbsent(id, () => true);
    }
  }

  static const int parameterCount = 28;
  static const Set<String> nativeBlockIds = {
    'input',
    'gate',
    'drive',
    'amp',
    'cab',
    'eq',
    'delay',
    'reverb',
  };
  static const Set<String> allVisibleBlockIds = {
    ...nativeBlockIds,
    'output',
  };

  static const Map<int, double> _defaultParameters = {
    0: 50,
    1: 70,
    2: 10,
    3: 50,
    4: 50,
    5: 20,
    6: 50,
    7: 50,
    8: 50,
    9: 50,
    10: 65,
    11: 65,
    12: 50,
    13: 50,
    14: 50,
    15: 50,
    16: 50,
    17: 50,
    18: 50,
    19: 50,
    20: 50,
    21: 32,
    22: 30,
    23: 20,
    24: 45,
    25: 50,
    26: 12,
    27: 100,
  };

  final PresetRepository _repository;
  final Map<int, double> _parameters = {};
  final Map<String, bool> _enabled = {};
  List<PresetSummary> _presets = [];
  EngineStatus? _status;
  String? _currentPresetId;
  String? _currentPresetName;
  double _peak = 0;
  Timer? _meterTimer;
  bool _meterReadPending = false;
  bool _busy = false;

  EngineStatus? get status => _status;
  List<PresetSummary> get presets => List.unmodifiable(_presets);
  String? get currentPresetId => _currentPresetId;
  String? get currentPresetName => _currentPresetName;
  double get peak => _peak;
  bool get busy => _busy;
  bool get isRunning => _status?.running ?? false;

  double parameter(int id) => _parameters[id] ?? 50;
  bool enabled(String block) => _enabled[block] ?? true;

  Future<void> refreshStatus() async {
    _status = await EngineChannel.probe();
    notifyListeners();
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
    const order = ['input', 'gate', 'drive', 'amp', 'cab', 'eq', 'delay', 'reverb'];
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
      _enabled[block] = preset.enabled[block] ?? true;
    }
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
      enabled: {
        for (final block in nativeBlockIds)
          block: imported.enabled[block] ?? true,
      },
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
    super.dispose();
  }
}
