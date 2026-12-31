import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ai_pedal_maker.dart';
import 'engine.dart';
import 'midi.dart';

const List<double> _defaultMixerLevels = [50, 50];
const List<double> _defaultMixerPans = [50, 50];
const List<double> _defaultMixerOutputLevels = [50];
const List<bool> _defaultMixerSeparateB = [false, false];
const List<bool> _defaultMixerPhaseB = [false, false];
const List<bool> _defaultMixerMute = [false, false];
const int _defaultSplitterColumn = 0;
const int _defaultMixerColumn = 8;
const int _defaultSplitterType = 0;
const bool _defaultSplitterStereo = false;
const bool _defaultSplitterMode = false;
const bool _defaultSplitterMute = false;
const double _defaultSplitterBalance = 50;
const double _defaultSplitterLevelA = 50;
const double _defaultSplitterLevelB = 50;
const double _defaultSplitterFrequency = 50;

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

/// Reads saved AI pedals keyed by rig block ID and drops invalid entries.
Map<String, GeneratedPedal>? _parseAiPedals(Object? raw) {
  if (raw is! Map) return null;
  final result = <String, GeneratedPedal>{};
  for (final entry in raw.entries) {
    final block = entry.key.toString();
    if (!ToneController.nativeBlockIds.contains(block)) continue;
    final pedal = GeneratedPedal.tryFromJson(entry.value);
    if (pedal == null || pedal.blockId != block) continue;
    result[block] = pedal;
  }
  return result;
}

Map<String, Object?>? _aiPedalsToJson(Map<String, GeneratedPedal>? pedals) {
  if (pedals == null) return null;
  return {
    for (final entry in pedals.entries) entry.key: entry.value.toJson(),
  };
}

class PresetScene {
  const PresetScene({
    required this.parameters,
    required this.enabled,
    this.name = '',
    this.color,
    this.aiPedals,
  });

  final Map<int, double> parameters;
  final Map<String, bool> enabled;
  final String name;

  /// Optional custom scene color as a 32-bit ARGB value.
  final int? color;

  /// AI pedal names and art active in this scene, keyed by block ID.
  final Map<String, GeneratedPedal>? aiPedals;

  factory PresetScene.fromJson(Map<Object?, Object?> raw) {
    final parameters = <int, double>{};
    final enabled = <String, bool>{};
    final name = (raw['name'] as String?)?.trim() ?? '';
    final rawColor = raw['color'];
    final color = rawColor is num ? rawColor.toInt() : null;
    final parametersJson = raw['parameters'];
    if (parametersJson is Map) {
      for (final entry in parametersJson.entries) {
        final id = int.tryParse(entry.key.toString());
        final value = entry.value;
        if (id == null || value is! num) continue;
        if (id >= 0 && id < ToneController.parameterCount) {
          parameters[id] = value.toDouble().clamp(0, 100).toDouble();
        }
      }
    }
    final enabledJson = raw['enabled'];
    if (enabledJson is Map) {
      for (final entry in enabledJson.entries) {
        final id = entry.key.toString();
        if (ToneController.nativeBlockIds.contains(id) &&
            entry.value is bool) {
          enabled[id] = entry.value as bool;
        }
      }
    }
    return PresetScene(
      parameters: parameters,
      enabled: enabled,
      name: name,
      color: color,
      aiPedals: _parseAiPedals(raw['aiPedals']),
    );
  }

  Map<String, Object?> toJson() {
    final pedals = _aiPedalsToJson(aiPedals);
    return {
      if (name.trim().isNotEmpty) 'name': name.trim(),
      if (color != null) 'color': color,
      if (pedals != null) 'aiPedals': pedals,
      'parameters': {
        for (final entry in parameters.entries)
          entry.key.toString(): entry.value,
      },
      'enabled': enabled,
    };
  }
}

class TonePreset {
  const TonePreset({
    required this.name,
    required this.parameters,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
    this.chainLayout,
    this.scenes,
    this.stompAssignments,
    this.activeScene,
    this.mixerLevels,
    this.mixerPans,
    this.mixerSeparateB,
    this.mixerPhaseB,
    this.mixerMute,
    this.mixerOutputLevels,
    this.splitterColumn,
    this.mixerColumn,
    this.splitterType,
    this.splitterStereo,
    this.splitterMode,
    this.splitterMute,
    this.splitterBalance,
    this.splitterLevelA,
    this.splitterLevelB,
    this.splitterFrequency,
    this.cabMicTypes,
    this.aiPedals,
  });

  final String name;
  final Map<int, double> parameters;
  final Map<String, bool> enabled;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<String?>? chainLayout;
  final List<PresetScene?>? scenes;
  final List<List<String>>? stompAssignments;
  final int? activeScene;
  final List<double>? mixerLevels;
  final List<double>? mixerPans;
  final List<bool>? mixerSeparateB;
  final List<bool>? mixerPhaseB;
  final List<bool>? mixerMute;
  final List<double>? mixerOutputLevels;
  final int? splitterColumn;
  final int? mixerColumn;
  final int? splitterType;
  final bool? splitterStereo;
  final bool? splitterMode;
  final bool? splitterMute;
  final double? splitterBalance;
  final double? splitterLevelA;
  final double? splitterLevelB;
  final double? splitterFrequency;

  /// Cab mic type choice per cab block ID: [Mic 1 type, Mic 2 type].
  /// Values: 0 = Shure SM57, 1 = Royer R-121, 2 = AKG C414.
  final Map<String, List<int>>? cabMicTypes;

  /// AI pedal names and art saved with the preset, keyed by block ID.
  final Map<String, GeneratedPedal>? aiPedals;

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
    if (decoded['type'] == 'toneconquest-scene') {
      throw const FormatException(
        'This file contains a scene, not a preset. Import it in Scene Mode.',
      );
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
            schemaVersion.toInt() != 8 &&
            schemaVersion.toInt() != 9)) {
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
    final mixerJson = decoded['mixer'];
    final mixerLevels = mixerJson is Map
        ? _parseMixerValues(mixerJson['levels'])
        : null;
    final mixerPans = mixerJson is Map
        ? _parseMixerValues(mixerJson['pans'])
        : null;
    final mixerSeparateB = mixerJson is Map
        ? _parseMixerSeparate(mixerJson['separateB'])
        : null;
    final mixerPhaseB = mixerJson is Map
        ? _parseMixerPairFlags(mixerJson['phaseB'])
        : null;
    final mixerMute = mixerJson is Map
        ? _parseMixerPairFlags(mixerJson['mute'])
        : null;
    final mixerOutputLevels = mixerJson is Map
        ? _parseMixerPairValues(mixerJson['outputLevels'])
        : null;
    final splitterColumn = _parseMixerInt(mixerJson?['splitterColumn'], 0, 7);
    final mixerColumn = _parseMixerInt(mixerJson?['mixerColumn'], 1, 8);
    final splitterType = _parseMixerInt(mixerJson?['splitterType'], 0, 2);
    final splitterStereo = _parseMixerBool(mixerJson?['splitterStereo']);
    final splitterMode = _parseMixerBool(mixerJson?['splitterMode']);
    final splitterMute = _parseMixerBool(mixerJson?['splitterMute']);
    final splitterBalance = _parseMixerScalar(mixerJson?['splitterBalance']);
    final splitterLevelA = _parseMixerScalar(mixerJson?['splitterLevelA']);
    final splitterLevelB = _parseMixerScalar(mixerJson?['splitterLevelB']);
    final splitterFrequency = _parseMixerScalar(mixerJson?['splitterFrequency']);

    return TonePreset(
      name: (decoded['name'] as String?)?.trim().isNotEmpty == true
          ? (decoded['name'] as String).trim()
          : 'Imported preset',
      parameters: parameters,
      enabled: enabled,
      createdAt: created ?? DateTime.now(),
      updatedAt: updated ?? DateTime.now(),
      chainLayout: _parseChainLayout(decoded['chain']),
      scenes: _parseScenes(decoded['scenes']),
      stompAssignments: _parseStompAssignments(decoded['stompAssignments']),
      activeScene: _parseActiveScene(decoded['activeScene']),
      mixerLevels: mixerLevels,
      mixerPans: mixerPans,
      mixerSeparateB: mixerSeparateB,
      mixerPhaseB: mixerPhaseB,
      mixerMute: mixerMute,
      mixerOutputLevels: mixerOutputLevels,
      splitterColumn: splitterColumn,
      mixerColumn: mixerColumn,
      splitterType: splitterType,
      splitterStereo: splitterStereo,
      splitterMode: splitterMode,
      splitterMute: splitterMute,
      splitterBalance: splitterBalance,
      splitterLevelA: splitterLevelA,
      splitterLevelB: splitterLevelB,
      splitterFrequency: splitterFrequency,
      cabMicTypes: _parseCabMicTypes(decoded['cabMicTypes']),
      aiPedals: _parseAiPedals(decoded['aiPedals']),
    );
  }

  static Map<String, List<int>>? _parseCabMicTypes(Object? raw) {
    if (raw is! Map) return null;
    final result = <String, List<int>>{};
    for (final entry in raw.entries) {
      final block = entry.key.toString();
      if (!ToneController.cabBlockIds.contains(block)) continue;
      final value = entry.value;
      if (value is! List) continue;
      final mics = <int>[0, 0];
      for (var i = 0; i < 2 && i < value.length; i++) {
        final type = value[i];
        if (type is num) mics[i] = type.toInt().clamp(0, 2).toInt();
      }
      result[block] = mics;
    }
    return result.isEmpty ? null : result;
  }

  static int? _parseMixerInt(Object? raw, int min, int max) {
    if (raw is! num) return null;
    return raw.toInt().clamp(min, max);
  }

  static bool? _parseMixerBool(Object? raw) {
    return raw is bool ? raw : null;
  }

  static double? _parseMixerScalar(Object? raw) {
    if (raw is! num) return null;
    return raw.toDouble().clamp(0, 100).toDouble();
  }

  static List<double>? _parseMixerValues(Object? raw) {
    if (raw is! List) return null;
    final result = List<double>.filled(4, 50);
    for (var i = 0; i < result.length; i++) {
      final value = i < raw.length ? raw[i] : null;
      if (value is num) result[i] = value.toDouble().clamp(0, 100).toDouble();
    }
    return result;
  }

  static List<bool>? _parseMixerSeparate(Object? raw) {
    if (raw is! List) return null;
    final result = List<bool>.filled(2, false);
    for (var i = 0; i < result.length; i++) {
      final value = i < raw.length ? raw[i] : null;
      if (value is bool) result[i] = value;
    }
    return result;
  }

  static List<bool>? _parseMixerPairFlags(Object? raw) {
    if (raw is! List) return null;
    final result = List<bool>.filled(2, false);
    for (var i = 0; i < result.length; i++) {
      final value = i < raw.length ? raw[i] : null;
      if (value is bool) result[i] = value;
    }
    return result;
  }

  static List<double>? _parseMixerPairValues(Object? raw) {
    if (raw is! List) return null;
    final result = List<double>.filled(2, 50);
    for (var i = 0; i < result.length; i++) {
      final value = i < raw.length ? raw[i] : null;
      if (value is num) result[i] = value.toDouble().clamp(0, 100).toDouble();
    }
    return result;
  }

  static List<String?>? _parseChainLayout(Object? raw) {
    if (raw is! List) return null;
    final result = List<String?>.filled(16, null);
    for (var i = 0; i < raw.length && i < 16; i++) {
      final value = raw[i];
      if (value is String && value.isNotEmpty) result[i] = value;
    }
    return result;
  }

  static List<PresetScene?>? _parseScenes(Object? raw) {
    if (raw is! List) return null;
    final result = List<PresetScene?>.filled(8, null);
    for (var i = 0; i < raw.length && i < 8; i++) {
      final entry = raw[i];
      if (entry is Map) result[i] = PresetScene.fromJson(entry);
    }
    return result;
  }

  static List<List<String>>? _parseStompAssignments(Object? raw) {
    if (raw is! List) return null;
    final result = <List<String>>[];
    for (var i = 0; i < 8; i++) {
      final ids = <String>[];
      if (i < raw.length && raw[i] is List) {
        for (final item in raw[i] as List) {
          if (item is String &&
              ToneController.stompAssignmentIds.contains(item) &&
              !ids.contains(item)) {
            ids.add(item);
          }
        }
      }
      result.add(ids);
    }
    return result;
  }

  static int? _parseActiveScene(Object? raw) {
    if (raw is! num) return null;
    return raw.toInt().clamp(0, 7);
  }

  String toJson() {
    return jsonEncode({
      'schemaVersion': 9,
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
      if (chainLayout != null) 'chain': chainLayout,
      if (scenes != null)
        'scenes': [for (final scene in scenes!) scene?.toJson()],
      if (stompAssignments != null)
        'stompAssignments': [
          for (final ids in stompAssignments!) List<String>.from(ids),
        ],
      if (activeScene != null) 'activeScene': activeScene,
      if (cabMicTypes != null && cabMicTypes!.isNotEmpty)
        'cabMicTypes': {
          for (final entry in cabMicTypes!.entries)
            entry.key: List<int>.from(entry.value),
        },
      if (aiPedals != null) 'aiPedals': _aiPedalsToJson(aiPedals),
      if (mixerLevels != null || mixerPans != null || mixerSeparateB != null ||
          mixerPhaseB != null || mixerMute != null || mixerOutputLevels != null ||
          splitterColumn != null || mixerColumn != null || splitterType != null ||
          splitterStereo != null || splitterMode != null || splitterMute != null ||
          splitterBalance != null || splitterLevelA != null ||
          splitterLevelB != null || splitterFrequency != null)
        'mixer': {
          if (mixerLevels != null) 'levels': mixerLevels,
          if (mixerPans != null) 'pans': mixerPans,
          if (mixerSeparateB != null) 'separateB': mixerSeparateB,
          if (mixerPhaseB != null) 'phaseB': mixerPhaseB,
          if (mixerMute != null) 'mute': mixerMute,
          if (mixerOutputLevels != null) 'outputLevels': mixerOutputLevels,
          if (splitterColumn != null) 'splitterColumn': splitterColumn,
          if (mixerColumn != null) 'mixerColumn': mixerColumn,
          if (splitterType != null) 'splitterType': splitterType,
          if (splitterStereo != null) 'splitterStereo': splitterStereo,
          if (splitterMode != null) 'splitterMode': splitterMode,
          if (splitterMute != null) 'splitterMute': splitterMute,
          if (splitterBalance != null) 'splitterBalance': splitterBalance,
          if (splitterLevelA != null) 'splitterLevelA': splitterLevelA,
          if (splitterLevelB != null) 'splitterLevelB': splitterLevelB,
          if (splitterFrequency != null) 'splitterFrequency': splitterFrequency,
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
      chainLayout: chainLayout == null ? null : List<String?>.from(chainLayout!),
      scenes: scenes == null ? null : List<PresetScene?>.from(scenes!),
      stompAssignments: stompAssignments == null
          ? null
          : [
              for (final ids in stompAssignments!) List<String>.from(ids),
            ],
      activeScene: activeScene,
      mixerLevels: mixerLevels == null ? null : List<double>.from(mixerLevels!),
      mixerPans: mixerPans == null ? null : List<double>.from(mixerPans!),
      mixerSeparateB: mixerSeparateB == null
          ? null
          : List<bool>.from(mixerSeparateB!),
      mixerPhaseB: mixerPhaseB == null ? null : List<bool>.from(mixerPhaseB!),
      mixerMute: mixerMute == null ? null : List<bool>.from(mixerMute!),
      mixerOutputLevels: mixerOutputLevels == null
          ? null
          : List<double>.from(mixerOutputLevels!),
      splitterColumn: splitterColumn,
      mixerColumn: mixerColumn,
      splitterType: splitterType,
      splitterStereo: splitterStereo,
      splitterMode: splitterMode,
      splitterMute: splitterMute,
      splitterBalance: splitterBalance,
      splitterLevelA: splitterLevelA,
      splitterLevelB: splitterLevelB,
      splitterFrequency: splitterFrequency,
      aiPedals: aiPedals == null
          ? null
          : Map<String, GeneratedPedal>.from(aiPedals!),
      cabMicTypes: cabMicTypes == null
          ? null
          : {
              for (final entry in cabMicTypes!.entries)
                entry.key: List<int>.from(entry.value),
            },
    );
  }
}

String _shareFileStem(String? value, String fallback) {
  final stem = (value ?? '')
      .replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), '-')
      .replaceAll(RegExp(r'-+'), '-')
      .replaceAll(RegExp(r'^[-.]+|[-.]+$'), '');
  if (stem.isEmpty) return fallback;
  return stem.length > 70 ? stem.substring(0, 70) : stem;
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
    if (exported != true) throw StateError('File export was cancelled.');
  }

  Future<void> share(String name, String json) async {
    final shared = await _channel.invokeMethod<bool>('sharePreset', {
      'name': name,
      'json': json,
    });
    if (shared != true) throw StateError('Preset share could not be opened.');
  }
}

/// Connection states shown in Settings for the audio interface.
enum AudioConnectionState {
  disconnected,
  searching,
  permissionRequired,
  connected,
  initializing,
  ready,
  unsupported,
  connectionLost,
  audioError,
}

class ToneController extends ChangeNotifier {
  ToneController({PresetRepository? repository})
      : _repository = repository ?? PresetRepository() {
    _parameters.addAll(_defaultParameters);
    for (var i = 0; i < parameterCount; i++) {
      _baselineParameters[i] = _parameters[i] ?? 50;
    }
    for (final id in nativeBlockIds) {
      _enabled[id] = _defaultEnabledForPresetBlock(id);
    }
    for (final id in allVisibleBlockIds) {
      _enabled.putIfAbsent(id, () => true);
    }
    _midi.addMessageListener(_onMidiLearnMessage);
    unawaited(loadMidiLearnMap());
  }

  static const int parameterCount = 533;
  static final List<String?> defaultChainLayout = [
    for (var i = 0; i < 16; i++) null,
  ];
  static const List<List<String>> defaultStompAssignments = [
    ['gate'],
    ['compressor'],
    ['drive'],
    ['amp'],
    ['cab'],
    ['eq'],
    ['delay'],
    ['reverb_hall'],
  ];
  static const Set<String> _optionalBlocksDisabledWhenMissing = {
    'compressor_vintage',
    'compressor_studio',
    'compressor_vca',
    'compressor_tube',
    'compressor_digital',
    'gate_utility',
    'gate_adaptive',
    'gate_sidechain',
    'eq_dynamic',
    'eq_tonestack',
    'eq_vintage',
    'reverb_plate',
    'reverb_spring',
    'reverb_shimmer',
    'reverb_cloud',
    'reverb_bloom',
    'delay_warm',
    'delay_tape',
    'delay_dual',
    'delay_slap',
    'mod_chorus',
    'mod_flanger',
    'mod_phaser',
    'mod_tremolo',
    'mod_vibrato',
    'pitch_octave',
    'pitch_chromatic',
    'pitch_expression',
  };
  static const List<String> _gateBlockIds = [
    'gate',
    'gate_utility',
    'gate_adaptive',
    'gate_sidechain',
  ];
  static const Set<String> cabBlockIds = {
    'cab_chime',
    'cab_american',
    'cab_british',
    'cab_orange',
  };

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
    'input_1',
    'input_2',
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
    'drive_gold',
    'drive_timmy',
    'drive_rat',
    'drive_vintage_fuzz',
    'drive_sustain_fuzz',
    'drive_clean_booster',
    'amp',
    'nam_amp',
    'amp_edge',
    'amp_overdrive',
    'amp_lead',
    'cab_chime',
    'cab_american',
    'cab_british',
    'cab_orange',
    'eq_parametric',
    'eq_dynamic',
    'eq_tonestack',
    'eq_vintage',
    'delay',
    'delay_warm',
    'delay_tape',
    'delay_dual',
    'delay_slap',
    'reverb_hall',
    'reverb_plate',
    'reverb_spring',
    'reverb_shimmer',
    'reverb_cloud',
    'reverb_bloom',
    'mod_chorus',
    'mod_flanger',
    'mod_phaser',
    'mod_tremolo',
    'mod_vibrato',
    'pitch_octave',
    'pitch_chromatic',
    'pitch_expression',
    'output',
    'output_1',
    'output_2',
    'route_split',
    'route_stereo',
    'route_parallel',
    'route_single',
    'route_send',
    'route_multi',
    'fx_loop',
    'send',
    'return',
    'sidechain',
    'volume',
    'gain',
    'phase_doctor',
    'blend',
    'doubler',
  };
  static const Set<String> allVisibleBlockIds = {
    ...nativeBlockIds,
  };

  /// Group aliases used by the eight stomp switches. They are not DSP block
  /// IDs; the rig resolves them to the matching family at runtime.
  static const Set<String> stompAssignmentIds = {
    ...allVisibleBlockIds,
    'cab',
    'eq',
  };

  static const Map<int, double> _defaultParameters = {
    0: 50, // Input gain
         1: 70, // Simple Gate threshold
    2: 42, // Optical Sensitivity
    3: 33, // Optical Recovery
    4: 55, // Optical Memory
    5: 30, // Optical Low-End Reject
    6: 50, // Optical Output Trim
    7: 100, // Optical Parallel
    8: 10, // Drive gain
    9: 50, // Drive tone
    10: 50, // Drive level
    11: 35, // Fender Twin Reverb gain
    12: 50, // Fender Twin Reverb bass
    13: 50, // Fender Twin Reverb mid
    14: 55, // Fender Twin Reverb treble
    15: 45, // Fender Twin Reverb presence
    16: 70, // Fender Twin Reverb master
    89: 0, // Fender Twin Reverb bright
    90: 40, // Matchless DC-30 sag
    91: 50, // Matchless DC-30 breakup
    92: 45, // Vox AC30 / Soldano SLO-100 resonance
    93: 55, // Vox AC30 tight
    94: 33, // Soldano SLO-100 lead boost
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
    34: 35, // Vintage Sustain
    35: 55, // Vintage Pick Attack
    36: 50, // Vintage Tone
    37: 25, // Vintage Color
    38: 50, // Vintage Level
    39: 100, // Vintage Blend
    40: 50, // Studio Threshold
    41: 18, // Studio Ratio
    42: 15, // Studio Attack
    43: 11, // Studio Release
    44: 33, // Studio Knee
    45: 50, // Studio Makeup Gain
    46: 35, // VCA Clamp
    47: 40, // VCA Punch
    48: 18, // VCA Snap
    49: 33, // VCA Max Reduction
    50: 29, // VCA Detector HPF
    51: 50, // VCA Output
    52: 25, // Tube Input Drive
    53: 50, // Tube Bias
    54: 40, // Tube Density
    55: 21, // Tube Bloom
    56: 25, // Tube Harmonics
    57: 50, // Tube Output
    58: 22, // Digital Reduction
    59: 10, // Digital Response
    60: 5, // Digital Return
    61: 10, // Digital Ahead
    62: 0, // Digital Hold
    63: 50, // Digital Detector (RMS)
    64: 25, // Digital Transient Keep
    65: 0, // Digital Output Guard (Off)
    66: 48, // Utility Gate threshold
    67: 1, // Utility Gate attack
    68: 16, // Utility Gate decay
    69: 15, // Utility Gate release
    70: 25, // Utility Gate floor
    71: 30, // Utility Gate softness
    72: 44, // Adaptive Gate threshold
    73: 50, // Adaptive Gate sensitivity
    74: 12, // Adaptive Gate adapt speed
    75: 16, // Adaptive Gate hold
    76: 13, // Adaptive Gate release
    77: 0, // Adaptive Gate noise learn (Off)
    78: 50, // Sidechain Gate threshold
    79: 0, // Sidechain Gate source (Input)
    80: 0, // Sidechain Gate detector (Peak)
    81: 35, // Sidechain Gate filter
    82: 1, // Sidechain Gate attack
    83: 12, // Sidechain Gate release
    84: 13, // Studio Sidechain HPF
    85: 2, // Simple Gate attack
    86: 10, // Simple Gate hold
    87: 12, // Simple Gate release
    88: 75, // Simple Gate depth
    95: 12.5, // Chime Low Cut
    96: 33.3, // Chime High Cut
    97: 55, // Chime Chime
    98: 25, // Chime Speaker Edge
    99: 10, // Chime Room
    100: 50, 101: 50, 102: 50, 103: 50, 104: 50, 105: 50, 106: 50, 107: 50, // Chime Mic
    108: 14.6, // American Low Cut
    109: 38.9, // American High Cut
    110: 55, // American Body
    111: 45, // American Tightness
    112: 8, // American Room
    113: 50, 114: 50, 115: 50, 116: 50, 117: 50, 118: 50, 119: 50, 120: 50, // American Mic
    121: 12.5, // British Low Cut
    122: 30.6, // British High Cut
    123: 33.3, // British Resonance
    124: 55, // British Thump
    125: 50, // British Bite
    126: 50, 127: 50, 128: 50, 129: 50, 130: 50, 131: 50, 132: 50, 133: 50, // British Mic
    134: 60, // Tube Screamer TS808 Mid Push
    135: 30, 136: 55, 137: 65, 138: 50, 139: 75, // Klon Centaur
    140: 45, 141: 55, 142: 50, 143: 100, 144: 65, // Timmy Overdrive
    145: 55, 146: 40, 147: 65, 148: 0, // Pro Co RAT 2
    149: 65, 150: 50, 151: 60, 152: 65, 153: 30, // Fuzz Face
    154: 75, 155: 55, 156: 60, 157: 40, 158: 60, // Big Muff Pi
    159: 25, 160: 50, 161: 50, 162: 80, 163: 50, // RC Booster
    // Source Audio EQ2 (8-band parametric EQ)
    164: 0, 165: 57, 166: 50, 167: 9, 168: 100,
    169: 0, 170: 57, 171: 50, 172: 9, 173: 100,
    174: 0, 175: 57, 176: 50, 177: 9, 178: 100,
    179: 0, 180: 57, 181: 50, 182: 9, 183: 100,
    184: 0, 185: 57, 186: 50, 187: 9, 188: 100,
    189: 0, 190: 57, 191: 50, 192: 9, 193: 100,
    194: 0, 195: 57, 196: 50, 197: 9, 198: 100,
    199: 0, 200: 57, 201: 50, 202: 9, 203: 100,
    204: 50, // Parametric Output
    // Origin Effects M-EQ Driver (dynamic EQ)
    205: 67, 206: 38, 207: 14, 208: 60, 209: 33, 210: 10, 211: 15, 212: 50,
    // GFI System Enieqma (tone-stack EQ)
    213: 50, 214: 50, 215: 55, 216: 45, 217: 45, 218: 50,
    // Origin Effects EQDELUXE (vintage EQ)
    219: 15, 220: 17, 221: 0, 222: 47, 223: 17, 224: 47, 225: 50,
    // Strymon BigSky Hall
    226: 23, 227: 14, 228: 65, 229: 43, 230: 80, 231: 50, 232: 25,
    // Empress Effects Reverb Plate
    233: 23, 234: 10, 235: 47, 236: 85, 237: 20, 238: 35, 239: 60, 240: 25,
    // Boss FRV-1 '63 Fender Reverb
    241: 45, 242: 29, 243: 55, 244: 55, 245: 50, 246: 50, 247: 25,
    // EarthQuaker Devices Astral Destiny
    248: 21, 249: 10, 250: 0, 251: 35, 252: 55, 253: 75, 254: 65, 255: 30,
    // Strymon Cloudburst
    256: 28, 257: 90, 258: 95, 259: 35, 260: 10, 261: 37, 262: 0, 263: 35,
    // Strymon BigSky Bloom
    264: 24, 265: 29, 266: 12, 267: 50, 268: 85, 269: 25, 270: 55, 271: 65, 272: 30,
    // Boss DD-8 Digital Delay
    273: 25, 274: 35, 275: 12.82, 276: 46.67, 277: 0, 278: 50, 279: 27.78, 280: 4.44, 281: 10, 282: 0, 283: 100,
    // MXR Carbon Copy
    284: 25, 285: 35, 286: 20, 287: 0, 288: 50, 289: 12.82, 290: 13.33, 291: 7.78, 292: 10, 293: 15, 294: 100, 295: 100,
    // Roland RE-201 Space Echo
    296: 25, 297: 35, 298: 21.72, 299: 0, 300: 50, 301: 12.82, 302: 13.33, 303: 6.67, 304: 35, 305: 30, 306: 100,
    // Boss DD-20 Giga Delay
    307: 25, 308: 6.14, 309: 8.23, 310: 0, 311: 0, 312: 50, 313: 30, 314: 35, 315: 25, 316: 0, 317: 12.82, 318: 13.33, 319: 100,
    // Catalinbread Belle Epoch
    320: 20, 321: 39.13, 322: 10, 323: 10.26, 324: 33.33, 325: 15, 326: 50, 327: 100,
    // Boss CE-2 Chorus
    328: 7.54, 329: 45, 330: 52, 331: 20, 332: 60, 333: 46.67, 334: 30, 335: 0,
    // Electro-Harmonix Electric Mistress
    336: 4.52, 337: 50, 338: 19.19, 339: 35, 340: 4.04, 341: 46.67, 342: 30, 343: 0,
    // MXR Phase 90
    344: 5.53, 345: 55, 346: 60, 347: 25, 348: 18.37, 349: 50, 350: 35, 351: 0,
    // Demeter Tremulator
    352: 24.14, 353: 50, 354: 0, 355: 50, 356: 100, 357: 50, 358: 0,
    // Boss VB-2 Vibrato
    359: 39.39, 360: 25, 361: 0, 362: 50, 363: 46.67, 364: 100, 365: 0,
    // Boss OC-2 Octaver
    366: 100, 367: 45, 368: 30, 369: 0, 370: 46.67,
    // Boss PS-6 Harmonist
    371: 75, 372: 50, 373: 100, 374: 50, 375: 50,
    // Digitech Whammy
    376: 50, 377: 75, 378: 0, 379: 100, 380: 50, 381: 0,
    382: 100,
    383: 100,
    384: 0, 385: 0,
    386: 0, 387: 50, 388: 50, 389: 100,
    390: 0, 391: 50, 392: 50, 393: 50,
    // NAM capture: input trim, post-capture EQ/cuts, and final volume.
    394: 50, // NAM Gain: 0 dB
    395: 50, // NAM Bass: 0 dB
    396: 50, // NAM Mid: 0 dB
    397: 50, // NAM Treble: 0 dB
    398: 43.1, // NAM Low Cut: 80 Hz
    399: 69.9, // NAM High Cut: 10 kHz
    400: 60, // NAM Volume: 0 dB
    // Orange PPC212V cab controls.
    401: 12.5, // HPF
    402: 33.3, // LPF
    403: 55, // Colour (engine only)
    404: 25, // Speaker Edge (engine only)
    405: 10, // Room
    406: 50, // Mic 1 Position
    407: 50, // Mic 1 Proximity
    408: 50, // Mic 1 Level
    409: 50, // Mic 1 Pan
    410: 50, // Mic 2 Position
    411: 50, // Mic 2 Proximity
    412: 50, // Mic 2 Level
    413: 50, // Mic 2 Pan
  };

  static double _rangeValue(double value, double min, double max) =>
      ((value - min) / (max - min) * 100).clamp(0, 100).toDouble();

  static double _eqFrequency(double hz) =>
      math.log(hz / 20) / math.log(1000) * 100;

  static double _eqGain(double db) => 50 + db / 0.24;

  static double _eqQ(double q) => (q - 0.1) / 0.99 * 100;

  static double _levelPercent(double percent) {
    final db = 20 * math.log(percent / 100) / math.ln10;
    return ((db + 60) / 1.2).clamp(0, 100).toDouble();
  }

  static Map<int, double> _eqBands(
    List<(String, double, double, double)> bands,
  ) {
    const typeValues = {
      'Peak': 12.5,
      'Low Shelf': 37.5,
      'High Shelf': 62.5,
    };
    final result = <int, double>{204: 50};
    for (var band = 0; band < 8; band++) {
      result[164 + band * 5 + 4] = 0;
    }
    for (var i = 0; i < bands.length; i++) {
      final (type, hz, db, q) = bands[i];
      final base = 164 + i * 5;
      result[base] = typeValues[type]!;
      result[base + 1] = _eqFrequency(hz);
      result[base + 2] = _eqGain(db);
      result[base + 3] = _eqQ(q);
      result[base + 4] = 100;
    }
    return result;
  }

  static Map<int, double> _micParameters(int firstId) => {
        firstId: 65,
        firstId + 1: 45,
        firstId + 2: 60,
        firstId + 3: 48,
        firstId + 4: 35,
        firstId + 5: 30,
        firstId + 6: 43,
        firstId + 7: 52,
      };

  static Map<int, double> _cabParameters({
    required int hpfId,
    required int lpfId,
    required int roomId,
    required int micBase,
    required double hpf,
    required double lpf,
    required double room,
  }) =>
      {
        hpfId: _rangeValue(hpf, 20, 500),
        lpfId: _rangeValue(lpf, 2000, 20000),
        roomId: room,
        17: 55,
        ..._micParameters(micBase),
      };

  static final Map<int, double> _cleanParameters = {
    // Sentry Gate
    73: 20,
    77: 0,
    74: _rangeValue(450, 10, 2000),
    72: _rangeValue(-68, -80, 0),
    75: _rangeValue(60, 0, 500),
    76: _rangeValue(250, 5, 1500),
    // Diamond Compressor
    2: 28,
    3: _rangeValue(360, 80, 1200),
    4: 40,
    5: _rangeValue(100, 20, 250),
    6: _rangeValue(1.0, -12, 12),
    7: 25,
    // Twin Reverb
    11: 24,
    12: 42,
    13: 51,
    14: 48,
    15: 42,
    89: 0,
    16: 70,
    // Fender Deluxe 1x12
    ..._cabParameters(
      hpfId: 108,
      lpfId: 109,
      roomId: 112,
      micBase: 113,
      hpf: 85,
      lpf: 8500,
      room: 8,
    ),
    // Source Audio EQ2
    ..._eqBands(const [
      ('Low Shelf', 100, -1.0, 0.70),
      ('Peak', 240, -1.5, 0.80),
      ('Peak', 900, 0.7, 0.70),
      ('Peak', 3200, -1.2, 0.85),
      ('High Shelf', 7500, -1.0, 0.70),
    ]),
    // CE-2 Chorus
    328: 15,
    329: 18,
    330: 36,
    331: 8,
    332: 78,
    333: 58,
    334: 100,
    335: 0,
    // DD-8 Digital Delay
    273: 100,
    274: 15,
    275: 22,
    276: 65,
    277: 100,
    278: 50,
    279: 27.78,
    280: 10,
    281: 5,
    282: 0,
    283: 100,
    // BigSky Hall
    226: 28,
    227: 22,
    228: 35,
    229: 62,
    230: 65,
    231: 85,
    232: 100,
  };

  static final Map<int, double> _ambientParameters = {
    // Diamond Compressor
    2: 24,
    3: _rangeValue(500, 80, 1200),
    4: 38,
    5: _rangeValue(120, 20, 250),
    6: _rangeValue(1.0, -12, 12),
    7: 35,
    // Twin Reverb
    11: 20,
    12: 40,
    13: 48,
    14: 46,
    15: 40,
    89: 0,
    16: 70,
    // Fender Deluxe 1x12
    ..._cabParameters(
      hpfId: 108,
      lpfId: 109,
      roomId: 112,
      micBase: 113,
      hpf: 95,
      lpf: 7800,
      room: 12,
    ),
    // Source Audio EQ2
    ..._eqBands(const [
      ('Low Shelf', 120, -1.5, 0.70),
      ('Peak', 300, -2.0, 0.80),
      ('Peak', 1100, 0.7, 0.70),
      ('Peak', 3000, -1.5, 0.90),
      ('High Shelf', 6800, -2.0, 0.70),
    ]),
    // CE-2 Chorus
    328: 14,
    329: 30,
    330: 40,
    331: 12,
    332: 100,
    333: 58,
    334: 100,
    335: 0,
    // Giga Delay
    307: 100,
    308: 6.14,
    309: 8.23,
    310: 100,
    311: 100,
    312: 10,
    313: 36,
    314: 42,
    315: 25,
    316: 0,
    317: 28,
    318: 65,
    319: 100,
    // Cloudburst
    256: 84,
    257: 88,
    258: 90,
    259: 40,
    260: 22,
    261: 62,
    262: 0,
    263: 100,
  };

  static final Map<int, double> _chorusParameters = {
    // Sentry Gate
    73: 22,
    77: 0,
    74: _rangeValue(450, 10, 2000),
    72: _rangeValue(-66, -80, 0),
    75: _rangeValue(60, 0, 500),
    76: _rangeValue(220, 5, 1500),
    // Diamond Compressor
    2: 30,
    3: _rangeValue(350, 80, 1200),
    4: 42,
    5: _rangeValue(100, 20, 250),
    6: _rangeValue(1.0, -12, 12),
    7: 25,
    // Twin Reverb
    11: 25,
    12: 42,
    13: 50,
    14: 48,
    15: 44,
    89: 0,
    16: 70,
    // Fender Deluxe 1x12
    ..._cabParameters(
      hpfId: 108,
      lpfId: 109,
      roomId: 112,
      micBase: 113,
      hpf: 85,
      lpf: 8500,
      room: 8,
    ),
    // Source Audio EQ2
    ..._eqBands(const [
      ('Low Shelf', 100, -1.2, 0.70),
      ('Peak', 280, -1.0, 0.80),
      ('Peak', 1400, 0.5, 0.70),
      ('Peak', 3500, -1.5, 0.90),
      ('High Shelf', 7000, -1.0, 0.70),
    ]),
    // CE-2 Chorus
    328: 20,
    329: 34,
    330: 35,
    331: 10,
    332: 100,
    333: 55,
    334: 100,
    335: 0,
    // DD-8 Digital Delay
    273: 100,
    274: 16,
    275: 25,
    276: 65,
    277: 100,
    278: 10,
    279: 27.78,
    280: 8,
    281: 5,
    282: 0,
    283: 100,
    // Empress Plate
    233: 26,
    234: 20,
    235: 60,
    236: 72,
    237: 18,
    238: 10,
    239: 90,
    240: 100,
  };

  static final Map<int, double> _overdriveParameters = {
    // Decimator Gate
    1: _rangeValue(-54, -80, 0),
    85: _rangeValue(1.5, 0.1, 100),
    86: _rangeValue(80, 0, 500),
    87: _rangeValue(150, 5, 1000),
    88: _rangeValue(55, 0, 80),
    // M76 Compressor
    46: 18,
    47: _rangeValue(14, 0.1, 50),
    48: _rangeValue(140, 10, 500),
    49: _rangeValue(3.0, 0, 24),
    50: _rangeValue(120, 20, 300),
    51: _rangeValue(0.5, -12, 12),
    // TS808 Drive
    8: 16,
    9: 46,
    10: 72,
    134: 62,
    // Matchless DC-30
    11: 48,
    12: 42,
    13: 55,
    14: 48,
    15: 42,
    90: 52,
    91: 50,
    16: 68,
    // Vox AC30 2x12
    ..._cabParameters(
      hpfId: 95,
      lpfId: 96,
      roomId: 99,
      micBase: 100,
      hpf: 90,
      lpf: 9000,
      room: 8,
    ),
    // Source Audio EQ2
    ..._eqBands(const [
      ('Low Shelf', 100, -1.0, 0.70),
      ('Peak', 250, -2.0, 0.85),
      ('Peak', 800, 1.0, 0.70),
      ('Peak', 3200, -1.5, 0.90),
      ('High Shelf', 6500, -1.5, 0.70),
    ]),
    // DD-8 Digital Delay
    273: 100,
    274: 18,
    275: 25,
    276: 65,
    277: 100,
    278: 10,
    279: 27.78,
    280: 8,
    281: 5,
    282: 0,
    283: 100,
    // Empress Plate
    233: 28,
    234: 18,
    235: 60,
    236: 70,
    237: 15,
    238: 8,
    239: 85,
    240: 100,
  };

  static final Map<int, double> _drivePlusParameters = {
    // NS-2 Gate
    66: _rangeValue(-48, -80, 0),
    67: _rangeValue(1.0, 0.1, 100),
    68: _rangeValue(75, 1, 500),
    69: _rangeValue(160, 5, 1000),
    70: _rangeValue(-65, -80, 0),
    71: _rangeValue(8, 2, 20),
    // TS808 Drive
    8: 8,
    9: 50,
    10: 78,
    134: 72,
    // RAT Distortion
    145: 32,
    146: 58,
    147: 62,
    148: 0,
    // AC30 OD
    11: 48,
    12: 40,
    13: 57,
    14: 48,
    15: 40,
    92: 42,
    93: 60,
    16: 66,
    // Marshall 1960 4x12
    ..._cabParameters(
      hpfId: 121,
      lpfId: 122,
      roomId: 125,
      micBase: 126,
      hpf: 95,
      lpf: 8500,
      room: 6,
    ),
    // Source Audio EQ2
    ..._eqBands(const [
      ('Low Shelf', 100, -1.5, 0.70),
      ('Peak', 300, -2.5, 0.85),
      ('Peak', 1000, 1.0, 0.70),
      ('Peak', 3800, -2.0, 0.95),
      ('High Shelf', 7000, -1.5, 0.70),
    ]),
    // Giga Delay
    307: 100,
    308: 6.14,
    309: 8.23,
    310: 100,
    311: 100,
    312: 10,
    313: 28,
    314: 32,
    315: 18,
    316: 0,
    317: 35,
    318: 60,
    319: 100,
    // Empress Plate
    233: 24,
    234: 15,
    235: 65,
    236: 65,
    237: 12,
    238: 8,
    239: 85,
    240: 100,
  };

  static final Map<int, double> _leadSoloParameters = {
    // Sentry Gate
    73: 35,
    77: 0,
    74: _rangeValue(250, 10, 2000),
    72: _rangeValue(-52, -80, 0),
    75: _rangeValue(80, 0, 500),
    76: _rangeValue(240, 5, 1500),
    // Empress Compressor
    40: _rangeValue(-22, -36, 0),
    41: _rangeValue(3, 1.5, 10),
    42: _rangeValue(18, 0.1, 100),
    43: _rangeValue(160, 10, 1000),
    44: _rangeValue(6, 0, 18),
    45: _rangeValue(2, -12, 18),
    84: _rangeValue(120, 20, 500),
    // TS808 Drive
    8: 9,
    9: 52,
    10: 82,
    134: 70,
    // SLO-100 Lead
    11: 55,
    12: 38,
    13: 62,
    14: 50,
    15: 40,
    92: 45,
    94: 72,
    16: 65,
    // Marshall 1960 4x12
    ..._cabParameters(
      hpfId: 121,
      lpfId: 122,
      roomId: 125,
      micBase: 126,
      hpf: 95,
      lpf: 8500,
      room: 8,
    ),
    // Source Audio EQ2
    ..._eqBands(const [
      ('Low Shelf', 90, -1.5, 0.70),
      ('Peak', 250, -2.0, 0.85),
      ('Peak', 750, 1.5, 0.70),
      ('Peak', 1600, 1.0, 0.80),
      ('Peak', 3600, -1.5, 0.90),
      ('High Shelf', 7000, -1.0, 0.70),
    ]),
    // Giga Delay
    307: 100,
    308: 6.14,
    309: 8.23,
    310: 100,
    311: 100,
    312: 50,
    313: 28,
    314: 36,
    315: 22,
    316: 0,
    317: 30,
    318: 65,
    319: 100,
    // Empress Plate
    233: 32,
    234: 25,
    235: 58,
    236: 78,
    237: 20,
    238: 10,
    239: 95,
    240: 100,
  };

  /// Places shared blocks in the main row and Path B blocks in the second row
  /// after the splitter. Path A is the dry main-row signal between them.
  static List<String?> _parallelChain(
    List<String> before,
    List<String> pathB,
  ) {
    final layout = List<String?>.filled(16, null);
    for (var i = 0; i < before.length && i < 8; i++) {
      layout[i] = before[i];
    }
    final start = before.length;
    for (var i = 0; i < pathB.length && start + i < 8; i++) {
      layout[8 + start + i] = pathB[i];
    }
    return layout;
  }

  static TonePreset _builtinPreset(
    String name,
    List<String?> chain, {
    Map<int, double> parameters = const {},
    Map<String, List<int>> cabMicTypes = const {},
    List<double>? mixerLevels,
    List<double>? mixerPans,
    int splitterColumn = _defaultSplitterColumn,
    int mixerColumn = _defaultMixerColumn,
    bool stereo = false,
  }) {
    final now = DateTime(2026);
    final enabled = <String, bool>{
      for (final id in ToneController.nativeBlockIds)
        id: ToneController._defaultEnabledForPresetBlock(id),
    };
    final chainGate = chain.firstWhere(
      (id) => id != null && ToneController._gateBlockIds.contains(id),
      orElse: () => null,
    );
    if (chainGate != null) {
      for (final id in ToneController._gateBlockIds) {
        enabled[id] = false;
      }
    }
    for (final id in chain) {
      if (id != null && ToneController.nativeBlockIds.contains(id)) {
        enabled[id] = true;
      }
    }
    return TonePreset(
      name: name,
      parameters: {
        ...ToneController._defaultParameters,
        ...parameters,
      },
      enabled: ToneController._normalizeGateSelection(enabled),
      createdAt: now,
      updatedAt: now,
      chainLayout: chain,
      mixerLevels: mixerLevels ?? const [50, 50],
      mixerPans: mixerPans ?? const [50, 50],
      splitterColumn: splitterColumn,
      mixerColumn: mixerColumn,
      splitterStereo: stereo,
      cabMicTypes: cabMicTypes,
    );
  }

  static final Map<String, TonePreset> _builtinPresets = {
    'builtin_clean': _builtinPreset(
      'Clean',
      _parallelChain(
        const ['gate_adaptive', 'compressor', 'amp', 'cab_american', 'eq_parametric'],
        const ['mod_chorus', 'delay', 'reverb_hall'],
      ),
      parameters: _cleanParameters,
      cabMicTypes: const {'cab_american': [1, 0]},
      mixerLevels: [_levelPercent(80), _levelPercent(20)],
      splitterColumn: 5,
      mixerColumn: 8,
      stereo: true,
    ),
    'builtin_overdrive': _builtinPreset(
      'Overdrive',
      _parallelChain(
        const [
          'gate',
          'compressor_vca',
          'drive',
          'amp_edge',
          'cab_chime',
          'eq_parametric',
        ],
        const ['delay', 'reverb_plate'],
      ),
      parameters: _overdriveParameters,
      cabMicTypes: const {'cab_chime': [1, 0]},
      mixerLevels: [_levelPercent(85), _levelPercent(15)],
      splitterColumn: 6,
      mixerColumn: 8,
      stereo: true,
    ),
    'builtin_drive_plus': _builtinPreset(
      'Drive+',
      _parallelChain(
        const [
          'gate_utility',
          'drive',
          'drive_rat',
          'amp_overdrive',
          'cab_british',
          'eq_parametric',
        ],
        const ['delay_dual', 'reverb_plate'],
      ),
      parameters: _drivePlusParameters,
      cabMicTypes: const {'cab_british': [1, 0]},
      mixerLevels: [_levelPercent(88), _levelPercent(12)],
      splitterColumn: 6,
      mixerColumn: 8,
      stereo: true,
    ),
    'builtin_lead_solo': _builtinPreset(
      'Lead Solo',
      _parallelChain(
        const [
          'gate_adaptive',
          'compressor_studio',
          'drive',
          'amp_lead',
          'cab_british',
          'eq_parametric',
        ],
        const ['delay_dual', 'reverb_plate'],
      ),
      parameters: _leadSoloParameters,
      cabMicTypes: const {'cab_british': [1, 0]},
      mixerLevels: [_levelPercent(80), _levelPercent(20)],
      splitterColumn: 6,
      mixerColumn: 8,
      stereo: true,
    ),
    'builtin_chorus': _builtinPreset(
      'Chorus',
      _parallelChain(
        const ['gate_adaptive', 'compressor', 'amp', 'cab_american', 'eq_parametric'],
        const ['mod_chorus', 'delay', 'reverb_plate'],
      ),
      parameters: _chorusParameters,
      cabMicTypes: const {'cab_american': [1, 0]},
      mixerLevels: [_levelPercent(70), _levelPercent(30)],
      splitterColumn: 5,
      mixerColumn: 8,
      stereo: true,
    ),
    'builtin_ambient': _builtinPreset(
      'Ambient',
      _parallelChain(
        const ['compressor', 'amp', 'cab_american', 'eq_parametric'],
        const ['mod_chorus', 'delay_dual', 'reverb_cloud'],
      ),
      parameters: _ambientParameters,
      cabMicTypes: const {'cab_american': [1, 0]},
      mixerLevels: [_levelPercent(65), _levelPercent(35)],
      splitterColumn: 4,
      mixerColumn: 7,
      stereo: true,
    ),
  };

  /// True when [id] is one of the bundled factory presets.
  static bool isBuiltinPresetId(String? id) =>
      id != null && _builtinPresets.containsKey(id);

  List<PresetSummary> get builtinPresetSummaries => _builtinPresets.entries
      .where((entry) => !_deletedBuiltinPresetIds.contains(entry.key))
      .map(
        (entry) => PresetSummary(
          id: entry.key,
          name: _builtinPresetNameOverrides[entry.key] ?? entry.value.name,
          updatedAt: entry.value.updatedAt,
        ),
      )
      .toList(growable: false);

  final PresetRepository _repository;
  final Map<int, double> _parameters = {};
  final Map<String, bool> _enabled = {};
  final Map<String, List<int>> _cabMicTypes = {};
  final Map<String, GeneratedPedal> _aiPedals = {};
  List<PresetSummary> _presets = [];
  final Set<String> _deletedBuiltinPresetIds = <String>{};
  final Map<String, String> _builtinPresetNameOverrides = <String, String>{};
  EngineStatus? _status;
  String? _currentPresetId;
  String? _currentPresetName;
  List<String?> _chainLayout = List<String?>.from(defaultChainLayout);
  List<PresetScene?> _scenes = List<PresetScene?>.filled(8, null);
  List<List<String>> _stompAssignments = [
    for (final ids in defaultStompAssignments) List<String>.from(ids),
  ];
  int _activeScene = 0;
  double _bpm = 120;
  DateTime? _lastTapTempo;
  final List<int> _tapTempoIntervals = <int>[];
  List<double> _mixerLevels = List<double>.from(_defaultMixerLevels);
  List<double> _mixerPans = List<double>.from(_defaultMixerPans);
  List<bool> _mixerSeparateB = List<bool>.from(_defaultMixerSeparateB);
  List<bool> _mixerPhaseB = List<bool>.from(_defaultMixerPhaseB);
  List<bool> _mixerMute = List<bool>.from(_defaultMixerMute);
  List<double> _mixerOutputLevels = List<double>.from(_defaultMixerOutputLevels);
  int _splitterColumn = _defaultSplitterColumn;
  int _mixerColumn = _defaultMixerColumn;
  int _splitterType = _defaultSplitterType;
  bool _splitterStereo = _defaultSplitterStereo;
  bool _splitterMode = _defaultSplitterMode;
  bool _splitterMute = _defaultSplitterMute;
  double _splitterBalance = _defaultSplitterBalance;
  double _splitterLevelA = _defaultSplitterLevelA;
  double _splitterLevelB = _defaultSplitterLevelB;
  double _splitterFrequency = _defaultSplitterFrequency;
  int _presetRigRevision = 0;
  bool _edited = false;
  String _baselineOther = '{}';
  List<double> _baselineParameters = List<double>.filled(
    parameterCount,
    50,
    growable: false,
  );
  double _peak = 0;
  double _inputPeak = 0;
  double _feedbackLevel = 0;
  double _cpuLoad = 0;
  double _memoryUsage = 0;
  bool _safetyLimiterEnabled = true;
  double _studioGainReductionDb = 0;
  double _opticalGainReductionDb = 0;
  double _vintageGainReductionDb = 0;
  double _vcaGainReductionDb = 0;
  double _tubeGainReductionDb = 0;
  double _digitalGainReductionDb = 0;
  double _gateGainReductionDb = 0;
  Timer? _meterTimer;
  bool _meterReadPending = false;
  final ValueNotifier<int> _meterRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> _controlRevision = ValueNotifier<int>(0);
  final MidiService _midi = MidiService();
  final Map<int, int> _midiLearnMap = {};
  static const String _midiLearnPrefsKey = 'tone_conquest_midi_learn_map';
  Timer? _sessionPersistTimer;
  Future<void>? _sessionWrite;
  bool _sessionPersistPending = false;
  DateTime? _lastSessionFlush;
  Timer? _mixerPushTimer;
  Timer? _splitterPushTimer;
  bool _busy = false;
  bool _namModelBusy = false;
  bool _namModelLoaded = false;
  String? _namModelName;
  String? _namModelError;
  List<NamModelSummary> _namModels = const [];
  bool _irBusy = false;
  bool _irLoaded = false;
  String? _irName;
  String? _irError;
  bool _recording = false;
  bool _recordingBusy = false;
  String? _recordingPath;
  int _recordingFrames = 0;
  bool _backingTrackBusy = false;
  bool _backingTrackLoaded = false;
  bool _backingTrackPlaying = false;
  bool _backingTrackLoop = true;
  double _backingTrackVolume = 0.8;
  int _backingTrackFrames = 0;
  int _backingTrackPosition = 0;
  String? _backingTrackName;
  String? _backingTrackError;
  List<AudioDevice> _audioInputs = const [];
  List<AudioDevice> _audioOutputs = const [];
  bool _audioSearching = false;
  bool _audioInitializing = false;
  bool _audioReady = false;
  bool _hadAudioOpen = false;
  bool _connectionLost = false;
  bool? _audioPermissionGranted;
  String? _audioError;

  EngineStatus? get status => _status;
  bool get audioSearching => _audioSearching;
  bool? get audioPermissionGranted => _audioPermissionGranted;
  String? get audioErrorMessage => _audioError;

  /// The one audio connection state the UI displays.
  AudioConnectionState get audioConnectionState {
    final current = _status;
    if (_audioSearching) return AudioConnectionState.searching;
    if (current == null) return AudioConnectionState.searching;
    if (!current.available) return AudioConnectionState.unsupported;
    if (_audioInitializing) return AudioConnectionState.initializing;
    if (_audioError != null) return AudioConnectionState.audioError;
    if (_connectionLost) return AudioConnectionState.connectionLost;
    if (current.audioOpen) {
      return _audioReady
          ? AudioConnectionState.ready
          : AudioConnectionState.connected;
    }
    if (_audioPermissionGranted == false) {
      return AudioConnectionState.permissionRequired;
    }
    return AudioConnectionState.disconnected;
  }

  String get audioConnectionTitle => switch (audioConnectionState) {
        AudioConnectionState.disconnected => 'No audio interface detected',
        AudioConnectionState.searching => 'Searching for audio devices',
        AudioConnectionState.permissionRequired => 'Permission required',
        AudioConnectionState.connected => 'Connected',
        AudioConnectionState.initializing => 'Preparing audio engine',
        AudioConnectionState.ready => 'Audio engine ready',
        AudioConnectionState.unsupported => 'Device not supported',
        AudioConnectionState.connectionLost => 'Connection lost',
        AudioConnectionState.audioError => 'Audio error',
      };

  String get audioConnectionDetail {
    final current = _status;
    final device = current != null && current.deviceName.isNotEmpty
        ? current.deviceName
        : '';
    return switch (audioConnectionState) {
      AudioConnectionState.disconnected =>
        'No audio interface is detected. Connect a USB audio interface, then search again.',
      AudioConnectionState.searching =>
        'Searching for audio devices. This takes a moment.',
      AudioConnectionState.permissionRequired =>
        'Request USB audio access so the app can open the interface input.',
      AudioConnectionState.connected => device.isEmpty
          ? 'Device connected. Preparing the audio engine.'
          : '$device connected. Preparing the audio engine.',
      AudioConnectionState.initializing =>
        'Preparing the audio engine and loading rig settings.',
      AudioConnectionState.ready => current != null && current.sampleRate > 0
          ? '${device.isEmpty ? 'Audio device' : device} is ready at ${current.sampleRate} Hz.'
          : '${device.isEmpty ? 'Audio device' : device} is ready.',
      AudioConnectionState.unsupported =>
        'This device cannot run the audio engine. Update the app or use a supported Android device.',
      AudioConnectionState.connectionLost =>
        'The audio interface was disconnected. Reconnect it, then retry the connection.',
      AudioConnectionState.audioError =>
        _audioError ?? 'The audio engine reported a problem. Check the interface and retry.',
    };
  }

  String get audioConnectionRecovery => switch (audioConnectionState) {
        AudioConnectionState.disconnected => 'Search devices',
        AudioConnectionState.searching => 'Searching…',
        AudioConnectionState.permissionRequired => 'Request USB audio access',
        AudioConnectionState.connected => 'Connecting…',
        AudioConnectionState.initializing => 'Preparing…',
        AudioConnectionState.ready => 'Search devices',
        AudioConnectionState.unsupported => 'Search devices',
        AudioConnectionState.connectionLost => 'Reconnect audio',
        AudioConnectionState.audioError => 'Retry audio',
      };
  List<AudioDevice> get audioInputs => List.unmodifiable(_audioInputs);
  List<AudioDevice> get audioOutputs => List.unmodifiable(_audioOutputs);
  bool get namModelBusy => _namModelBusy;
  bool get namModelLoaded => _namModelLoaded;
  String? get namModelName => _namModelName;
  String? get namModelError => _namModelError;

  bool get namModelNeedsAttention =>
      isRunning && _namModelName != null && !_namModelLoaded;

  String get namModelStatusLabel {
    if (_namModelLoaded) return isRunning ? 'Capture loaded' : 'Loaded · audio stopped';
    if (_namModelName == null) return 'No capture selected';
    if (!isRunning) return 'Selected · loads when audio starts';
    final rate = _status?.sampleRate ?? 0;
    if (rate <= 0) return 'Selected · not active in current rig';
    final khz = (rate / 1000).toStringAsFixed(rate % 1000 == 0 ? 0 : 1);
    return 'Selected · not active at $khz kHz';
  }

  String get namModelInactiveHint {
    final rate = _status?.sampleRate ?? 0;
    final rateLabel = rate > 0
        ? '${(rate / 1000).toStringAsFixed(rate % 1000 == 0 ? 0 : 1)} kHz'
        : 'the current device rate';
    return 'The selected capture is not active. Check that NAM Amp + Cab is in the rig and that the capture supports $rateLabel.';
  }
  List<NamModelSummary> get namModels => List.unmodifiable(_namModels);
  bool get irBusy => _irBusy;
  bool get irLoaded => _irLoaded;
  String? get irName => _irName;
  String? get irError => _irError;
  bool get recording => _recording;
  bool get recordingBusy => _recordingBusy;
  String? get recordingPath => _recordingPath;
  int get recordingFrames => _recordingFrames;
  bool get backingTrackBusy => _backingTrackBusy;
  bool get backingTrackLoaded => _backingTrackLoaded;
  bool get backingTrackPlaying => _backingTrackPlaying;
  bool get backingTrackLoop => _backingTrackLoop;
  double get backingTrackVolume => _backingTrackVolume;
  int get backingTrackFrames => _backingTrackFrames;
  int get backingTrackPosition => _backingTrackPosition;
  String? get backingTrackName => _backingTrackName;
  String? get backingTrackError => _backingTrackError;
  double get backingTrackProgress => _backingTrackFrames <= 0
      ? 0
      : (_backingTrackPosition / _backingTrackFrames).clamp(0, 1).toDouble();
  String get backingTrackStatusLabel {
    if (_backingTrackLoaded) {
      final name = _backingTrackName ?? 'Backing track';
      return _backingTrackPlaying ? 'Playing · $name' : name;
    }
    if (_backingTrackName != null) return '$_backingTrackName · loads when audio starts';
    return 'No backing track';
  }
  String get irStatusLabel {
    if (_irLoaded) return _irName ?? 'Custom impulse';
    if (_irName != null) return '$_irName · loads when audio starts';
    return 'Built-in cabinet impulse';
  }
  List<PresetSummary> get presets => List.unmodifiable(_presets);
  String? get currentPresetId => _currentPresetId;
  String? get currentPresetName => _currentPresetName;
  double get peak => _peak;
  double get inputPeak => _inputPeak;
  double get feedbackLevel => _feedbackLevel;
  double get cpuLoad => _cpuLoad;
  double get memoryUsage => _memoryUsage;
  bool get safetyLimiterEnabled => _safetyLimiterEnabled;
  double get studioGainReductionDb => _studioGainReductionDb;
  double get opticalGainReductionDb => _opticalGainReductionDb;
  double get vintageGainReductionDb => _vintageGainReductionDb;
  double get vcaGainReductionDb => _vcaGainReductionDb;
  double get tubeGainReductionDb => _tubeGainReductionDb;
  double get digitalGainReductionDb => _digitalGainReductionDb;
  double get gateGainReductionDb => _gateGainReductionDb;

  /// Notifies meter widgets without rebuilding the whole rig or app shell.
  ValueListenable<int> get meterRevision => _meterRevision;

  /// Notifies continuous knob controls without rebuilding static screens.
  ValueListenable<int> get controlRevision => _controlRevision;

  bool get busy => _busy;
  bool get isRunning => _status?.running ?? false;
  List<String?> get chainLayout => List.unmodifiable(_chainLayout);
  List<PresetScene?> get scenes => List.unmodifiable(_scenes);
  List<List<String>> get stompAssignments => [
        for (final ids in _stompAssignments) List<String>.unmodifiable(ids),
      ];
  int get activeScene => _activeScene;
  List<double> get mixerLevels => List.unmodifiable(_mixerLevels);
  List<double> get mixerPans => List.unmodifiable(_mixerPans);
  List<bool> get mixerSeparateB => List.unmodifiable(_mixerSeparateB);
  List<bool> get mixerPhaseB => List.unmodifiable(_mixerPhaseB);
  List<bool> get mixerMute => List.unmodifiable(_mixerMute);
  List<double> get mixerOutputLevels => List.unmodifiable(_mixerOutputLevels);
  int get splitterColumn => _splitterColumn;
  int get mixerColumn => _mixerColumn;
  int get splitterType => _splitterType;
  bool get splitterStereo => _splitterStereo;
  bool get splitterMode => _splitterMode;
  bool get splitterMute => _splitterMute;
  double get splitterBalance => _splitterBalance;
  double get splitterLevelA => _splitterLevelA;
  double get splitterLevelB => _splitterLevelB;
  double get splitterFrequency => _splitterFrequency;
  int get presetRigRevision => _presetRigRevision;
  Map<String, GeneratedPedal> get aiPedals => Map.unmodifiable(_aiPedals);
  double get bpm => _bpm;
  MidiService get midi => _midi;
  Map<int, int> get midiLearnMap => Map.unmodifiable(_midiLearnMap);
  int? midiParamForCc(int cc) => _midiLearnMap[cc];

  /// CC numbers used by the built-in MIDI map. MIDI Learn skips them.
  static bool isReservedMidiCc(int cc) {
    return cc == 0 ||
        cc == 1 ||
        cc == 2 ||
        cc == 3 ||
        cc == 5 ||
        cc == 6 ||
        cc == 38 ||
        cc == 98 ||
        cc == 99 ||
        cc == 100 ||
        cc == 101 ||
        (cc >= 20 && cc <= 27) ||
        cc >= 120;
  }

  Future<void> loadMidiLearnMap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_midiLearnPrefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final loaded = <int, int>{};
      decoded.forEach((key, value) {
        final cc = int.tryParse(key.toString());
        final paramId = value is num ? value.toInt() : int.tryParse(value.toString());
        if (cc == null || paramId == null) return;
        if (cc < 0 || cc > 127 || isReservedMidiCc(cc)) return;
        if (paramId < 0 || paramId >= parameterCount) return;
        loaded[cc] = paramId;
      });
      _midiLearnMap
        ..clear()
        ..addAll(loaded);
      notifyListeners();
    } catch (_) {
      // Ignore unavailable preferences in tests and on first launch.
    }
  }

  Future<void> _persistMidiLearnMap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _midiLearnPrefsKey,
        jsonEncode({
          for (final entry in _midiLearnMap.entries)
            entry.key.toString(): entry.value,
        }),
      );
    } catch (_) {
      // Mappings still work for this session.
    }
  }

  Future<void> mapMidiCc(int cc, int paramId) async {
    if (cc < 0 || cc > 127 || isReservedMidiCc(cc)) return;
    if (paramId < 0 || paramId >= parameterCount) return;
    _midiLearnMap.removeWhere((key, value) => value == paramId && key != cc);
    _midiLearnMap[cc] = paramId;
    notifyListeners();
    await _persistMidiLearnMap();
  }

  Future<void> removeMidiCc(int cc) async {
    if (_midiLearnMap.remove(cc) == null) return;
    notifyListeners();
    await _persistMidiLearnMap();
  }

  Future<void> clearMidiLearnMap() async {
    if (_midiLearnMap.isEmpty) return;
    _midiLearnMap.clear();
    notifyListeners();
    await _persistMidiLearnMap();
  }

  void _onMidiLearnMessage(MidiCommand command) {
    if (command.type != MidiCommandType.controlChange) return;
    final cc = command.controller;
    if (cc == null || isReservedMidiCc(cc)) return;
    final paramId = _midiLearnMap[cc];
    if (paramId == null) return;
    unawaited(setParameter(paramId, command.value / 127.0 * 100.0));
  }

  /// Clamps and stores the shared tap-tempo value. The Metronome reads it.
  void setBpm(double value) {
    final next = value.round().clamp(40, 240).toDouble();
    if (_bpm == next) return;
    _bpm = next;
    notifyListeners();
  }

  /// Registers one tap and returns the new BPM. The first tap starts a new
  /// measurement. Taps more than 2 seconds apart also restart it.
  double tapTempo({DateTime? now}) {
    final current = now ?? DateTime.now();
    final previous = _lastTapTempo;
    _lastTapTempo = current;
    if (previous == null ||
        current.difference(previous).inMilliseconds > 2000) {
      _tapTempoIntervals.clear();
      return _bpm;
    }
    final elapsed = current.difference(previous).inMilliseconds;
    if (elapsed >= 250 && elapsed <= 1500) {
      _tapTempoIntervals.add(elapsed);
      if (_tapTempoIntervals.length > 4) {
        _tapTempoIntervals.removeAt(0);
      }
      final average = _tapTempoIntervals.reduce((a, b) => a + b) /
          _tapTempoIntervals.length;
      setBpm(60000 / average);
    }
    return _bpm;
  }

  /// Recalls a scene from any screen. An empty slot captures the current tone.
  Future<void> selectScene(int index) async {
    final slot = index.clamp(0, 7);
    final current = slot < _scenes.length ? _scenes[slot] : null;
    if (current == null) {
      final updated = List<PresetScene?>.from(_scenes);
      while (updated.length < 8) {
        updated.add(null);
      }
      updated[slot] = PresetScene(
        parameters: captureParameterState(),
        enabled: captureEnabledState(),
        aiPedals: Map<String, GeneratedPedal>.from(_aiPedals),
      );
      updateRigState(scenes: updated, activeScene: slot);
      notifyListeners();
      return;
    }
    await applyState(
      parameters: current.parameters,
      enabledStates: current.enabled,
      aiPedals: current.aiPedals,
    );
    updateRigState(activeScene: slot);
    notifyListeners();
  }

  /// Toggles every block assigned to a stomp footswitch from any screen.
  Future<void> toggleStompSwitch(int index) async {
    final slot = index.clamp(0, 7);
    if (slot >= _stompAssignments.length) return;
    final blocks = <String>{};
    for (final assignment in _stompAssignments[slot]) {
      for (final id in _chainLayout) {
        if (id == null || !nativeBlockIds.contains(id)) continue;
        final matches = assignment == id ||
            (assignment == 'cab' && id.startsWith('cab_')) ||
            (assignment == 'eq' && id.startsWith('eq_')) ||
            (assignment == 'gate' &&
                (id == 'gate' || id.startsWith('gate_')));
        if (matches) blocks.add(id);
      }
    }
    if (blocks.isEmpty) return;
    final enable = blocks.every((id) => !enabled(id));
    await setEnabledBlocks(blocks, enable);
  }

  /// Loads the preset at [index] in the library list.
  Future<bool> loadPresetAt(int index) async {
    final list = _presets;
    if (index < 0 || index >= list.length) return false;
    await loadPreset(list[index].id);
    return true;
  }

  /// True when the live rig differs from the loaded or saved preset.
  bool get hasUnsavedChanges => _edited;

  String _otherStateJson() => jsonEncode({
        'enabled': _enabled,
        'chain': _chainLayout,
        'scenes': [for (final scene in _scenes) scene?.toJson()],
        'stomps': _stompAssignments,
        'activeScene': _activeScene,
        'mixerLevels': _mixerLevels,
        'mixerPans': _mixerPans,
        'mixerSeparateB': _mixerSeparateB,
        'mixerPhaseB': _mixerPhaseB,
        'mixerMute': _mixerMute,
        'mixerOutputLevels': _mixerOutputLevels,
        'splitterColumn': _splitterColumn,
        'mixerColumn': _mixerColumn,
        'splitterType': _splitterType,
        'splitterStereo': _splitterStereo,
        'splitterMode': _splitterMode,
        'splitterMute': _splitterMute,
        'splitterBalance': _splitterBalance,
        'splitterLevelA': _splitterLevelA,
        'splitterLevelB': _splitterLevelB,
        'splitterFrequency': _splitterFrequency,
        'cabMicTypes': _cabMicTypes,
        'aiPedals': _aiPedalsToJson(_aiPedals),
      });

  bool _hasEdits() {
    for (var i = 0; i < parameterCount; i++) {
      if ((_parameters[i] ?? 50) != _baselineParameters[i]) return true;
    }
    return _otherStateJson() != _baselineOther;
  }

  /// Records the loaded or saved preset as the clean baseline for edits.
  void _captureEditBaseline() {
    for (var i = 0; i < parameterCount; i++) {
      _baselineParameters[i] = _parameters[i] ?? 50;
    }
    _baselineOther = _otherStateJson();
    _edited = false;
  }

  bool _markEdited() {
    if (_currentPresetId == null) {
      _edited = false;
      return false;
    }
    final wasEdited = _edited;
    _edited = _hasEdits();
    return _edited != wasEdited;
  }

  void updateRigState({
    List<String?>? chainLayout,
    List<PresetScene?>? scenes,
    List<List<String>>? stompAssignments,
    int? activeScene,
  }) {
    var memoryChanged = false;
    var layoutChanged = false;
    if (chainLayout != null) {
      final next = List<String?>.from(chainLayout);
      final changed = !listEquals(_chainLayout, next);
      _chainLayout = next;
      if (changed) {
        layoutChanged = true;
        unawaited(syncControls());
      }
    }
    if (scenes != null) {
      if (!_sameSceneList(_scenes, scenes)) memoryChanged = true;
      _scenes = List<PresetScene?>.from(scenes);
    }
    if (stompAssignments != null) {
      if (!_sameStompAssignments(_stompAssignments, stompAssignments)) {
        memoryChanged = true;
      }
      _stompAssignments = [
        for (final ids in stompAssignments) List<String>.from(ids),
      ];
    }
    if (activeScene != null) {
      final clamped = activeScene.clamp(0, 7);
      if (clamped != _activeScene) memoryChanged = true;
      _activeScene = clamped;
    }
    if (layoutChanged || memoryChanged) _markEdited();
    _persistSession();
    if (memoryChanged) unawaited(_savePresetMemory());
  }

  /// Adds a library block to the first empty rig slot and refreshes the rig.
  bool addBlockToRig(String blockId) {
    if (!allVisibleBlockIds.contains(blockId)) return false;
    final layout = List<String?>.from(_chainLayout);
    final index = layout.indexWhere((slot) => slot == null);
    if (index < 0) return false;
    layout[index] = blockId;
    updateRigState(chainLayout: layout);
    _presetRigRevision++;
    notifyListeners();
    return true;
  }

  /// Remembers the AI pedal look and name for its rig block.
  void registerAiPedal(GeneratedPedal pedal) {
    _aiPedals[pedal.blockId] = pedal;
    _markEdited();
    _presetRigRevision++;
    notifyListeners();
    _persistSession();
    unawaited(_savePresetMemory());
  }

  /// The AI pedal shown for [blockId], if one was added to the rig.
  GeneratedPedal? aiPedalForBlock(String blockId) => _aiPedals[blockId];

  static bool _sameSceneList(
    List<PresetScene?> a,
    List<PresetScene?> b,
  ) {
    final length = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      final left = i < a.length ? a[i] : null;
      final right = i < b.length ? b[i] : null;
      if (identical(left, right)) continue;
      if (left == null || right == null) return false;
      return false;
    }
    return true;
  }

  static bool _sameStompAssignments(
    List<List<String>> a,
    List<List<String>> b,
  ) {
    final length = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      final left = i < a.length ? a[i] : const <String>[];
      final right = i < b.length ? b[i] : const <String>[];
      if (!listEquals(left, right)) return false;
    }
    return true;
  }

  static const String _sessionKey = 'rig_last_session_v1';
  static const String _lastPresetKey = 'tone_conquest_last_preset';
  static const String _presetMemoryPrefix = 'tone_conquest_preset_memory_';

  /// Saves scenes and stomp assignments per preset so switching presets or
  /// restarting the app keeps the saved scenes and stomps of each preset.
  Future<void> _savePresetMemory() async {
    final id = _currentPresetId;
    if (id == null || id.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_presetMemoryPrefix$id',
        jsonEncode({
          'scenes': [for (final scene in _scenes) scene?.toJson()],
          'stompAssignments': _stompAssignments,
          'activeScene': _activeScene,
          'aiPedals': _aiPedalsToJson(_aiPedals),
        }),
      );
    } catch (_) {
      // Preset memory is optional in tests and preview hosts.
    }
  }

  Future<void> _applyPresetMemory(String id) async {
    if (id.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_presetMemoryPrefix$id');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final scenesRaw = decoded['scenes'];
      if (scenesRaw is List) {
        final scenes = List<PresetScene?>.filled(8, null);
        for (var i = 0; i < scenesRaw.length && i < 8; i++) {
          final entry = scenesRaw[i];
          if (entry is Map) {
            scenes[i] = PresetScene.fromJson(Map<Object?, Object?>.from(entry));
          }
        }
        _scenes = scenes;
      }
      final stompsRaw = decoded['stompAssignments'];
      if (stompsRaw is List) {
        final stomps = <List<String>>[];
        for (var i = 0; i < 8; i++) {
          final ids = <String>[];
          if (i < stompsRaw.length && stompsRaw[i] is List) {
            for (final item in stompsRaw[i] as List) {
              if (item is String &&
                  stompAssignmentIds.contains(item) &&
                  !ids.contains(item)) {
                ids.add(item);
              }
            }
          }
          stomps.add(ids);
        }
        _stompAssignments = stomps;
      }
      final activeRaw = decoded['activeScene'];
      if (activeRaw is num) _activeScene = activeRaw.toInt().clamp(0, 7);
      if (decoded.containsKey('aiPedals')) {
        _aiPedals
          ..clear()
          ..addAll(_parseAiPedals(decoded['aiPedals']) ?? const {});
      }
    } catch (_) {
      // Fall back to the scenes stored inside the preset.
    }
  }

  Future<void> _rememberLastPreset(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastPresetKey, id);
    } catch (_) {
      // Preferences are optional in tests and preview hosts.
    }
  }

  /// Loads the preset that was open last time the app ran. A fresh install
  /// opens the Clean factory preset instead of an empty rig.
  Future<void> restoreStartupPreset() async {
    String? remembered;
    try {
      final prefs = await SharedPreferences.getInstance();
      remembered = prefs.getString(_lastPresetKey);
    } catch (_) {
      remembered = null;
    }
    if (remembered == null || remembered.isEmpty) {
      await restoreLastSession();
      remembered = _currentPresetId;
    }
    final available = <String>{
      ..._builtinPresets.keys,
      ..._presets.map((preset) => preset.id),
    };
    if (remembered != null &&
        remembered.isNotEmpty &&
        available.contains(remembered) &&
        !_deletedBuiltinPresetIds.contains(remembered)) {
      try {
        await loadPreset(remembered);
        return;
      } catch (_) {
        // Fall through to the Clean preset when the stored preset is gone.
      }
    }
    await loadPreset('builtin_clean');
  }

  void _persistSession() {
    _sessionPersistPending = true;
    if (_sessionPersistTimer?.isActive ?? false) return;
    var delayMs = 12;
    final last = _lastSessionFlush;
    if (last != null) {
      final since = DateTime.now().difference(last).inMilliseconds;
      if (since < 180 && 180 - since > delayMs) delayMs = 180 - since;
    }
    _sessionPersistTimer = Timer(
      Duration(milliseconds: delayMs),
      _flushSession,
    );
  }

  void _flushSession() {
    _sessionPersistTimer = null;
    if (!_sessionPersistPending) return;
    _sessionPersistPending = false;
    _lastSessionFlush = DateTime.now();
    final snapshot = _currentSnapshot(_currentPresetName ?? 'Last rig');
    final presetJson = snapshot.toJson();
    _sessionWrite =     _writeSession(jsonEncode({
      'presetId': _currentPresetId,
      'presetName': _currentPresetName,
      'preset': jsonDecode(presetJson),
      'edited': _edited,
      'baselineOther': _baselineOther,
      'baselineParameters': _baselineParameters,
    }));
  }

  /// Writes any pending session snapshot immediately and waits for it.
  Future<void> flushSession() async {
    _sessionPersistTimer?.cancel();
    _sessionPersistTimer = null;
    if (_sessionPersistPending) _flushSession();
    await _sessionWrite;
  }

  Future<void> _writeSession(String raw) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionKey, raw);
    } catch (_) {
      // Tests and preview hosts have no preferences store.
    }
  }

  /// Restores the preset or rig the user last edited, saved, or loaded.
  Future<bool> restoreLastSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_sessionKey);
      if (raw == null || raw.isEmpty) return false;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      final presetRaw = decoded['preset'];
      if (presetRaw is! Map) return false;
      final preset = TonePreset.fromJson(jsonEncode(presetRaw));
      _parameters
        ..clear()
        ..addAll(_defaultParameters)
        ..addAll(preset.parameters);
      for (final block in nativeBlockIds) {
        _enabled[block] =
            preset.enabled[block] ?? _defaultEnabledForPresetBlock(block);
      }
      _enabled.addAll(_normalizeGateSelection({
        for (final id in _gateBlockIds) id: _enabled[id] ?? false,
      }));
      _chainLayout = List<String?>.from(preset.chainLayout ?? defaultChainLayout);
      _scenes = List<PresetScene?>.from(
        preset.scenes ?? List<PresetScene?>.filled(8, null),
      );
      _stompAssignments = [
        for (final ids in preset.stompAssignments ?? defaultStompAssignments)
          List<String>.from(ids),
      ];
      _activeScene = preset.activeScene ?? 0;
      _mixerLevels = List<double>.from(preset.mixerLevels ?? _defaultMixerLevels);
      _mixerPans = List<double>.from(preset.mixerPans ?? _defaultMixerPans);
      _mixerSeparateB = List<bool>.from(
        preset.mixerSeparateB ?? _defaultMixerSeparateB,
      );
      _mixerPhaseB = List<bool>.from(
        preset.mixerPhaseB ?? _defaultMixerPhaseB,
      );
      _mixerMute = List<bool>.from(preset.mixerMute ?? _defaultMixerMute);
      _mixerOutputLevels = List<double>.from(
        preset.mixerOutputLevels ?? _defaultMixerOutputLevels,
      );
      _applySplitterFromPreset(preset);
      _setCabMicTypes(preset.cabMicTypes);
      _aiPedals
        ..clear()
        ..addAll(preset.aiPedals ?? const {});
      final storedId = decoded['presetId'];
      _currentPresetId = storedId is String && storedId.isNotEmpty ? storedId : null;
      final storedName = decoded['presetName'];
      _currentPresetName = storedName is String && storedName.isNotEmpty
          ? storedName
          : (storedId is String && storedId.isNotEmpty ? preset.name : null);
      final storedEdited = decoded['edited'] == true;
      final baselineRaw = decoded['baselineParameters'];
      if (baselineRaw is List) {
        for (var i = 0; i < parameterCount; i++) {
          final v = i < baselineRaw.length ? baselineRaw[i] : null;
          _baselineParameters[i] = (v is num) ? v.toDouble() : (_parameters[i] ?? 50);
        }
      } else if (storedEdited) {
        // Older sessions did not store a baseline. Use global defaults so a
        // changed parameter keeps the marker.
        for (var i = 0; i < parameterCount; i++) {
          _baselineParameters[i] = _defaultParameters[i] ?? 50;
        }
      } else {
        for (var i = 0; i < parameterCount; i++) {
          _baselineParameters[i] = _parameters[i] ?? 50;
        }
      }
      final storedOther = decoded['baselineOther'];
      if (storedOther is String) {
        _baselineOther = storedOther;
        _edited = _hasEdits();
      } else {
        _baselineOther = _otherStateJson();
        _edited = storedEdited;
      }
      _presetRigRevision++;
      await syncControls();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  double parameter(int id) => _parameters[id] ?? 50;

  /// Factory default value for a DSP parameter.
  double defaultParameterValue(int id) => _defaultParameters[id] ?? 50;
  bool enabled(String block) => _enabled[block] ?? true;

  /// Cab mic type for [mic] (0 or 1): 0 = SM57, 1 = R-121, 2 = C414.
  int cabMicType(String block, int mic) {
    if (mic < 0 || mic > 1) return 0;
    final types = _cabMicTypes[block];
    if (types != null && mic < types.length) return types[mic];
    return 0;
  }

  void _setCabMicTypes(Map<String, List<int>>? types) {
    _cabMicTypes.clear();
    if (types == null) return;
    for (final entry in types.entries) {
      if (!cabBlockIds.contains(entry.key)) continue;
      final values = <int>[0, 0];
      for (var i = 0; i < 2 && i < entry.value.length; i++) {
        values[i] = entry.value[i].clamp(0, 2).toInt();
      }
      _cabMicTypes[entry.key] = values;
    }
  }

  void setCabMicType(String block, int mic, int type) {
    if (!cabBlockIds.contains(block) || mic < 0 || mic > 1) return;
    final clamped = type.clamp(0, 2).toInt();
    final current = _cabMicTypes[block] ?? const <int>[0, 0];
    if (current[mic] == clamped) return;
    _cabMicTypes[block] = List<int>.from(current)..[mic] = clamped;
    _markEdited();
    notifyListeners();
    _persistSession();
  }

  /// Marks the audio search state from a user action, never during build.
  void markAudioSearching() {
    _audioSearching = true;
    notifyListeners();
  }

  Future<void> refreshStatus() async {
    _audioSearching = true;
    try {
    _status = await EngineChannel.probe();
    _audioPermissionGranted = await EngineChannel.audioPermissionGranted();
    if (_status != null && _status!.available) {
      if (_status!.running && _status!.audioOpen) {
        _hadAudioOpen = true;
        _connectionLost = false;
      } else if (_hadAudioOpen && !_status!.running) {
        _connectionLost = true;
        _audioReady = false;
      }
    }
    await refreshAudioDevices(notify: false);
    _namModelLoaded = await EngineChannel.namModelLoaded();
    final restoredNamName = await EngineChannel.currentNamModelName();
    if (restoredNamName != null && restoredNamName.isNotEmpty) {
      _namModelName = restoredNamName;
    } else if (!_namModelLoaded) {
      _namModelName = null;
    }
    await _reloadNamModels();
    final selectedModels = _namModels.where((model) => model.selected);
    if (selectedModels.isNotEmpty) {
      _namModelName = selectedModels.first.name;
      _namModelLoaded = selectedModels.first.loaded;
    }
    _irLoaded = await EngineChannel.irLoaded();
    final restoredIrName = await EngineChannel.currentIrName();
    if (restoredIrName != null && restoredIrName.isNotEmpty) {
      _irName = restoredIrName;
    } else if (!_irLoaded) {
      _irName = null;
    }
    _backingTrackLoaded = await EngineChannel.backingTrackLoaded();
    _backingTrackPlaying = await EngineChannel.backingTrackPlaying();
    _backingTrackLoop = await EngineChannel.backingTrackLoop();
    _backingTrackVolume = (await EngineChannel.backingTrackVolume()).clamp(0, 1).toDouble();
    _backingTrackFrames = await EngineChannel.backingTrackFrames();
    _backingTrackPosition = await EngineChannel.backingTrackPositionFrames();
    final restoredBackingName = await EngineChannel.currentBackingTrackName();
    if (restoredBackingName != null && restoredBackingName.isNotEmpty) {
      _backingTrackName = restoredBackingName;
    } else if (!_backingTrackLoaded) {
      _backingTrackName = null;
    }
    } finally {
      _audioSearching = false;
      notifyListeners();
    }
  }

  Future<void> refreshAudioDevices({bool notify = true}) async {
    final snapshot = await EngineChannel.listAudioDevices();
    _audioInputs = snapshot.inputs;
    _audioOutputs = snapshot.outputs;
    if (notify) notifyListeners();
  }

  Future<bool> setAudioDevices({required int inputId, required int outputId}) async {
    final changed = await EngineChannel.setAudioDevices(
      inputId: inputId,
      outputId: outputId,
    );
    await refreshStatus();
    return changed;
  }

  Future<bool> setAudioBufferMode(int mode) async {
    final changed = await EngineChannel.setAudioBufferMode(mode);
    await refreshStatus();
    return changed;
  }

  Future<bool> fixAudioGlitches() async {
    final fixed = await EngineChannel.fixAudioGlitches();
    await refreshStatus();
    return fixed;
  }

  Future<void> _reloadNamModels() async {
    try {
      _namModels = await EngineChannel.listNamModels();
    } catch (_) {
      // Keep the last known local inventory if the platform is unavailable.
    }
  }

  Future<void> refreshNamModels() async {
    await _reloadNamModels();
    _namModelLoaded = _namModels.any((model) => model.loaded);
    notifyListeners();
  }

  Future<T?> _runNamModelOperation<T>(Future<T> Function() action) async {
    if (_namModelBusy) return null;
    _namModelBusy = true;
    _namModelError = null;
    notifyListeners();
    try {
      final value = await action();
      await _reloadNamModels();
      _namModelLoaded = _namModels.any((model) => model.loaded);
      return value;
    } on PlatformException catch (error) {
      _namModelError = error.message ?? 'NAM capture operation failed.';
      return null;
    } catch (error) {
      _namModelError = error.toString();
      return null;
    } finally {
      _namModelBusy = false;
      notifyListeners();
    }
  }

  Future<bool> connect() async {
    if (_busy) return false;
    _busy = true;
    _audioError = null;
    _connectionLost = false;
    _audioInitializing = true;
    _audioReady = false;
    notifyListeners();
    try {
      final started = _status?.running == true || await EngineChannel.start();
      if (started) {
        _audioSearching = false;
        await refreshStatus();
      }
      if (started && isRunning) {
        await syncControls();
        _audioReady = true;
        _audioInitializing = false;
        _startMeterPolling();
        notifyListeners();
        return true;
      }
      _audioInitializing = false;
      if (!started) {
        _audioError =
            'The audio engine could not start. Check the interface connection, then retry.';
      }
      notifyListeners();
      return false;
    } catch (error) {
      _audioInitializing = false;
      _audioError = 'The audio engine failed to start: $error';
      notifyListeners();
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
    _recording = false;
    _recordingBusy = false;
    _audioReady = false;
    _hadAudioOpen = false;
    _connectionLost = false;
    _audioError = null;
    await refreshStatus();
    return stopped;
  }

  Future<NamModelCompatibility?> probeNamModel(String id) async {
    return _runNamModelOperation<NamModelCompatibility>(
      () => EngineChannel.probeNamModel(id),
    );
  }

  Future<T?> _runIrOperation<T>(Future<T> Function() action) async {
    if (_irBusy) return null;
    _irBusy = true;
    _irError = null;
    notifyListeners();
    try {
      return await action();
    } on PlatformException catch (error) {
      _irError = error.message ?? 'Impulse response operation failed.';
      return null;
    } catch (error) {
      _irError = error.toString();
      return null;
    } finally {
      _irBusy = false;
      notifyListeners();
    }
  }

  Future<bool> selectIr() async {
    final name = await _runIrOperation<String?>(EngineChannel.selectIr);
    if (name == null || name.isEmpty) return false;
    _irName = name;
    _irLoaded = await EngineChannel.irLoaded();
    notifyListeners();
    return true;
  }

  Future<bool> unloadIr() async {
    final unloaded = await _runIrOperation<bool>(EngineChannel.unloadIr);
    if (unloaded == true) {
      _irName = null;
      _irLoaded = false;
      notifyListeners();
    }
    return unloaded == true;
  }

  /// Exports the active custom impulse response to a user-chosen file.
  Future<bool> exportIr() async {
    if (!_irLoaded && (_irName == null || _irName!.isEmpty)) {
      _irError = 'Load a custom impulse response first.';
      notifyListeners();
      return false;
    }
    final exported = await _runIrOperation<bool>(EngineChannel.exportIr);
    return exported == true;
  }

  /// Opens the Android share sheet for the active custom impulse response.
  Future<bool> shareIr() async {
    if (!_irLoaded && (_irName == null || _irName!.isEmpty)) {
      _irError = 'Load a custom impulse response first.';
      notifyListeners();
      return false;
    }
    final shared = await _runIrOperation<bool>(EngineChannel.shareIr);
    return shared == true;
  }

  Future<bool> startRecording() async {
    if (_recordingBusy || _recording) return false;
    _recordingBusy = true;
    notifyListeners();
    try {
      final path = await EngineChannel.startRecording();
      if (path == null || path.isEmpty) return false;
      _recording = true;
      _recordingPath = path;
      _recordingFrames = 0;
      return true;
    } finally {
      _recordingBusy = false;
      notifyListeners();
    }
  }

  Future<bool> stopRecording() async {
    if (_recordingBusy) return false;
    _recordingBusy = true;
    notifyListeners();
    try {
      final path = await EngineChannel.stopRecording();
      if (path == null) return false;
      if (path.isNotEmpty) _recordingPath = path;
      _recording = false;
      return true;
    } finally {
      _recordingBusy = false;
      notifyListeners();
    }
  }

  Future<bool> selectBackingTrack() async {
    if (_backingTrackBusy) return false;
    _backingTrackBusy = true;
    _backingTrackError = null;
    notifyListeners();
    try {
      final name = await EngineChannel.selectBackingTrack();
      if (name == null || name.isEmpty) return false;
      _backingTrackName = name;
      _backingTrackLoaded = await EngineChannel.backingTrackLoaded();
      _backingTrackFrames = await EngineChannel.backingTrackFrames();
      _backingTrackPosition = 0;
      _backingTrackPlaying = await EngineChannel.backingTrackPlaying();
      _backingTrackError = null;
      return true;
    } on PlatformException catch (error) {
      _backingTrackError = error.message ?? 'Backing track could not be loaded.';
      return false;
    } catch (error) {
      _backingTrackError = error.toString();
      return false;
    } finally {
      _backingTrackBusy = false;
      notifyListeners();
    }
  }

  Future<bool> unloadBackingTrack() async {
    if (_backingTrackBusy) return false;
    _backingTrackBusy = true;
    _backingTrackError = null;
    notifyListeners();
    try {
      final unloaded = await EngineChannel.unloadBackingTrack();
      if (unloaded) {
        _backingTrackName = null;
        _backingTrackLoaded = false;
        _backingTrackPlaying = false;
        _backingTrackFrames = 0;
        _backingTrackPosition = 0;
      }
      return unloaded;
    } on PlatformException catch (error) {
      _backingTrackError = error.message ?? 'Backing track could not be unloaded.';
      return false;
    } finally {
      _backingTrackBusy = false;
      notifyListeners();
    }
  }

  Future<bool> toggleBackingTrack() async {
    if (!_backingTrackLoaded) return false;
    final changed = await EngineChannel.setBackingTrackPlaying(
      !_backingTrackPlaying,
    );
    if (changed) {
      _backingTrackPlaying = await EngineChannel.backingTrackPlaying();
      notifyListeners();
    }
    return changed;
  }

  Future<bool> setBackingTrackLoop(bool loop) async {
    final changed = await EngineChannel.setBackingTrackLoop(loop);
    if (changed) {
      _backingTrackLoop = loop;
      notifyListeners();
    }
    return changed;
  }

  Future<bool> setBackingTrackVolume(double volume) async {
    final clamped = volume.clamp(0, 1).toDouble();
    _backingTrackVolume = clamped;
    notifyListeners();
    return EngineChannel.setBackingTrackVolume(clamped);
  }

  Future<bool> selectNamModel() async {
    final name = await _runNamModelOperation<String?>(
      EngineChannel.selectNamModel,
    );
    if (name == null || name.isEmpty) return false;
    _namModelName = name;
    notifyListeners();
    return true;
  }

  Future<bool> loadNamModel(String id) async {
    final name = await _runNamModelOperation<String?>(
      () => EngineChannel.loadNamModel(id),
    );
    if (name == null || name.isEmpty) return false;
    _namModelName = name;
    _namModelLoaded = await EngineChannel.namModelLoaded();
    notifyListeners();
    return true;
  }

  /// Re-tries the persisted capture after a device-rate fallback or rig change.
  Future<bool> reloadSelectedNamModel() async {
    NamModelSummary? selected;
    for (final model in _namModels) {
      if (model.selected) {
        selected = model;
        break;
      }
    }
    if (selected == null) return false;
    return loadNamModel(selected.id);
  }

  /// Exports a local NAM or AIDA-X capture to a user-chosen file.
  Future<bool> exportNamModel(String id) async {
    final exported = await _runNamModelOperation<bool>(
      () => EngineChannel.exportNamModel(id),
    );
    return exported == true;
  }

  /// Opens the Android share sheet for a local NAM or AIDA-X capture.
  Future<bool> shareNamModel(String id) async {
    final shared = await _runNamModelOperation<bool>(
      () => EngineChannel.shareNamModel(id),
    );
    return shared == true;
  }

  Future<bool> deleteNamModel(String id) async {
    final wasSelected = _namModels.any(
      (model) => model.id == id && model.selected,
    );
    final deleted = await _runNamModelOperation<bool>(
      () => EngineChannel.deleteNamModel(id),
    );
    if (deleted == true && wasSelected) {
      _namModelName = null;
      _namModelLoaded = false;
      notifyListeners();
    }
    return deleted == true;
  }

  Future<bool> unloadNamModel() async {
    final unloaded = await _runNamModelOperation<bool>(
      EngineChannel.unloadNamModel,
    );
    if (unloaded == true) {
      _namModelName = null;
      _namModelLoaded = false;
      notifyListeners();
    }
    return unloaded == true;
  }

  Future<void> setParameter(int id, double value) async {
    if (id < 0 || id >= parameterCount) return;
    final normalized = value.clamp(0, 100).toDouble();
    if (_parameters[id] == normalized) return;
    _parameters[id] = normalized;
    _controlRevision.value++;
    if (_markEdited()) notifyListeners();
    _persistSession();
    await EngineChannel.setParameter(id, normalized);
  }

  Future<void> setEnabled(String block, bool value) async {
    if (!allVisibleBlockIds.contains(block)) return;
    _enabled[block] = value;
    _markEdited();
    notifyListeners();
    _persistSession();
    final nativeIndex = _nativeBlockIndex(block);
    if (nativeIndex != null) {
      await EngineChannel.setBypass(nativeIndex, !_engineEnabled(block));
    }
  }

  Future<void> _pushMixer() => EngineChannel.setGridMixer(
        levels: _mixerLevels,
        pans: _mixerPans,
        separateB: _mixerSeparateB,
        phaseB: _mixerPhaseB,
        mute: _mixerMute,
        outputLevels: _mixerOutputLevels,
      );

  void _resetSplitterDefaults() {
    _splitterColumn = _defaultSplitterColumn;
    _mixerColumn = _defaultMixerColumn;
    _splitterType = _defaultSplitterType;
    _splitterStereo = _defaultSplitterStereo;
    _splitterMode = _defaultSplitterMode;
    _splitterMute = _defaultSplitterMute;
    _splitterBalance = _defaultSplitterBalance;
    _splitterLevelA = _defaultSplitterLevelA;
    _splitterLevelB = _defaultSplitterLevelB;
    _splitterFrequency = _defaultSplitterFrequency;
  }

  void _applySplitterFromPreset(TonePreset preset) {
    _splitterColumn =
        (preset.splitterColumn ?? _defaultSplitterColumn).clamp(0, 7);
    _mixerColumn = (preset.mixerColumn ?? _defaultMixerColumn).clamp(1, 8);
    if (_mixerColumn <= _splitterColumn) {
      _mixerColumn = (_splitterColumn + 1).clamp(1, 8);
    }
    if (_splitterColumn >= _mixerColumn) {
      _splitterColumn = (_mixerColumn - 1).clamp(0, 7);
    }
    _splitterType = (preset.splitterType ?? _defaultSplitterType).clamp(0, 2);
    _splitterStereo = preset.splitterStereo ?? _defaultSplitterStereo;
    _splitterMode = preset.splitterMode ?? _defaultSplitterMode;
    _splitterMute = preset.splitterMute ?? _defaultSplitterMute;
    _splitterBalance = preset.splitterBalance ?? _defaultSplitterBalance;
    _splitterLevelA = preset.splitterLevelA ?? _defaultSplitterLevelA;
    _splitterLevelB = preset.splitterLevelB ?? _defaultSplitterLevelB;
    _splitterFrequency = preset.splitterFrequency ?? _defaultSplitterFrequency;
  }

  Future<void> _pushSplitter() => EngineChannel.setGridSplitter(
        splitColumns: [_splitterColumn],
        mixColumns: [_mixerColumn],
        types: [_splitterType],
        stereo: [_splitterStereo],
        mode: [_splitterMode],
        mute: [_splitterMute],
        balances: [_splitterBalance],
        levelA: [_splitterLevelA],
        levelB: [_splitterLevelB],
        frequencies: [_splitterFrequency],
      );

  void _scheduleMixerPush() {
    if (_mixerPushTimer?.isActive ?? false) return;
    _mixerPushTimer = Timer(const Duration(milliseconds: 12), () {
      _mixerPushTimer = null;
      unawaited(_pushMixer());
    });
  }

  void _scheduleSplitterPush() {
    if (_splitterPushTimer?.isActive ?? false) return;
    _splitterPushTimer = Timer(const Duration(milliseconds: 12), () {
      _splitterPushTimer = null;
      unawaited(_pushSplitter());
    });
  }

  Future<void> setMixerLevel(int row, double value) async {
    if (row < 0 || row > 3) return;
    _mixerLevels[row] = value.clamp(0, 100).toDouble();
    _controlRevision.value++;
    if (_markEdited()) notifyListeners();
    _persistSession();
    _scheduleMixerPush();
  }

  Future<void> setMixerPan(int row, double value) async {
    if (row < 0 || row > 3) return;
    _mixerPans[row] = value.clamp(0, 100).toDouble();
    _controlRevision.value++;
    if (_markEdited()) notifyListeners();
    _persistSession();
    _scheduleMixerPush();
  }

  Future<void> setMixerSeparateB(int pair, bool value) async {
    if (pair < 0 || pair > 1) return;
    _mixerSeparateB[pair] = value;
    _markEdited();
    notifyListeners();
    _persistSession();
    await _pushMixer();
  }

  Future<void> setMixerPhaseB(int pair, bool value) async {
    if (pair < 0 || pair > 1) return;
    _mixerPhaseB[pair] = value;
    _markEdited();
    notifyListeners();
    _persistSession();
    await _pushMixer();
  }

  Future<void> setMixerMute(int pair, bool value) async {
    if (pair < 0 || pair > 1) return;
    _mixerMute[pair] = value;
    _markEdited();
    notifyListeners();
    _persistSession();
    await _pushMixer();
  }

  Future<void> setMixerOutputLevel(int pair, double value) async {
    if (pair < 0 || pair > 1) return;
    _mixerOutputLevels[pair] = value.clamp(0, 100).toDouble();
    _controlRevision.value++;
    if (_markEdited()) notifyListeners();
    _persistSession();
    _scheduleMixerPush();
  }

  Future<void> setSplitterColumn(int value) async {
    _splitterColumn = value.clamp(0, _mixerColumn - 1).toInt();
    _markEdited();
    notifyListeners();
    _persistSession();
    await _pushSplitter();
  }

  Future<void> setMixerColumn(int value) async {
    _mixerColumn = value.clamp(_splitterColumn + 1, 8).toInt();
    _markEdited();
    notifyListeners();
    _persistSession();
    await _pushSplitter();
  }

  Future<void> setSplitterType(int value) async {
    _splitterType = value.clamp(0, 2).toInt();
    _markEdited();
    notifyListeners();
    _persistSession();
    await _pushSplitter();
  }

  Future<void> setSplitterStereo(bool value) async {
    _splitterStereo = value;
    _markEdited();
    notifyListeners();
    _persistSession();
    await _pushSplitter();
  }

  Future<void> setSplitterMode(bool value) async {
    _splitterMode = value;
    _markEdited();
    notifyListeners();
    _persistSession();
    await _pushSplitter();
  }

  Future<void> setSplitterMute(bool value) async {
    _splitterMute = value;
    _markEdited();
    notifyListeners();
    _persistSession();
    await _pushSplitter();
  }

  Future<void> setSplitterBalance(double value) async {
    _splitterBalance = value.clamp(0, 100).toDouble();
    _controlRevision.value++;
    if (_markEdited()) notifyListeners();
    _persistSession();
    _scheduleSplitterPush();
  }

  Future<void> setSplitterLevelA(double value) async {
    _splitterLevelA = value.clamp(0, 100).toDouble();
    _controlRevision.value++;
    if (_markEdited()) notifyListeners();
    _persistSession();
    _scheduleSplitterPush();
  }

  Future<void> setSplitterLevelB(double value) async {
    _splitterLevelB = value.clamp(0, 100).toDouble();
    _controlRevision.value++;
    if (_markEdited()) notifyListeners();
    _persistSession();
    _scheduleSplitterPush();
  }

  Future<void> setSplitterFrequency(double value) async {
    _splitterFrequency = value.clamp(0, 100).toDouble();
    _controlRevision.value++;
    if (_markEdited()) notifyListeners();
    _persistSession();
    _scheduleSplitterPush();
  }

  // Must match ToneChain::Block in engine/src/dsp/chain.h exactly.
  // Routing stages are included so the later utility IDs stay aligned.
  static const List<String> nativeBlockOrder = [
    'input',
    'gate',
    'compressor',
    'compressor_vintage',
    'drive',
    'amp',
    'cab',
    'compressor_studio',
    'eq_parametric',
    'delay',
    'reverb',
    'compressor_vca',
    'compressor_tube',
    'compressor_digital',
    'gate_utility',
    'gate_adaptive',
    'gate_sidechain',
    'amp_edge',
    'amp_overdrive',
    'amp_lead',
    'cab_chime',
    'cab_american',
    'cab_british',
    'drive_gold',
    'drive_timmy',
    'drive_rat',
    'drive_vintage_fuzz',
    'drive_sustain_fuzz',
    'drive_clean_booster',
    'eq_dynamic',
    'eq_tonestack',
    'eq_vintage',
    'reverb_hall',
    'reverb_plate',
    'reverb_spring',
    'reverb_shimmer',
    'reverb_cloud',
    'reverb_bloom',
    'delay_warm',
    'delay_tape',
    'delay_dual',
    'delay_slap',
    'mod_chorus',
    'mod_flanger',
    'mod_phaser',
    'mod_tremolo',
    'mod_vibrato',
    'pitch_octave',
    'pitch_chromatic',
    'pitch_expression',
    'output',
    'route_split',
    'route_stereo',
    'route_parallel',
    'route_single',
    'route_send',
    'route_multi',
    'fx_loop',
    'send',
    'return',
    'sidechain',
    'volume',
    'gain',
    'phase_doctor',
    'blend',
    'doubler',
    'nam_amp',
    'cab_orange',
  ];

  int? _nativeBlockIndex(String block) {
    final nativeId = switch (block) {
      'input_1' || 'input_2' => 'input',
      'output_1' || 'output_2' => 'output',
      _ => block,
    };
    final index = nativeBlockOrder.indexOf(nativeId);
    return index < 0 ? null : index;
  }

  /// Maps the UI chain layout to native block indexes in signal order. Blocks
  /// the layout does not contain are appended so the engine still gets a full
  /// order; their bypass state keeps them silent.
  List<int> engineChainOrder([List<String?>? layout]) {
    final source = layout ?? _chainLayout;
    final order = <int>[];
    final seen = <int>{};
    for (final id in source) {
      if (id == null) continue;
      final index = _nativeBlockIndex(id);
      if (index != null && seen.add(index)) order.add(index);
    }
    for (var i = 0; i < nativeBlockOrder.length; i++) {
      if (seen.add(i)) order.add(i);
    }
    return order;
  }

  /// Native block IDs for the 4x8 grid, -1 for an empty slot.
  List<int> engineGridSlots() {
    final slots = List<int>.filled(16, -1);
    for (var i = 0; i < _chainLayout.length && i < slots.length; i++) {
      final id = _chainLayout[i];
      if (id == null) continue;
      final index = _nativeBlockIndex(id);
      if (index != null) slots[i] = index;
    }
    return slots;
  }

  /// Output route for each grid row: 0 for Out 1, 1 for Out 2.
  /// Defaults alternate by lane so pair-left/right channel wiring is not
  /// implied; stereo placement is controlled by the mixer pan.
  List<int> engineOutputRouting([List<String?>? layout]) {
    final source = layout ?? _chainLayout;
    final routes = <int>[0, 0];
    for (var row = 0; row < 2; row++) {
      for (var column = 0; column < 8; column++) {
        final index = row * 8 + column;
        if (index >= source.length) break;
        final id = source[index];
        if (id == 'output_1') {
          routes[row] = 0;
        } else if (id == 'output_2') {
          routes[row] = 1;
        }
      }
    }
    return routes;
  }

  bool _nativeBlockInLayout(int index) {
    for (final id in _chainLayout) {
      if (id != null && _nativeBlockIndex(id) == index) return true;
    }
    return false;
  }

  /// A native block only plays when its UI slot holds it and it is enabled.
  /// Removed blocks that stay appended in the engine order remain bypassed.
  bool _engineEnabled(String block) {
    final index = _nativeBlockIndex(block);
    if (index == null || !_nativeBlockInLayout(index)) return false;
    // Several UI endpoints can alias one native stage. Keep its bypass state
    // active when any matching block ID is enabled in the current chain.
    return nativeBlockIds.any(
      (id) => _nativeBlockIndex(id) == index && enabled(id),
    );
  }

  Future<void> _pushBypassStates({Iterable<String>? blocks}) {
    final map = <int, bool>{};
    for (final id in blocks ?? nativeBlockIds) {
      final index = _nativeBlockIndex(id);
      if (index == null) continue;
      map[index] = !_engineEnabled(id);
    }
    if (map.isEmpty) return Future.value();
    return EngineChannel.setBypassStates(
      blocks: map.keys.toList(growable: false),
      bypassed: map.values.toList(growable: false),
    );
  }

  Future<void> setEnabledBlocks(Iterable<String> blocks, bool value) async {
    var changed = false;
    for (final block in blocks) {
      if (!allVisibleBlockIds.contains(block)) continue;
      if (_enabled[block] == value) continue;
      _enabled[block] = value;
      changed = true;
    }
    if (!changed) return;
    _markEdited();
    notifyListeners();
    _persistSession();
    await _pushBypassStates(blocks: blocks);
  }

  Future<void> syncControls() async {
    final parameterIds = <int>[];
    final parameterValues = <double>[];
    for (final entry in _parameters.entries) {
      if (entry.key < 0 || entry.key >= parameterCount) continue;
      parameterIds.add(entry.key);
      parameterValues.add(entry.value);
    }
    final bypassBlocks = <int>[];
    final bypassStates = <bool>[];
    final seen = <int>{};
    for (final id in nativeBlockIds) {
      final index = _nativeBlockIndex(id);
      if (index == null || !seen.add(index)) continue;
      bypassBlocks.add(index);
      bypassStates.add(!_engineEnabled(id));
    }
    await EngineChannel.applyRigState(
      chainOrder: engineChainOrder(),
      gridSlots: engineGridSlots(),
      gridOutputs: engineOutputRouting(),
      mixerLevels: _mixerLevels,
      mixerPans: _mixerPans,
      mixerSeparateB: _mixerSeparateB,
      mixerPhaseB: _mixerPhaseB,
      mixerMute: _mixerMute,
      mixerOutputLevels: _mixerOutputLevels,
      splitColumns: [_splitterColumn],
      mixColumns: [_mixerColumn],
      splitterTypes: [_splitterType],
      splitterStereo: [_splitterStereo],
      splitterMode: [_splitterMode],
      splitterMute: [_splitterMute],
      splitterBalances: [_splitterBalance],
      splitterLevelA: [_splitterLevelA],
      splitterLevelB: [_splitterLevelB],
      splitterFrequencies: [_splitterFrequency],
      parameterIds: parameterIds,
      parameterValues: parameterValues,
      bypassBlocks: bypassBlocks,
      bypassed: bypassStates,
    );
  }

  Future<void> loadPresets() async {
    List<PresetSummary> saved = const [];
    try {
      saved = await _repository.list();
      final savedIds = saved.map((preset) => preset.id).toSet();
      // Seed the factory defaults into device storage the first time the app
      // runs. Failures are ignored so preview/test hosts still show them.
      for (final id in _builtinPresets.keys) {
        if (savedIds.contains(id)) continue;
        try {
          final preset = _builtinPresets[id]!;
          await _repository.save(
            id,
            _builtinPresetNameOverrides[id] ?? preset.name,
            preset.copyWith(
              name: _builtinPresetNameOverrides[id] ?? preset.name,
            ).toJson(),
          );
        } catch (_) {
          // Keep going; the in-memory fallback below still exposes defaults.
        }
      }
      saved = await _repository.list();
    } on MissingPluginException {
      // Keeps widget tests and non-Android preview hosts usable. The Android
      // application registers the repository methods in MainActivity.
      saved = const [];
    } catch (_) {
      saved = const [];
    }
    final savedIds = saved.map((preset) => preset.id).toSet();
    _presets = [
      for (final preset in builtinPresetSummaries)
        if (!savedIds.contains(preset.id)) preset,
      ...saved,
    ]..sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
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
      chainLayout: List<String?>.from(_chainLayout),
      scenes: List<PresetScene?>.from(_scenes),
      stompAssignments: [
        for (final ids in _stompAssignments) List<String>.from(ids),
      ],
      activeScene: _activeScene,
      mixerLevels: List<double>.from(_mixerLevels),
      mixerPans: List<double>.from(_mixerPans),
      mixerSeparateB: List<bool>.from(_mixerSeparateB),
      mixerPhaseB: List<bool>.from(_mixerPhaseB),
      mixerMute: List<bool>.from(_mixerMute),
      mixerOutputLevels: List<double>.from(_mixerOutputLevels),
      splitterColumn: _splitterColumn,
      mixerColumn: _mixerColumn,
      splitterType: _splitterType,
      splitterStereo: _splitterStereo,
      splitterMode: _splitterMode,
      splitterMute: _splitterMute,
      splitterBalance: _splitterBalance,
      splitterLevelA: _splitterLevelA,
      splitterLevelB: _splitterLevelB,
      splitterFrequency: _splitterFrequency,
      cabMicTypes: {
        for (final entry in _cabMicTypes.entries)
          entry.key: List<int>.from(entry.value),
      },
      aiPedals: Map<String, GeneratedPedal>.from(_aiPedals),
    );
  }

  Future<void> saveCurrentPreset(
    String name, {
    List<String?>? chainLayout,
    List<PresetScene?>? scenes,
    List<List<String>>? stompAssignments,
    int? activeScene,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 80) {
      throw ArgumentError('Preset name must be between 1 and 80 characters.');
    }
    updateRigState(
      chainLayout: chainLayout,
      scenes: scenes,
      stompAssignments: stompAssignments,
      activeScene: activeScene,
    );
    final id = _currentPresetId ??
        'preset_${DateTime.now().microsecondsSinceEpoch}';
    final snapshot = _currentSnapshot(trimmed);
    await _repository.save(id, trimmed, snapshot.toJson());
    _currentPresetId = id;
    _currentPresetName = trimmed;
    _captureEditBaseline();
    await _rememberLastPreset(id);
    _persistSession();
    await loadPresets();
  }

  Future<void> createPreset(
    String name, {
    List<String?>? chainLayout,
    List<PresetScene?>? scenes,
    List<List<String>>? stompAssignments,
    int? activeScene,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 80) {
      throw ArgumentError('Preset name must be between 1 and 80 characters.');
    }
    updateRigState(
      chainLayout: chainLayout,
      scenes: scenes,
      stompAssignments: stompAssignments,
      activeScene: activeScene,
    );
    final id = 'preset_${DateTime.now().microsecondsSinceEpoch}';
    final snapshot = _currentSnapshot(trimmed);
    await _repository.save(id, trimmed, snapshot.toJson());
    _currentPresetId = id;
    _currentPresetName = trimmed;
    _captureEditBaseline();
    await _rememberLastPreset(id);
    _persistSession();
    await loadPresets();
  }

  Map<int, double> captureParameterState() => Map.unmodifiable(_parameters);

  Map<String, bool> captureEnabledState() => {
        for (final id in nativeBlockIds) id: enabled(id),
      };

  /// Loads the saved and built-in presets as full snapshots.
  Future<List<TonePreset>> loadPresetSamples() async {
    final summaries = List<PresetSummary>.from(_presets);
    if (summaries.isEmpty) summaries.addAll(builtinPresetSummaries);
    final samples = <TonePreset>[];
    for (final summary in summaries) {
      try {
        final builtin = _builtinPresets[summary.id];
        samples.add(
          builtin ?? TonePreset.fromJson(await _repository.load(summary.id)),
        );
      } catch (_) {
        // Skip a preset that cannot be read.
      }
    }
    return samples;
  }

  Future<void> applyState({
    required Map<int, double> parameters,
    required Map<String, bool> enabledStates,
    Map<String, GeneratedPedal>? aiPedals,
  }) async {
    final normalizedParameters = <int, double>{};
    for (final entry in parameters.entries) {
      if (entry.key < 0 ||
          entry.key >= parameterCount ||
          !entry.value.isFinite) {
        continue;
      }
      normalizedParameters[entry.key] =
          entry.value.clamp(0, 100).toDouble();
    }
    _parameters
      ..clear()
      ..addAll(_defaultParameters)
      ..addAll(normalizedParameters);

    final nextEnabled = <String, bool>{
      for (final id in nativeBlockIds) id: enabledStates[id] ?? enabled(id),
    };
    _enabled.addAll(_normalizeGateSelection(nextEnabled));
    if (aiPedals != null) {
      _aiPedals
        ..clear()
        ..addAll(aiPedals);
      _presetRigRevision++;
    }
    notifyListeners();
    try {
      await syncControls();
    } finally {
      // Scene recall is a state change just like preset loading. Persist after
      // the recalled values have been applied so relaunch restores this scene.
      _persistSession();
    }
  }

  Future<void> loadPreset(String id) async {
    late TonePreset preset;
    if (_builtinPresets.containsKey(id) &&
        !_deletedBuiltinPresetIds.contains(id)) {
      // Built-in presets are immutable templates: always take their rig
      // content from the bundled definition so a stale or name-only saved
      // copy can never replace the chain, parameters, and routing. Only the
      // persisted name (from a rename) is honored.
      final base = _builtinPresets[id]!;
      String? persistedName;
      try {
        final raw = await _repository.load(id);
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['name'] is String) {
          final candidate = (decoded['name'] as String).trim();
          if (candidate.isNotEmpty) persistedName = candidate;
        }
      } catch (_) {
        // Fall back to the in-memory override or the bundled name.
      }
      final resolvedName = persistedName ?? _builtinPresetNameOverrides[id];
      preset = resolvedName == null
          ? base
          : base.copyWith(name: resolvedName);
    } else {
      final raw = await _repository.load(id);
      preset = TonePreset.fromJson(raw);
    }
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
    _chainLayout = List<String?>.from(preset.chainLayout ?? defaultChainLayout);
    _scenes = List<PresetScene?>.from(
      preset.scenes ?? List<PresetScene?>.filled(8, null),
    );
    _stompAssignments = [
      for (final ids in preset.stompAssignments ?? defaultStompAssignments)
        List<String>.from(ids),
    ];
    _activeScene = preset.activeScene ?? 0;
    _mixerLevels = List<double>.from(preset.mixerLevels ?? _defaultMixerLevels);
    _mixerPans = List<double>.from(preset.mixerPans ?? _defaultMixerPans);
    _mixerSeparateB = List<bool>.from(
      preset.mixerSeparateB ?? _defaultMixerSeparateB,
    );
    _mixerPhaseB = List<bool>.from(
      preset.mixerPhaseB ?? _defaultMixerPhaseB,
    );
    _mixerMute = List<bool>.from(preset.mixerMute ?? _defaultMixerMute);
    _mixerOutputLevels = List<double>.from(
      preset.mixerOutputLevels ?? _defaultMixerOutputLevels,
    );
    _applySplitterFromPreset(preset);
    _setCabMicTypes(preset.cabMicTypes);
    _aiPedals
      ..clear()
      ..addAll(preset.aiPedals ?? const {});
    await _applyPresetMemory(id);
    _presetRigRevision++;
    _currentPresetId = id;
    _currentPresetName = preset.name;
    _captureEditBaseline();
    await _rememberLastPreset(id);
    _persistSession();
    await syncControls();
    notifyListeners();
  }

  Future<void> loadEmptyPreset() async {
    _parameters
      ..clear()
      ..addAll(_defaultParameters);
    for (final block in nativeBlockIds) {
      _enabled[block] = _defaultEnabledForPresetBlock(block);
    }
    for (final id in allVisibleBlockIds) {
      _enabled.putIfAbsent(id, () => true);
    }
    _enabled.addAll(_normalizeGateSelection({
      for (final id in _gateBlockIds) id: true,
    }));
    _chainLayout = List<String?>.from(defaultChainLayout);
    _scenes = List<PresetScene?>.filled(8, null);
    _stompAssignments = [
      for (final ids in defaultStompAssignments) List<String>.from(ids),
    ];
    _activeScene = 0;
    _mixerLevels = List<double>.from(_defaultMixerLevels);
    _mixerPans = List<double>.from(_defaultMixerPans);
    _mixerSeparateB = List<bool>.from(_defaultMixerSeparateB);
    _mixerPhaseB = List<bool>.from(_defaultMixerPhaseB);
    _mixerMute = List<bool>.from(_defaultMixerMute);
    _mixerOutputLevels = List<double>.from(_defaultMixerOutputLevels);
    _resetSplitterDefaults();
    _cabMicTypes.clear();
    _aiPedals.clear();
    _presetRigRevision++;
    _currentPresetId = null;
    _currentPresetName = null;
    _captureEditBaseline();
    _persistSession();
    await syncControls();
    notifyListeners();
  }

  Future<void> renamePreset(String id, String name) async {
    if (_builtinPresets.containsKey(id)) {
      final trimmed = name.trim();
      if (trimmed.isEmpty || trimmed.length > 80) {
        throw ArgumentError('Preset name must be between 1 and 80 characters.');
      }
      try {
        await _repository.rename(id, trimmed);
      } catch (_) {
        _builtinPresetNameOverrides[id] = trimmed;
      }
      if (_currentPresetId == id) {
        _currentPresetName = trimmed;
        _persistSession();
      }
      await loadPresets();
      return;
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 80) {
      throw ArgumentError('Preset name must be between 1 and 80 characters.');
    }
    await _repository.rename(id, trimmed);
    if (_currentPresetId == id) {
      _currentPresetName = trimmed;
      _persistSession();
    }
    await loadPresets();
  }

  /// Restores a factory preset to its bundled settings. This clears edits,
  /// scenes, stomp setup, and any renamed copy saved for the preset.
  Future<void> resetBuiltinPreset(String id) async {
    if (!_builtinPresets.containsKey(id)) {
      throw ArgumentError('Only factory presets can be reset.');
    }
    final base = _builtinPresets[id]!;
    _builtinPresetNameOverrides.remove(id);
    _deletedBuiltinPresetIds.remove(id);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_presetMemoryPrefix$id');
    } catch (_) {
      // Preset memory is optional in tests and preview hosts.
    }
    try {
      await _repository.save(id, base.name, base.toJson());
    } catch (_) {
      // The bundled template still restores the live rig without storage.
    }
    if (_currentPresetId == id) {
      await loadPreset(id);
    } else {
      await loadPresets();
    }
  }

  Future<void> deletePreset(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_presetMemoryPrefix$id');
    } catch (_) {
      // No stored memory to remove.
    }
    if (_builtinPresets.containsKey(id)) {
      try {
        await _repository.delete(id);
      } catch (_) {
        _deletedBuiltinPresetIds.add(id);
      }
      if (_currentPresetId == id) {
        _currentPresetId = null;
        _currentPresetName = null;
        _captureEditBaseline();
        _persistSession();
      }
      await loadPresets();
      return;
    }
    await _repository.delete(id);
    if (_currentPresetId == id) {
      _currentPresetId = null;
      _currentPresetName = null;
      _captureEditBaseline();
      _persistSession();
    }
    await loadPresets();
  }

  Future<bool> importPreset() async {
    final raw = await _repository.importFile();
    if (raw == null) return false;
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
      chainLayout: imported.chainLayout ?? List<String?>.from(defaultChainLayout),
      scenes: imported.scenes ?? List<PresetScene?>.filled(8, null),
      stompAssignments: imported.stompAssignments ??
          [
            for (final ids in defaultStompAssignments) List<String>.from(ids),
          ],
      activeScene: imported.activeScene ?? 0,
      mixerLevels: imported.mixerLevels,
      mixerPans: imported.mixerPans,
      mixerSeparateB: imported.mixerSeparateB,
      mixerPhaseB: imported.mixerPhaseB,
      mixerMute: imported.mixerMute,
      mixerOutputLevels: imported.mixerOutputLevels,
      splitterColumn: imported.splitterColumn,
      mixerColumn: imported.mixerColumn,
      splitterType: imported.splitterType,
      splitterStereo: imported.splitterStereo,
      splitterMode: imported.splitterMode,
      splitterMute: imported.splitterMute,
      splitterBalance: imported.splitterBalance,
      splitterLevelA: imported.splitterLevelA,
      splitterLevelB: imported.splitterLevelB,
      splitterFrequency: imported.splitterFrequency,
      cabMicTypes: imported.cabMicTypes,
      aiPedals: imported.aiPedals,
    );
    await _repository.save(id, imported.name, normalized.toJson());
    await loadPresets();
    return true;
  }

  Future<void> exportPreset(String id) async {
    final raw = await _repository.load(id);
    final summary = _presets.firstWhere((preset) => preset.id == id);
    await _repository.exportFile(
      '${_shareFileStem(summary.name, 'Tone-Conquest-preset')}.json',
      raw,
    );
  }

  Future<void> sharePreset(String id) async {
    final raw = await _repository.load(id);
    final summary = _presets.firstWhere((preset) => preset.id == id);
    await _repository.share(summary.name, raw);
  }

  /// Serializes the current rig, including scenes and routing, as preset JSON.
  String currentRigJson() {
    final stored = _currentPresetName?.trim();
    final name = stored == null || stored.isEmpty ? 'My Rig' : stored;
    return _currentSnapshot(name).toJson();
  }

  Future<void> exportCurrentRig() async {
    final raw = currentRigJson();
    final name = _currentPresetName?.trim();
    await _repository.exportFile(
      '${_shareFileStem(name, 'Tone-Conquest-rig')}.json',
      raw,
    );
  }

  Future<void> shareCurrentRig() async {
    final raw = currentRigJson();
    final name = _currentPresetName?.trim();
    await _repository.share(
      name == null || name.isEmpty ? 'My Rig' : name,
      raw,
    );
  }

  Map<String, Object?> _sceneSharePayload(int index) {
    if (index < 0 || index >= _scenes.length || _scenes[index] == null) {
      throw StateError('Save this scene before exporting it.');
    }
    final scene = _scenes[index]!;
    final customName = scene.name.trim();
    final name = customName.isEmpty
        ? 'Scene ${String.fromCharCode(65 + index)}'
        : customName;
    return {
      'type': 'toneconquest-scene',
      'schemaVersion': 1,
      'name': name,
      if (_currentPresetName != null) 'presetName': _currentPresetName,
      'scene': scene.toJson(),
    };
  }

  /// Exports one saved scene as a portable JSON file.
  Future<void> exportScene(int index) async {
    final payload = _sceneSharePayload(index);
    final name = payload['name'] as String;
    await _repository.exportFile(
      '${_shareFileStem(name, 'Tone-Conquest-scene')}.json',
      jsonEncode(payload),
    );
  }

  /// Shares one saved scene as a portable JSON file.
  Future<void> shareScene(int index) async {
    final payload = _sceneSharePayload(index);
    await _repository.share(payload['name'] as String, jsonEncode(payload));
  }

  /// Imports a scene file into the active slot (or [slot]) and recalls it.
  Future<bool> importScene({int? slot}) async {
    final raw = await _repository.importFile();
    if (raw == null) return false;
    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['type'] != 'toneconquest-scene') {
      throw const FormatException('Select a Tone Conquest scene file.');
    }
    final sceneJson = decoded['scene'];
    if (sceneJson is! Map) {
      throw const FormatException('The scene file is missing its scene data.');
    }
    final parsed = PresetScene.fromJson(
      Map<Object?, Object?>.from(sceneJson),
    );
    if (parsed.parameters.isEmpty && parsed.enabled.isEmpty) {
      throw const FormatException('The scene file has no saved rig state.');
    }
    final envelopeName =
        decoded['name'] is String ? (decoded['name'] as String).trim() : '';
    final sceneName = parsed.name.trim().isNotEmpty
        ? parsed.name.trim()
        : envelopeName;
    final imported = PresetScene(
      parameters: {..._defaultParameters, ...parsed.parameters},
      enabled: _normalizeGateSelection({
        for (final block in nativeBlockIds)
          block: parsed.enabled[block] ??
              _defaultEnabledForPresetBlock(block),
      }),
      name: sceneName.length > 80 ? sceneName.substring(0, 80) : sceneName,
      color: parsed.color,
      aiPedals: parsed.aiPedals,
    );
    final target = (slot ?? _activeScene).clamp(0, 7);
    final scenes = List<PresetScene?>.from(_scenes);
    while (scenes.length < 8) {
      scenes.add(null);
    }
    scenes[target] = imported;
    updateRigState(scenes: scenes, activeScene: target);
    await applyState(
      parameters: imported.parameters,
      enabledStates: imported.enabled,
      aiPedals: imported.aiPedals,
    );
    return true;
  }

  Future<void> _refreshPeak() async {
    if (_meterReadPending || !isRunning) return;
    _meterReadPending = true;
    try {
      final cpuFuture = EngineChannel.cpuLoadPercent();
      final memoryFuture = EngineChannel.memoryUsagePercent();
      _peak = (await EngineChannel.takePeakLevel()).clamp(0, 1).toDouble();
      _inputPeak = (await EngineChannel.takeInputPeakLevel()).clamp(0, 1).toDouble();
      _feedbackLevel =
          (await EngineChannel.takeFeedbackLevel()).clamp(0, 1).toDouble();
      _studioGainReductionDb =
          (await EngineChannel.takeStudioGainReductionDb()).clamp(0, 24).toDouble();
      _opticalGainReductionDb =
          (await EngineChannel.takeOpticalGainReductionDb()).clamp(0, 24).toDouble();
      _vintageGainReductionDb =
          (await EngineChannel.takeVintageGainReductionDb()).clamp(0, 24).toDouble();
      _vcaGainReductionDb =
          (await EngineChannel.takeVcaGainReductionDb()).clamp(0, 24).toDouble();
      _tubeGainReductionDb =
          (await EngineChannel.takeTubeGainReductionDb()).clamp(0, 24).toDouble();
      _digitalGainReductionDb =
          (await EngineChannel.takeDigitalGainReductionDb()).clamp(0, 24).toDouble();
      _gateGainReductionDb =
          (await EngineChannel.gateGainReductionDb()).clamp(0, 80).toDouble();
      if (_recording) {
        _recordingFrames = await EngineChannel.recordingFrames();
      }
      if (_backingTrackLoaded) {
        _backingTrackPosition = await EngineChannel.backingTrackPositionFrames();
        _backingTrackPlaying = await EngineChannel.backingTrackPlaying();
      }
      _cpuLoad = await cpuFuture;
      _memoryUsage = await memoryFuture;
      _meterRevision.value++;
    } finally {
      _meterReadPending = false;
    }
  }

  Future<void> setSafetyLimiter(bool enabled) async {
    _safetyLimiterEnabled = enabled;
    await EngineChannel.setSafetyLimiter(enabled);
    notifyListeners();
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
    _midi.removeMessageListener(_onMidiLearnMessage);
    _midi.dispose();
    _meterTimer?.cancel();
    _mixerPushTimer?.cancel();
    _splitterPushTimer?.cancel();
    _sessionPersistTimer?.cancel();
    if (_sessionPersistPending) _flushSession();
    _meterRevision.dispose();
    _controlRevision.dispose();
    super.dispose();
  }
}
