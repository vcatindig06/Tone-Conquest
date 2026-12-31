import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'brand.dart';
import 'ai_pedal_maker.dart';
import 'block_art.dart';
import 'engine.dart';
import 'name_prompt_dialog.dart';

import 'presets.dart';
import 'routing_stage.dart';
import 'tap_tempo.dart';
import 'tone_knob.dart';

const Color _rigPanel = Color(0xFF0A1019);
const Color _rigCard = Color(0xFF111B28);
const Color _rigDock = Color(0xFF151C27);
const Color _rigText = Color(0xFFE2E8F0);
const Color _rigMuted = Color(0xFFA7B5C7);
const Color _rigCyan = toneConquestOrange;
const Color _rigTeal = Color(0xFF50ACB8);

enum RigMode { preset, scene, stomp }

class _RigHistoryEntry {
  const _RigHistoryEntry({
    required this.mode,
    required this.chain,
    required this.scenes,
    required this.stompAssignments,
    required this.activeScene,
  });
  final RigMode mode;
  final List<String?> chain;
  final List<PresetScene?> scenes;
  final List<List<String>> stompAssignments;
  final int activeScene;
}

class _FxFamily {
  const _FxFamily(this.name, this.icon);

  final String name;
  final IconData icon;
}

class _RigBlock {
  const _RigBlock({
    required this.id,
    required this.name,
    required this.family,
    required this.icon,
    this.model = '',
    this.nativeStage,
    this.parameterIds = const [],
    this.labels = const [],
    this.sourceId,
    this.aiPedal,
  });

  final String id;
  final String name;
  final String family;
  final IconData icon;
  final String model;
  final int? nativeStage;
  final List<int> parameterIds;
  final List<String> labels;

  /// AI pedal that overrides the block name and art on the rig.
  final GeneratedPedal? aiPedal;

  /// Local NAM capture file id when this block represents an uploaded NAM.
  final String? sourceId;

  bool get isNative => nativeStage != null;
  bool get hasBypass => nativeStage != null;
}

/// One rig parameter choice shown in the MIDI Learn picker.
class ToneParameterChoice {
  const ToneParameterChoice({
    required this.id,
    required this.label,
    required this.blockName,
    required this.family,
  });

  final int id;
  final String label;
  final String blockName;
  final String family;

  String get displayLabel => '$family · $blockName · $label';
}

/// Returns each native rig parameter once with its block and category name.
List<ToneParameterChoice> toneRigParameterChoices() {
  final seen = <int>{};
  final result = <ToneParameterChoice>[];
  void addBlock(_RigBlock block, String family) {
    for (var i = 0; i < block.parameterIds.length && i < block.labels.length; i++) {
      final id = block.parameterIds[i];
      if (id < 0 || id >= ToneController.parameterCount || !seen.add(id)) {
        continue;
      }
      result.add(
        ToneParameterChoice(
          id: id,
          label: block.labels[i],
          blockName: block.name,
          family: family,
        ),
      );
    }
  }

  for (final entry in _fxCatalog.entries) {
    if (entry.key == 'NAM') continue;
    for (final block in entry.value) {
      addBlock(block, entry.key);
    }
  }
  addBlock(_namAmpBlock, 'NAM');
  return result;
}

/// Read-only catalog entry shown in the Library AMP and CAB tabs.
class ToneLibraryBlock {
  const ToneLibraryBlock({
    required this.id,
    required this.name,
    required this.model,
    required this.family,
  });

  final String id;
  final String name;
  final String model;
  final String family;
}

List<ToneLibraryBlock> toneLibraryAmpModels() => [
  for (final block in _fxCatalog['Amp'] ?? const <_RigBlock>[])
    ToneLibraryBlock(
      id: block.id,
      name: block.name,
      model: block.model,
      family: block.family,
    ),
];

List<ToneLibraryBlock> toneLibraryCabModels() => [
  for (final block in _fxCatalog['Cab'] ?? const <_RigBlock>[])
    ToneLibraryBlock(
      id: block.id,
      name: block.name,
      model: block.model,
      family: block.family,
    ),
];

const List<_FxFamily> _fxFamilies = [
  _FxFamily('WAH', Icons.tune_rounded),
  _FxFamily('Dynamics', Icons.compress_rounded),
  _FxFamily('Amp', Icons.speaker_rounded),
  _FxFamily('Cab', Icons.speaker_group_rounded),
  _FxFamily('EQ', Icons.graphic_eq_rounded),
  _FxFamily('Drive', Icons.bolt_rounded),
  _FxFamily('Reverb', Icons.water_drop_outlined),
  _FxFamily('Delay', Icons.av_timer_rounded),
  _FxFamily('Modulation', Icons.waves_rounded),
  _FxFamily('Pitch', Icons.swap_horiz_rounded),
  _FxFamily('Custom', Icons.auto_awesome_rounded),
  _FxFamily('NAM', Icons.graphic_eq_rounded),
  _FxFamily('Utility', Icons.tune_rounded),
];

// Legacy chain sentinel: retained for saved-preset compatibility and slot
// alignment, but intentionally excluded from the user-facing FX catalogue.
const _RigBlock _inputBlock = _RigBlock(
  id: 'input',
  name: 'Input',
  family: 'Routing',
  icon: Icons.input_rounded,
  model: 'Input trim',
  nativeStage: 0,
  parameterIds: [0],
  labels: ['Gain'],
);
const _RigBlock _input1Block = _RigBlock(
  id: 'input_1',
  name: 'In 1',
  family: 'Routing',
  icon: Icons.input_rounded,
  model: 'Input 1',
  nativeStage: 0,
  parameterIds: [0, 382, 383, 384],
  labels: ['Gain', 'HPF', 'Phase', 'Pan'],
);
const _RigBlock _input2Block = _RigBlock(
  id: 'input_2',
  name: 'In 2',
  family: 'Routing',
  icon: Icons.input_rounded,
  model: 'Input 2',
  nativeStage: 0,
  parameterIds: [0, 382, 383, 384],
  labels: ['Gain', 'HPF', 'Phase', 'Pan'],
);
const _RigBlock _output1Block = _RigBlock(
  id: 'output_1',
  name: 'Out 1',
  family: 'Routing',
  icon: Icons.call_made_rounded,
  model: 'Output 1',
  nativeStage: 50,
  parameterIds: [382, 385, 386, 387],
  labels: ['Level', 'Pan', 'Phase', 'Delay'],
);
const _RigBlock _output2Block = _RigBlock(
  id: 'output_2',
  name: 'Out 2',
  family: 'Routing',
  icon: Icons.call_made_rounded,
  model: 'Output 2',
  nativeStage: 50,
  parameterIds: [382, 385, 386, 387],
  labels: ['Level', 'Pan', 'Phase', 'Delay'],
);
const _RigBlock _gateBlock = _RigBlock(
  id: 'gate',
  name: 'Decimator Gate',
  family: 'Dynamics',
  icon: Icons.shield_outlined,
  model: 'ISP Technologies Decimator',
  nativeStage: 1,
  parameterIds: [1, 85, 86, 87, 88],
  labels: ['Threshold', 'Attack', 'Hold', 'Release', 'Depth'],
);
const _RigBlock _utilityGateBlock = _RigBlock(
  id: 'gate_utility',
  name: 'NS-2 Gate',
  family: 'Dynamics',
  icon: Icons.shield_outlined,
  model: 'BOSS NS-2 Noise Suppressor',
  nativeStage: 14,
  parameterIds: [66, 67, 68, 69, 70, 71],
  labels: ['Threshold', 'Attack', 'Decay', 'Release', 'Floor', 'Softness'],
);
const _RigBlock _adaptiveGateBlock = _RigBlock(
  id: 'gate_adaptive',
  name: 'Sentry Gate',
  family: 'Dynamics',
  icon: Icons.shield_outlined,
  model: 'TC Electronic Sentry Noise Gate',
  nativeStage: 15,
  parameterIds: [73, 77, 74, 72, 75, 76],
  labels: ['Sensitivity', 'Noise Learn', 'Adapt Speed', 'Threshold', 'Hold', 'Release'],
);
const _RigBlock _sidechainGateBlock = _RigBlock(
  id: 'gate_sidechain',
  name: 'Zuul Gate',
  family: 'Dynamics',
  icon: Icons.shield_outlined,
  model: 'Fortin Zuul Noise Gate',
  nativeStage: 16,
  parameterIds: [78, 79, 80, 81, 82, 83],
  labels: ['Threshold', 'Sidechain Source', 'Detector', 'Sidechain Filter', 'Attack', 'Release'],
);
const _RigBlock _compressorBlock = _RigBlock(
  id: 'compressor',
  name: 'Diamond Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'Diamond Compressor CPR-1',
  nativeStage: 2,
  parameterIds: [2, 3, 4, 5, 6, 7],
  labels: ['Sensitivity', 'Recovery', 'Memory', 'HPF', 'Output Trim', 'Parallel'],
);
const _RigBlock _vintageCompressorBlock = _RigBlock(
  id: 'compressor_vintage',
  name: 'Dyna Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'MXR Dyna Comp',
  nativeStage: 3,
  parameterIds: [34, 35, 36, 37, 38, 39],
  labels: ['Sustain', 'Pick Attack', 'Tone', 'Color', 'Level', 'Blend'],
);
const _RigBlock _vcaCompressorBlock = _RigBlock(
  id: 'compressor_vca',
  name: 'M76 Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'MXR M76 Studio Compressor',
  nativeStage: 11,
  parameterIds: [46, 47, 48, 49, 50, 51],
  labels: ['Clamp', 'Punch', 'Snap', 'Max Reduction', 'Detector HPF', 'Output'],
);
const _RigBlock _tubeCompressorBlock = _RigBlock(
  id: 'compressor_tube',
  name: 'PC-2A Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'Effectrode PC-2A Tube Compressor',
  nativeStage: 12,
  parameterIds: [52, 53, 54, 55, 56, 57],
  labels: ['Input Drive', 'Bias', 'Density', 'Bloom', 'Harmonics', 'Output'],
);
const _RigBlock _digitalCompressorBlock = _RigBlock(
  id: 'compressor_digital',
  name: 'Atlas Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'Source Audio Atlas Compressor',
  nativeStage: 13,
  parameterIds: [58, 59, 60, 61, 62, 63, 64, 65],
  labels: ['Reduction', 'Response', 'Return', 'Ahead', 'Hold', 'Detector', 'Transient Keep', 'Output Guard'],
);
const _RigBlock _driveBlock = _RigBlock(
  id: 'drive',
  name: 'TS808 Drive',
  family: 'Drive',
  icon: Icons.bolt_rounded,
  model: 'Ibanez Tube Screamer TS808',
  nativeStage: 4,
  parameterIds: [8, 9, 10, 134],
  labels: ['Drive', 'Tone', 'Level', 'Mid Push'],
);
const _RigBlock _ampBlock = _RigBlock(
  id: 'amp',
  name: 'Twin Reverb',
  family: 'Amp',
  icon: Icons.speaker_rounded,
  model: 'Fender Twin Reverb',
  nativeStage: 5,
  parameterIds: [11, 12, 13, 14, 15, 89, 16],
  labels: ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Bright', 'Master'],
);
const _RigBlock _namAmpBlock = _RigBlock(
  id: 'nam_amp',
  name: 'NAM Capture',
  family: 'NAM',
  icon: Icons.graphic_eq_rounded,
  model: 'Neural Amp Modeler capture',
  nativeStage: 66,
  parameterIds: [394, 395, 396, 397, 398, 399, 400],
  labels: ['Gain', 'Bass', 'Mid', 'Treble', 'HPF', 'LPF', 'Volume'],
);

/// Builds a FX catalog entry for an uploaded NAM capture.
_RigBlock _namCaptureBlock(NamModelSummary model) => _RigBlock(
      id: 'nam_amp',
      name: model.name,
      family: 'NAM',
      icon: Icons.graphic_eq_rounded,
      model: model.name,
      nativeStage: 66,
      parameterIds: _namAmpBlock.parameterIds,
      labels: _namAmpBlock.labels,
      sourceId: model.id,
    );
const _RigBlock _chimeCabBlock = _RigBlock(
  id: 'cab_chime',
  name: 'Vox AC30 2x12',
  family: 'Cab',
  icon: Icons.speaker_group_rounded,
  model: 'Vox AC30 2x12',
  nativeStage: 20,
  parameterIds: [95, 96, 99, 17, 100, 101, 102, 103, 104, 105, 106, 107],
  labels: ['HPF', 'LPF', 'Room', 'Output', 'Mic1 Position', 'Mic1 Proximity', 'Mic1 Level', 'Mic1 Pan', 'Mic2 Position', 'Mic2 Proximity', 'Mic2 Level', 'Mic2 Pan'],
);
const _RigBlock _americanCabBlock = _RigBlock(
  id: 'cab_american',
  name: 'Fender Deluxe 1x12',
  family: 'Cab',
  icon: Icons.speaker_group_rounded,
  model: 'Fender Deluxe 1x12',
  nativeStage: 21,
  parameterIds: [108, 109, 112, 17, 113, 114, 115, 116, 117, 118, 119, 120],
  labels: ['HPF', 'LPF', 'Room', 'Output', 'Mic1 Position', 'Mic1 Proximity', 'Mic1 Level', 'Mic1 Pan', 'Mic2 Position', 'Mic2 Proximity', 'Mic2 Level', 'Mic2 Pan'],
);
const _RigBlock _britishCabBlock = _RigBlock(
  id: 'cab_british',
  name: 'Marshall 1960 4x12',
  family: 'Cab',
  icon: Icons.speaker_group_rounded,
  model: 'Marshall 1960 4x12',
  nativeStage: 22,
  parameterIds: [121, 122, 125, 17, 126, 127, 128, 129, 130, 131, 132, 133],
  labels: ['HPF', 'LPF', 'Room', 'Output', 'Mic1 Position', 'Mic1 Proximity', 'Mic1 Level', 'Mic1 Pan', 'Mic2 Position', 'Mic2 Proximity', 'Mic2 Level', 'Mic2 Pan'],
);
const _RigBlock _orangeCabBlock = _RigBlock(
  id: 'cab_orange',
  name: 'Orange PPC212V 2x12',
  family: 'Cab',
  icon: Icons.speaker_group_rounded,
  model: 'Orange PPC212V 2x12 Neo Creamback',
  nativeStage: 67,
  parameterIds: [401, 402, 405, 17, 406, 407, 408, 409, 410, 411, 412, 413],
  labels: ['HPF', 'LPF', 'Room', 'Output', 'Mic1 Position', 'Mic1 Proximity', 'Mic1 Level', 'Mic1 Pan', 'Mic2 Position', 'Mic2 Proximity', 'Mic2 Level', 'Mic2 Pan'],
);
const _RigBlock _studioCompressorBlock = _RigBlock(
  id: 'compressor_studio',
  name: 'Empress Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'Empress Effects Compressor MkII',
  nativeStage: 7,
  parameterIds: [40, 41, 42, 43, 44, 45, 84],
  labels: ['Threshold', 'Ratio', 'Attack', 'Release', 'Knee', 'Makeup Gain', 'Sidechain HPF'],
);
const _RigBlock _parametricEqBlock = _RigBlock(
  id: 'eq_parametric',
  name: 'Source Audio EQ2',
  family: 'EQ',
  icon: Icons.graphic_eq_rounded,
  model: 'Source Audio EQ2 Programmable Equalizer',
  nativeStage: 8,
  parameterIds: [164,165,166,167,168,169,170,171,172,173,174,175,176,177,178,179,180,181,182,183,184,185,186,187,188,189,190,191,192,193,194,195,196,197,198,199,200,201,202,203,204],
  labels: ['Band 1 Type','Band 1 Freq','Band 1 Gain','Band 1 Q','Band 1 Bypass','Band 2 Type','Band 2 Freq','Band 2 Gain','Band 2 Q','Band 2 Bypass','Band 3 Type','Band 3 Freq','Band 3 Gain','Band 3 Q','Band 3 Bypass','Band 4 Type','Band 4 Freq','Band 4 Gain','Band 4 Q','Band 4 Bypass','Band 5 Type','Band 5 Freq','Band 5 Gain','Band 5 Q','Band 5 Bypass','Band 6 Type','Band 6 Freq','Band 6 Gain','Band 6 Q','Band 6 Bypass','Band 7 Type','Band 7 Freq','Band 7 Gain','Band 7 Q','Band 7 Bypass','Band 8 Type','Band 8 Freq','Band 8 Gain','Band 8 Q','Band 8 Bypass','Output'],
);
const _RigBlock _dynamicEqBlock = _RigBlock(
  id: 'eq_dynamic',
  name: 'M-EQ Driver',
  family: 'EQ',
  icon: Icons.graphic_eq_rounded,
  model: 'Origin Effects M-EQ Driver',
  nativeStage: 29,
  parameterIds: [205,206,207,208,209,210,211,212],
  labels: ['Frequency','Gain','Q','Threshold','Dynamic Range','Attack','Release','Output'],
);
const _RigBlock _toneStackEqBlock = _RigBlock(
  id: 'eq_tonestack',
  name: 'Enieqma',
  family: 'EQ',
  icon: Icons.graphic_eq_rounded,
  model: 'GFI System Enieqma',
  nativeStage: 30,
  parameterIds: [213,214,215,216,217,218],
  labels: ['Bass','Mid','Treble','Presence','Depth','Output'],
);
const _RigBlock _vintageEqBlock = _RigBlock(
  id: 'eq_vintage',
  name: 'EQDELUXE',
  family: 'EQ',
  icon: Icons.graphic_eq_rounded,
  model: 'Origin Effects EQDELUXE',
  nativeStage: 31,
  parameterIds: [219,220,221,222,223,224,225],
  labels: ['Low Frequency','Low Boost','Low Attenuation','High Frequency','High Boost','Bandwidth','Output'],
);
const _RigBlock _delayBlock = _RigBlock(
  id: 'delay',
  name: 'DD-8 Digital',
  family: 'Delay',
  icon: Icons.av_timer_rounded,
  model: 'Boss DD-8 Digital Delay',
  nativeStage: 9,
  parameterIds: [273, 274, 275, 276, 277, 278, 279, 280, 281, 282, 283],
  labels: ['Mix', 'Feedback', 'High Pass', 'Low Pass', 'Sync', 'Sync Note', 'Delay Time', 'Mod Rate', 'Mod Depth', 'Drive', 'Trails'],
);
const _RigBlock _reverbHallBlock = _RigBlock(
  id: 'reverb_hall',
  name: 'BigSky Hall',
  family: 'Reverb',
  icon: Icons.water_drop_outlined,
  model: 'Strymon BigSky Hall',
  nativeStage: 32,
  parameterIds: [226, 227, 228, 229, 230, 231, 232],
  labels: ['Decay', 'Pre-Delay', 'Size', 'Damping', 'Diffusion', 'Stereo Width', 'Mix'],
);
const List<_RigBlock> _initialRig = [];

const Map<String, List<_RigBlock>> _fxCatalog = {
  'WAH': [
    _RigBlock(id: 'wah_crybaby', name: 'Cry Baby Wah', family: 'WAH', icon: Icons.tune_rounded, model: 'Dunlop Cry Baby GCB95', nativeStage: 68, parameterIds: [414], labels: ['Position']),
    _RigBlock(id: 'wah_auto', name: 'Auto Wah', family: 'WAH', icon: Icons.tune_rounded, model: 'BOSS AW-3 Dynamic Wah', nativeStage: 69, parameterIds: [415, 416, 417, 418, 419], labels: ['Mode', 'Sensitivity', 'Manual', 'Decay', 'Tempo']),
  ],
  'Dynamics': [
    _compressorBlock,
    _vintageCompressorBlock,
    _studioCompressorBlock,
    _vcaCompressorBlock,
    _tubeCompressorBlock,
    _digitalCompressorBlock,
    _gateBlock,
    _utilityGateBlock,
    _adaptiveGateBlock,
    _sidechainGateBlock,
    _RigBlock(id: 'env_filter', name: 'Envelope Filter', family: 'Dynamics', icon: Icons.compress_rounded, model: 'Electro-Harmonix Q-Tron+', nativeStage: 70, parameterIds: [420, 421, 422, 423, 424, 425, 426], labels: ['Gain', 'Peak / Q', 'Filter Mode', 'Response', 'Range', 'Sweep', 'Boost']),
    _RigBlock(id: 'attack_decay', name: 'Attack Decay', family: 'Dynamics', icon: Icons.compress_rounded, model: 'Electro-Harmonix Attack Decay', nativeStage: 71, parameterIds: [427, 428, 429, 430, 431, 432, 433, 434, 435], labels: ['Attack', 'Decay', 'Sensitivity', 'Blend', 'Volume', 'Poly Mode', 'Harmonix Gain', 'Harmonix Tone', 'Harmonix Volume']),
  ],
  'Amp': [
    _ampBlock,
    _RigBlock(id: 'amp_edge', name: 'Matchless DC-30', family: 'Amp', icon: Icons.speaker_rounded, model: 'Matchless DC-30', nativeStage: 17, parameterIds: [11, 12, 13, 14, 15, 90, 91, 16], labels: ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Sag', 'Breakup', 'Master']),
    _RigBlock(id: 'amp_overdrive', name: 'AC30 OD', family: 'Amp', icon: Icons.speaker_rounded, model: 'Vox AC30', nativeStage: 18, parameterIds: [11, 12, 13, 14, 15, 92, 93, 16], labels: ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Resonance', 'Tight', 'Master']),
    _RigBlock(id: 'amp_lead', name: 'SLO-100 Lead', family: 'Amp', icon: Icons.speaker_rounded, model: 'Soldano SLO-100', nativeStage: 19, parameterIds: [11, 12, 13, 14, 15, 92, 94, 16], labels: ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Resonance', 'Lead Boost', 'Master']),
  ],
  'Cab': [
    _chimeCabBlock,
    _americanCabBlock,
    _britishCabBlock,
    _orangeCabBlock,
  ],
  'NAM': [],
  'EQ': [
    _parametricEqBlock,
    _dynamicEqBlock,
    _toneStackEqBlock,
    _vintageEqBlock,
  ],
  'Drive': [
    _driveBlock,
    _RigBlock(id: 'drive_gold', name: 'Klon Centaur', family: 'Drive', icon: Icons.bolt_rounded, model: 'Klon Centaur', nativeStage: 23, parameterIds: [135, 136, 137, 138, 139], labels: ['Gain', 'Treble', 'Output', 'Clean Blend', 'Headroom']),
    _RigBlock(id: 'drive_timmy', name: 'Timmy Overdrive', family: 'Drive', icon: Icons.bolt_rounded, model: 'Paul Cochrane Timmy Overdrive', nativeStage: 24, parameterIds: [140, 141, 142, 143, 144], labels: ['Drive', 'Tone', 'Presence', 'Clipping', 'Level']),
    _RigBlock(id: 'drive_rat', name: 'RAT Distortion', family: 'Drive', icon: Icons.bolt_rounded, model: 'Pro Co RAT 2', nativeStage: 25, parameterIds: [145, 146, 147, 148], labels: ['Distortion', 'Filter', 'Volume', 'Clipping']),
    _RigBlock(id: 'drive_vintage_fuzz', name: 'Fuzz Face', family: 'Drive', icon: Icons.bolt_rounded, model: 'Dallas Arbiter Fuzz Face', nativeStage: 26, parameterIds: [149, 150, 151, 152, 153], labels: ['Fuzz', 'Tone', 'Volume', 'Bias', 'Cleanup']),
    _RigBlock(id: 'drive_sustain_fuzz', name: 'Big Muff', family: 'Drive', icon: Icons.bolt_rounded, model: 'Electro-Harmonix Big Muff Pi', nativeStage: 27, parameterIds: [154, 155, 156, 157, 158], labels: ['Sustain', 'Tone', 'Compression', 'Texture', 'Level']),
    _RigBlock(id: 'drive_clean_booster', name: 'RC Booster', family: 'Drive', icon: Icons.bolt_rounded, model: 'Xotic RC Booster', nativeStage: 28, parameterIds: [159, 160, 161, 162, 163], labels: ['Boost', 'Bass', 'Treble', 'Headroom', 'Output']),
    _RigBlock(id: 'drive_blues', name: 'Blues Driver', family: 'Drive', icon: Icons.bolt_rounded, model: 'BOSS BD-2 Blues Driver', nativeStage: 72, parameterIds: [436, 437, 438], labels: ['Gain', 'Tone', 'Level']),
    _RigBlock(id: 'drive_bluesbreaker', name: 'Bluesbreaker', family: 'Drive', icon: Icons.bolt_rounded, model: 'Marshall Bluesbreaker / JHS Morning Glory', nativeStage: 73, parameterIds: [439, 440, 441], labels: ['Gain', 'Tone', 'Volume']),
    _RigBlock(id: 'drive_ocd', name: 'OCD Overdrive', family: 'Drive', icon: Icons.bolt_rounded, model: 'Fulltone OCD V2', nativeStage: 74, parameterIds: [442, 443, 444, 445], labels: ['Drive', 'Tone', 'Volume', 'HP / LP Mode']),
    _RigBlock(id: 'drive_classic_dist', name: 'Classic Distortion', family: 'Drive', icon: Icons.bolt_rounded, model: 'BOSS DS-1 Distortion', nativeStage: 75, parameterIds: [446, 447, 448], labels: ['Distortion', 'Tone', 'Level']),
    _RigBlock(id: 'drive_amp_box', name: 'Amp-in-a-Box', family: 'Drive', icon: Icons.bolt_rounded, model: 'Friedman BE-OD', nativeStage: 76, parameterIds: [449, 450, 451, 452, 453, 454], labels: ['Gain', 'Tight', 'Bass', 'Treble', 'Presence', 'Volume']),
    _RigBlock(id: 'drive_gated_fuzz', name: 'Gated Fuzz', family: 'Drive', icon: Icons.bolt_rounded, model: 'ZVEX Fuzz Factory', nativeStage: 77, parameterIds: [455, 456, 457, 458, 459], labels: ['Volume', 'Gate', 'Compression', 'Drive', 'Stability']),
  ],
  'Reverb': [
    _reverbHallBlock,
    _RigBlock(id: 'reverb_plate', name: 'Empress Plate', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Empress Effects Reverb Plate', nativeStage: 33, parameterIds: [233, 234, 235, 236, 237, 238, 239, 240], labels: ['Decay', 'Pre-Delay', 'Damping', 'Diffusion', 'Modulation', 'Metal', 'Stereo Width', 'Mix']),
    _RigBlock(id: 'reverb_spring', name: 'FRV-1 Spring', family: 'Reverb', icon: Icons.water_drop_outlined, model: "Boss FRV-1 '63 Fender Reverb", nativeStage: 34, parameterIds: [241, 242, 243, 244, 245, 246, 247], labels: ['Dwell', 'Decay', 'Drip', 'Tone', 'Spring Resonance', 'Stereo Width', 'Mix']),
    _RigBlock(id: 'reverb_shimmer', name: 'Astral Shimmer', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'EarthQuaker Devices Astral Destiny', nativeStage: 35, parameterIds: [248, 249, 250, 251, 252, 253, 254, 255], labels: ['Decay', 'Pre-Delay', 'Pitch Shift', 'Shimmer Level', 'Tone', 'Diffusion', 'Stereo Width', 'Mix']),
    _RigBlock(id: 'reverb_cloud', name: 'Cloudburst', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Strymon Cloudburst', nativeStage: 36, parameterIds: [256, 257, 258, 259, 260, 261, 262, 263], labels: ['Decay', 'Density', 'Diffusion', 'Modulation Depth', 'HPF', 'LPF', 'Freeze', 'Mix']),
    _RigBlock(id: 'reverb_bloom', name: 'BigSky Bloom', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Strymon BigSky Bloom', nativeStage: 37, parameterIds: [264, 265, 266, 267, 268, 269, 270, 271, 272], labels: ['Bloom Time', 'Decay', 'Pre-Delay', 'Bloom Amount', 'Diffusion', 'Modulation Depth', 'Tone', 'Stereo Width', 'Mix']),
    _RigBlock(id: 'reverb_room', name: 'Room Reverb', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'BOSS RV-6', nativeStage: 86, parameterIds: [510, 511, 512], labels: ['Mix (E.Level)', 'Decay (Time)', 'Tone']),
    _RigBlock(id: 'reverb_ambient', name: 'Ambient Swell', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Source Audio Ventris', nativeStage: 87, parameterIds: [513, 514, 515, 516, 517, 518, 519, 520], labels: ['Envelope Gain', 'Swell Time', 'Mix', 'Decay', 'Pre-Delay', 'High Damping', 'Low Damping', 'Modulation']),
    _RigBlock(id: 'reverb_particle', name: 'Particle Reverb', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Red Panda Context 2', nativeStage: 88, parameterIds: [521, 522, 523, 524, 525, 526, 527, 528, 529, 530], labels: ['Blend', 'Pre-Delay', 'Decay', 'High Damping', 'Low Damping', 'Modulation', 'Reverb / Delay Balance', 'Delay Time', 'Feedback', 'Modulation Rate']),
    _RigBlock(id: 'reverb_freeze', name: 'Freeze Sustain', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Electro-Harmonix Freeze', nativeStage: 89, parameterIds: [531, 532], labels: ['Effect Level', 'Mode']),
  ],
  'Delay': [
    _delayBlock,
    _RigBlock(id: 'delay_warm', name: 'Carbon Copy', family: 'Delay', icon: Icons.av_timer_rounded, model: 'MXR Carbon Copy', nativeStage: 38, parameterIds: [284, 285, 286, 287, 288, 289, 290, 291, 292, 293, 294, 295], labels: ['Mix', 'Feedback', 'Delay Time', 'Sync', 'Sync Note', 'High Pass', 'Low Pass', 'Mod Rate', 'Mod Depth', 'Drive', 'Width', 'Trails']),
    _RigBlock(id: 'delay_tape', name: 'Space Echo', family: 'Delay', icon: Icons.av_timer_rounded, model: 'Roland RE-201 Space Echo', nativeStage: 39, parameterIds: [296, 297, 298, 299, 300, 301, 302, 303, 304, 305, 306], labels: ['Mix', 'Feedback', 'Delay Time', 'Sync', 'Sync Note', 'High Pass', 'Low Pass', 'Mod Rate', 'Mod Depth', 'Drive', 'Trails']),
    _RigBlock(id: 'delay_dual', name: 'Giga Delay', family: 'Delay', icon: Icons.av_timer_rounded, model: 'Boss DD-20 Giga Delay', nativeStage: 40, parameterIds: [307, 308, 309, 310, 311, 312, 313, 314, 315, 316, 317, 318, 319], labels: ['Mix', 'Delay Time L', 'Delay Time R', 'Sync L', 'Sync R', 'Sync Note', 'Feedback L', 'Feedback R', 'X-Feedback', 'Link Feedback', 'High Pass', 'Low Pass', 'Trails']),
    _RigBlock(id: 'delay_slap', name: 'Belle Epoch', family: 'Delay', icon: Icons.av_timer_rounded, model: 'Catalinbread Belle Epoch', nativeStage: 41, parameterIds: [320, 321, 322, 323, 324, 325, 326, 327], labels: ['Mix', 'Delay Time', 'Feedback', 'High Pass', 'Low Pass', 'Drive', 'Width', 'Trails']),
    _RigBlock(id: 'delay_reverse', name: 'Reverse Delay', family: 'Delay', icon: Icons.av_timer_rounded, model: 'Electro-Harmonix Grand Canyon', nativeStage: 84, parameterIds: [494, 495, 496, 497, 498, 499, 500, 501], labels: ['Mix', 'Delay Time', 'Feedback', 'Sync', 'Sync Note', 'High Pass', 'Low Pass', 'Trails']),
    _RigBlock(id: 'delay_granular', name: 'Granular Delay', family: 'Delay', icon: Icons.av_timer_rounded, model: 'Red Panda Particle 2', nativeStage: 85, parameterIds: [502, 503, 504, 505, 506, 507, 508, 509], labels: ['Blend', 'Delay / Pitch', 'Feedback', 'Chop (Grain Size)', 'Param', 'Mode', 'Tap Sync', 'Freeze']),
  ],
  'Modulation': [
    _RigBlock(id: 'mod_chorus', name: 'CE-2 Chorus', family: 'Modulation', icon: Icons.waves_rounded, model: 'Boss CE-2 Chorus', nativeStage: 42, parameterIds: [328, 329, 330, 331, 332, 333, 334, 335], labels: ['Rate', 'Depth', 'Delay', 'Feedback', 'Width', 'Tone', 'Mix', 'Sync']),
    _RigBlock(id: 'mod_flanger', name: 'Electric Mistress', family: 'Modulation', icon: Icons.waves_rounded, model: 'Electro-Harmonix Electric Mistress', nativeStage: 43, parameterIds: [336, 337, 338, 339, 340, 341, 342, 343], labels: ['Rate', 'Depth', 'Manual', 'Feedback', 'HPF', 'LPF', 'Mix', 'Sync']),
    _RigBlock(id: 'mod_phaser', name: 'Phase 90', family: 'Modulation', icon: Icons.waves_rounded, model: 'MXR Phase 90', nativeStage: 44, parameterIds: [344, 345, 346, 347, 348, 349, 350, 351], labels: ['Rate', 'Depth', 'Stages', 'Feedback', 'Center Frequency', 'Stereo Width', 'Mix', 'Sync']),
    _RigBlock(id: 'mod_tremolo', name: 'Tremulator', family: 'Modulation', icon: Icons.waves_rounded, model: 'Demeter Tremulator', nativeStage: 45, parameterIds: [352, 353, 354, 355, 356, 357, 358], labels: ['Rate', 'Depth', 'Waveform', 'Symmetry', 'Stereo Phase', 'Level', 'Sync']),
    _RigBlock(id: 'mod_vibrato', name: 'VB-2 Vibrato', family: 'Modulation', icon: Icons.waves_rounded, model: 'Boss VB-2 Vibrato', nativeStage: 46, parameterIds: [359, 360, 361, 362, 363, 364, 365], labels: ['Rate', 'Pitch Depth', 'Waveform', 'Stereo Width', 'Tone', 'Mix', 'Sync']),
    _RigBlock(id: 'mod_univibe', name: 'Modern Uni-Vibe', family: 'Modulation', icon: Icons.waves_rounded, model: 'Dunlop MXR M68 Uni-Vibe', nativeStage: 78, parameterIds: [460, 461, 462, 463, 464, 465], labels: ['Speed', 'Depth', 'Level', 'Mode', 'Sync', 'Sync Note']),
    _RigBlock(id: 'mod_dimension', name: 'Dimension Chorus', family: 'Modulation', icon: Icons.waves_rounded, model: 'BOSS DC-2W Dimension C', nativeStage: 79, parameterIds: [466, 467, 468, 469, 470], labels: ['Rate Mode', 'Dimension I', 'Dimension II', 'Dimension III', 'Dimension IV']),
    _RigBlock(id: 'mod_rotary', name: 'Rotary Speaker', family: 'Modulation', icon: Icons.waves_rounded, model: 'BOSS RT-2 Rotary Ensemble', nativeStage: 80, parameterIds: [471, 472, 473, 474, 475, 476, 477, 478], labels: ['Slow Speed', 'Fast Speed', 'Drive', 'Level', 'Mode', 'Rise / Fall Time', 'Drive Control Function', 'Drive / Balance']),
    _RigBlock(id: 'mod_harmonic_trem', name: 'Harmonic Tremolo', family: 'Modulation', icon: Icons.waves_rounded, model: 'Electro-Harmonix MOD 11', nativeStage: 81, parameterIds: [479, 480, 481], labels: ['Sync', 'Speed', 'Intensity']),
    _RigBlock(id: 'mod_drop', name: 'Drop Tuning', family: 'Modulation', icon: Icons.waves_rounded, model: 'DigiTech Drop', nativeStage: 82, parameterIds: [482, 483], labels: ['Drop Interval', 'Momentary']),
  ],
  'Pitch': [
    _RigBlock(id: 'pitch_octave', name: 'OC-2 Octaver', family: 'Pitch', icon: Icons.swap_horiz_rounded, model: 'Boss OC-2 Octaver', nativeStage: 47, parameterIds: [366, 367, 368, 369, 370], labels: ['Dry', 'Sub Octave', 'Octave Up', 'Octave -2', 'Tone']),
    _RigBlock(id: 'pitch_chromatic', name: 'PS-6 Harmonist', family: 'Pitch', icon: Icons.swap_horiz_rounded, model: 'Boss PS-6 Harmonist', nativeStage: 48, parameterIds: [371, 372, 373, 374, 375], labels: ['Pitch', 'Fine Tune', 'Mode', 'Mix', 'Level']),
    _RigBlock(id: 'pitch_expression', name: 'Whammy', family: 'Pitch', icon: Icons.swap_horiz_rounded, model: 'Digitech Whammy', nativeStage: 49, parameterIds: [376, 377, 378, 379, 380, 381], labels: ['Heel Pitch', 'Toe Pitch', 'Pedal Position', 'Mix', 'Level', 'Pedal Curve']),
    _RigBlock(id: 'mod_poly_octave', name: 'Polyphonic Octave', family: 'Pitch', icon: Icons.swap_horiz_rounded, model: 'Electro-Harmonix POG2', nativeStage: 83, parameterIds: [484, 485, 486, 487, 488, 489, 490, 491, 492, 493], labels: ['Dry', 'Sub Octave (-1)', 'Octave Down (-2)', 'Octave Up (+1)', 'Octave Up (+2)', 'Attack', 'Low Pass Filter', 'Detune', 'Filter Q', 'Dry FX']),
  ],
  'Utility': [
    _RigBlock(id: 'volume', name: 'Volume', family: 'Utility', icon: Icons.volume_up_rounded, model: 'Volume', nativeStage: 61, parameterIds: [382], labels: ['Volume']),
    _RigBlock(id: 'gain', name: 'Gain', family: 'Utility', icon: Icons.tune_rounded, model: 'Gain', nativeStage: 62, parameterIds: [383], labels: ['Level']),
    _RigBlock(id: 'phase_doctor', name: 'Phase Doctor', family: 'Utility', icon: Icons.sync_rounded, model: 'Phase Doctor', nativeStage: 63, parameterIds: [384, 385], labels: ['Phase Alignment', 'Additional Phase Adjustment']),
    _RigBlock(id: 'blend', name: 'Blend', family: 'Utility', icon: Icons.blender_rounded, model: 'Blend', nativeStage: 64, parameterIds: [386, 387, 388, 389], labels: ['Source', 'Blend', 'Blend Level', 'Output']),
    _RigBlock(id: 'doubler', name: 'Doubler', family: 'Utility', icon: Icons.content_copy_rounded, model: 'Doubler', nativeStage: 65, parameterIds: [390, 391, 392, 393], labels: ['Source / Trigger', 'Input', 'Spread', 'Level']),
  ],
};

Map<String, GeneratedPedal>? _copyAiPedals(
  Map<String, GeneratedPedal>? source,
) {
  if (source == null) return null;
  return Map<String, GeneratedPedal>.from(source);
}

_RigBlock _aiPedalBlock(_RigBlock block, GeneratedPedal pedal) {
  if (block.family == 'Routing') return block;
  return _RigBlock(
    id: block.id,
    name: pedal.name,
    family: block.family,
    icon: block.icon,
    model: pedal.name,
    nativeStage: block.nativeStage,
    parameterIds: block.parameterIds,
    labels: block.labels,
    sourceId: block.sourceId,
    aiPedal: pedal,
  );
}

_RigBlock? _baseCatalogBlockById(String id) {
  for (final family in _fxCatalog.values) {
    for (final block in family) {
      if (block.id == id) return block;
    }
  }
  return null;
}

/// The FX catalog plus the Custom category with the user's AI pedals.
Map<String, List<_RigBlock>> _fxCatalogWithAi(ToneController controller) {
  final custom = <_RigBlock>[];
  for (final pedal in controller.aiPedals.values) {
    final base = _baseCatalogBlockById(pedal.blockId);
    if (base == null) continue;
    custom.add(_aiPedalBlock(base, pedal));
  }
  return {
    ..._fxCatalog,
    if (custom.isNotEmpty) 'Custom': custom,
  };
}

class RigWorkspaceScreen extends StatefulWidget {
  const RigWorkspaceScreen({
    super.key,
    required this.controller,
    this.mode = RigMode.preset,
    this.initialChain,
    this.onModeChange,
  });

  final ToneController controller;
  final RigMode mode;
  final List<String?>? initialChain;
  final ValueChanged<RigMode>? onModeChange;

  @override
  State<RigWorkspaceScreen> createState() => _RigWorkspaceScreenState();
}

class _RigWorkspaceScreenState extends State<RigWorkspaceScreen> {
  late final List<_RigBlock?> _chain = () {
    final layout = widget.initialChain;
    final chain = List<_RigBlock?>.filled(16, null);
    if (layout != null) {
      for (var i = 0; i < layout.length && i < chain.length; i++) {
        chain[i] = _blockById(layout[i]);
      }
    }
    return chain;
  }();

  final GlobalKey _presetTriggerKey = GlobalKey();
  final List<PresetScene?> _scenes = List<PresetScene?>.filled(8, null);
  final List<List<String>> _stompAssignments = [
    ['gate'],
    ['compressor'],
    ['drive'],
    ['amp'],
    ['cab'],
    ['eq'],
    ['delay'],
    ['reverb_hall'],
  ];
  String _selectedFamily = 'Dynamics';
  int? _selectedSlot;
  int? _selectedOutputRow;
  _RigBlock? _selectedIoBlock;
  bool _paramsFullscreen = false;
  int _selectedParameterPage = 0;
  int _activeScene = 0;
  final Map<int, String> _draftPresetNames = {};
  int _selectedPresetSlot = 0;
  String _selectedBank = 'A';
  bool _showAllBanks = false;
  String? _pendingSaveTarget;
  double _paramsHeight = 0.36;
  int _appliedRigRevision = 0;
  final List<_RigHistoryEntry> _undoHistory = [];
  int _undoIndex = -1;
  bool _isUndoing = false;
  _RigBlock? _copiedBlock;


  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _appliedRigRevision = widget.controller.presetRigRevision;
    if (widget.initialChain == null || _appliedRigRevision > 0) {
      _applyPresetRigState();
    }
    _applyControllerSceneState();
    if (widget.mode == RigMode.scene && _scenes[_activeScene] == null) {
      _scenes[_activeScene] = _snapshotForScene(_activeScene);
    }
    _syncRigState();
    _loadParamsHeight();
  }

  Future<void> _loadParamsHeight() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getDouble('rig_params_height');
      if (value != null && mounted) {
        setState(() => _paramsHeight = value.clamp(0.30, 0.72));
      }
    } catch (_) {
      // Ignore missing plugin in tests.
    }
  }

  Future<void> _saveParamsHeight() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('rig_params_height', _paramsHeight);
    } catch (_) {
      // Ignore missing plugin in tests.
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (widget.controller.presetRigRevision != _appliedRigRevision) {
      setState(_applyPresetRigState);
      return;
    }
    // MIDI and Gig View can recall a scene without rebuilding the rig screen.
    if (widget.controller.activeScene != _activeScene) {
      setState(_applyControllerSceneState);
    }
  }

  _RigBlock? _blockById(String? id) {
    if (id == null) return null;
    // Keep the legacy slot-zero input sentinel when reading older saved rigs.
    if (id == 'input') return _inputBlock;
    if (id == 'nam_amp') {
      for (final model in widget.controller.namModels) {
        if (model.loaded || model.selected) {
          return _withAiPedal(_namCaptureBlock(model));
        }
      }
      return _withAiPedal(_namAmpBlock);
    }
    for (final block in _initialRig) {
      if (block.id == id) return _withAiPedal(block);
    }
    for (final family in _fxCatalog.values) {
      for (final block in family) {
        if (block.id == id) return _withAiPedal(block);
      }
    }
    return null;
  }

  _RigBlock _withAiPedal(_RigBlock block) {
    final pedal = widget.controller.aiPedalForBlock(block.id);
    if (pedal == null) return block;
    return _aiPedalBlock(block, pedal);
  }

  void _applyPresetRigState() {
    final controller = widget.controller;
    final layout = controller.chainLayout;
    final restored = List<_RigBlock?>.filled(16, null);
    for (var i = 0; i < layout.length && i < restored.length; i++) {
      restored[i] = _blockById(layout[i]);
    }
    for (var i = 0; i < _chain.length; i++) {
      _chain[i] = restored[i];
    }
    final scenes = controller.scenes;
    for (var i = 0; i < _scenes.length; i++) {
      final scene = i < scenes.length ? scenes[i] : null;
      _scenes[i] = scene == null
          ? null
          : PresetScene(
              parameters: Map<int, double>.from(scene.parameters),
              enabled: Map<String, bool>.from(scene.enabled),
              name: scene.name,
              color: scene.color,
              aiPedals: _copyAiPedals(scene.aiPedals),
            );
    }
    final assignments = controller.stompAssignments;
    for (var i = 0; i < _stompAssignments.length; i++) {
      _stompAssignments[i] = i < assignments.length
          ? List<String>.from(assignments[i])
          : <String>[];
    }
    _activeScene = controller.activeScene;
    _selectedSlot = null;
    _selectedOutputRow = null;
    _selectedIoBlock = null;
    _selectedParameterPage = 0;
    _appliedRigRevision = controller.presetRigRevision;
  }

  void _applyControllerSceneState() {
    final scenes = widget.controller.scenes;
    for (var i = 0; i < _scenes.length; i++) {
      final scene = i < scenes.length ? scenes[i] : null;
      _scenes[i] = scene == null
          ? null
          : PresetScene(
              parameters: Map<int, double>.from(scene.parameters),
              enabled: Map<String, bool>.from(scene.enabled),
              name: scene.name,
              color: scene.color,
              aiPedals: _copyAiPedals(scene.aiPedals),
            );
    }
    final assignments = widget.controller.stompAssignments;
    for (var i = 0; i < _stompAssignments.length; i++) {
      _stompAssignments[i] = i < assignments.length
          ? List<String>.from(assignments[i])
          : <String>[];
    }
    _activeScene = widget.controller.activeScene;
  }

  List<String?> _chainIds() => [
        for (final block in _chain) block?.id,
      ];

  void _syncRigState() {
    widget.controller.updateRigState(
      chainLayout: _chainIds(),
      scenes: _scenes,
      stompAssignments: _stompAssignments,
      activeScene: _activeScene,
    );
    _recordHistory();
  }

  List<PresetScene?> _copyScenes(List<PresetScene?> source) => [
        for (final scene in source)
          scene == null
              ? null
              : PresetScene(
                  parameters: Map<int, double>.from(scene.parameters),
                  enabled: Map<String, bool>.from(scene.enabled),
                  name: scene.name,
                  color: scene.color,
                  aiPedals: _copyAiPedals(scene.aiPedals),
                ),
      ];

  List<List<String>> _copyStomps(List<List<String>> source) => [
        for (final ids in source) List<String>.from(ids),
      ];

  bool _sameSceneList(List<PresetScene?> a, List<PresetScene?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final left = a[i];
      final right = b[i];
      if (left == null || right == null) {
        if (left != right) return false;
        continue;
      }
      if (left.name != right.name || left.color != right.color) return false;
      if (left.parameters.length != right.parameters.length ||
          left.enabled.length != right.enabled.length) {
        return false;
      }
      for (final entry in left.parameters.entries) {
        if (right.parameters[entry.key] != entry.value) return false;
      }
      for (final entry in left.enabled.entries) {
        if (right.enabled[entry.key] != entry.value) return false;
      }
    }
    return true;
  }

  bool _sameStompList(List<List<String>> a, List<List<String>> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].length != b[i].length) return false;
      for (var j = 0; j < a[i].length; j++) {
        if (a[i][j] != b[i][j]) return false;
      }
    }
    return true;
  }

  void _recordHistory() {
    if (_isUndoing) return;
    final snapshot = _RigHistoryEntry(
      mode: widget.mode,
      chain: _chainIds(),
      scenes: _copyScenes(_scenes),
      stompAssignments: _copyStomps(_stompAssignments),
      activeScene: _activeScene,
    );
    if (_undoHistory.isNotEmpty) {
      final last = _undoHistory.last;
      var same = last.mode == snapshot.mode &&
          last.chain.length == snapshot.chain.length &&
          last.activeScene == snapshot.activeScene &&
          _sameSceneList(last.scenes, snapshot.scenes) &&
          _sameStompList(last.stompAssignments, snapshot.stompAssignments);
      if (same) {
        for (var i = 0; i < last.chain.length; i++) {
          if (last.chain[i] != snapshot.chain[i]) {
            same = false;
            break;
          }
        }
      }
      if (same) return;
    }
    if (_undoIndex < _undoHistory.length - 1) {
      _undoHistory.removeRange(_undoIndex + 1, _undoHistory.length);
    }
    _undoHistory.add(snapshot);
    _undoIndex = _undoHistory.length - 1;
  }

  void _applyHistoryEntry(_RigHistoryEntry entry) {
    for (var i = 0; i < _chain.length && i < entry.chain.length; i++) {
      _chain[i] = _blockById(entry.chain[i]);
    }
    final restoredScenes = _copyScenes(entry.scenes);
    for (var i = 0; i < _scenes.length; i++) {
      _scenes[i] = i < restoredScenes.length ? restoredScenes[i] : null;
    }
    final restoredStomps = _copyStomps(entry.stompAssignments);
    for (var i = 0; i < _stompAssignments.length; i++) {
      _stompAssignments[i] =
          i < restoredStomps.length ? restoredStomps[i] : <String>[];
    }
    _activeScene = entry.activeScene;
  }

  void _undo() {
    if (_undoIndex <= 0) return;
    _selectedParameterPage = 0;
    _isUndoing = true;
    _undoIndex--;
    final entry = _undoHistory[_undoIndex];
    _applyHistoryEntry(entry);
    if (entry.mode != widget.mode) {
      widget.onModeChange?.call(entry.mode);
    }
    setState(() {});
    // Keep the controller in sync without recording the restored state again.
    widget.controller.updateRigState(
      chainLayout: _chainIds(),
      scenes: _scenes,
      stompAssignments: _stompAssignments,
      activeScene: _activeScene,
    );
    _isUndoing = false;
  }

  void _redo() {
    if (_undoIndex >= _undoHistory.length - 1) return;
    _selectedParameterPage = 0;
    _isUndoing = true;
    _undoIndex++;
    final entry = _undoHistory[_undoIndex];
    _applyHistoryEntry(entry);
    if (entry.mode != widget.mode) {
      widget.onModeChange?.call(entry.mode);
    }
    setState(() {});
    widget.controller.updateRigState(
      chainLayout: _chainIds(),
      scenes: _scenes,
      stompAssignments: _stompAssignments,
      activeScene: _activeScene,
    );
    _isUndoing = false;
  }

  @override
  void didUpdateWidget(covariant RigWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      _recordHistory();
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _appliedRigRevision = widget.controller.presetRigRevision;
      _applyPresetRigState();
    }
    if (widget.mode == RigMode.scene &&
        oldWidget.mode != RigMode.scene &&
        _scenes[_activeScene] == null) {
      _scenes[_activeScene] = _snapshotForScene(_activeScene);
      _syncRigState();
    }
  }

  /// Captures the current rig into a scene slot and keeps its custom name.
  PresetScene _snapshotForScene(int index) {
    final existing =
        index >= 0 && index < _scenes.length ? _scenes[index] : null;
    return PresetScene(
      parameters: widget.controller.captureParameterState(),
      enabled: widget.controller.captureEnabledState(),
      name: existing?.name ?? '',
      color: existing?.color,
      aiPedals: Map<String, GeneratedPedal>.from(widget.controller.aiPedals),
    );
  }

  void _resetScenes() {
    for (var i = 0; i < _scenes.length; i++) {
      _scenes[i] = null;
    }
    _activeScene = 0;
    _syncRigState();
  }

  _RigBlock? get _selectedBlock {
    if (_selectedSlot == -2) return _selectedIoBlock;
    if (_selectedSlot == -1) {
      return (_selectedOutputRow ?? 0) == 0 ? _output1Block : _output2Block;
    }
    if (_selectedSlot == null) return null;
    return _chain[_selectedSlot!];
  }

  void _selectInput(int input) {
    setState(() {
      _selectedSlot = -2;
      _selectedOutputRow = null;
      _selectedParameterPage = 0;
      _selectedIoBlock = input == 0 ? _input1Block : _input2Block;
    });
  }

  void _selectOutput(int output) {
    setState(() {
      _selectedSlot = -1;
      _selectedOutputRow = output.clamp(0, 1).toInt();
      _selectedParameterPage = 0;
      _selectedIoBlock = null;
    });
  }

  void _selectSlot(int index) {
    setState(() {
      _selectedSlot = index;
      _selectedOutputRow = null;
      _selectedParameterPage = 0;
      _selectedIoBlock = null;
    });
  }

  void _addBlock(_RigBlock block, {int? preferredSlot}) {
    // Gate variants are alternatives in the existing Gate slot. Selecting one
    // swaps the active gate without consuming another position in the chain.
    final isGateChoice = block.id == 'gate' || block.id.startsWith('gate_');
    if (isGateChoice) {
      final gateSlot = _chain.indexWhere((item) =>
          item?.id == 'gate' || (item?.id.startsWith('gate_') ?? false));
      if (gateSlot >= 0) {
        final previousGateId = _chain[gateSlot]!.id;
        if (block.id == 'gate') {
          if (previousGateId != 'gate') {
            widget.controller.setEnabled(previousGateId, false);
          }
          widget.controller.setEnabled('gate', true);
        } else {
          if (previousGateId != block.id) {
            widget.controller.setEnabled(previousGateId, false);
          }
          // Keep the legacy Simple Gate out of the signal path when an
          // alternative is selected; its gain reduction would mask the variant.
          widget.controller.setEnabled('gate', false);
          widget.controller.setEnabled(block.id, true);
        }
        setState(() {
          _chain[gateSlot] = block;
          _selectedSlot = gateSlot;
          _selectedParameterPage = 0;
        });
        _syncRigState();
        return;
      }
    }


    final index = preferredSlot != null &&
            preferredSlot >= 0 &&
            preferredSlot < _chain.length &&
            _chain[preferredSlot] == null
        ? preferredSlot
        : _chain.indexWhere((item) => item == null);
    if (index < 0) {
      _showRigNotice(context, 'All 32 slots are occupied. Remove an effect block first.');
      return;
    }

    if (block.hasBypass && !widget.controller.enabled(block.id)) {
      widget.controller.setEnabled(block.id, true);
    }
    setState(() {
      _chain[index] = block;
      _selectedSlot = index;
      _selectedParameterPage = 0;
      _selectedIoBlock = null;
    });
    _syncRigState();
  }

  void _removeSelected() {
    final index = _selectedSlot;
    if (index == null || index < 0) return;
    final block = _chain[index];
    if (block == null || block.id == 'input') return;
    if (block.hasBypass) {
      widget.controller.setEnabled(block.id, false);
    }
    setState(() {
      _chain[index] = null;
      _selectedSlot = null;
      _selectedParameterPage = 0;
    });
    _syncRigState();
  }

  Future<void> _openSwapDialog() async {
    final index = _selectedSlot;
    if (index == null || index < 0) return;
    final current = _chain[index];
    if (current == null || !current.hasBypass || current.family == 'Routing') return;
    final block = await showDialog<_RigBlock>(
      context: context,
      builder: (_) => _FxChooserDialog(
        families: _fxFamilies,
        catalog: _fxCatalog,
        initialFamily: current.family,
        controller: widget.controller,
        lockFamily: true,
        title: 'Swap model',
        subtitle: 'Pick another ${current.family} model for this slot.',
        currentId: current.id,
        currentSourceId: current.sourceId,
      ),
    );
    if (!mounted || block == null) return;
    if (block.id == current.id && block.sourceId == current.sourceId) return;
    _swapSelectedBlock(index, current, block);
  }

  /// Replaces the block in [index] and keeps values for parameters that share
  /// a label with the old model.
  void _swapSelectedBlock(int index, _RigBlock previous, _RigBlock replacement) {
    if (_chain[index] != previous) return;
    final controller = widget.controller;
    final remap = <int, int>{};
    for (var i = 0; i < previous.parameterIds.length && i < previous.labels.length; i++) {
      final oldLabel = previous.labels[i].trim().toLowerCase();
      final newIndex = replacement.labels.indexWhere(
        (label) => label.trim().toLowerCase() == oldLabel,
      );
      if (newIndex >= 0 && newIndex < replacement.parameterIds.length) {
        final oldId = previous.parameterIds[i];
        final newId = replacement.parameterIds[newIndex];
        remap[oldId] = newId;
        if (newId != oldId) {
          unawaited(controller.setParameter(newId, controller.parameter(oldId)));
        }
      }
    }
    for (var s = 0; s < _scenes.length; s++) {
      final scene = _scenes[s];
      if (scene == null) continue;
      var changed = false;
      final params = Map<int, double>.from(scene.parameters);
      remap.forEach((oldId, newId) {
        if (oldId != newId && params.containsKey(oldId)) {
          params[newId] = params[oldId]!;
          changed = true;
        }
      });
      if (changed) {
        _scenes[s] = PresetScene(
          parameters: params,
          enabled: Map<String, bool>.from(scene.enabled),
          name: scene.name,
          color: scene.color,
          aiPedals: _copyAiPedals(scene.aiPedals),
        );
      }
    }
    for (final ids in _stompAssignments) {
      for (var i = 0; i < ids.length; i++) {
        if (ids[i] == previous.id) ids[i] = replacement.id;
      }
    }
    if (previous.hasBypass && previous.id != replacement.id) {
      unawaited(controller.setEnabled(previous.id, false));
    }
    if (replacement.hasBypass) {
      unawaited(controller.setEnabled(replacement.id, true));
    }
    setState(() {
      _chain[index] = replacement;
      _selectedSlot = index;
      _selectedParameterPage = 0;
    });
    _syncRigState();
    _showRigNotice(context, 'Swapped to ${replacement.name}');
  }

  Future<void> _handleBlockAction(String action) async {
    final selected = _selectedBlock;
    switch (action) {
      case 'swap':
        await _openSwapDialog();
      case 'copy':
        if (selected == null ||
            !selected.hasBypass ||
            selected.family == 'Routing') {
          return;
        }
        setState(() => _copiedBlock = selected);
        _showRigNotice(context, '${selected.name} copied.');
      case 'paste':
        final copied = _copiedBlock;
        if (copied == null) return;
        final empty = _chain.indexWhere((block) => block == null);
        if (empty < 0) {
          _showRigNotice(context, 'All 32 slots are occupied. Remove an effect block first.');
          return;
        }
        _addBlock(copied, preferredSlot: empty);
        _showRigNotice(context, '${copied.name} pasted.');
      case 'duplicate':
        if (selected == null ||
            !selected.hasBypass ||
            selected.family == 'Routing') {
          return;
        }
        final empty = _chain.indexWhere((block) => block == null);
        if (empty < 0) {
          _showRigNotice(context, 'All 32 slots are occupied. Remove an effect block first.');
          return;
        }
        _addBlock(selected, preferredSlot: empty);
        _showRigNotice(context, '${selected.name} duplicated.');
      case 'bypass':
        if (selected == null || !selected.hasBypass) return;
        await widget.controller.setEnabled(
          selected.id,
          !widget.controller.enabled(selected.id),
        );
        if (mounted) setState(() {});
      case 'assign':
        await _openStompAssignDialog();
      case 'remove':
        _removeSelected();
    }
  }

  void _moveBlock(int from, int to) {
    if (from == to || from < 0 || to < 0) return;
    if (from >= _chain.length || to >= _chain.length) return;
    setState(() {
      final moved = _chain[from];
      _chain[from] = _chain[to];
      _chain[to] = moved;
      if (_selectedSlot == from) {
        _selectedSlot = to;
      } else if (_selectedSlot == to) {
        _selectedSlot = from;
      }
    });
    _syncRigState();
  }

  Future<void> _selectScene(int index) async {
    final snapshot = _scenes[index];
    if (snapshot == null) {
      _scenes[index] = _snapshotForScene(index);
      setState(() => _activeScene = index);
      _syncRigState();
      return;
    }
    setState(() => _activeScene = index);
    _syncRigState();
    await widget.controller.applyState(
      parameters: snapshot.parameters,
      enabledStates: snapshot.enabled,
      aiPedals: snapshot.aiPedals,
    );
  }

  void _saveActiveScene() {
    _scenes[_activeScene] = _snapshotForScene(_activeScene);
    setState(() {});
    _syncRigState();
  }

  bool _assignmentMatchesBlock(String assignment, _RigBlock block) {
    if (assignment == 'gate') {
      return block.id == 'gate' || block.id.startsWith('gate_');
    }
    if (assignment == 'cab') return block.family == 'Cab';
    if (assignment == 'eq') return block.family == 'EQ';
    return assignment == block.id;
  }

  bool _isAssignedToSwitch(int index, _RigBlock block) =>
      _stompAssignments[index].any(
        (assignment) => _assignmentMatchesBlock(assignment, block),
      );

  List<_RigBlock> _stompBlocksFor(int index, ToneController controller) {
    final result = <_RigBlock>[];
    for (final id in _stompAssignments[index]) {
      for (final block in _chain) {
        if (block == null || !block.hasBypass || result.contains(block)) {
          continue;
        }
        if (_assignmentMatchesBlock(id, block)) {
          // Family assignments such as Cab and EQ are group switches:
          // every matching block in the active rig must follow the switch.
          result.add(block);
        }
      }
    }
    return result;
  }

  Future<void> _toggleStompSwitch(int index) async {
    final blocks = _stompBlocksFor(index, widget.controller);
    if (blocks.isEmpty) return;
    final enable = blocks.every((block) => !widget.controller.enabled(block.id));
    await widget.controller.setEnabledBlocks(
      blocks.map((block) => block.id),
      enable,
    );
  }

  Set<String> _litStomps(ToneController controller) {
    final lit = <String>{};
    for (var i = 0; i < _stompAssignments.length; i++) {
      final blocks = _stompBlocksFor(i, controller);
      if (blocks.any((block) => controller.enabled(block.id))) {
        lit.add(String.fromCharCode(65 + i));
      }
    }
    return lit;
  }

  Future<void> _openStompAssignDialog() async {
    final block = _selectedBlock;
    if (block == null || !block.hasBypass) {
      _showRigNotice(context, 'Select a DSP effect block to assign it to a footswitch.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF171717),
            scrollable: true,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: ToneSpacing.md,
              vertical: ToneSpacing.md,
            ),
            title: Text(
              'Assign ${block.name} to footswitch',
              style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.title, fontWeight: FontWeight.w700),
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 8; i++)
                    Builder(builder: (context) {
                      final letter = String.fromCharCode(65 + i);
                      final assigned = _isAssignedToSwitch(i, block);
                      return ListTile(
                        key: ValueKey('stomp-assign-$letter'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          assigned ? Icons.check_circle_rounded : Icons.circle_outlined,
                          color: assigned ? _rigTeal : _rigMuted,
                          size: 20,
                        ),
                        title: Text(
                          'Switch $letter',
                          style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.body),
                        ),
                        onTap: () {
                          setDialogState(() {
                            if (assigned) {
                              _stompAssignments[i].removeWhere(
                                (id) => _assignmentMatchesBlock(id, block),
                              );
                            } else {
                              _stompAssignments[i].add(block.id);
                            }
                          });
                          setState(() {});
                          _syncRigState();
                        },
                      );
                    }),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _handleFootswitch(String letter) {
    final index = letter.codeUnitAt(0) - 65;
    switch (widget.mode) {
      case RigMode.preset:
        setState(() {
          _selectedBank = letter;
          _showAllBanks = false;
        });
      case RigMode.scene:
        _selectScene(index);
      case RigMode.stomp:
        _toggleStompSwitch(index);
    }
  }

  void _handleBankSelected(String letter) {
    if (_pendingSaveTarget != null) {
      _performSaveTo(_pendingSaveTarget!, letter);
      return;
    }
    _handleFootswitch(letter);
  }

  Future<void> _performSaveTo(String target, String letter) async {
    final index = letter.codeUnitAt(0) - 65;
    try {
      if (target == 'bank') {
        setState(() {
          _selectedBank = letter;
          _showAllBanks = false;
        });
        await _savePreset();
        if (mounted) _showRigNotice(context, 'Saved to Bank $letter');
      } else if (target == 'scene') {
        if (index < 0 || index >= _scenes.length) {
          throw StateError('Invalid scene slot');
        }
        _scenes[index] = _snapshotForScene(index);
        setState(() => _activeScene = index);
        _syncRigState();
        if (mounted) _showRigNotice(context, 'Saved to Scene $letter');
      } else if (target == 'stomp') {
        final block = _selectedBlock;
        if (block == null || !block.hasBypass) {
          if (mounted) {
            _showRigNotice(
              context,
              'Select a DSP effect block to save to stomp.',
            );
          }
        } else {
          if (index < 0 || index >= _stompAssignments.length) {
            throw StateError('Invalid stomp slot');
          }
          _stompAssignments[index] = [block.id];
          setState(() {});
          _syncRigState();
          if (mounted) {
            _showRigNotice(context, 'Saved ${block.name} to Stomp $letter');
          }
        }
      }
    } catch (error) {
      if (mounted) _showRigNotice(context, 'Could not save: $error');
    } finally {
      if (mounted) setState(() => _pendingSaveTarget = null);
    }
  }

  void _handleAllBanksAction() {
    switch (widget.mode) {
      case RigMode.preset:
        setState(() => _showAllBanks = true);
      case RigMode.scene:
        _saveActiveScene();
      case RigMode.stomp:
        _openStompAssignDialog();
    }
  }

  Future<void> _openFxChooser({
    int? preferredSlot,
    String? initialFamily,
  }) async {
    final block = await showDialog<_RigBlock>(
      context: context,
      builder: (_) => _FxChooserDialog(
        families: _fxFamilies,
        catalog: _fxCatalogWithAi(widget.controller),
        initialFamily: initialFamily ?? _selectedFamily,
        controller: widget.controller,
      ),
    );
    if (!mounted || block == null) return;
    setState(() => _selectedFamily = block.family);
    _addBlock(block, preferredSlot: preferredSlot);
  }

  Future<void> _openSplitterDialog(int pair) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _SplitterControlsDialog(
        controller: widget.controller,
        pair: pair.clamp(0, 0).toInt(),
      ),
    );
  }

  Future<void> _openMixerDialog(int pair) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _MixerControlsDialog(
        controller: widget.controller,
        pair: pair.clamp(0, 1).toInt(),
      ),
    );
  }

  List<_PresetEntry> _presetEntries(ToneController controller) {
    final presets = controller.presets;
    final entries = <_PresetEntry>[];
    for (var i = 0; i < 10; i++) {
      final preset = i < presets.length ? presets[i] : null;
      final code = '${i + 1}A';
      entries.add(
        _PresetEntry(
          id: preset?.id,
          name: preset?.name ?? _draftPresetNames[i] ?? code,
          code: code,
          bank: 'A',
          slot: i,
        ),
      );
    }
    final currentId = controller.currentPresetId;
    if (currentId != null && !entries.any((entry) => entry.id == currentId)) {
      final slot = _selectedPresetSlot.clamp(0, 9);
      entries[slot] = _PresetEntry(
        id: currentId,
        name: controller.currentPresetName ?? 'Untitled preset',
        code: '${slot + 1}A',
        bank: 'A',
        slot: slot,
      );
    }
    return entries;
  }

  _PresetEntry _activeEntry(ToneController controller, List<_PresetEntry> entries) {
    final currentId = controller.currentPresetId;
    if (currentId != null) {
      for (final entry in entries) {
        if (entry.id == currentId) return entry;
      }
      return entries.first;
    }
    final slot = _selectedPresetSlot.clamp(0, entries.length - 1);
    final entry = entries[slot];
    if (entry.id == null) return entry;
    // A saved preset in the current slot is not active until it is loaded.
    return _PresetEntry(
      id: null,
      name: _draftPresetNames[slot] ?? entry.name,
      code: entry.code,
      bank: entry.bank,
      slot: slot,
    );
  }

  Future<void> _openPresetMenu() async {
    final triggerContext = _presetTriggerKey.currentContext;
    if (triggerContext == null) return;
    final box = triggerContext.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;

    final controller = widget.controller;
    final entries = _presetEntries(controller);
    final visible = _showAllBanks
        ? entries
        : entries.where((entry) => entry.bank == _selectedBank).toList();
    final activeSlot = controller.currentPresetId != null
        ? _activeEntry(controller, entries).slot
        : entries[_selectedPresetSlot.clamp(0, entries.length - 1)].id == null
            ? _selectedPresetSlot.clamp(0, entries.length - 1)
            : null;
    final offset = box.localToGlobal(Offset.zero, ancestor: overlay);
    final position = RelativeRect.fromLTRB(
      offset.dx,
      offset.dy + box.size.height + 2,
      overlay.size.width - offset.dx - box.size.width,
      overlay.size.height - offset.dy - box.size.height,
    );

    final items = <PopupMenuEntry<_PresetMenuResult>>[
      if (visible.isEmpty)
        const PopupMenuItem<_PresetMenuResult>(
          enabled: false,
          height: 40,
          child: Text(
            'No presets in this bank',
            style: TextStyle(color: _rigMuted, fontSize: ToneTypeScale.bodySmall),
          ),
        ),
      for (final entry in visible)
        PopupMenuItem<_PresetMenuResult>(
          value: _PresetMenuResult(entry, _PresetMenuAction.select),
          height: 42,
          padding: EdgeInsets.zero,
          child: SizedBox(
            width: 352,
            child: Row(
              children: [
                const SizedBox(width: ToneSpacing.tightPlus),
                Container(
                  width: 31,
                  padding: const EdgeInsets.symmetric(vertical: ToneSpacing.micro),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF282828),
                    borderRadius: BorderRadius.circular(ToneRadii.tiny),
                  ),
                  child: Text(
                    entry.code,
                    style: const TextStyle(
                      color: Color(0xFFE8E8E8),
                      fontSize: ToneTypeScale.caption,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: ToneSpacing.xs),
                Expanded(
                  child: Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: entry.slot == activeSlot
                          ? const Color(0xFFF1F1F1)
                          : const Color(0xFFC5C5C5),
                      fontSize: ToneTypeScale.bodyEmphasis,
                      fontWeight: entry.slot == activeSlot
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (entry.slot == activeSlot)
                  const Padding(
                    padding: EdgeInsets.only(left: ToneSpacing.xxs),
                    child: Icon(Icons.check_rounded, size: 15, color: Color(0xFFF4D21C)),
                  ),
                if (ToneController.isBuiltinPresetId(entry.id))
                  IconButton(
                    key: ValueKey('preset-reset-${entry.id}'),
                    tooltip: 'Reset preset',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: ToneControlMetrics.minTapTarget, height: ToneControlMetrics.minTapTarget),
                    onPressed: () => Navigator.of(context).pop(
                      _PresetMenuResult(entry, _PresetMenuAction.reset),
                    ),
                    icon: const Icon(Icons.restart_alt_rounded, size: 17, color: Color(0xFFBDBDBD)),
                  ),
                IconButton(
                  tooltip: 'Rename preset',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: ToneControlMetrics.minTapTarget, height: ToneControlMetrics.minTapTarget),
                  onPressed: () => Navigator.of(context).pop(
                    _PresetMenuResult(entry, _PresetMenuAction.rename),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFFBDBDBD)),
                ),
                IconButton(
                  tooltip: 'Delete preset',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: ToneControlMetrics.minTapTarget, height: ToneControlMetrics.minTapTarget),
                  onPressed: () => Navigator.of(context).pop(
                    _PresetMenuResult(entry, _PresetMenuAction.delete),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 17, color: Color(0xFFBDBDBD)),
                ),
              ],
            ),
          ),
        ),
    ];

    final result = await showMenu<_PresetMenuResult>(
      context: context,
      position: position,
      items: items,
      color: const Color(0xFF1B1B1B),
      elevation: 14,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ToneRadii.tile),
        side: const BorderSide(color: Color(0x24FFFFFF)),
      ),
    );
    if (!mounted || result == null) return;
    switch (result.action) {
      case _PresetMenuAction.rename:
        await _renamePreset(result.entry);
      case _PresetMenuAction.delete:
        await _deletePreset(result.entry);
      case _PresetMenuAction.reset:
        await _resetPreset(result.entry);
      case _PresetMenuAction.select:
        await _selectPreset(result.entry);
    }
  }

  Future<bool> _confirmDiscardEdits() async {
    if (!widget.controller.hasUnsavedChanges) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF171717),
        title: const Text(
          'Discard unsaved changes?',
          style: TextStyle(color: _rigText, fontSize: ToneTypeScale.titleEmphasis, fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'This preset has edits that are not saved. If you switch presets, these edits will be lost.',
          style: TextStyle(color: _rigMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('discard-edits-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _selectPreset(_PresetEntry entry) async {
    final id = entry.id;
    if (!await _confirmDiscardEdits() || !mounted) return;
    try {
      if (id == null) {
        await widget.controller.loadEmptyPreset();
        if (!mounted) return;
        setState(() {
          _selectedPresetSlot = entry.slot;
          _draftPresetNames.putIfAbsent(entry.slot, () => entry.name);
          _selectedBank = entry.bank;
          _showAllBanks = false;
          _selectedSlot = null;
        });
        return;
      }
      await widget.controller.loadPreset(id);
      if (!mounted) return;
      setState(() {
        _selectedPresetSlot = entry.slot;
        _selectedBank = entry.bank;
        _showAllBanks = false;
      });
    } catch (error) {
      if (mounted) _showRigNotice(context, 'Could not load preset: $error');
    }
  }

  Future<String?> _askPresetName(
    String title,
    String initial, {
    String confirmLabel = 'Rename',
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _PresetNameDialog(
        title: title,
        initialName: initial,
        confirmLabel: confirmLabel,
      ),
    );
  }

  Future<void> _renamePreset(_PresetEntry entry) async {
    final name = await _askPresetName('Rename preset', entry.name);
    if (!mounted || name == null || name.isEmpty) return;
    if (name.length > 80) {
      _showRigNotice(context, 'Preset name must be 80 characters or fewer.');
      return;
    }
    if (entry.id == null) {
      setState(() => _draftPresetNames[entry.slot] = name);
      return;
    }
    try {
      await widget.controller.renamePreset(entry.id!, name);
      if (!mounted) return;
    } catch (error) {
      if (mounted) _showRigNotice(context, 'Could not rename preset: $error');
    }
  }

  Future<void> _savePreset() async {
    final controller = widget.controller;
    final entries = _presetEntries(controller);
    final active = _activeEntry(controller, entries);
    try {
      await controller.saveCurrentPreset(
        active.name,
        chainLayout: _chainIds(),
        scenes: _scenes,
        stompAssignments: _stompAssignments,
        activeScene: _activeScene,
      );
      if (!mounted) return;
      final savedEntries = _presetEntries(controller);
      final savedActive = _activeEntry(controller, savedEntries);
      setState(() {
        _selectedPresetSlot = savedActive.slot;
        _draftPresetNames.remove(savedActive.slot);
        _selectedBank = savedActive.bank;
        _showAllBanks = false;
      });
    } catch (error) {
      if (mounted) _showRigNotice(context, 'Could not save preset: $error');
    }
  }

  Future<void> _addPreset() async {
    final name = await _askPresetName(
      'Add preset',
      'New preset',
      confirmLabel: 'Add',
    );
    if (!mounted || name == null || name.isEmpty) return;
    if (name.length > 80) {
      _showRigNotice(context, 'Preset name must be 80 characters or fewer.');
      return;
    }
    try {
      await widget.controller.createPreset(
        name,
        chainLayout: _chainIds(),
        scenes: _scenes,
        stompAssignments: _stompAssignments,
        activeScene: _activeScene,
      );
      if (!mounted) return;
      final entries = _presetEntries(widget.controller);
      final active = _activeEntry(widget.controller, entries);
      setState(() {
        _selectedPresetSlot = active.slot;
        _draftPresetNames.remove(active.slot);
        _selectedBank = active.bank;
        _showAllBanks = false;
      });
    } catch (error) {
      if (mounted) _showRigNotice(context, 'Could not add preset: $error');
    }
  }

  Future<void> _resetPreset(_PresetEntry entry) async {
    final id = entry.id;
    if (!ToneController.isBuiltinPresetId(id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF171717),
        title: const Text(
          'Reset preset?',
          style: TextStyle(color: _rigText, fontSize: ToneTypeScale.titleEmphasis, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Reset "${entry.name}" to factory settings? Edits, scenes, and stomp setup for this preset will be removed.',
          style: const TextStyle(color: _rigMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('preset-reset-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await widget.controller.resetBuiltinPreset(id!);
      if (!mounted) return;
      _showRigNotice(context, 'Preset reset to factory settings.');
    } catch (error) {
      if (mounted) _showRigNotice(context, 'Could not reset preset: $error');
    }
  }

  Future<void> _deletePreset(_PresetEntry entry) async {
    final id = entry.id;
    if (id == null) {
      _showRigNotice(context, 'Save this preset before deleting it.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF171717),
        title: const Text(
          'Delete preset?',
          style: TextStyle(color: _rigText, fontSize: ToneTypeScale.titleEmphasis, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Delete "${entry.name}" from this device?',
          style: const TextStyle(color: _rigMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await widget.controller.deletePreset(id);
      if (!mounted) return;
      setState(() {
        _selectedPresetSlot = 0;
        _draftPresetNames.clear();
        _selectedBank = 'A';
        _showAllBanks = false;
        _activeScene = 0;
        _resetScenes();
      });
    } catch (error) {
      if (mounted) _showRigNotice(context, 'Could not delete preset: $error');
    }
  }

  Future<void> _deleteCurrentPreset() async {
    final controller = widget.controller;
    final entries = _presetEntries(controller);
    await _deletePreset(_activeEntry(controller, entries));
  }

  Future<void> _stepPreset(int delta) async {
    final controller = widget.controller;
    final entries = _presetEntries(controller);
    if (entries.isEmpty) return;
    final active = _activeEntry(controller, entries);
    final currentIndex = entries.indexWhere((entry) => entry.slot == active.slot);
    final targetIndex = (currentIndex + delta + entries.length) % entries.length;
    await _selectPreset(entries[targetIndex]);
  }

  Future<void> _handleMenuAction(String action) async {
    switch (action) {
      case 'add':
        await _addPreset();
      case 'delete':
        await _deleteCurrentPreset();
      case 'rename':
        final controller = widget.controller;
        final entries = _presetEntries(controller);
        await _renamePreset(_activeEntry(controller, entries));
      case 'refresh':
        await widget.controller.loadPresets();
    }
  }

  RoutingStageBlock _stageBlock(
    _RigBlock block,
    ToneController controller, {
    bool output = false,
    bool selected = false,
    String? id,
  }) {
    final isOutput = output || block.id == 'output' || block.id.startsWith('output_');
    final isRouting = isOutput || block.family == 'Routing';
    return RoutingStageBlock(
      id: id ?? block.id,
      label: block.name,
      color: _routingColor(block),
      enabled: block.hasBypass ? controller.enabled(block.id) : true,
      selected: selected,
      icon: isOutput ? null : _blockIcon(block),
      art: isRouting ? null : _rigBlockArt(block, 19),
      output: isOutput,
    );
  }

  @override
  Widget build(BuildContext context) {
    final modeScreenKey = switch (widget.mode) {
      RigMode.preset => 'preset-mode-screen',
      RigMode.scene => 'scene-mode-screen',
      RigMode.stomp => 'stomp-mode-screen',
    };
    return Container(
      key: ValueKey(modeScreenKey),
      child: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
        final controller = widget.controller;
        final selected = _selectedBlock;
        final entries = _presetEntries(controller);
        final active = _activeEntry(controller, entries);

        return LayoutBuilder(
          builder: (context, constraints) {
            final compactLandscape =
                constraints.maxHeight < 620 && constraints.maxWidth > constraints.maxHeight;
            final needsRoomyParameters = selected?.id == 'eq_parametric' ||
                (selected?.id.startsWith('cab_') ?? false) ||
                selected?.id == 'nam_amp';
            final parameterHeight = needsRoomyParameters
                ? (constraints.maxHeight * math.max(_paramsHeight, 0.50))
                    .clamp(224.0, 480.0)
                    .toDouble()
                : (constraints.maxHeight * _paramsHeight)
                    .clamp(176.0, 420.0)
                    .toDouble();
            final sceneLetter = String.fromCharCode(65 + _activeScene);
            final selectedBank = switch (widget.mode) {
              RigMode.preset => _selectedBank,
              RigMode.scene => sceneLetter,
              RigMode.stomp => '',
            };
            final displayCode = switch (widget.mode) {
              RigMode.preset => active.code,
              RigMode.scene => 'SCENE $sceneLetter',
              RigMode.stomp => 'STOMP',
            };
            final displayName = switch (widget.mode) {
              RigMode.preset => active.name,
              RigMode.scene => _scenes[_activeScene] == null
                  ? 'Empty scene · tap a switch to capture'
                  : _scenes[_activeScene]!.name.trim().isNotEmpty
                      ? _scenes[_activeScene]!.name
                      : 'Saved scene snapshot',
              RigMode.stomp => 'Footswitch control',
            };
            final litSwitches = switch (widget.mode) {
              RigMode.preset => const <String>{},
              RigMode.scene => {
                  for (var i = 0; i < _scenes.length; i++)
                    if (_scenes[i] != null) String.fromCharCode(65 + i),
                },
              RigMode.stomp => _litStomps(controller),
            };
            final allBanksLabel = switch (widget.mode) {
              RigMode.preset => 'All',
              RigMode.scene => 'Save',
              RigMode.stomp => 'Assign',
            };
            final allBanksSubLabel = switch (widget.mode) {
              RigMode.preset => 'BANKS',
              RigMode.scene => 'SCENE',
              RigMode.stomp => 'SWITCH',
            };
            final canRemoveSelected = selected != null &&
                _selectedSlot != null &&
                _selectedSlot! >= 0 &&
                selected.id != 'input' &&
                selected.id != 'output';

            final stage = RoutingStage(
              chain: [
                for (final block in _chain)
                  block == null ? null : _stageBlock(block, controller),
              ],
              outputs: [
                _stageBlock(
                  _output1Block,
                  controller,
                  output: true,
                  selected: _selectedSlot == -1,
                ),
              ],
              selectedSlot: _selectedSlot,
              selectedInput: _selectedSlot == -2
                  ? (_selectedIoBlock?.id == 'input_2' ? 1 : 0)
                  : null,
              activeCode: displayCode,
              activeName: displayName,
              edited: widget.mode == RigMode.preset && controller.hasUnsavedChanges,
              selectedBank: selectedBank,
              showAllBanks: widget.mode == RigMode.preset && _showAllBanks,
              saveMode: _pendingSaveTarget != null,
              onSaveTargetSelected: (target) => setState(() => _pendingSaveTarget = target),
              litSwitches: litSwitches,
              allBanksLabel: allBanksLabel,
              allBanksSubLabel: allBanksSubLabel,
              triggerKey: _presetTriggerKey,
              separateB: controller.mixerSeparateB,
              splitColumn: controller.splitterColumn,
              mixColumn: controller.mixerColumn,
              onSplitColumnChanged: (value) =>
                  controller.setSplitterColumn(value),
              onMixerColumnChanged: (value) =>
                  controller.setMixerColumn(value),
              onSplitterTap: () => _openSplitterDialog(0),
              onMixerTap: () => _openMixerDialog(0),
              onSlotTap: _selectSlot,
              onEmptySlotTap: (slot) => _openFxChooser(preferredSlot: slot),
              onInputTap: _selectInput,
              onOutputTap: _selectOutput,
              onAddTap: () => _openFxChooser(),
              onPresetTap: _openPresetMenu,
              onSave: _savePreset,
              onPrevious: () => _stepPreset(-1),
              onNext: () => _stepPreset(1),
              onBankSelected: _handleBankSelected,
              onAllBanks: _handleAllBanksAction,
              onMenuAction: _handleMenuAction,
              canUndo: _undoIndex > 0,
              canRedo: _undoIndex < _undoHistory.length - 1,
              onUndo: _undo,
              onRedo: _redo,
              showHistory: !_paramsFullscreen,
              onMoveSlot: _moveBlock,
            );

            if (_paramsFullscreen && selected != null) {
              return Stack(
                children: [
                  Positioned.fill(child: stage),
                  Positioned.fill(
                    child: _BottomParameterPanel(
                      block: selected,
                      controller: controller,
                      parameterPage: _selectedParameterPage,
                      onParameterPageChanged: (page) => setState(() => _selectedParameterPage = page),
                      fullScreen: true,
                      canUndo: _undoIndex > 0,
                      canRedo: _undoIndex < _undoHistory.length - 1,
                      onUndo: _undo,
                      onRedo: _redo,
                      onRemove: canRemoveSelected ? _removeSelected : null,
                      onSwapBlock: _openSwapDialog,
                      onBlockAction: _handleBlockAction,
                      canPaste: _copiedBlock != null,
                      onToggleFullscreen: () => setState(() => _paramsFullscreen = false),
                      onClose: () => setState(() {
                        _selectedSlot = null;
                        _selectedOutputRow = null;
                        _selectedIoBlock = null;
                        _selectedParameterPage = 0;
                        _paramsFullscreen = false;
                      }),
                    ),
                  ),
                ],
              );
            }

            if (compactLandscape) {
              final overlayHeight = (constraints.maxHeight *
                      (needsRoomyParameters ? 0.70 : 0.64))
                  .clamp(
                    needsRoomyParameters ? 248.0 : 232.0,
                    needsRoomyParameters ? 330.0 : 272.0,
                  )
                  .toDouble();
              return Stack(
                children: [
                  Positioned.fill(child: stage),
                  if (selected != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: overlayHeight,
                      child: Material(
                        color: _rigDock,
                        elevation: 16,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            border: Border(top: BorderSide(color: Color(0x24FFFFFF))),
                          ),
                          child: _BottomParameterPanel(
                            block: selected,
                            controller: controller,
                            parameterPage: _selectedParameterPage,
                            onParameterPageChanged: (page) => setState(() => _selectedParameterPage = page),
                            onRemove: canRemoveSelected ? _removeSelected : null,
                            onSwapBlock: _openSwapDialog,
                            onBlockAction: _handleBlockAction,
                            canPaste: _copiedBlock != null,
                            onToggleFullscreen: () => setState(() => _paramsFullscreen = true),
                            onClose: () => setState(() {
                              _selectedSlot = null;
                              _selectedOutputRow = null;
                              _selectedIoBlock = null;
                              _selectedParameterPage = 0;
                            }),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            }

            return Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(ToneSpacing.xs, ToneSpacing.xs, ToneSpacing.xs, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(ToneRadii.panel),
                      child: stage,
                    ),
                  ),
                ),
                Container(
                  decoration: const BoxDecoration(
                    color: _rigPanel,
                    border: Border(
                      top: BorderSide(color: Color(0x1FFFFFFF)),
                    ),
                  ),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 48,
                        child: Row(
                          children: [
                            const SizedBox(width: ToneSpacing.xxs),
                            IconButton(
                              key: const ValueKey('rig-mixer-0'),
                              tooltip: 'Mixer rows 1-2',
                              icon: const Icon(Icons.tune_rounded, size: 17),
                              onPressed: () => _openMixerDialog(0),
                              color: _rigCyan,
                            ),
                            Expanded(
                              child: MouseRegion(
                                cursor: SystemMouseCursors.resizeUpDown,
                                child: GestureDetector(
                                  key: const ValueKey('params-expand-handle'),
                                  behavior: HitTestBehavior.opaque,
                                  onVerticalDragUpdate: (details) {
                                    setState(() {
                                      _paramsHeight = (_paramsHeight -
                                              details.delta.dy / constraints.maxHeight)
                                          .clamp(0.30, 0.72);
                                    });
                                    _saveParamsHeight();
                                  },
                                  child: SizedBox(
                                    height: 48,
                                    child: Center(
                                      child: Container(
                                        width: 46,
                                        height: 4,
                                        decoration: BoxDecoration(
                                          color: _rigMuted.withValues(alpha: 0.65),
                                          borderRadius: BorderRadius.circular(ToneRadii.control),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: ToneSpacing.sm),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: parameterHeight - 14,
                        child: _BottomParameterPanel(
                          block: selected,
                          controller: controller,
                          parameterPage: _selectedParameterPage,
                          onParameterPageChanged: (page) => setState(() => _selectedParameterPage = page),
                          onRemove: canRemoveSelected ? _removeSelected : null,
                          onSwapBlock: _openSwapDialog,
                          onBlockAction: _handleBlockAction,
                          canPaste: _copiedBlock != null,
                          onToggleFullscreen: () => setState(() => _paramsFullscreen = true),
                          onClose: () => setState(() {
                            _selectedSlot = null;
                            _selectedOutputRow = null;
                            _selectedIoBlock = null;
                            _selectedParameterPage = 0;
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    ),
  );
  }
}

class _PresetEntry {
  const _PresetEntry({
    required this.id,
    required this.name,
    required this.code,
    required this.bank,
    required this.slot,
  });

  final String? id;
  final String name;
  final String code;
  final String bank;
  final int slot;
}

enum _PresetMenuAction { select, rename, delete, reset }

class _PresetMenuResult {
  const _PresetMenuResult(this.entry, this.action);

  final _PresetEntry entry;
  final _PresetMenuAction action;
}

class _PresetNameDialog extends StatelessWidget {
  const _PresetNameDialog({
    required this.title,
    required this.initialName,
    required this.confirmLabel,
  });

  final String title;
  final String initialName;
  final String confirmLabel;

  @override
  Widget build(BuildContext context) {
    return ToneTextPromptDialog(
      title: title,
      initialValue: initialName,
      confirmLabel: confirmLabel,
      hintText: 'Preset name',
    );
  }
}

const Map<String, Color> _blockColors = {
  'input': Color(0xFFF4D21C),
  'output': Color(0xFF206CFF),
  'output_1': Color(0xFF206CFF),
  'output_2': Color(0xFF4B8BFF),
  // Dynamics: warm gate family and distinct compressor personalities.
  'gate': Color(0xFFEB7A24),
  'gate_utility': Color(0xFFF09A3E),
  'gate_adaptive': Color(0xFFD9A441),
  'gate_sidechain': Color(0xFFC77A2A),
  'compressor': Color(0xFFE5322D),
  'compressor_vintage': Color(0xFFD45B4B),
  'compressor_studio': Color(0xFFC94F6A),
  'compressor_vca': Color(0xFFAD3E55),
  'compressor_tube': Color(0xFFE06C3F),
  'compressor_digital': Color(0xFF6152D9),
  // Amps: saturated orange and amber shades.
  'amp': Color(0xFFF08A32),
  'amp_edge': Color(0xFFE6A23C),
  'amp_overdrive': Color(0xFFE0662B),
  'amp_lead': Color(0xFFD9534F),
  'nam_amp': Color(0xFF2AB3A6),
  // Cabs: cabinet wood and speaker tones.
  'cab_chime': Color(0xFF4A90D9),
  'cab_american': Color(0xFF4CAF50),
  'cab_british': Color(0xFFD2B48C),
  'cab_orange': Color(0xFFFF8C00),
  // EQ: violet shades.
  'eq_parametric': Color(0xFF7B3FE4),
  'eq_dynamic': Color(0xFF9A5CF0),
  'eq_tonestack': Color(0xFF6D4AD8),
  'eq_vintage': Color(0xFF8A63C9),
  // Drive: gold, yellow, and fuzz shades.
  'drive': Color(0xFFF0B41C),
  'drive_gold': Color(0xFFE8A317),
  'drive_timmy': Color(0xFFE6C84A),
  'drive_rat': Color(0xFFD99A1E),
  'drive_vintage_fuzz': Color(0xFFD9772E),
  'drive_sustain_fuzz': Color(0xFFC9A227),
  'drive_clean_booster': Color(0xFFF2CE5C),
  // Reverb: fresh green shades.
  'reverb_hall': Color(0xFF1FC94B),
  'reverb_plate': Color(0xFF2DBE6C),
  'reverb_spring': Color(0xFF35A87A),
  'reverb_shimmer': Color(0xFF4CC9A0),
  'reverb_cloud': Color(0xFF5EB89E),
  'reverb_bloom': Color(0xFF3E9E68),
  // Delay: cyan and blue shades.
  'delay': Color(0xFF1FD7CE),
  'delay_warm': Color(0xFF2BBFC9),
  'delay_tape': Color(0xFF3BA7C9),
  'delay_dual': Color(0xFF1FA8D8),
  'delay_slap': Color(0xFF42D4E0),
  // Modulation: teal and blue shades.
  'mod_chorus': Color(0xFF22C7B8),
  'mod_flanger': Color(0xFF2E9FD4),
  'mod_phaser': Color(0xFF5B8DEF),
  'mod_tremolo': Color(0xFF3DBB8A),
  'mod_vibrato': Color(0xFF2D9F9F),
  // Pitch: magenta shades.
  'pitch_octave': Color(0xFFEA5AA8),
  'pitch_chromatic': Color(0xFFD65BD6),
  'pitch_expression': Color(0xFFB65CE0),
  // Utility: cool blue and teal shades.
  'volume': Color(0xFF50ACB8),
  'gain': Color(0xFF6FA8DC),
  'phase_doctor': Color(0xFF8B9CF0),
  'blend': Color(0xFFA78BFA),
  'doubler': Color(0xFF7DD3FC),
};

Color _routingColor(_RigBlock block) {
  final aiPedal = block.aiPedal;
  if (aiPedal != null) return aiPedal.bodyColor;
  final base = _baseRoutingColor(block);
  return blockArtColor(
    family: block.family,
    model: block.model,
    name: block.name,
    fallback: base,
  );
}

Widget _rigBlockArt(_RigBlock block, double size) {
  final aiPedal = block.aiPedal;
  if (aiPedal != null) {
    return CustomPedalArt(pedal: aiPedal, size: size);
  }
  return blockArt(
    family: block.family,
    name: block.name,
    model: block.model,
    color: _routingColor(block),
    size: size,
  );
}

Color _baseRoutingColor(_RigBlock block) {
  if (block.id.startsWith('output_')) return const Color(0xFF206CFF);
  final explicit = _blockColors[block.id];
  if (explicit != null) return explicit;
  switch (block.family) {
    case 'Amp':
      return const Color(0xFFF08A32);
    case 'Cab':
      return const Color(0xFFD69A4A);
    case 'Dynamics':
      return const Color(0xFFEB7A24);
    case 'Drive':
      return const Color(0xFFF0B41C);
    case 'EQ':
      return const Color(0xFF7B3FE4);
    case 'Delay':
      return const Color(0xFF1FD7CE);
    case 'Reverb':
      return const Color(0xFF1FC94B);
    case 'Modulation':
      return const Color(0xFF22C7B8);
    case 'Pitch':
      return const Color(0xFFEA5AA8);
    case 'Utility':
      return const Color(0xFF50ACB8);
    default:
      return const Color(0xFFC9CED3);
  }
}

IconData _blockIcon(_RigBlock block) {
  for (final family in _fxFamilies) {
    if (family.name == block.family) return family.icon;
  }
  return block.icon;
}

class _FxChooserDialog extends StatefulWidget {
  const _FxChooserDialog({
    required this.families,
    required this.catalog,
    required this.initialFamily,
    required this.controller,
    this.lockFamily = false,
    this.title = 'Add effect',
    this.subtitle = 'Choose an effect to place on the routing stage.',
    this.currentId,
    this.currentSourceId,
  });

  final List<_FxFamily> families;
  final Map<String, List<_RigBlock>> catalog;
  final String initialFamily;
  final ToneController controller;
  final bool lockFamily;
  final String title;
  final String subtitle;
  final String? currentId;
  final String? currentSourceId;

  @override
  State<_FxChooserDialog> createState() => _FxChooserDialogState();
}

class _FxChooserDialogState extends State<_FxChooserDialog> {
  static const _familyRowHeight = 48.0;
  static const _familyRowGap = 4.0;

  late String _family = widget.initialFamily;
  final ScrollController _familyScroll = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_familyScroll.hasClients) return;
      final index = widget.families.indexWhere((family) => family.name == _family);
      if (index <= 0) return;
      final target = (index * (_familyRowHeight + _familyRowGap)).clamp(
        0.0,
        _familyScroll.position.maxScrollExtent,
      );
      _familyScroll.jumpTo(target);
    });
  }

  @override
  void dispose() {
    _familyScroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    // Uploaded NAM captures replace the old static NAM entry in the catalog.
    final catalog = <String, List<_RigBlock>>{
      for (final entry in widget.catalog.entries)
        if (!widget.lockFamily || entry.key == widget.initialFamily)
          entry.key: entry.key == 'NAM'
              ? [
                  for (final model in widget.controller.namModels)
                    _namCaptureBlock(model),
                ]
              : entry.value,
    };
    final variants = query.isEmpty
        ? catalog[_family] ?? const <_RigBlock>[]
        : [
            for (final family in catalog.entries)
              for (final block in family.value)
                if (block.name.toLowerCase().contains(query) ||
                    block.model.toLowerCase().contains(query) ||
                    family.key.toLowerCase().contains(query))
                  block,
          ];
    final resultHeading = query.isEmpty ? _family.toUpperCase() : 'SEARCH RESULTS';
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: ToneSpacing.md, vertical: ToneSpacing.dense),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 660;
          final height = math.min(760.0, constraints.maxHeight);
          final familyWidth = compact ? 128.0 : 150.0;
          return SizedBox(
            width: 760,
            height: height,
            child: Container(
              key: ValueKey(widget.lockFamily ? 'swap-fx-dialog' : 'add-fx-dialog'),
              padding: EdgeInsets.all(compact ? ToneSpacing.medium : ToneSpacing.md),
              decoration: BoxDecoration(
                color: const Color(0xFF0D1520),
                borderRadius: BorderRadius.circular(ToneRadii.expanded),
                border: Border.all(color: const Color(0x24FFFFFF)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x99000000),
                    blurRadius: 32,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: _rigCyan.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(ToneRadii.tile),
                        ),
                        child: Icon(
                          widget.lockFamily
                              ? Icons.swap_horiz_rounded
                              : Icons.add_rounded,
                          color: _rigCyan,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: ToneSpacing.dense),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: const TextStyle(
                                color: _rigText,
                                fontSize: ToneTypeScale.titleEmphasis,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: ToneSpacing.nano),
                            Text(
                              widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: _rigMuted, fontSize: ToneTypeScale.captionEmphasis),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close FX chooser',
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, color: _rigMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: ToneSpacing.dense),
                  const Divider(height: 1, color: Color(0x1AFFFFFF)),
                  const SizedBox(height: ToneSpacing.dense),
                  SizedBox(
                    height: 38,
                    child: TextField(
                      key: const ValueKey('fx-chooser-search'),
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.bodySmall),
                      cursorColor: _rigCyan,
                      decoration: InputDecoration(
                        hintText: 'Search effects, models, or categories',
                        hintStyle: const TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption),
                        prefixIcon: const Icon(Icons.search_rounded, color: _rigMuted, size: 18),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.close_rounded, size: 16),
                                color: _rigMuted,
                              ),
                        filled: true,
                        fillColor: _rigCard,
                        contentPadding: const EdgeInsets.symmetric(vertical: ToneSpacing.xs),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(ToneRadii.tile),
                          borderSide: const BorderSide(color: Color(0x20FFFFFF)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(ToneRadii.tile),
                          borderSide: const BorderSide(color: Color(0x20FFFFFF)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(ToneRadii.tile),
                          borderSide: const BorderSide(color: _rigCyan, width: 1.2),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: ToneSpacing.dense),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!widget.lockFamily) SizedBox(
                          width: familyWidth,
                          child: ListView.separated(
                            key: const ValueKey('fx-chooser-families'),
                            controller: _familyScroll,
                            padding: EdgeInsets.zero,
                            itemCount: widget.families.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: _familyRowGap),
                            itemBuilder: (context, index) {
                              final family = widget.families[index];
                              final selected = family.name == _family;
                              return Material(
                                color: selected
                                    ? _rigCyan.withValues(alpha: 0.16)
                                    : _rigCard,
                                borderRadius: BorderRadius.circular(ToneRadii.control),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  key: ValueKey(
                                    'fx-chooser-family-${family.name}',
                                  ),
                                  onTap: () {
                                    _searchController.clear();
                                    setState(() {
                                      _family = family.name;
                                      _query = '';
                                    });
                                  },
                                  child: SizedBox(
                                    height: _familyRowHeight,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: ToneSpacing.dense,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            family.icon,
                                            size: 16,
                                            color: selected
                                                ? _rigCyan
                                                : _rigMuted,
                                          ),
                                          const SizedBox(width: ToneSpacing.xs),
                                          Expanded(
                                            child: Text(
                                              family.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: selected
                                                    ? _rigText
                                                    : _rigMuted,
                                                fontSize: ToneTypeScale.bodyEmphasis,
                                                fontWeight: selected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        if (!widget.lockFamily)
                          const SizedBox(width: ToneSpacing.dense),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    widget.lockFamily ? widget.initialFamily.toUpperCase() : resultHeading,
                                    style: const TextStyle(
                                      color: _rigText,
                                      fontSize: ToneTypeScale.caption,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${variants.length} FX',
                                    style: const TextStyle(
                                      color: _rigMuted,
                                      fontSize: ToneTypeScale.caption,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: ToneSpacing.tight),
                              Expanded(
                                child: variants.isEmpty
                                    ? Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.search_off_rounded, color: _rigMuted, size: 24),
                                            const SizedBox(height: ToneSpacing.xs),
                                            Text(
                                              _family == 'Custom' && query.isEmpty
                                                  ? 'No custom pedals yet'
                                                  : 'No matching effects',
                                              style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w700),
                                            ),
                                            const SizedBox(height: ToneSpacing.micro),
                                            Text(
                                              _family == 'Custom' && query.isEmpty
                                                  ? 'Create a pedal in AI Pedal Maker, then add it to the rig.'
                                                  : 'Try another name or category.',
                                              style: const TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption),
                                            ),
                                          ],
                                        ),
                                      )
                                    : ListView.separated(
                                  padding: EdgeInsets.zero,
                                  itemCount: variants.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: ToneSpacing.fine),
                                  itemBuilder: (context, index) {
                                    final block = variants[index];
                                    return Material(
                                      color: _rigCard,
                                      borderRadius: BorderRadius.circular(ToneRadii.control),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        key: ValueKey(
                                          'fx-chooser-item-${block.id}${block.sourceId != null ? '-${block.sourceId}' : ''}',
                                        ),
                                        onTap: () async {
                                          final sourceId = block.sourceId;
                                          if (sourceId != null) {
                                            final loaded = await widget
                                                .controller
                                                .loadNamModel(sourceId);
                                            if (!context.mounted) return;
                                            if (!loaded) {
                                              final error = widget
                                                  .controller
                                                  .namModelError;
                                              if (error != null &&
                                                  error.isNotEmpty) {
                                                ScaffoldMessenger.maybeOf(context)
                                                    ?.showSnackBar(
                                                  SnackBar(
                                                    content: Text(error),
                                                    behavior: SnackBarBehavior
                                                        .floating,
                                                  ),
                                                );
                                              }
                                              return;
                                            }
                                          }
                                          Navigator.of(context).pop(block);
                                        },
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            minHeight: 52,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: ToneSpacing.dense,
                                              vertical: ToneSpacing.xs,
                                            ),
                                            child: Row(
                                              children: [
                                                if (block.aiPedal != null)
                                                  CustomPedalArt(
                                                    pedal: block.aiPedal!,
                                                    size: 19,
                                                  )
                                                else
                                                  blockArt(
                                                    family: block.family,
                                                    name: block.name,
                                                    model: block.model,
                                                    color: _routingColor(block),
                                                    size: 19,
                                                  ),
                                                const SizedBox(width: ToneSpacing.inline),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        block.name,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          color: _rigText,
                                                          fontSize: ToneTypeScale.bodySmall,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                      const SizedBox(height: ToneSpacing.nano),
                                                      Text(
                                                        block.model.isEmpty
                                                            ? block.family.toUpperCase()
                                                            : '${block.family.toUpperCase()} · ${block.model}',
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: const TextStyle(
                                                          color: _rigMuted,
                                                          fontSize: ToneTypeScale.caption,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: ToneSpacing.tight,
                                                        vertical: ToneSpacing.micro,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: block.isNative
                                                        ? _rigTeal.withValues(
                                                            alpha: 0.14,
                                                          )
                                                        : Colors.amber
                                                            .withValues(
                                                              alpha: 0.12,
                                                            ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          5,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    block.isNative
                                                        ? 'DSP'
                                                        : 'PREVIEW',
                                                    style: TextStyle(
                                                      color: block.isNative
                                                          ? _rigTeal
                                                          : Colors
                                                                .amber
                                                                .shade600,
                                                      fontSize: ToneTypeScale.caption,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      letterSpacing: 0.4,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: ToneSpacing.tight),
                                                const Icon(
                                                  Icons
                                                      .add_circle_outline_rounded,
                                                  color: _rigCyan,
                                                  size: 20,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

double _parameterArtSize(String family, bool fullScreen) {
  // Normalize the rendered height across pedal/amp/cab art so the parameter
  // panel header row keeps a consistent height regardless of block family.
  final targetHeight = fullScreen ? 60.0 : 48.0;
  switch (family) {
    case 'Amp':
      return targetHeight; // AmpHeadArt height == size
    case 'Cab':
      return targetHeight / 1.25; // CabArt height == size * 1.25
    case 'NAM':
      return targetHeight / 1.40; // NamArt height == size * 1.40
    default:
      return targetHeight / 1.38; // PedalArt height == size * 1.38
  }
}

class _BottomParameterPanel extends StatefulWidget {
  const _BottomParameterPanel({
    required this.block,
    required this.controller,
    required this.parameterPage,
    required this.onParameterPageChanged,
    required this.onRemove,
    this.onSwapBlock,
    this.onBlockAction,
    this.canPaste = false,
    this.onClose,
    this.fullScreen = false,
    this.onToggleFullscreen,
    this.canUndo = false,
    this.canRedo = false,
    this.onUndo,
    this.onRedo,
  });

  final _RigBlock? block;
  final ToneController controller;
  final int parameterPage;
  final ValueChanged<int> onParameterPageChanged;
  final VoidCallback? onRemove;
  final VoidCallback? onSwapBlock;
  final ValueChanged<String>? onBlockAction;
  final bool canPaste;
  final VoidCallback? onClose;
  final bool fullScreen;
  final VoidCallback? onToggleFullscreen;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;

  @override
  State<_BottomParameterPanel> createState() => _BottomParameterPanelState();
}

class _BottomParameterPanelState extends State<_BottomParameterPanel> {
  void _onControlsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.controller.controlRevision.addListener(_onControlsChanged);
  }

  @override
  void didUpdateWidget(covariant _BottomParameterPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.controlRevision.removeListener(_onControlsChanged);
      widget.controller.controlRevision.addListener(_onControlsChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.controlRevision.removeListener(_onControlsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final block = widget.block;
    if (block == null) {
      return Container(
        color: _rigDock,
        padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.md, vertical: ToneSpacing.sm),
        alignment: Alignment.centerLeft,
        child: const Row(
          children: [
            Icon(Icons.tune_rounded, color: _rigMuted, size: 20),
            SizedBox(width: ToneSpacing.dense),
            Expanded(
              child: Text(
                'Select a block to edit its parameters.',
                style: TextStyle(color: _rigMuted, fontSize: ToneTypeScale.bodySmall),
              ),
            ),
          ],
        ),
      );
    }

    final controller = widget.controller;
    final isNamAmp = block.id == 'nam_amp';
    final isCab = block.id.startsWith('cab_');
    final isEq = block.id == 'eq_parametric';
    final isGate = block.id == 'gate' || block.id.startsWith('gate_');
    final isCompressor = const {
      'compressor',
      'compressor_vintage',
      'compressor_vca',
      'compressor_tube',
      'compressor_digital',
      'compressor_studio',
    }.contains(block.id);
    final ids = block.parameterIds;
    final labels = block.labels;
    // Cabinet tone uses one five-control page; its second page restores the
    // dual-mic placement editor with four controls for the selected mic.
    final pageCount = isCab ? 2 : (ids.isEmpty ? 0 : (ids.length + 4) ~/ 5);
    final page = pageCount == 0 ? 0 : widget.parameterPage.clamp(0, pageCount - 1).toInt();
    final first = page * 5;
    final pageIds = isCab
        ? (page == 0 ? ids.take(4).toList(growable: false) : const <int>[])
        : ids.skip(first).take(5).toList(growable: false);
    final pageLabels = isCab
        ? (page == 0 ? labels.take(4).toList(growable: false) : const <String>[])
        : labels.skip(first).take(5).toList(growable: false);
    final title = block.model.isEmpty ? block.name : block.model;

    Widget parameterControl(int index) {
      final id = pageIds[index];
      return Container(
        key: ValueKey('rig-parameter-$id'),
        margin: const EdgeInsets.symmetric(horizontal: ToneSpacing.xxs, vertical: ToneSpacing.xxs),
        padding: EdgeInsets.symmetric(
          horizontal: widget.fullScreen ? ToneSpacing.sm : ToneSpacing.tightPlus,
          vertical: widget.fullScreen ? ToneSpacing.sm : ToneSpacing.xs,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(_rigCard, _routingColor(block), 0.10)!,
              const Color(0xFF0D1622),
            ],
          ),
          borderRadius: BorderRadius.circular(ToneRadii.medium),
          border: Border.all(
            color: _routingColor(block).withValues(alpha: 0.34),
          ),
        ),
        child: _BottomParameter(
          id: id,
          label: pageLabels[index],
          value: controller.parameter(id),
          defaultValue: controller.defaultParameterValue(id),
          accentColor: _routingColor(block),
          onChanged: (value) => controller.setParameter(id, value),
        ),
      );
    }

    final panel = Container(
      color: _rigDock,
      padding: EdgeInsets.fromLTRB(
        widget.fullScreen ? ToneSpacing.xl - ToneSpacing.nano : ToneSpacing.panel - ToneSpacing.nano,
        widget.fullScreen ? ToneSpacing.md : ToneSpacing.xs - ToneSpacing.hairline,
        widget.fullScreen ? ToneSpacing.xl - ToneSpacing.nano : ToneSpacing.panel - ToneSpacing.nano,
        widget.fullScreen ? ToneSpacing.cardInset : ToneSpacing.tightPlus,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (block.family != 'Routing') ...[
                _rigBlockArt(
                  block,
                  _parameterArtSize(block.family, widget.fullScreen),
                ),
                const SizedBox(width: ToneSpacing.sm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Builder(builder: (context) {
                      final canSwap = widget.onSwapBlock != null &&
                          block.hasBypass &&
                          block.family != 'Routing';
                      final titleText = Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _rigText,
                          fontSize: widget.fullScreen
                              ? ToneTypeScale.brand
                              : ToneTypeScale.titleSmall,
                          fontWeight: FontWeight.w800,
                        ),
                      );
                      if (!canSwap) return titleText;
                      return Tooltip(
                        message: 'Tap to swap model',
                        child: InkWell(
                          key: const ValueKey('rig-swap-block'),
                          onTap: widget.onSwapBlock,
                          borderRadius: BorderRadius.circular(ToneRadii.tiny),
                          child: Row(
                            children: [
                              Flexible(child: titleText),
                              const SizedBox(width: ToneSpacing.micro),
                              const Icon(
                                Icons.swap_horiz_rounded,
                                color: _rigMuted,
                                size: 16,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: ToneSpacing.nano),
                    Text(
                      isNamAmp ? 'NEURAL AMP MODELER' : (block.isNative ? 'NATIVE DSP PARAMETERS' : 'CATALOG PREVIEW · DSP NOT CONNECTED'),
                      style: const TextStyle(
                        color: _rigMuted,
                        fontSize: ToneTypeScale.caption,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.fullScreen && widget.onUndo != null)
                IconButton(
                  key: const ValueKey('rig-undo'),
                  tooltip: 'Undo rig change',
                  onPressed: widget.canUndo ? widget.onUndo : null,
                  icon: const Icon(Icons.undo_rounded, color: _rigText),
                  disabledColor: _rigMuted.withValues(alpha: 0.35),
                  constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                ),
              if (widget.fullScreen && widget.onRedo != null)
                IconButton(
                  key: const ValueKey('rig-redo'),
                  tooltip: 'Redo rig change',
                  onPressed: widget.canRedo ? widget.onRedo : null,
                  icon: const Icon(Icons.redo_rounded, color: _rigText),
                  disabledColor: _rigMuted.withValues(alpha: 0.35),
                  constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                ),
              if (widget.onBlockAction != null)
                PopupMenuButton<String>(
                  key: const ValueKey('rig-block-menu'),
                  tooltip: 'Block actions',
                  padding: EdgeInsets.zero,
                  position: PopupMenuPosition.under,
                  color: const Color(0xFF1B1B1B),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(ToneRadii.control),
                  ),
                  constraints: const BoxConstraints(minWidth: 214),
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    color: _rigText,
                    size: 22,
                  ),
                  onSelected: widget.onBlockAction,
                  itemBuilder: (context) {
                    final isFx = block.hasBypass && block.family != 'Routing';
                    return [
                      if (isFx)
                        const PopupMenuItem<String>(
                          key: ValueKey('block-menu-swap'),
                          value: 'swap',
                          height: 44,
                          child: Row(
                            children: [
                              Icon(Icons.swap_horiz_rounded, size: 18),
                              SizedBox(width: ToneSpacing.sm),
                              Text('Swap model'),
                            ],
                          ),
                        ),
                      const PopupMenuItem<String>(
                        key: ValueKey('block-menu-copy'),
                        value: 'copy',
                        height: 44,
                        child: Row(
                          children: [
                            Icon(Icons.content_copy_rounded, size: 17),
                            SizedBox(width: ToneSpacing.sm),
                            Text('Copy block'),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        key: const ValueKey('block-menu-paste'),
                        value: 'paste',
                        enabled: widget.canPaste,
                        height: 44,
                        child: const Row(
                          children: [
                            Icon(Icons.content_paste_rounded, size: 17),
                            SizedBox(width: ToneSpacing.sm),
                            Text('Paste block'),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        key: const ValueKey('block-menu-duplicate'),
                        value: 'duplicate',
                        enabled: isFx,
                        height: 44,
                        child: const Row(
                          children: [
                            Icon(Icons.copy_all_rounded, size: 17),
                            SizedBox(width: ToneSpacing.sm),
                            Text('Duplicate block'),
                          ],
                        ),
                      ),
                      if (isFx)
                        PopupMenuItem<String>(
                          key: const ValueKey('rig-power-toggle'),
                          value: 'bypass',
                          height: 44,
                          child: Row(
                            children: [
                              Icon(
                                Icons.power_settings_new_rounded,
                                size: 18,
                                color: controller.enabled(block.id)
                                    ? _rigCyan
                                    : _rigMuted,
                              ),
                              const SizedBox(width: ToneSpacing.sm),
                              Text(controller.enabled(block.id)
                                  ? 'Bypass block'
                                  : 'Enable block'),
                            ],
                          ),
                        ),
                      if (isFx)
                        PopupMenuItem<String>(
                          key: const ValueKey('block-menu-assign'),
                          value: 'assign',
                          height: 44,
                          child: const Row(
                            children: [
                              Icon(Icons.grid_view_rounded, size: 17),
                              SizedBox(width: ToneSpacing.sm),
                              Flexible(child: Text('Assign to stomp switch')),
                            ],
                          ),
                        ),
                      if (widget.onRemove != null)
                        const PopupMenuItem<String>(
                          key: ValueKey('rig-remove-selected'),
                          value: 'remove',
                          height: 44,
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded, size: 17),
                              SizedBox(width: ToneSpacing.sm),
                              Text('Remove block'),
                            ],
                          ),
                        ),
                    ];
                  },
                ),
              if (widget.onToggleFullscreen != null)
                IconButton(
                  key: const ValueKey('rig-parameters-fullscreen'),
                  tooltip: widget.fullScreen ? 'Restore normal layout' : 'Full-screen parameters',
                  onPressed: widget.onToggleFullscreen,
                  icon: Icon(widget.fullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded),
                  iconSize: 23,
                  constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                ),
              if (widget.onClose != null)
                IconButton(
                  tooltip: 'Close parameters',
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close_rounded, color: _rigMuted),
                  constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                ),
            ],
          ),

          if (isGate && !widget.fullScreen) ...[
            const SizedBox(height: ToneSpacing.xxs),
            ValueListenableBuilder<int>(
              valueListenable: controller.meterRevision,
              builder: (context, _, __) {
                final gateReductionDb =
                    controller.gateGainReductionDb.clamp(0.0, 80.0);
                final gateStatus = !controller.isRunning
                    ? 'IDLE'
                    : !controller.enabled(block.id)
                        ? 'BYPASSED'
                        : gateReductionDb < 1.0
                            ? 'OPEN'
                            : 'REDUCING';
                return Row(
                  children: [
                    const Text(
                      'GATE REDUCTION',
                      style: TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(width: ToneSpacing.dense),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: gateStatus == 'OPEN' || gateStatus == 'REDUCING'
                            ? gateReductionDb / 80.0
                            : 0.0,
                        minHeight: 5,
                        backgroundColor: const Color(0xFF263345),
                        color: _rigTeal,
                      ),
                    ),
                    const SizedBox(width: ToneSpacing.xs),
                    Text(
                      gateStatus == 'OPEN' || gateStatus == 'REDUCING'
                          ? '${gateReductionDb.toStringAsFixed(1)} dB'
                          : '-- dB',
                      style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.caption),
                    ),
                    const SizedBox(width: ToneSpacing.xs),
                    Text(
                      gateStatus,
                      style: const TextStyle(
                        color: _rigMuted,
                        fontSize: ToneTypeScale.caption,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
          if (isCompressor && !widget.fullScreen) ...[
            const SizedBox(height: ToneSpacing.xxs),
            ValueListenableBuilder<int>(
              valueListenable: controller.meterRevision,
              builder: (context, _, __) {
                final compressorReductionDb = switch (block.id) {
                  'compressor' => controller.opticalGainReductionDb,
                  'compressor_vintage' => controller.vintageGainReductionDb,
                  'compressor_vca' => controller.vcaGainReductionDb,
                  'compressor_tube' => controller.tubeGainReductionDb,
                  'compressor_digital' => controller.digitalGainReductionDb,
                  'compressor_studio' => controller.studioGainReductionDb,
                  _ => 0.0,
                };
                return Row(
                  children: [
                    const Text(
                      'GAIN REDUCTION',
                      style: TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(width: ToneSpacing.dense),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: (compressorReductionDb / 24).clamp(0.0, 1.0),
                        minHeight: 5,
                        backgroundColor: const Color(0xFF263345),
                        color: _rigTeal,
                      ),
                    ),
                    const SizedBox(width: ToneSpacing.xs),
                    Text(
                      '${compressorReductionDb.toStringAsFixed(1)} dB',
                      style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.caption),
                    ),
                  ],
                );
              },
            ),
          ],
          if (block.id == 'gate_sidechain' && !widget.fullScreen)
            const Padding(
              padding: EdgeInsets.only(top: ToneSpacing.xxs),
              child: Text(
                'INTERNAL SIDECHAIN DETECTOR · HPF APPLIES TO DETECTION ONLY',
                style: TextStyle(
                  color: _rigMuted,
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (block.id == 'gate_adaptive' && !widget.fullScreen)
            const Padding(
              padding: EdgeInsets.only(top: ToneSpacing.xxs),
              child: Text(
                'ADAPTIVE NOISE-FLOOR TRACKING',
                style: TextStyle(
                  color: _rigMuted,
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          const SizedBox(height: ToneSpacing.xs),
          if (pageCount > 1)
            Row(
              children: [
                Text(
                  isCab ? 'CAB / MIC CONTROLS' : 'PARAMETERS',
                  style: const TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                ),
                const Spacer(),
                IconButton(
                  key: const ValueKey('rig-parameter-previous'),
                  tooltip: 'Previous parameter page',
                  onPressed: page > 0 ? () => widget.onParameterPageChanged(page - 1) : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                  constraints: const BoxConstraints.tightFor(width: ToneControlMetrics.iconButton, height: ToneControlMetrics.iconButton),
                  visualDensity: VisualDensity.compact,
                ),
                Text(
                  '${page + 1} / $pageCount',
                  key: const ValueKey('rig-parameter-page-indicator'),
                  style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w700),
                ),
                IconButton(
                  key: const ValueKey('rig-parameter-next'),
                  tooltip: 'Next parameter page',
                  onPressed: page < pageCount - 1 ? () => widget.onParameterPageChanged(page + 1) : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                  constraints: const BoxConstraints.tightFor(width: ToneControlMetrics.iconButton, height: ToneControlMetrics.iconButton),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          Expanded(
            flex: isEq ? (widget.fullScreen ? 4 : 3) : 1,
            child: isCab && page > 0
                ? _CabMicPositionPanel(
                    key: const ValueKey('cab-mic-editor'),
                    block: block,
                    controller: controller,
                  )
                : block.isNative
                ? widget.fullScreen
                    ? LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth > 920 ? 3 : 2;
                          return GridView.builder(
                            padding: const EdgeInsets.only(top: ToneSpacing.xs),
                            physics: const ClampingScrollPhysics(),
                            itemCount: pageIds.length,
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: columns,
                              mainAxisExtent: 154,
                              crossAxisSpacing: ToneSpacing.medium,
                              mainAxisSpacing: ToneSpacing.dense,
                            ),
                            itemBuilder: (_, index) => parameterControl(index),
                          );
                        },
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final minimumCardWidth =
                              constraints.maxWidth < 620 ? 124.0 : 116.0;
                          final contentWidth = math
                              .max(
                                constraints.maxWidth,
                                pageIds.length * minimumCardWidth,
                              )
                              .toDouble();
                          return SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: contentWidth,
                              height: constraints.maxHeight,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var index = 0; index < pageIds.length; index++)
                                    Expanded(child: parameterControl(index)),
                                ],
                              ),
                            ),
                          );
                        },
                      )
                : const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: Colors.amber, size: 18),
                      SizedBox(width: ToneSpacing.inline),
                      Expanded(child: Text(
                        'The native audio-processing module for this effect is not connected yet.',
                        style: TextStyle(color: _rigMuted, fontSize: ToneTypeScale.bodySmall),
                      )),
                    ],
                  ),
          ),
        ],
      ),
    );

    if (!widget.fullScreen) return panel;
    return SafeArea(child: Material(color: _rigPanel, child: panel));
  }
}

const Set<int> _eqBandTypeIds = {
  164,169,174,179,184,189,194,199,
};

const Set<int> _eqBandBypassIds = {
  168,173,178,183,188,193,198,203,
};

class _ChoiceOption {
  const _ChoiceOption(this.label, this.value);

  final String label;
  final double value;
}

const List<_ChoiceOption> _offOnOptions = [
  _ChoiceOption('Off', 0),
  _ChoiceOption('On', 100),
];

const List<_ChoiceOption> _syncNoteOptions = [
  _ChoiceOption('1/16', 0),
  _ChoiceOption('1/8D', 10),
  _ChoiceOption('1/8', 20),
  _ChoiceOption('1/4D', 35),
  _ChoiceOption('1/4', 50),
  _ChoiceOption('1/2', 75),
  _ChoiceOption('1/1', 100),
];

const List<_ChoiceOption> _waveformOptions = [
  _ChoiceOption('Sine', 0),
  _ChoiceOption('Triangle', 50),
  _ChoiceOption('Square', 100),
];

const List<_ChoiceOption> _eqBandBypassOptions = [
  _ChoiceOption('Active', 100),
  _ChoiceOption('Bypassed', 0),
];

const Map<int, List<_ChoiceOption>> _choiceOptions = {
  63: [
    _ChoiceOption('Peak', 0),
    _ChoiceOption('RMS', 50),
    _ChoiceOption('Hybrid', 100),
  ],
  65: [
    _ChoiceOption('Off', 0),
    _ChoiceOption('-0.3', 25),
    _ChoiceOption('-1', 50),
    _ChoiceOption('-3', 100),
  ],
  77: _offOnOptions,
  79: [
    _ChoiceOption('Input', 0),
    _ChoiceOption('External', 50),
    _ChoiceOption('Internal', 100),
  ],
  80: [
    _ChoiceOption('Peak', 0),
    _ChoiceOption('RMS', 50),
  ],
  89: _offOnOptions,
  143: [
    _ChoiceOption('Soft', 0),
    _ChoiceOption('Hard', 50),
    _ChoiceOption('Asymmetric', 100),
  ],
  148: [
    _ChoiceOption('Silicon', 0),
    _ChoiceOption('LED', 100),
  ],
  250: [
    _ChoiceOption('+12', 0),
    _ChoiceOption('+24', 100),
  ],
  262: _offOnOptions,
  277: _offOnOptions,
  278: _syncNoteOptions,
  287: _offOnOptions,
  288: _syncNoteOptions,
  299: _offOnOptions,
  300: _syncNoteOptions,
  310: _offOnOptions,
  311: _offOnOptions,
  312: _syncNoteOptions,
  316: _offOnOptions,
  319: _offOnOptions,
  327: _offOnOptions,
  335: _offOnOptions,
  343: _offOnOptions,
  346: [
    _ChoiceOption('2', 0),
    _ChoiceOption('4', 20),
    _ChoiceOption('6', 40),
    _ChoiceOption('8', 60),
    _ChoiceOption('10', 80),
    _ChoiceOption('12', 100),
  ],
  351: _offOnOptions,
  354: _waveformOptions,
  358: _offOnOptions,
  361: _waveformOptions,
  365: _offOnOptions,
  373: [
    _ChoiceOption('Mono', 0),
    _ChoiceOption('Poly', 100),
  ],
  381: [
    _ChoiceOption('Linear', 0),
    _ChoiceOption('Logarithmic', 100),
  ],
  384: _offOnOptions,
  385: _offOnOptions,
  386: [
    _ChoiceOption('Input', 0),
    _ChoiceOption('Grid', 100),
  ],
  390: [
    _ChoiceOption('Off', 0),
    _ChoiceOption('Grid', 100),
  ],
  391: [
    _ChoiceOption('Left', 0),
    _ChoiceOption('Stereo', 50),
    _ChoiceOption('Right', 100),
  ],
  464: _offOnOptions,
  465: _syncNoteOptions,
  466: [
    _ChoiceOption('Slow', 0),
    _ChoiceOption('Medium Slow', 25),
    _ChoiceOption('Medium', 50),
    _ChoiceOption('Medium Fast', 75),
    _ChoiceOption('Fast', 100),
  ],
  467: _offOnOptions,
  468: _offOnOptions,
  469: _offOnOptions,
  470: _offOnOptions,
  479: _offOnOptions,
  497: _offOnOptions,
  498: _syncNoteOptions,
  501: _offOnOptions,
  508: _offOnOptions,
  509: _offOnOptions,
  482: [
    _ChoiceOption('Standard E', 0),
    _ChoiceOption('Eb', 100 / 7),
    _ChoiceOption('Drop D', 200 / 7),
    _ChoiceOption('Db', 300 / 7),
    _ChoiceOption('Drop C', 400 / 7),
    _ChoiceOption('B', 500 / 7),
    _ChoiceOption('Bb', 600 / 7),
    _ChoiceOption('A', 100),
  ],
  168: _eqBandBypassOptions,
  173: _eqBandBypassOptions,
  178: _eqBandBypassOptions,
  183: _eqBandBypassOptions,
  188: _eqBandBypassOptions,
  193: _eqBandBypassOptions,
  198: _eqBandBypassOptions,
  203: _eqBandBypassOptions,
};

bool _isOffOnChoice(List<_ChoiceOption> options) =>
    options.length == 2 &&
    options[0].label == 'Off' &&
    options[0].value == 0 &&
    options[1].label == 'On' &&
    options[1].value == 100;

class _BottomParameter extends StatelessWidget {
  const _BottomParameter({
    required this.id,
    required this.label,
    required this.value,
    required this.accentColor,
    required this.onChanged,
    this.defaultValue = 50,
  });

  final int id;
  final String label;
  final double value;
  final Color accentColor;
  final ValueChanged<double> onChanged;
  final double defaultValue;

  String get _displayValue {
    if (id >= 394 && id <= 397) {
      return value.round().toString() + '%';
    }
    if (id == 398) {
      return (20 + value * 2.8).round().toString() + ' Hz';
    }
    if (id == 399) {
      return (5 + value * 0.13).toStringAsFixed(1) + ' kHz';
    }
    if (id == 400) {
      final db = -18 + value * 0.30;
      return '${db > 0 ? '+' : ''}${db.toStringAsFixed(1)} dB';
    }
    // Parametric EQ bands: frequency, gain, and Q use physical units.
    if (id >= 165 && id <= 200 && (id - 165) % 5 <= 2) {
      final offset = (id - 165) % 5;
      if (offset == 0) {
        final hz = 20 * math.pow(1000, value / 100);
        return hz >= 1000
            ? '${(hz / 1000).toStringAsFixed(hz >= 10000 ? 1 : 2)} kHz'
            : '${hz.round()} Hz';
      }
      if (offset == 1) {
        final db = (value - 50) * 0.24;
        return '${db > 0 ? '+' : ''}${db.toStringAsFixed(1)} dB';
      }
      return (0.1 + value * 0.99).toStringAsFixed(2);
    }
    if (id == 0) return ((value - 50) * 0.48).toStringAsFixed(1) + ' dB';
    if (id == 1) return (-80 + value * 0.8).toStringAsFixed(1) + ' dBFS';
    // Optical Compressor
    if (id == 2) return value.round().toString() + '%';
    if (id == 3) return (80 + value * 11.2).round().toString() + ' ms';
    if (id == 4) return value.round().toString() + '%';
    if (id == 5) return (20 + value * 2.3).round().toString() + ' Hz';
    if (id == 6) return (-12 + value * 0.24).toStringAsFixed(1) + ' dB';
    if (id == 7) return value.round().toString() + '%';
    // Vintage Compressor
    if (id == 34) return value.round().toString() + '%';
    if (id == 35) return value.round().toString() + '%';
    if (id == 36) return value.round().toString() + '%';
    if (id == 37) return value.round().toString() + '%';
    if (id == 38) return (-12 + value * 0.24).toStringAsFixed(1) + ' dB';
    if (id == 39) return value.round().toString() + '%';
    // Studio Compressor
    if (id == 40) return (-48 + value * 0.48).toStringAsFixed(1) + ' dBFS';
    if (id == 41) return (1.5 + value * 0.085).toStringAsFixed(1) + ':1';
    if (id == 42) return (0.1 + value * 0.999).toStringAsFixed(1) + ' ms';
    if (id == 43) return (10 + value * 9.9).round().toString() + ' ms';
    if (id == 44) return (value * 0.18).toStringAsFixed(1) + ' dB';
    if (id == 45) return (-12 + value * 0.30).toStringAsFixed(1) + ' dB';
    if (id == 84) {
      if (value < 1) return 'Off';
      return (20 + value * 4.8).round().toString() + ' Hz';
    }
    // VCA Compressor
    if (id == 46) return value.round().toString() + '%';
    if (id == 47) return (0.1 + value * 0.499).toStringAsFixed(1) + ' ms';
    if (id == 48) return (10 + value * 4.9).round().toString() + ' ms';
    if (id == 49) return (value * 0.24).toStringAsFixed(1) + ' dB';
    if (id == 50) {
      if (value < 1) return 'Off';
      return (20 + value * 2.8).round().toString() + ' Hz';
    }
    if (id == 51) return (-12 + value * 0.24).toStringAsFixed(1) + ' dB';
    // Tube Compressor
    if (id == 52) return (value * 0.24).toStringAsFixed(1) + ' dB';
    if (id == 53) return (value - 50).round().toString() + '%';
    if (id == 54) return value.round().toString() + '%';
    if (id == 55) return (50 + value * 14.5).round().toString() + ' ms';
    if (id == 56) return value.round().toString() + '%';
    if (id == 57) return (-18 + value * 0.30).toStringAsFixed(1) + ' dB';
    // Digital Compressor
    if (id == 58) return (value * 0.18).toStringAsFixed(1) + ' dB';
    if (id == 59) return (0.1 + value * 0.999).toStringAsFixed(1) + ' ms';
    if (id == 60) return (5 + value * 19.95).round().toString() + ' ms';
    if (id == 61) return (value * 0.10).toStringAsFixed(1) + ' ms';
    if (id == 62) return (value * 5.0).round().toString() + ' ms';
    if (id == 63) {
      if (value < 25) return 'Peak';
      if (value < 75) return 'RMS';
      return 'Hybrid';
    }
    if (id == 64) return value.round().toString() + '%';
    if (id == 65) {
      if (value < 12.5) return 'Off';
      if (value < 37.5) return '-0.3 dBFS';
      if (value < 62.5) return '-1 dBFS';
      return '-3 dBFS';
    }
    if (id == 66 || id == 72 || id == 78) return (-80 + value * 0.8).toStringAsFixed(1) + ' dBFS';
    if (id == 67) return (0.1 + value * 0.999).toStringAsFixed(1) + ' ms';
    if (id == 68) return (1 + value * 4.99).round().toString() + ' ms';
    if (id == 69) return (5 + value * 9.95).round().toString() + ' ms';
    if (id == 70) return (-80 + value * 0.8).toStringAsFixed(1) + ' dB';
    if (id == 71) return (2 + value * 0.18).toStringAsFixed(1) + ' dB';
    if (id == 73) return value.round().toString() + '%';
    if (id == 74) return (10 + value * 19.9).round().toString() + ' ms';
    if (id == 75) return (value * 5).round().toString() + ' ms';
    if (id == 76) return (5 + value * 14.95).round().toString() + ' ms';
    if (id == 77) {
      if (value < 50) return 'Off';
      return 'On';
    }
    if (id == 79) {
      if (value < 33) return 'Input';
      if (value < 66) return 'External';
      return 'Internal';
    }
    if (id == 80) {
      if (value < 50) return 'Peak';
      return 'RMS';
    }
    if (id == 81) return (20 * math.pow(100, value / 100)).round().toString() + ' Hz';
    if (id == 82) return (0.1 + value * 0.999).toStringAsFixed(1) + ' ms';
    if (id == 83) return (5 + value * 9.95).round().toString() + ' ms';
    if (id == 85) return (0.1 + value * 0.999).toStringAsFixed(1) + ' ms';
    if (id == 86) return (value * 5).round().toString() + ' ms';
    if (id == 87) return (5 + value * 9.95).round().toString() + ' ms';
    if (id == 88) return (value * 0.8).toStringAsFixed(1) + ' dB';
    if (id >= 18 && id <= 26) {
      return ((value - 50) * 0.24).toStringAsFixed(1) + ' dB';
    }
    if (id >= 12 && id <= 15) {
      return value.round().toString() + '%';
    }
    if (id == 27) return (40 + value * 9.6).round().toString() + ' ms';
    if (id == 95 || id == 108 || id == 121) return (20 + value / 100 * 480).round().toString() + ' Hz';
    if (id == 96 || id == 109 || id == 122) return (2000 + value / 100 * 18000).round().toString() + ' Hz';
    if (id == 123) return (60 + value / 100 * 120).round().toString() + ' Hz';
    return value.round().toString() + '%';
  }

  @override
  Widget build(BuildContext context) {
    final hasChoice = _choiceOptions.containsKey(id) ||
        _eqBandTypeIds.contains(id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.max,
      children: [
        // Hierarchy: parameter name, then value and unit, then slider/buttons.
        // Rows have fixed heights so every parameter card stays balanced.
        SizedBox(
          height: 14,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label.toUpperCase(),
              maxLines: 1,
              style: const TextStyle(
                color: _rigMuted,
                fontSize: ToneTypeScale.caption,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.35,
              ),
            ),
          ),
        ),
        const SizedBox(height: ToneSpacing.micro),
        if (hasChoice)
          const SizedBox(height: ToneSpacing.wide)
        else ...[
          SizedBox(
            height: 18,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                _displayValue,
                maxLines: 1,
                style: const TextStyle(
                  color: _rigText,
                  fontSize: ToneTypeScale.bodySmall,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: ToneSpacing.tight),
        ],
        Expanded(
          child: _eqBandTypeIds.contains(id)
              ? Center(child: _EqBandTypeSelector(value: value, onChanged: onChanged))
              : _choiceOptions.containsKey(id)
                  ? _isOffOnChoice(_choiceOptions[id]!)
                      ? Center(
                          child: _PowerChoiceToggle(
                            key: ValueKey('rig-power-param-$id'),
                            active: _choiceIndexFor(id, value, _choiceOptions[id]!) == 1,
                            accentColor: accentColor,
                            tooltip: _choiceIndexFor(id, value, _choiceOptions[id]!) == 1
                                ? 'On'
                                : 'Off',
                            onChanged: (on) => onChanged(on ? 100 : 0),
                          ),
                        )
                      : Center(
                          child: _ChoiceDropdown(
                            id: id,
                            options: _choiceOptions[id]!,
                            value: value,
                            accentColor: accentColor,
                            onChanged: onChanged,
                          ),
                        )
                  : _KnobParameter(
                      key: ValueKey('rig-knob-$id'),
                      label: label,
                      value: value,
                      defaultValue: defaultValue,
                      color: accentColor,
                      onChanged: onChanged,
                    ),
        ),
      ],
    );
  }
}

int _nearestChoiceIndex(List<_ChoiceOption> options, double value) {
  var selected = 0;
  var bestDistance = double.infinity;
  for (var i = 0; i < options.length; i++) {
    final distance = (options[i].value - value).abs();
    if (distance <= bestDistance) {
      bestDistance = distance;
      selected = i;
    }
  }
  return selected;
}

// Select choices with the same comparisons the native engine uses.
int _choiceIndexFor(int id, double value, List<_ChoiceOption> options) {
  final high = options.length - 1;
  if (_eqBandBypassIds.contains(id)) {
    return value >= 50 ? 0 : 1;
  }
  switch (id) {
    case 63:
      return value < 25 ? 0 : (value < 75 ? 1 : 2);
    case 65:
      return value < 12.5
          ? 0
          : (value < 37.5 ? 1 : (value < 62.5 ? 2 : 3));
    case 79:
      return value < 33 ? 0 : (value < 66 ? 1 : 2);
    case 143:
      return value < 33.33 ? 0 : (value < 66.67 ? 1 : 2);
    case 346:
      final normalized = value.clamp(0.0, 100.0).toDouble();
      if (normalized >= 100) return 5;
      final index = (normalized / 20).floor();
      return index < 0 ? 0 : (index > 4 ? 4 : index);
    case 354:
    case 361:
      return value < 25 ? 0 : (value < 75 ? 1 : 2);
    case 464:
    case 467:
    case 468:
    case 469:
    case 470:
    case 479:
    case 497:
    case 501:
    case 508:
    case 509:
      return value > 50 ? 1 : 0;
    case 482:
      return (value.clamp(0.0, 100.0) / 100.0 * 7.0)
          .round()
          .clamp(0, high)
          .toInt();
    case 391:
      return value < 33 ? 0 : (value > 66 ? 2 : 1);
    case 262:
    case 316:
    case 335:
    case 343:
    case 351:
    case 358:
    case 365:
    case 373:
    case 381:
    case 384:
    case 385:
      return value > 50 ? high : 0;
    case 77:
    case 80:
    case 89:
    case 148:
    case 250:
    case 277:
    case 283:
    case 287:
    case 295:
    case 299:
    case 306:
    case 310:
    case 311:
    case 319:
    case 327:
    case 386:
    case 390:
      return value >= 50 ? high : 0;
    default:
      return _nearestChoiceIndex(options, value);
  }
}

class _ChoiceDropdown extends StatelessWidget {
  const _ChoiceDropdown({
    required this.id,
    required this.options,
    required this.value,
    required this.accentColor,
    required this.onChanged,
  });

  final int id;
  final List<_ChoiceOption> options;
  final double value;
  final Color accentColor;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = options[_choiceIndexFor(id, value, options)];
    return Container(
      key: ValueKey('rig-choice-$id'),
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.xs),
      decoration: BoxDecoration(
        color: _rigCard,
        borderRadius: BorderRadius.circular(ToneRadii.tile),
        border: Border.all(color: accentColor.withValues(alpha: 0.38)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<double>(
          key: ValueKey('rig-choice-dropdown-$id'),
          value: selected.value,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
          dropdownColor: _rigCard,
          borderRadius: BorderRadius.circular(ToneRadii.medium),
          style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w700),
          items: [
            for (final option in options)
              DropdownMenuItem<double>(
                value: option.value,
                child: Text(option.label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      ),
    );
  }
}

class _EqBandTypeSelector extends StatelessWidget {
  const _EqBandTypeSelector({required this.value, required this.onChanged});
  final double value;
  final ValueChanged<double> onChanged;

  int get _mode {
    if (value < 20) return 0;
    if (value < 40) return 1;
    if (value < 60) return 2;
    return 3;
  }

  @override
  Widget build(BuildContext context) {
    const labels = ['Peak', 'Low Shelf', 'High Shelf', 'LPF'];
    const values = [12.5, 37.5, 62.5, 100.0];
    return Container(
      key: const ValueKey('rig-eq-band-type-dropdown'),
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.xs),
      decoration: BoxDecoration(
        color: _rigCard,
        borderRadius: BorderRadius.circular(ToneRadii.tile),
        border: Border.all(color: _rigCyan.withValues(alpha: 0.38)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<double>(
          value: values[_mode],
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
          dropdownColor: _rigCard,
          borderRadius: BorderRadius.circular(ToneRadii.medium),
          style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w700),
          items: [
            for (var i = 0; i < labels.length; i++)
              DropdownMenuItem<double>(value: values[i], child: Text(labels[i])),
          ],
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      ),
    );
  }
}

class _CabMicPositionPanel extends StatefulWidget {
  const _CabMicPositionPanel({
    super.key,
    required this.block,
    required this.controller,
  });

  final _RigBlock block;
  final ToneController controller;

  @override
  State<_CabMicPositionPanel> createState() => _CabMicPositionPanelState();
}

class _CabMicPositionPanelState extends State<_CabMicPositionPanel> {
  int _selectedMic = 0;
  int? _draggingMic;

  List<int> _idsFor(int mic) {
    final offset = mic == 0 ? 4 : 8;
    return widget.block.parameterIds.sublist(offset, offset + 4);
  }

  void _setMic(int mic) {
    setState(() {
      _selectedMic = mic;
      _draggingMic = null;
    });
  }

  IconData _micTypeIcon(int type) {
    switch (type) {
      case 1:
        return Icons.graphic_eq_rounded;
      case 2:
        return Icons.radio_button_checked_rounded;
      default:
        return Icons.mic_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ids = _idsFor(_selectedMic);
    final position = widget.controller.parameter(ids[0]);
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxSize = math.min(
          140.0,
          math.min(constraints.maxHeight - 8, constraints.maxWidth * 0.38),
        );
        final size = maxSize.clamp(72.0, 140.0).toDouble();
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              GestureDetector(
                key: const ValueKey('cab-mic-visual'),
                behavior: HitTestBehavior.opaque,
                onPanStart: (details) => _startDrag(details.localPosition, size),
                onPanUpdate: (details) => _updateDrag(details.localPosition, size),
                onPanEnd: (_) => setState(() => _draggingMic = null),
                onPanCancel: () => setState(() => _draggingMic = null),
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Stack(
                    children: [
                      CustomPaint(
                        size: Size(size, size),
                        painter: const _CabSpeakerPainter(),
                      ),
                      for (var mic = 0; mic < 2; mic++)
                        _micDot(mic, _idsFor(mic), size),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: ToneSpacing.cardInset),
              SizedBox(
                width: math.max(250.0, constraints.maxWidth - size - 24).toDouble(),
                height: size,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                    const Text(
                      'MIC PLACEMENT',
                      style: TextStyle(
                        color: _rigMuted,
                        fontSize: ToneTypeScale.caption,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.tight),
                    Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.dense),
                      decoration: BoxDecoration(
                        color: _rigCard,
                        borderRadius: BorderRadius.circular(ToneRadii.tile),
                        border: Border.all(color: _rigCyan.withValues(alpha: 0.38)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          key: const ValueKey('cab-mic-selector'),
                          value: _selectedMic,
                          isExpanded: true,
                          dropdownColor: _rigCard,
                          borderRadius: BorderRadius.circular(ToneRadii.medium),
                          style: const TextStyle(
                            color: _rigText,
                            fontSize: ToneTypeScale.bodySmall,
                            fontWeight: FontWeight.w700,
                          ),
                          items: const [
                            DropdownMenuItem(value: 0, child: Text('Microphone 1')),
                            DropdownMenuItem(value: 1, child: Text('Microphone 2')),
                          ],
                          onChanged: (value) {
                            if (value != null) _setMic(value);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.tightPlus),
                    const Text(
                      'MIC TYPE',
                      style: TextStyle(
                        color: _rigMuted,
                        fontSize: ToneTypeScale.caption,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.tight),
                    Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.dense),
                      decoration: BoxDecoration(
                        color: _rigCard,
                        borderRadius: BorderRadius.circular(ToneRadii.tile),
                        border: Border.all(color: _rigCyan.withValues(alpha: 0.38)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          key: const ValueKey('cab-mic-type'),
                          value: widget.controller.cabMicType(
                            widget.block.id,
                            _selectedMic,
                          ),
                          isExpanded: true,
                          dropdownColor: _rigCard,
                          borderRadius: BorderRadius.circular(ToneRadii.medium),
                          style: const TextStyle(
                            color: _rigText,
                            fontSize: ToneTypeScale.bodySmall,
                            fontWeight: FontWeight.w700,
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 0,
                              child: Row(
                                children: const [
                                  Icon(Icons.mic_rounded, size: 18),
                                  SizedBox(width: ToneSpacing.tight),
                                  Text('Shure SM57'),
                                  Spacer(),
                                  Text('Dynamic', style: TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption)),
                                ],
                              ),
                            ),
                            DropdownMenuItem(
                              value: 1,
                              child: Row(
                                children: const [
                                  Icon(Icons.graphic_eq_rounded, size: 18),
                                  SizedBox(width: ToneSpacing.tight),
                                  Text('Royer R-121'),
                                  Spacer(),
                                  Text('Ribbon', style: TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption)),
                                ],
                              ),
                            ),
                            DropdownMenuItem(
                              value: 2,
                              child: Row(
                                children: const [
                                  Icon(Icons.radio_button_checked_rounded, size: 18),
                                  SizedBox(width: ToneSpacing.tight),
                                  Text('AKG C414'),
                                  Spacer(),
                                  Text('Condenser', style: TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption)),
                                ],
                              ),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              widget.controller.setCabMicType(
                                widget.block.id,
                                _selectedMic,
                                value,
                              );
                              setState(() {});
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.tightPlus),
                    _micSlider('Position', ids[0]),
                    _micSlider('Proximity', ids[1]),
                    _micSlider('Level', ids[2]),
                    _micSlider('Pan', ids[3]),
                    Text(
                      'Position ${position.round()}%',
                      style: const TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption),
                    ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _micDot(int index, List<int> ids, double size) {
    final position = widget.controller.parameter(ids[0]);
    final proximity = widget.controller.parameter(ids[1]);
    return Positioned(
      left: (position / 100.0) * (size - 24),
      top: (proximity / 100.0) * (size - 24),
      child: Container(
        key: ValueKey('cab-mic-dot-$index'),
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: index == _selectedMic ? _rigCyan : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.black, width: 1),
          boxShadow: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 5, offset: Offset(0, 2)),
          ],
        ),
        child: Icon(
          _micTypeIcon(widget.controller.cabMicType(widget.block.id, index)),
          size: 12,
          color: Colors.black,
        ),
      ),
    );
  }

  void _startDrag(Offset local, double size) {
    var best = double.infinity;
    int? bestIndex;
    for (var mic = 0; mic < 2; mic++) {
      final ids = _idsFor(mic);
      final position = widget.controller.parameter(ids[0]);
      final proximity = widget.controller.parameter(ids[1]);
      final point = Offset(
        (position / 100.0) * (size - 24) + 10,
        (proximity / 100.0) * (size - 24) + 10,
      );
      final distance = (point - local).distance;
      if (distance < best) {
        best = distance;
        bestIndex = mic;
      }
    }
    if (bestIndex == null || best >= 40) return;
    setState(() {
      _draggingMic = bestIndex;
      _selectedMic = bestIndex!;
    });
    _applyDrag(local, size);
  }

  void _updateDrag(Offset local, double size) {
    if (_draggingMic == null) return;
    _applyDrag(local, size);
  }

  void _applyDrag(Offset local, double size) {
    final ids = _idsFor(_draggingMic!);
    final center = Offset(size / 2, size / 2);
    final radius = size / 2 - 12;
    var dx = local.dx - center.dx;
    var dy = local.dy - center.dy;
    final distance = math.sqrt(dx * dx + dy * dy);
    if (distance > radius && distance > 0) {
      final scale = radius / distance;
      dx *= scale;
      dy *= scale;
    }
    final position = (((center.dx + dx - 10) / (size - 24)) * 100)
        .clamp(0.0, 100.0)
        .toDouble();
    final proximity = (((center.dy + dy - 10) / (size - 24)) * 100)
        .clamp(0.0, 100.0)
        .toDouble();
    widget.controller.setParameter(ids[0], position);
    widget.controller.setParameter(ids[1], proximity);
  }

  Widget _micSlider(String label, int id) {
    final value = widget.controller.parameter(id);
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: const TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption),
            ),
          ),
          SizedBox(
            width: ToneControlMetrics.minTapTarget,
            height: ToneControlMetrics.minTapTarget,
            child: ToneKnob(
              key: ValueKey('cab-mic-${label.toLowerCase()}-knob'),
              value: value,
              min: 0,
              max: 100,
              color: _rigCyan,
              label: label,
              defaultValue: 50,
              compact: true,
              semanticValue: value.round().toString(),
              onChanged: (next) => widget.controller.setParameter(id, next),
            ),
          ),
          const SizedBox(width: ToneSpacing.xs),
          Expanded(
            child: Text(
              value.round().toString(),
              textAlign: TextAlign.end,
              style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.caption),
            ),
          ),
        ],
      ),
    );
  }
}

class _CabSpeakerPainter extends CustomPainter {
  const _CabSpeakerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outer = Paint()..color = const Color(0xFF2A3441);
    canvas.drawCircle(center, size.width / 2 - 4, outer);
    final cone = Paint()..color = const Color(0xFF1B2330);
    canvas.drawCircle(center, size.width / 3, cone);
    final dust = Paint()..color = const Color(0xFF0F1720);
    canvas.drawCircle(center, size.width / 8, dust);
    final ring = Paint()
      ..color = const Color(0x557A8A9C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, size.width / 3, ring);
  }

  @override
  bool shouldRepaint(covariant _CabSpeakerPainter oldDelegate) => false;
}

String _mixerLevelLabel(double value) {
  final db = value <= 50 ? -60 + value * 1.2 : (value - 50) * 0.12;
  if (value <= 0.01) return '-inf dB';
  final sign = db > 0 ? '+' : '';
  return '$sign${db.toStringAsFixed(1)} dB';
}

String _mixerPanLabel(double value) {
  final pan = ((value - 50) * 2).round();
  if (pan == 0) return 'Center';
  return pan < 0 ? 'L ${-pan}' : 'R $pan';
}

String _splitterFrequencyLabel(double value) {
  final hz = 20 * math.pow(1000, value.clamp(0, 100) / 100);
  return hz >= 1000
      ? '${(hz / 1000).toStringAsFixed(hz >= 10000 ? 1 : 2)} kHz'
      : '${hz.round()} Hz';
}

class _SplitterControlsDialog extends StatelessWidget {
  const _SplitterControlsDialog({required this.controller, required this.pair});

  final ToneController controller;
  final int pair;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: ToneSpacing.md,
        vertical: ToneSpacing.sm,
      ),
      child: AnimatedBuilder(
        animation: Listenable.merge([controller, controller.controlRevision]),
        builder: (context, _) {
          final type = controller.splitterType;
          final stereo = controller.splitterStereo;
          final mode = controller.splitterMode;
          final muted = controller.splitterMute;
          final balance = controller.splitterBalance;
          final column = controller.splitterColumn;
          return ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 14),
              decoration: BoxDecoration(
                color: _rigDock,
                borderRadius: BorderRadius.circular(ToneRadii.expanded),
                border: Border.all(color: const Color(0x24FFFFFF)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x99000000),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.call_split_rounded, color: Color(0xFF4DD0E1), size: 19),
                        const SizedBox(width: ToneSpacing.xs),
                        const Expanded(
                          child: Text(
                            'Splitter · Rows 1–2',
                            style: TextStyle(
                              color: _rigText,
                              fontSize: ToneTypeScale.titleSmall,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('rig-splitter-close'),
                          tooltip: 'Close splitter',
                          onPressed: () => Navigator.of(context).pop(),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                          icon: const Icon(Icons.close_rounded, color: _rigMuted, size: 19),
                        ),
                      ],
                    ),
                    Text(
                      'Drag S on the signal chain to move the split. Before block ${column + 1}.',
                      style: const TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption),
                    ),
                    const SizedBox(height: ToneSpacing.xs),
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      decoration: BoxDecoration(
                        color: _rigCard,
                        borderRadius: BorderRadius.circular(ToneRadii.tile),
                        border: Border.all(color: const Color(0x1AFFFFFF)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'TYPE',
                            style: TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption, fontWeight: FontWeight.w800, letterSpacing: 0.4),
                          ),
                          const SizedBox(height: ToneSpacing.fine),
                          Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.xs),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0E1724),
                              borderRadius: BorderRadius.circular(ToneRadii.tile),
                              border: Border.all(color: const Color(0x33FFFFFF)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<int>(
                                key: const ValueKey('rig-splitter-type'),
                                value: type,
                                isExpanded: true,
                                dropdownColor: _rigCard,
                                borderRadius: BorderRadius.circular(ToneRadii.medium),
                                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                                style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w700),
                                items: const [
                                  DropdownMenuItem<int>(value: 0, child: Text('Balance')),
                                  DropdownMenuItem<int>(value: 1, child: Text('A/B')),
                                  DropdownMenuItem<int>(value: 2, child: Text('Crossover')),
                                ],
                                onChanged: (value) {
                                  if (value != null) controller.setSplitterType(value);
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: ToneSpacing.xs),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Stereo split',
                                  style: TextStyle(color: _rigText, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                stereo ? 'Left → A · Right → B' : 'Mono split',
                                style: const TextStyle(color: _rigMuted, fontSize: ToneTypeScale.caption),
                              ),
                              const SizedBox(width: ToneSpacing.tight),
                              _PowerChoiceToggle(
                                key: const ValueKey('rig-splitter-stereo'),
                                active: stereo,
                                accentColor: const Color(0xFF4DD0E1),
                                tooltip: stereo ? 'Disable stereo split' : 'Enable stereo split',
                                onChanged: controller.setSplitterStereo,
                              ),
                            ],
                          ),
                          const SizedBox(height: ToneSpacing.xxs),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Mute splitter path',
                                  style: TextStyle(color: _rigText, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w700),
                                ),
                              ),
                              _PowerChoiceToggle(
                                key: const ValueKey('rig-splitter-mute'),
                                active: muted,
                                accentColor: const Color(0xFFEF4444),
                                tooltip: muted ? 'Unmute splitter path' : 'Mute splitter path',
                                onChanged: controller.setSplitterMute,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.xs),
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                      decoration: BoxDecoration(
                        color: _rigCard,
                        borderRadius: BorderRadius.circular(ToneRadii.tile),
                        border: Border.all(color: const Color(0x1AFFFFFF)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (type == 0) ...[
                            _MixerLabeledBar(
                              barKey: ValueKey('rig-splitter-balance-$pair'),
                              label: 'Balance',
                              valueLabel: 'A ${(100 - balance).round()}% · B ${balance.round()}%',
                              value: balance,
                              color: const Color(0xFF4DD0E1),
                              onChanged: controller.setSplitterBalance,
                            ),
                          ] else if (type == 1) ...[
                            _MixerLabeledBar(
                              barKey: ValueKey('rig-splitter-level-a-$pair'),
                              label: 'Level to A',
                              valueLabel: _mixerLevelLabel(controller.splitterLevelA),
                              value: controller.splitterLevelA,
                              color: const Color(0xFF4DD0E1),
                              onChanged: controller.setSplitterLevelA,
                            ),
                            const SizedBox(height: ToneSpacing.tight),
                            _MixerLabeledBar(
                              barKey: ValueKey('rig-splitter-level-b-$pair'),
                              label: 'Level to B',
                              valueLabel: _mixerLevelLabel(controller.splitterLevelB),
                              value: controller.splitterLevelB,
                              color: const Color(0xFFF59E0B),
                              onChanged: controller.setSplitterLevelB,
                            ),
                          ] else ...[
                            _MixerLabeledBar(
                              barKey: ValueKey('rig-splitter-frequency-$pair'),
                              label: 'Frequency',
                              valueLabel: _splitterFrequencyLabel(controller.splitterFrequency),
                              value: controller.splitterFrequency,
                              color: const Color(0xFF4DD0E1),
                              onChanged: controller.setSplitterFrequency,
                            ),
                            const SizedBox(height: ToneSpacing.xs),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    mode ? 'Mode · Low → B / High → A' : 'Mode · Low → A / High → B',
                                    style: const TextStyle(color: _rigText, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                _PowerChoiceToggle(
                                  key: ValueKey('rig-splitter-mode-$pair'),
                                  active: mode,
                                  accentColor: const Color(0xFF4DD0E1),
                                  tooltip: mode ? 'Swap crossover bands' : 'Swap crossover bands',
                                  onChanged: controller.setSplitterMode,
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MixerControlsDialog extends StatelessWidget {
  const _MixerControlsDialog({required this.controller, required this.pair});

  final ToneController controller;
  final int pair;

  @override
  Widget build(BuildContext context) {
    final rowA = pair * 2;
    final rowB = rowA + 1;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: ToneSpacing.md,
        vertical: ToneSpacing.sm,
      ),
      child: AnimatedBuilder(
        animation: Listenable.merge([controller, controller.controlRevision]),
        builder: (context, _) {
          final separate = controller.mixerSeparateB[pair];
          final phaseB = controller.mixerPhaseB[pair];
          final mute = controller.mixerMute[pair];
          final outputLevel = controller.mixerOutputLevels[pair];
          return ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 14),
              decoration: BoxDecoration(
                color: _rigDock,
                borderRadius: BorderRadius.circular(ToneRadii.expanded),
                border: Border.all(color: const Color(0x24FFFFFF)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x99000000),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.tune_rounded, color: _rigCyan, size: 18),
                        const SizedBox(width: ToneSpacing.xs),
                        Expanded(
                          child: Text(
                            'Mixer · Rows ${rowA + 1}–${rowB + 1}',
                            style: const TextStyle(
                              color: _rigText,
                              fontSize: ToneTypeScale.label,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('rig-mixer-close'),
                          tooltip: 'Close mixer',
                          onPressed: () => Navigator.of(context).pop(),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: ToneControlMetrics.minTapTarget,
                            height: ToneControlMetrics.minTapTarget,
                          ),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: _rigMuted,
                            size: 19,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: ToneSpacing.tight),
                    _MixerPathControls(
                      title: 'Path A · Row ${rowA + 1}',
                      color: _rigCyan,
                      row: rowA,
                      level: controller.mixerLevels[rowA],
                      pan: controller.mixerPans[rowA],
                      onLevelChanged: (value) =>
                          controller.setMixerLevel(rowA, value),
                      onPanChanged: (value) =>
                          controller.setMixerPan(rowA, value),
                    ),
                    const SizedBox(height: ToneSpacing.xs),
                    _MixerPathControls(
                      title: 'Path B · Row ${rowB + 1}',
                      color: const Color(0xFFF59E0B),
                      row: rowB,
                      level: controller.mixerLevels[rowB],
                      pan: controller.mixerPans[rowB],
                      onLevelChanged: (value) =>
                          controller.setMixerLevel(rowB, value),
                      onPanChanged: (value) =>
                          controller.setMixerPan(rowB, value),
                    ),
                    const SizedBox(height: ToneSpacing.xs),
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 6, 8, 8),
                      decoration: BoxDecoration(
                        color: _rigCard,
                        borderRadius: BorderRadius.circular(ToneRadii.tile),
                        border: Border.all(color: const Color(0x1AFFFFFF)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _MixerLabeledBar(
                            barKey: ValueKey('rig-mixer-output-$pair'),
                            label: 'Mixer Level',
                            valueLabel: _mixerLevelLabel(outputLevel),
                            value: outputLevel,
                            color: _rigTeal,
                            onChanged: (value) =>
                                controller.setMixerOutputLevel(pair, value),
                          ),
                          const SizedBox(height: ToneSpacing.micro),
                          Row(
                            children: [
                              const Text(
                                'Phase B',
                                style: TextStyle(
                                  color: _rigMuted,
                                  fontSize: ToneTypeScale.caption,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: ToneSpacing.xxs),
                              _PowerChoiceToggle(
                                key: ValueKey('rig-mixer-phase-$pair'),
                                active: phaseB,
                                accentColor: const Color(0xFFF59E0B),
                                tooltip: phaseB
                                    ? 'Path B is inverted'
                                    : 'Invert Path B',
                                onChanged: (value) =>
                                    controller.setMixerPhaseB(pair, value),
                              ),
                              const Spacer(),
                              const Text(
                                'Mute',
                                style: TextStyle(
                                  color: _rigMuted,
                                  fontSize: ToneTypeScale.caption,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: ToneSpacing.xxs),
                              _PowerChoiceToggle(
                                key: ValueKey('rig-mixer-mute-$pair'),
                                active: mute,
                                accentColor: const Color(0xFFEF4444),
                                tooltip: mute ? 'Unmute pair' : 'Mute pair',
                                onChanged: (value) =>
                                    controller.setMixerMute(pair, value),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.xs),
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                      decoration: BoxDecoration(
                        color: _rigCard,
                        borderRadius: BorderRadius.circular(ToneRadii.tile),
                        border: Border.all(
                          color: separate
                              ? _rigTeal.withValues(alpha: 0.55)
                              : const Color(0x1AFFFFFF),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            separate
                                ? Icons.call_split_rounded
                                : Icons.call_merge_rounded,
                            color: separate ? _rigTeal : _rigMuted,
                            size: 18,
                          ),
                          const SizedBox(width: ToneSpacing.inline),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Separate output for Path B',
                                  style: TextStyle(
                                    color: _rigText,
                                    fontSize: ToneTypeScale.captionEmphasis,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  separate
                                      ? 'Path B uses its own output route.'
                                      : 'Path B merges into Path A before output.',
                                  style: const TextStyle(
                                    color: _rigMuted,
                                    fontSize: ToneTypeScale.caption,
                                    height: 1.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: ToneSpacing.xs),
                          _PowerChoiceToggle(
                            key: ValueKey('rig-mixer-separate-$pair'),
                            active: separate,
                            accentColor: _rigTeal,
                            tooltip: separate
                                ? 'Merge Path B into Path A'
                                : 'Send Path B to separate output',
                            onChanged: (value) =>
                                controller.setMixerSeparateB(pair, value),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MixerPathControls extends StatelessWidget {
  const _MixerPathControls({
    required this.title,
    required this.color,
    required this.row,
    required this.level,
    required this.pan,
    required this.onLevelChanged,
    required this.onPanChanged,
  });

  final String title;
  final Color color;
  final int row;
  final double level;
  final double pan;
  final ValueChanged<double> onLevelChanged;
  final ValueChanged<double> onPanChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: _rigCard,
        borderRadius: BorderRadius.circular(ToneRadii.tile),
        border: Border.all(color: const Color(0x1AFFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: ToneSpacing.tightPlus),
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: ToneTypeScale.bodySmall,
                  letterSpacing: 0.3,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: ToneSpacing.fine),
          _MixerLabeledBar(
            barKey: ValueKey('rig-mixer-level-$row'),
            label: 'Level',
            valueLabel: _mixerLevelLabel(level),
            value: level,
            color: color,
            onChanged: onLevelChanged,
          ),
          const SizedBox(height: ToneSpacing.micro),
          _MixerLabeledBar(
            barKey: ValueKey('rig-mixer-pan-$row'),
            label: 'Pan',
            valueLabel: _mixerPanLabel(pan),
            value: pan,
            color: color,
            onChanged: onPanChanged,
          ),
        ],
      ),
    );
  }
}

class _MixerLabeledBar extends StatelessWidget {
  const _MixerLabeledBar({
    required this.barKey,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  final Key barKey;
  final String label;
  final String valueLabel;
  final double value;
  final Color color;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: barKey,
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1724),
        borderRadius: BorderRadius.circular(ToneRadii.control),
        border: Border.all(color: const Color(0x1AFFFFFF)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: _KnobParameter(
              label: label,
              value: value,
              defaultValue: 50,
              color: color,
              onChanged: onChanged,
              compact: true,
            ),
          ),
          const SizedBox(width: ToneSpacing.tightPlus),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _rigMuted,
                    fontSize: ToneTypeScale.caption,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: ToneSpacing.hairline),
                Text(
                  valueLabel,
                  maxLines: 1,
                  style: const TextStyle(
                    color: _rigText,
                    fontSize: ToneTypeScale.captionEmphasis,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: ToneSpacing.micro),
                Row(
                  children: [
                    _StepButton(
                      key: const ValueKey('rig-step-down'),
                      icon: Icons.remove_rounded,
                      tooltip: 'Decrease $label',
                      onTap: () => onChanged((value - 1).clamp(0.0, 100.0)),
                    ),
                    const SizedBox(width: ToneSpacing.xxs),
                    _StepButton(
                      key: const ValueKey('rig-step-up'),
                      icon: Icons.add_rounded,
                      tooltip: 'Increase $label',
                      onTap: () => onChanged((value + 1).clamp(0.0, 100.0)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PowerChoiceToggle extends StatelessWidget {
  const _PowerChoiceToggle({
    super.key,
    required this.active,
    required this.accentColor,
    required this.tooltip,
    required this.onChanged,
  });

  final bool active;
  final Color accentColor;
  final String tooltip;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: active,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: Material(
          color: active
              ? accentColor.withValues(alpha: 0.16)
              : const Color(0xFF111B28),
          borderRadius: BorderRadius.circular(ToneRadii.compact),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onChanged(!active),
            child: SizedBox(
              width: 48,
              height: ToneControlMetrics.minTapTarget,
              child: Icon(
                Icons.power_settings_new_rounded,
                size: 17,
                color: active ? accentColor : _rigMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quad Cortex style rotary parameter: drag vertically to change the value.
class _KnobParameter extends StatefulWidget {
  const _KnobParameter({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
    this.label = '',
    this.compact = false,
    this.defaultValue,
  });

  final double value;
  final Color color;
  final ValueChanged<double> onChanged;
  final String label;
  final bool compact;
  final double? defaultValue;

  @override
  State<_KnobParameter> createState() => _KnobParameterState();
}

class _KnobParameterState extends State<_KnobParameter> {
  double _dragStartValue = 0;
  double _dragDelta = 0;
  DateTime? _lastTap;

  void _handleTap() {
    final reset = widget.defaultValue;
    if (reset == null) return;
    final now = DateTime.now();
    final last = _lastTap;
    if (last != null &&
        now.difference(last) <= ToneMotion.doubleTap) {
      _lastTap = null;
      _setValue(reset);
    } else {
      _lastTap = now;
    }
  }

  void _setValue(double value) {
    widget.onChanged(value.clamp(0.0, 100.0).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final knobLabel = widget.label.isEmpty ? 'Parameter' : widget.label;
    return Semantics(
      slider: true,
      label: knobLabel,
      hint: 'Drag to change. Double-tap to reset. Long-press to type a value.',
      value: widget.value.round().toString(),
      increasedValue: (widget.value + 1).clamp(0.0, 100.0).round().toString(),
      decreasedValue: (widget.value - 1).clamp(0.0, 100.0).round().toString(),
      onIncrease: () => _setValue(widget.value + 1),
      onDecrease: () => _setValue(widget.value - 1),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.hasBoundedWidth ? constraints.maxWidth : 74.0;
          final height = constraints.hasBoundedHeight ? constraints.maxHeight : 74.0;
          final inset = widget.compact ? 2.0 : 5.0;
          final diameter = math.max(
            30.0,
            math.min(84.0, math.min(width, height) - inset),
          );
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (_) {
              _dragStartValue = widget.value;
              _dragDelta = 0;
            },
            onVerticalDragUpdate: (details) {
              _dragDelta += details.primaryDelta ?? details.delta.dy;
              _setValue(_dragStartValue - _dragDelta * 0.6);
            },
            onTap: widget.defaultValue == null ? null : _handleTap,
            onLongPress: () async {
              final next = await showKnobValueDialog(
                context,
                label: knobLabel,
                value: widget.value,
                min: 0,
                max: 100,
              );
              if (next != null) _setValue(next);
            },
            child: Center(
              child: SizedBox(
                width: diameter,
                height: diameter,
                child: CustomPaint(
                  painter: _QuadCortexKnobPainter(
                    value: widget.value,
                    color: widget.color,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StepButton extends StatefulWidget {
  const _StepButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_StepButton> createState() => _StepButtonState();
}

class _StepButtonState extends State<_StepButton> {
  Timer? _delayTimer;
  Timer? _repeatTimer;

  void _startHold() {
    _stopHold();
    widget.onTap();
    _delayTimer = Timer(ToneMotion.hold, () {
      _repeatTimer = Timer.periodic(
        ToneMotion.repeat,
        (_) => widget.onTap(),
      );
    });
  }

  void _stopHold() {
    _delayTimer?.cancel();
    _delayTimer = null;
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  @override
  void dispose() {
    _stopHold();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: Tooltip(
      message: widget.tooltip,
      triggerMode: TooltipTriggerMode.manual,
      excludeFromSemantics: true,
      child: Material(
        color: const Color(0xFF152233),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ToneRadii.control),
          side: const BorderSide(color: Color(0x33FFFFFF)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTapDown: (_) => _startHold(),
          onTapUp: (_) => _stopHold(),
          onTapCancel: _stopHold,
          child: SizedBox(
            width: ToneControlMetrics.minTapTarget,
            height: ToneControlMetrics.minTapTarget,
            child: Icon(widget.icon, size: 18, color: _rigText),
          ),
        ),
      ),
      ),
    );
  }
}

/// Paints a dark metal knob with a 270-degree illuminated value arc and
/// pointer, following the Quad Cortex parameter-editor knob design.
class _QuadCortexKnobPainter extends CustomPainter {
  const _QuadCortexKnobPainter({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final fraction = (value / 100).clamp(0.0, 1.0).toDouble();
    final startAngle = math.pi * 0.75;
    final sweepAngle = math.pi * 1.5;
    final bodyRadius = radius * 0.72;

    // Soft shadow under the knob cap.
    canvas.drawOval(
      Rect.fromCenter(
        center: center.translate(0, radius * 0.10),
        width: radius * 1.5,
        height: radius * 1.25,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.40)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.12),
    );

    // Outer value track.
    final arcRect = Rect.fromCircle(center: center, radius: radius - 2);
    final trackWidth = math.max(3.0, size.width * 0.055);
    canvas.drawArc(
      arcRect,
      startAngle,
      sweepAngle,
      false,
      Paint()
        ..color = const Color(0xFF26313C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = trackWidth
        ..strokeCap = StrokeCap.round,
    );
    if (fraction > 0.001) {
      canvas.drawArc(
        arcRect,
        startAngle,
        sweepAngle * fraction,
        false,
        Paint()
          ..color = color.withValues(alpha: 0.22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = trackWidth * 2.1
          ..strokeCap = StrokeCap.round
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.2),
      );
      canvas.drawArc(
        arcRect,
        startAngle,
        sweepAngle * fraction,
        false,
        Paint()
          ..shader = SweepGradient(
            startAngle: startAngle,
            endAngle: startAngle + sweepAngle,
            colors: [Color.lerp(color, Colors.white, 0.25)!, color],
          ).createShader(arcRect)
          ..style = PaintingStyle.stroke
          ..strokeWidth = trackWidth
          ..strokeCap = StrokeCap.round,
      );
    }

    // Knurled metal cap with a top-left light source.
    final capRect = Rect.fromCircle(center: center, radius: bodyRadius);
    canvas.drawCircle(
      center,
      bodyRadius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.38, -0.48),
          radius: 1.05,
          colors: [
            Color(0xFF5D6977),
            Color(0xFF343D48),
            Color(0xFF1B222B),
            Color(0xFF0E1319),
          ],
          stops: [0.0, 0.42, 0.78, 1.0],
        ).createShader(capRect),
    );
    canvas.drawCircle(
      center,
      bodyRadius,
      Paint()
        ..color = const Color(0x38FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
    canvas.drawCircle(
      center,
      bodyRadius * 0.86,
      Paint()
        ..color = const Color(0x22000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Pointer line from the cap edge toward the active arc position.
    final angle = startAngle + sweepAngle * fraction;
    final direction = Offset(math.cos(angle), math.sin(angle));
    final pointerStart = center + direction * (bodyRadius * 0.34);
    final pointerEnd = center + direction * (bodyRadius * 0.86);
    canvas.drawLine(
      pointerStart,
      pointerEnd,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..strokeWidth = math.max(3.0, size.width * 0.052)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      pointerStart,
      pointerEnd,
      Paint()
        ..color = const Color(0xFFF8FAFC)
        ..strokeWidth = math.max(2.0, size.width * 0.034)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      center,
      math.max(2.0, bodyRadius * 0.10),
      Paint()..color = color.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(covariant _QuadCortexKnobPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color;
}

void _showRigNotice(BuildContext context, String message) {
  // Errors and blocked operations remain visible; successful preset, scene,
  // and stomp actions intentionally do not produce transient text popups.
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

_RigBlock? _rigBlockById(String? id) {
  if (id == null) return null;
  if (id == 'input') return _inputBlock;
  for (final family in _fxCatalog.values) {
    for (final block in family) {
      if (block.id == id) return block;
    }
  }
  return null;
}

bool _rigAssignmentMatches(String assignment, _RigBlock block) {
  if (assignment == 'gate') {
    return block.id == 'gate' || block.id.startsWith('gate_');
  }
  if (assignment == 'cab') return block.family == 'Cab';
  if (assignment == 'eq') return block.family == 'EQ';
  return assignment == block.id;
}

/// Full-screen performance view like the Quad Cortex Gig View. It follows
/// Preset, Scene or Stomp mode and uses eight large footswitch tiles.
class GigViewScreen extends StatefulWidget {
  const GigViewScreen({
    super.key,
    required this.controller,
    required this.mode,
    required this.onModeChanged,
    required this.onExit,
    this.onPractice,
  });

  final ToneController controller;
  final RigMode mode;
  final ValueChanged<RigMode> onModeChanged;
  final VoidCallback onExit;
  final VoidCallback? onPractice;

  @override
  State<GigViewScreen> createState() => _GigViewScreenState();
}

class _GigViewScreenState extends State<GigViewScreen> {
  late RigMode _mode = widget.mode;

  @override
  void didUpdateWidget(covariant GigViewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      _mode = widget.mode;
    }
  }

  void _setMode(RigMode mode) {
    setState(() => _mode = mode);
    widget.onModeChanged(mode);
  }

  Future<void> _loadPreset(int slot) async {
    final controller = widget.controller;
    if (slot < 0 || slot >= controller.presets.length) return;
    await controller.loadPresetAt(slot);
    if (mounted) setState(() {});
  }

  Future<void> _loadScene(int slot) async {
    await widget.controller.selectScene(slot);
    if (mounted) setState(() {});
  }

  Future<void> _toggleStomp(int slot) async {
    await widget.controller.toggleStompSwitch(slot);
    if (mounted) setState(() {});
  }

  List<String> _stompLabels(int index) {
    final controller = widget.controller;
    final assignments = index < controller.stompAssignments.length
        ? controller.stompAssignments[index]
        : const <String>[];
    final labels = <String>[];
    for (final assignment in assignments) {
      for (final id in controller.chainLayout) {
        if (id == null) continue;
        final block = _rigBlockById(id);
        if (block == null || !block.hasBypass) continue;
        if (_rigAssignmentMatches(assignment, block) &&
            !labels.contains(block.name)) {
          labels.add(block.name);
        }
      }
    }
    return labels;
  }

  bool _stompOn(int index) {
    final controller = widget.controller;
    final assignments = index < controller.stompAssignments.length
        ? controller.stompAssignments[index]
        : const <String>[];
    for (final assignment in assignments) {
      for (final id in controller.chainLayout) {
        if (id == null) continue;
        final block = _rigBlockById(id);
        if (block == null || !block.hasBypass) continue;
        if (_rigAssignmentMatches(assignment, block) && controller.enabled(id)) {
          return true;
        }
      }
    }
    return false;
  }

  Widget _tile({
    required int index,
    required String title,
    required String subtitle,
    required Color color,
    required bool active,
    required bool enabled,
    required VoidCallback? onTap,
  }) {
    final letter = String.fromCharCode(65 + index);
    final dark = ThemeData.estimateBrightnessForColor(color) == Brightness.dark;
    final textColor = dark ? Colors.white : Colors.black87;
    return Semantics(
      button: true,
      selected: active,
      enabled: enabled,
      label: 'Switch $letter, $title, ${active ? 'on' : 'off'}',
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(ToneRadii.expanded),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('gig-tile-$index'),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ToneRadii.expanded),
              border: Border.all(
                color: active
                    ? Colors.white
                    : enabled
                        ? Colors.white54
                        : Colors.white24,
                width: active ? 2.5 : 1,
              ),
            ),
            padding: const EdgeInsets.all(ToneSpacing.sm),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    letter,
                    style: TextStyle(
                      color: textColor.withValues(alpha: 0.65),
                      fontSize: ToneTypeScale.body,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: ToneSpacing.xxs),
                  Text(
                    title,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textColor,
                      fontSize: ToneTypeScale.titleEmphasis,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: ToneSpacing.xxs),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textColor.withValues(alpha: 0.8),
                        fontSize: ToneTypeScale.caption,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tileFor(int index, ToneController controller) {
    final letter = String.fromCharCode(65 + index);
    switch (_mode) {
      case RigMode.preset:
        final presets = controller.presets;
        final preset = index < presets.length ? presets[index] : null;
        final active = preset != null && preset.id == controller.currentPresetId;
        return _tile(
          index: index,
          title: preset?.name ?? 'Empty $letter',
          subtitle: '${index + 1}A',
          color: active ? const Color(0xFFF07832) : const Color(0xFF172433),
          active: active,
          enabled: preset != null,
          onTap: preset == null ? null : () => _loadPreset(index),
        );
      case RigMode.scene:
        final scenes = controller.scenes;
        final scene = index < scenes.length ? scenes[index] : null;
        final active = controller.activeScene == index;
        final name = scene != null && scene.name.trim().isNotEmpty
            ? scene.name.trim()
            : scene != null
                ? 'Scene $letter'
                : 'Empty $letter';
        final color = scene?.color != null
            ? Color(scene!.color!)
            : active
                ? const Color(0xFFF07832)
                : const Color(0xFF172433);
        return _tile(
          index: index,
          title: name,
          subtitle: 'SCENE $letter',
          color: color,
          active: active,
          enabled: scene != null,
          onTap: () => _loadScene(index),
        );
      case RigMode.stomp:
        final labels = _stompLabels(index);
        final on = _stompOn(index);
        return _tile(
          index: index,
          title: labels.isEmpty ? 'Unassigned' : labels.join(' · '),
          subtitle: on ? 'ON' : 'OFF',
          color: on ? const Color(0xFF2E8C98) : const Color(0xFF172433),
          active: on,
          enabled: labels.isNotEmpty,
          onTap: labels.isEmpty ? null : () => _toggleStomp(index),
        );
    }
  }

  Widget _modeChip(String label, RigMode mode, String key) {
    final selected = _mode == mode;
    return Padding(
      padding: const EdgeInsets.only(right: ToneSpacing.xs),
      child: Material(
        color: selected ? _rigCyan.withValues(alpha: 0.22) : const Color(0xFF172433),
        borderRadius: BorderRadius.circular(ToneRadii.control),
        child: InkWell(
          key: ValueKey(key),
          onTap: () => _setMode(mode),
          borderRadius: BorderRadius.circular(ToneRadii.control),
          child: SizedBox(
            height: ToneControlMetrics.minTapTarget,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.smPlus),
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? _rigText : _rigMuted,
                    fontSize: ToneTypeScale.bodySmall,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final sceneLetter = String.fromCharCode(
          65 + controller.activeScene.clamp(0, 7),
        );
        final scenes = controller.scenes;
        final activeScene = controller.activeScene < scenes.length
            ? scenes[controller.activeScene]
            : null;
        final sceneName = activeScene != null && activeScene.name.trim().isNotEmpty
            ? activeScene.name.trim()
            : 'Scene $sceneLetter';
        return Container(
          key: const ValueKey('gig-view-screen'),
          color: const Color(0xFF070D15),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(ToneSpacing.smPlus),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        key: const ValueKey('gig-exit-button'),
                        tooltip: 'Exit Gig View',
                        onPressed: widget.onExit,
                        icon: const Icon(Icons.close_rounded, color: _rigText),
                      ),
                      const SizedBox(width: ToneSpacing.xs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'GIG VIEW',
                              style: TextStyle(
                                color: _rigMuted,
                                fontSize: ToneTypeScale.caption,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                              ),
                            ),
                            Text(
                              controller.currentPresetName ?? 'Unsaved rig',
                              key: const ValueKey('gig-current-preset'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _rigText,
                                fontSize: ToneTypeScale.title,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<int>(
                        key: const ValueKey('gig-scene-selector'),
                        tooltip: 'Select scene',
                        color: const Color(0xFF1B1B1B),
                        onSelected: _loadScene,
                        itemBuilder: (context) => [
                          for (var i = 0; i < 8; i++)
                            PopupMenuItem<int>(
                              key: ValueKey('gig-scene-option-$i'),
                              value: i,
                              height: 44,
                              child: Text(
                                i < scenes.length && scenes[i] != null
                                    ? (scenes[i]!.name.trim().isNotEmpty
                                        ? scenes[i]!.name.trim()
                                        : 'Scene ${String.fromCharCode(65 + i)}')
                                    : 'Empty ${String.fromCharCode(65 + i)}',
                              ),
                            ),
                        ],
                        child: Container(
                          height: ToneControlMetrics.minTapTarget,
                          padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.sm),
                          decoration: BoxDecoration(
                            color: const Color(0xFF172433),
                            borderRadius: BorderRadius.circular(ToneRadii.control),
                            border: Border.all(color: const Color(0x24FFFFFF)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.photo_library_outlined,
                                  color: _rigCyan, size: 18),
                              const SizedBox(width: ToneSpacing.xs),
                              Text(
                                'SCENE $sceneLetter · $sceneName',
                                style: const TextStyle(
                                  color: _rigText,
                                  fontSize: ToneTypeScale.bodySmall,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: ToneSpacing.xs),
                      if (widget.onPractice != null)
                        IconButton(
                          key: const ValueKey('gig-practice-button'),
                          tooltip: 'Practice Mode',
                          onPressed: widget.onPractice,
                          icon: const Icon(Icons.school_outlined, color: _rigText),
                        ),
                    ],
                  ),
                  const SizedBox(height: ToneSpacing.xs),
                  Row(
                    children: [
                      _modeChip('PRESET', RigMode.preset, 'gig-mode-preset'),
                      _modeChip('SCENE', RigMode.scene, 'gig-mode-scene'),
                      _modeChip('STOMP', RigMode.stomp, 'gig-mode-stomp'),
                      const Spacer(),
                      OutlinedButton.icon(
                        key: const ValueKey('gig-prev-preset'),
                        onPressed: () async {
                          final presets = controller.presets;
                          if (presets.isEmpty) return;
                          final current = presets.indexWhere(
                            (preset) => preset.id == controller.currentPresetId,
                          );
                          final next = (current <= 0 ? presets.length : current) - 1;
                          await _loadPreset(next);
                        },
                        icon: const Icon(Icons.chevron_left_rounded, size: 18),
                        label: const Text('Prev'),
                      ),
                      const SizedBox(width: ToneSpacing.xs),
                      OutlinedButton.icon(
                        key: const ValueKey('gig-next-preset'),
                        onPressed: () async {
                          final presets = controller.presets;
                          if (presets.isEmpty) return;
                          final current = presets.indexWhere(
                            (preset) => preset.id == controller.currentPresetId,
                          );
                          await _loadPreset((current + 1) % presets.length);
                        },
                        icon: const Icon(Icons.chevron_right_rounded, size: 18),
                        label: const Text('Next'),
                      ),
                    ],
                  ),
                  const SizedBox(height: ToneSpacing.xs),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final spacing = 10.0;
                        final cellW = (constraints.maxWidth - spacing * 3) / 4;
                        final cellH = (constraints.maxHeight - spacing) / 2;
                        final ratio = cellW <= 0 || cellH <= 0 ? 1.0 : cellW / cellH;
                        return GridView.builder(
                          physics: const NeverScrollableScrollPhysics(),
                          padding: EdgeInsets.zero,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: spacing,
                            crossAxisSpacing: spacing,
                            childAspectRatio: ratio,
                          ),
                          itemCount: 8,
                          itemBuilder: (context, i) => _tileFor(i, controller),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Focused practice screen with large scene switches, tap tempo and quick
/// access to the tuner and metronome.
class PracticeModeScreen extends StatelessWidget {
  const PracticeModeScreen({
    super.key,
    required this.controller,
    required this.onExit,
    required this.onGigView,
    required this.onOpenTool,
    required this.onToggleRecord,
  });

  final ToneController controller;
  final VoidCallback onExit;
  final VoidCallback onGigView;
  final ValueChanged<String> onOpenTool;
  final VoidCallback onToggleRecord;

  Future<void> _stepPreset(int delta) async {
    final presets = controller.presets;
    if (presets.isEmpty) return;
    final index = presets.indexWhere((preset) => preset.id == controller.currentPresetId);
    final next = index < 0
        ? 0
        : (index + delta + presets.length) % presets.length;
    await controller.loadPresetAt(next);
  }

  void _showBackingNotice(BuildContext context, String message) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _loadBackingTrack(BuildContext context) async {
    final loaded = await controller.selectBackingTrack();
    if (!context.mounted) return;
    if (loaded) {
      final name = controller.backingTrackName;
      _showBackingNotice(
        context,
        name == null || name.isEmpty
            ? 'Backing track loaded.'
            : 'Loaded backing track $name.',
      );
    } else {
      final error = controller.backingTrackError;
      if (error != null && error.isNotEmpty) {
        _showBackingNotice(context, error);
      }
    }
  }

  Future<void> _unloadBackingTrack(BuildContext context) async {
    final unloaded = await controller.unloadBackingTrack();
    if (!context.mounted) return;
    if (unloaded) {
      _showBackingNotice(context, 'Backing track removed.');
    } else {
      final error = controller.backingTrackError;
      if (error != null && error.isNotEmpty) {
        _showBackingNotice(context, error);
      }
    }
  }

  Future<void> _toggleBackingTrack(BuildContext context) async {
    final changed = await controller.toggleBackingTrack();
    if (!context.mounted) return;
    if (!changed) {
      _showBackingNotice(
        context,
        'Backing track playback could not be changed.',
      );
    }
  }

  void _openBackingTrack(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _rigCard,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(ToneSpacing.cardInset),
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) => _buildBackingTrackPanel(context),
          ),
        ),
      ),
    );
  }

  Widget _buildBackingTrackPanel(BuildContext context) {
    return Column(
      key: const ValueKey('practice-backing-track-panel'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.library_music_rounded, color: _rigCyan),
            SizedBox(width: ToneSpacing.dense),
            Text(
              'Backing track',
              style: TextStyle(
                color: _rigText,
                fontSize: ToneTypeScale.title,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: ToneSpacing.cardInset),
        Text(
          controller.backingTrackStatusLabel,
          key: const ValueKey('backing-track-status'),
          style: const TextStyle(
            color: _rigText,
            fontSize: ToneTypeScale.bodySmall,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (controller.backingTrackBusy) ...[
          const SizedBox(height: ToneSpacing.smPlus),
          const LinearProgressIndicator(minHeight: 2),
        ],
        if (controller.backingTrackError != null) ...[
          const SizedBox(height: ToneSpacing.smPlus),
          Text(
            controller.backingTrackError!,
            key: const ValueKey('backing-track-error'),
            style: const TextStyle(
              color: Color(0xFFFF8B80),
              fontSize: ToneTypeScale.caption,
            ),
          ),
        ],
        if (controller.backingTrackLoaded) ...[
          const SizedBox(height: ToneSpacing.smPlus),
          ValueListenableBuilder<int>(
            valueListenable: controller.meterRevision,
            builder: (context, _, __) => LinearProgressIndicator(
              key: const ValueKey('backing-track-progress'),
              value: controller.backingTrackProgress,
              minHeight: 3,
            ),
          ),
        ],
        const SizedBox(height: ToneSpacing.mdPlus),
        Wrap(
          spacing: ToneSpacing.dense,
          runSpacing: ToneSpacing.xs,
          children: [
            FilledButton.tonalIcon(
              key: const ValueKey('backing-track-load-button'),
              onPressed: controller.backingTrackBusy
                  ? null
                  : () => _loadBackingTrack(context),
              icon: const Icon(Icons.file_upload_outlined, size: 17),
              label: Text(
                controller.backingTrackName == null
                    ? 'Load .wav'
                    : 'Change .wav',
              ),
            ),
            if (controller.backingTrackLoaded)
              FilledButton.tonalIcon(
                key: const ValueKey('backing-track-play-button'),
                onPressed: controller.backingTrackBusy
                    ? null
                    : () => _toggleBackingTrack(context),
                icon: Icon(
                  controller.backingTrackPlaying
                      ? Icons.stop_rounded
                      : Icons.play_arrow_rounded,
                  size: 17,
                ),
                label: Text(
                  controller.backingTrackPlaying ? 'Stop' : 'Play',
                ),
              ),
            if (controller.backingTrackLoaded ||
                controller.backingTrackName != null)
              OutlinedButton.icon(
                key: const ValueKey('backing-track-unload-button'),
                onPressed: controller.backingTrackBusy
                    ? null
                    : () => _unloadBackingTrack(context),
                icon: const Icon(Icons.restart_alt_rounded, size: 17),
                label: const Text('Remove'),
              ),
          ],
        ),
        if (controller.backingTrackLoaded) ...[
          const SizedBox(height: ToneSpacing.smPlus),
          Row(
            children: [
              const Text(
                'Loop',
                style: TextStyle(
                  color: _rigMuted,
                  fontSize: ToneTypeScale.caption,
                ),
              ),
              const SizedBox(width: ToneSpacing.xs),
              Switch(
                key: const ValueKey('backing-track-loop-switch'),
                value: controller.backingTrackLoop,
                onChanged: (value) => controller.setBackingTrackLoop(value),
              ),
            ],
          ),
          Row(
            children: [
              const Text(
                'Volume',
                style: TextStyle(
                  color: _rigMuted,
                  fontSize: ToneTypeScale.caption,
                ),
              ),
              const SizedBox(width: ToneSpacing.xs),
              SizedBox(
                width: 44,
                height: 44,
                child: ToneKnob(
                  key: const ValueKey('backing-track-volume-slider'),
                  value: controller.backingTrackVolume * 100,
                  min: 0,
                  max: 100,
                  color: _rigCyan,
                  label: 'Backing track volume',
                  defaultValue: 80,
                  compact: true,
                  semanticValue:
                      '${(controller.backingTrackVolume * 100).round()}%',
                  onChanged: (value) =>
                      controller.setBackingTrackVolume(value / 100),
                ),
              ),
              const SizedBox(width: ToneSpacing.xs),
              Text(
                '${(controller.backingTrackVolume * 100).round()}%',
                style: const TextStyle(
                  color: _rigMuted,
                  fontSize: ToneTypeScale.caption,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: ToneSpacing.smPlus),
        const Text(
          'Load a mono or stereo PCM/float .wav file up to 10 minutes long. The track is resampled to the device rate and mixed into the output after the rig and metronome.',
          style: TextStyle(
            color: _rigMuted,
            fontSize: ToneTypeScale.caption,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final sceneLetter = String.fromCharCode(
          65 + controller.activeScene.clamp(0, 7),
        );
        final scenes = controller.scenes;
        return Container(
          key: const ValueKey('practice-mode-screen'),
          color: const Color(0xFF070D15),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(ToneSpacing.smPlus),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        key: const ValueKey('practice-exit-button'),
                        tooltip: 'Exit Practice Mode',
                        onPressed: onExit,
                        icon: const Icon(Icons.close_rounded, color: _rigText),
                      ),
                      const SizedBox(width: ToneSpacing.xs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'PRACTICE MODE',
                              style: TextStyle(
                                color: _rigMuted,
                                fontSize: ToneTypeScale.caption,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                              ),
                            ),
                            Text(
                              '${controller.currentPresetName ?? 'Unsaved rig'} · Scene $sceneLetter',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _rigText,
                                fontSize: ToneTypeScale.title,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('practice-gig-button'),
                        onPressed: onGigView,
                        icon: const Icon(Icons.fullscreen_rounded, size: 18),
                        label: const Text('Gig View'),
                      ),
                    ],
                  ),
                  const SizedBox(height: ToneSpacing.xs),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final narrow = constraints.maxWidth < 700;
                        final controls = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: TapTempoControl(
                                large: true,
                                hint: true,
                                bpm: controller.bpm,
                                onTap: controller.tapTempo,
                                buttonKey: const ValueKey(
                                  'practice-tap-tempo-button',
                                ),
                                bpmKey: const ValueKey('practice-bpm-value'),
                              ),
                            ),
                            const SizedBox(height: ToneSpacing.xs),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.tonalIcon(
                                    key: const ValueKey('practice-tuner-button'),
                                    onPressed: () => onOpenTool('tuner'),
                                    icon: const Icon(Icons.speed_rounded, size: 18),
                                    label: const Text('Tuner'),
                                  ),
                                ),
                                const SizedBox(width: ToneSpacing.xs),
                                Expanded(
                                  child: FilledButton.tonalIcon(
                                    key: const ValueKey('practice-metronome-button'),
                                    onPressed: () => onOpenTool('metronome'),
                                    icon: const Icon(Icons.av_timer_rounded, size: 18),
                                    label: const Text('Metronome'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: ToneSpacing.xs),
                            FilledButton.tonalIcon(
                              key: const ValueKey('practice-backing-track-button'),
                              onPressed: () => _openBackingTrack(context),
                              icon: const Icon(
                                Icons.library_music_rounded,
                                size: 18,
                              ),
                              label: Text(
                                controller.backingTrackPlaying
                                    ? 'Backing track · Playing'
                                    : 'Backing track',
                              ),
                            ),
                            const SizedBox(height: ToneSpacing.xs),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    key: const ValueKey('practice-record-button'),
                                    onPressed: controller.recordingBusy ? null : onToggleRecord,
                                    icon: Icon(
                                      controller.recording
                                          ? Icons.stop_rounded
                                          : Icons.fiber_manual_record_rounded,
                                      size: 18,
                                    ),
                                    label: Text(controller.recording ? 'Stop' : 'Record'),
                                  ),
                                ),
                                const SizedBox(width: ToneSpacing.xs),
                                Expanded(
                                  child: OutlinedButton(
                                    key: const ValueKey('practice-preset-prev'),
                                    onPressed: () => _stepPreset(-1),
                                    child: const Text('Prev preset'),
                                  ),
                                ),
                                const SizedBox(width: ToneSpacing.xs),
                                Expanded(
                                  child: OutlinedButton(
                                    key: const ValueKey('practice-preset-next'),
                                    onPressed: () => _stepPreset(1),
                                    child: const Text('Next preset'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                        final sceneGrid = LayoutBuilder(
                          builder: (context, gridConstraints) {
                            final spacing = 10.0;
                            final cellW = (gridConstraints.maxWidth - spacing * 3) / 4;
                            final cellH = (gridConstraints.maxHeight - spacing) / 2;
                            final ratio = cellW <= 0 || cellH <= 0 ? 1.0 : cellW / cellH;
                            return GridView.builder(
                              physics: const NeverScrollableScrollPhysics(),
                              padding: EdgeInsets.zero,
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 4,
                                mainAxisSpacing: spacing,
                                crossAxisSpacing: spacing,
                                childAspectRatio: ratio,
                              ),
                              itemCount: 8,
                              itemBuilder: (context, i) {
                                final scene = i < scenes.length ? scenes[i] : null;
                                final active = controller.activeScene == i;
                                final letter = String.fromCharCode(65 + i);
                                final name = scene != null && scene.name.trim().isNotEmpty
                                    ? scene.name.trim()
                                    : scene != null
                                        ? 'Scene $letter'
                                        : 'Empty $letter';
                                final color = scene?.color != null
                                    ? Color(scene!.color!)
                                    : active
                                        ? const Color(0xFFF07832)
                                        : const Color(0xFF172433);
                                final dark = ThemeData.estimateBrightnessForColor(color) ==
                                    Brightness.dark;
                                return Material(
                                  color: color,
                                  borderRadius: BorderRadius.circular(ToneRadii.panel),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    key: ValueKey('practice-scene-$i'),
                                    onTap: () => controller.selectScene(i),
                                    child: Container(
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.all(ToneSpacing.xs),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(ToneRadii.panel),
                                        border: Border.all(
                                          color: active ? Colors.white : Colors.white24,
                                          width: active ? 2.5 : 1,
                                        ),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          name,
                                          style: TextStyle(
                                            color: dark ? Colors.white : Colors.black87,
                                            fontWeight: active ? FontWeight.w900 : FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        );
                        if (narrow) {
                          return Row(
                            children: [
                              Expanded(flex: 2, child: controls),
                              const SizedBox(width: ToneSpacing.sm),
                              Expanded(flex: 3, child: sceneGrid),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(flex: 2, child: controls),
                            const SizedBox(width: ToneSpacing.sm),
                            Expanded(flex: 3, child: sceneGrid),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class SceneModeScreen extends StatefulWidget {
  const SceneModeScreen({
    super.key,
    required this.controller,
    this.initialChain,
    this.onModeChange,
    this.fullscreen = false,
  });

  final ToneController controller;
  final List<String?>? initialChain;
  final ValueChanged<RigMode>? onModeChange;
  final bool fullscreen;

  @override
  State<SceneModeScreen> createState() => _SceneModeScreenState();
}

class _SceneHistoryEntry {
  const _SceneHistoryEntry({required this.scenes, required this.activeScene});
  final List<PresetScene?> scenes;
  final int activeScene;
}

class _SceneModeScreenState extends State<SceneModeScreen> {
  final List<_SceneHistoryEntry> _history = [];
  int _historyIndex = -1;
  String? _historyPresetId;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rebuild);
    if (widget.initialChain != null) {
      widget.controller.updateRigState(chainLayout: widget.initialChain);
    }
    _historyPresetId = widget.controller.currentPresetId;
    _recordSceneHistory();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    final presetId = widget.controller.currentPresetId;
    if (presetId != _historyPresetId && !widget.fullscreen) {
      _historyPresetId = presetId;
      _history.clear();
      _historyIndex = -1;
      _recordSceneHistory();
    } else if (_history.isEmpty) {
      _recordSceneHistory();
    }
    setState(() {});
  }

  _SceneHistoryEntry _captureSceneHistory() {
    final controller = widget.controller;
    return _SceneHistoryEntry(
      scenes: [
        for (final scene in controller.scenes)
          scene == null
              ? null
              : PresetScene(
                  parameters: Map<int, double>.from(scene.parameters),
                  enabled: Map<String, bool>.from(scene.enabled),
                  name: scene.name,
                  color: scene.color,
                  aiPedals: _copyAiPedals(scene.aiPedals),
                ),
      ],
      activeScene: controller.activeScene,
    );
  }

  bool _sameSceneHistory(_SceneHistoryEntry a, _SceneHistoryEntry b) {
    if (a.activeScene != b.activeScene || a.scenes.length != b.scenes.length) {
      return false;
    }
    for (var i = 0; i < a.scenes.length; i++) {
      final left = a.scenes[i];
      final right = b.scenes[i];
      if (left == null || right == null) {
        if (left != right) return false;
        continue;
      }
      if (left.name != right.name || left.color != right.color) return false;
      if (left.parameters.length != right.parameters.length ||
          left.enabled.length != right.enabled.length) {
        return false;
      }
      for (final entry in left.parameters.entries) {
        if (right.parameters[entry.key] != entry.value) return false;
      }
      for (final entry in left.enabled.entries) {
        if (right.enabled[entry.key] != entry.value) return false;
      }
    }
    return true;
  }

  void _recordSceneHistory() {
    final next = _captureSceneHistory();
    if (_historyIndex >= 0 && _historyIndex < _history.length) {
      if (_sameSceneHistory(_history[_historyIndex], next)) return;
      if (_historyIndex < _history.length - 1) {
        _history.removeRange(_historyIndex + 1, _history.length);
      }
    } else {
      _history.clear();
    }
    _history.add(next);
    _historyIndex = _history.length - 1;
  }

  Future<void> _applySceneHistory(_SceneHistoryEntry entry) async {
    final controller = widget.controller;
    final scenes = [
      for (final scene in entry.scenes)
        scene == null
            ? null
            : PresetScene(
                parameters: Map<int, double>.from(scene.parameters),
                enabled: Map<String, bool>.from(scene.enabled),
                name: scene.name,
                color: scene.color,
                aiPedals: _copyAiPedals(scene.aiPedals),
              ),
    ];
    controller.updateRigState(scenes: scenes, activeScene: entry.activeScene);
    final active = entry.activeScene < scenes.length
        ? scenes[entry.activeScene]
        : null;
    if (active != null) {
      await controller.applyState(
        parameters: active.parameters,
        enabledStates: active.enabled,
        aiPedals: active.aiPedals,
      );
    }
    if (mounted) setState(() {});
  }

  void _undoScene() {
    if (_historyIndex <= 0) return;
    _historyIndex--;
    _applySceneHistory(_history[_historyIndex]);
  }

  void _redoScene() {
    if (_historyIndex >= _history.length - 1) return;
    _historyIndex++;
    _applySceneHistory(_history[_historyIndex]);
  }

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SceneModeScreen(
          controller: widget.controller,
          onModeChange: widget.onModeChange,
          fullscreen: true,
        ),
      ),
    );
  }

  Future<void> _selectScene(int index) async {
    final controller = widget.controller;
    final scenes = controller.scenes;
    final snapshot = index < scenes.length ? scenes[index] : null;
    if (snapshot == null) {
      final newScene = PresetScene(
        parameters: controller.captureParameterState(),
        enabled: controller.captureEnabledState(),
        aiPedals: Map<String, GeneratedPedal>.from(controller.aiPedals),
      );
      final updated = List<PresetScene?>.from(scenes);
      while (updated.length <= index) {
        updated.add(null);
      }
      updated[index] = newScene;
      controller.updateRigState(scenes: updated, activeScene: index);
    } else {
      await controller.applyState(
        parameters: snapshot.parameters,
        enabledStates: snapshot.enabled,
        aiPedals: snapshot.aiPedals,
      );
      controller.updateRigState(activeScene: index);
    }
    _recordSceneHistory();
    if (mounted) setState(() {});
  }

  Future<void> _showSceneMenu(int index) async {
    final hasScene = index < widget.controller.scenes.length &&
        widget.controller.scenes[index] != null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF172433),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('scene-option-rename'),
              leading: const Icon(Icons.edit_rounded, color: Colors.white),
              title: const Text(
                'Rename scene',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              onTap: () => Navigator.of(sheetContext).pop('rename'),
            ),
            ListTile(
              key: const ValueKey('scene-option-color'),
              leading: const Icon(Icons.palette_rounded, color: Colors.white),
              title: const Text(
                'Modify scene color',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              onTap: () => Navigator.of(sheetContext).pop('color'),
            ),
            if (hasScene) ...[
              ListTile(
                key: const ValueKey('scene-option-export'),
                leading: const Icon(Icons.download_rounded, color: Colors.white),
                title: const Text(
                  'Export scene',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                onTap: () => Navigator.of(sheetContext).pop('export'),
              ),
              ListTile(
                key: const ValueKey('scene-option-share'),
                leading: const Icon(Icons.ios_share_rounded, color: Colors.white),
                title: const Text(
                  'Share scene',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                onTap: () => Navigator.of(sheetContext).pop('share'),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'rename') await _renameScene(index);
    if (choice == 'color') await _modifySceneColor(index);
    if (choice == 'export') await _exportScene(index);
    if (choice == 'share') await _shareScene(index);
  }

  void _showSceneNotice(String message) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _exportScene(int index) async {
    try {
      await widget.controller.exportScene(index);
      if (!mounted) return;
      _showSceneNotice('Scene exported.');
    } catch (error) {
      if (!mounted) return;
      _showSceneNotice('Export failed: $error');
    }
  }

  Future<void> _shareScene(int index) async {
    try {
      await widget.controller.shareScene(index);
      if (!mounted) return;
      _showSceneNotice('Share sheet opened.');
    } catch (error) {
      if (!mounted) return;
      _showSceneNotice('Share failed: $error');
    }
  }

  Future<void> _importScene() async {
    final controller = widget.controller;
    final target = controller.activeScene;
    final existing = target < controller.scenes.length
        ? controller.scenes[target]
        : null;
    if (existing != null) {
      final letter = String.fromCharCode(65 + target);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Replace scene?'),
          content: Text(
            'Importing replaces the saved scene in slot $letter. Continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('scene-import-replace'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    try {
      final imported = await controller.importScene(slot: target);
      if (!mounted) return;
      if (!imported) return;
      _recordSceneHistory();
      setState(() {});
      final letter = String.fromCharCode(65 + target);
      _showSceneNotice('Scene imported into slot $letter.');
    } catch (error) {
      if (!mounted) return;
      _showSceneNotice('Import failed: $error');
    }
  }

  Widget _sceneExchangeMenu({Color iconColor = Colors.white}) {
    return PopupMenuButton<String>(
      key: const ValueKey('scene-exchange-menu'),
      tooltip: 'Scene sharing',
      icon: Icon(Icons.ios_share_rounded, color: iconColor),
      onSelected: (action) {
        switch (action) {
          case 'export':
            _exportScene(widget.controller.activeScene);
          case 'share':
            _shareScene(widget.controller.activeScene);
          case 'import':
            _importScene();
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(value: 'export', child: Text('Export scene')),
        PopupMenuItem(value: 'share', child: Text('Share scene')),
        PopupMenuItem(value: 'import', child: Text('Import scene')),
      ],
    );
  }

  static const List<int> _sceneColors = [
    0xFFE5484D,
    0xFFD9365E,
    0xFFE056A0,
    0xFFB14BE0,
    0xFF7B3FE4,
    0xFF5E5CE6,
    0xFF3B6EF5,
    0xFF206CFF,
    0xFF0EA5E9,
    0xFF1FD7CE,
    0xFF2AB3A6,
    0xFF14B87A,
    0xFF34C759,
    0xFF7BD33B,
    0xFFB7D63C,
    0xFFE8D44D,
    0xFFF5A524,
    0xFFF07832,
    0xFFE8552B,
    0xFFD9483B,
    0xFFA8552F,
    0xFF8B6B4A,
    0xFF64748B,
    0xFF94A3B8,
  ];

  Future<void> _modifySceneColor(int index) async {
    final controller = widget.controller;
    final scenes = controller.scenes;
    final existing = index < scenes.length ? scenes[index] : null;
    final current = existing ??
        PresetScene(
          parameters: controller.captureParameterState(),
          enabled: controller.captureEnabledState(),
          aiPedals: Map<String, GeneratedPedal>.from(controller.aiPedals),
        );
    final picked = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        final initialHsv = HSVColor.fromColor(
          current.color == null ? const Color(0xFFF07832) : Color(current.color!),
        );
        var hue = initialHsv.hue;
        var saturation = initialHsv.saturation;
        var brightness = initialHsv.value == 0 ? 0.95 : initialHsv.value;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final customColor =
                HSVColor.fromAHSV(1, hue, saturation, brightness).toColor();
            final compactActionStyle = TextButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            );
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: ToneSpacing.md,
                vertical: ToneSpacing.dense,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final dialogWidth = math.min(700.0, constraints.maxWidth);
                  // Reserve space for the title, description, controls, quick
                  // picks and padding so the whole dialog fits without scrolling.
                  final wheelSize = math
                      .min(dialogWidth * 0.30, constraints.maxHeight - 196.0)
                      .clamp(76.0, 168.0)
                      .toDouble();
                  return Center(
                    child: Container(
                      width: dialogWidth,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF171717),
                        borderRadius: BorderRadius.circular(ToneRadii.expanded),
                        border: Border.all(color: const Color(0x24FFFFFF)),
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Scene color palette',
                                  style: TextStyle(
                                    color: _rigText,
                                    fontSize: ToneTypeScale.title,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              TextButton(
                                key: const ValueKey('scene-color-default'),
                                style: compactActionStyle,
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(-1),
                                child: const Text('Default'),
                              ),
                              TextButton(
                                style: compactActionStyle,
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                child: const Text('Cancel'),
                              ),
                            ],
                          ),
                          Center(
                            child: _SceneColorWheel(
                              key: const ValueKey('scene-color-wheel'),
                              size: wheelSize,
                              hue: hue,
                              saturation: saturation,
                              value: brightness,
                              onChanged: (nextHue, nextSaturation) {
                                setDialogState(() {
                                  hue = nextHue;
                                  saturation = nextSaturation;
                                });
                              },
                            ),
                          ),
                          const SizedBox(height: ToneSpacing.xxs),
                          const Text(
                            'Drag the wheel for hue and saturation. Use the knob for brightness.',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _rigMuted,
                              fontSize: ToneTypeScale.caption,
                            ),
                          ),
                          const SizedBox(height: ToneSpacing.tight),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                key: const ValueKey('scene-color-preview'),
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: customColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white70),
                                ),
                              ),
                              const SizedBox(width: ToneSpacing.xs),
                              SizedBox(
                                width: ToneControlMetrics.minTapTarget,
                                height: ToneControlMetrics.minTapTarget,
                                child: ToneKnob(
                                  key: const ValueKey('scene-color-value'),
                                  value: brightness * 100,
                                  min: 0,
                                  max: 100,
                                  color: customColor,
                                  label: 'Brightness',
                                  defaultValue: 95,
                                  semanticValue:
                                      '${(brightness * 100).round()}%',
                                  compact: true,
                                  onChanged: (value) => setDialogState(
                                    () => brightness = value / 100,
                                  ),
                                ),
                              ),
                              const SizedBox(width: ToneSpacing.sm),
                              FilledButton(
                                key: const ValueKey('scene-color-custom'),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 34),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                  ),
                                ),
                                onPressed: () => Navigator.of(dialogContext)
                                    .pop(customColor.toARGB32()),
                                child: const Text('Use'),
                              ),
                            ],
                          ),
                          const SizedBox(height: ToneSpacing.tight),
                          const Text(
                            'QUICK PICKS',
                            style: TextStyle(
                              color: _rigMuted,
                              fontSize: ToneTypeScale.caption,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: ToneSpacing.xxs),
                          Wrap(
                            spacing: 3,
                            runSpacing: 4,
                            children: [
                              for (final value in _sceneColors)
                                Semantics(
                                  button: true,
                                  selected: current.color == value,
                                  label: 'Select scene color',
                                  child: GestureDetector(
                                    key: ValueKey('scene-color-$value'),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () =>
                                        Navigator.of(dialogContext).pop(value),
                                    child: SizedBox(
                                      width: ToneControlMetrics.minTapTarget,
                                      height: ToneControlMetrics.minTapTarget,
                                      child: Center(
                                        child: Container(
                                          width: 28,
                                          height: 28,
                                    decoration: BoxDecoration(
                                      color: Color(value),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: current.color == value
                                            ? Colors.white
                                            : Colors.white30,
                                        width:
                                            current.color == value ? 2.5 : 1,
                                      ),
                                    ),
                                    child: current.color == value
                                        ? Icon(
                                            Icons.check_rounded,
                                            color: ThemeData
                                                        .estimateBrightnessForColor(
                                                      Color(value),
                                                    ) ==
                                                    Brightness.dark
                                                ? Colors.white
                                                : Colors.black,
                                            size: 15,
                                          )
                                        : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
    if (!mounted || picked == null) return;
    final updated = List<PresetScene?>.from(scenes);
    while (updated.length <= index) {
      updated.add(null);
    }
    updated[index] = PresetScene(
      parameters: Map<int, double>.from(current.parameters),
      enabled: Map<String, bool>.from(current.enabled),
      name: current.name,
      color: picked == -1 ? null : picked,
      aiPedals: _copyAiPedals(current.aiPedals),
    );
    controller.updateRigState(scenes: updated);
    _recordSceneHistory();
    if (mounted) setState(() {});
  }

  Future<void> _renameScene(int index) async {
    final controller = widget.controller;
    final scenes = controller.scenes;
    final existing = index < scenes.length ? scenes[index] : null;
    final current = existing ??
        PresetScene(
          parameters: controller.captureParameterState(),
          enabled: controller.captureEnabledState(),
          aiPedals: Map<String, GeneratedPedal>.from(controller.aiPedals),
        );
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _PresetNameDialog(
        title: 'Rename scene',
        initialName: current.name.trim().isNotEmpty
            ? current.name
            : 'Scene ${String.fromCharCode(65 + index)}',
        confirmLabel: 'Rename',
      ),
    );
    if (!mounted || name == null) return;
    final updated = List<PresetScene?>.from(scenes);
    while (updated.length <= index) {
      updated.add(null);
    }
    updated[index] = PresetScene(
      parameters: Map<int, double>.from(current.parameters),
      enabled: Map<String, bool>.from(current.enabled),
      name: name.trim(),
      color: current.color,
      aiPedals: _copyAiPedals(current.aiPedals),
    );
    controller.updateRigState(scenes: updated);
    _recordSceneHistory();
    if (mounted) setState(() {});
  }

  Widget _fitGrid(BuildContext context, {required double spacing}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellW = (constraints.maxWidth - spacing * 3) / 4;
        final cellH = (constraints.maxHeight - spacing) / 2;
        final ratio = cellW <= 0 || cellH <= 0 ? 1.0 : cellW / cellH;
        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: spacing,
            crossAxisSpacing: spacing,
            childAspectRatio: ratio,
          ),
          itemCount: 8,
          itemBuilder: (context, i) {
            final controller = widget.controller;
            final active = controller.activeScene == i;
            final has = i < controller.scenes.length &&
                controller.scenes[i] != null;
            final customName = has ? controller.scenes[i]!.name.trim() : '';
            final customColor = has ? controller.scenes[i]!.color : null;
            final name = customName.isNotEmpty
                ? customName
                : has
                    ? 'Scene ${String.fromCharCode(65 + i)}'
                    : 'Empty ${String.fromCharCode(65 + i)}';
            final tileColor = customColor != null
                ? Color(customColor)
                : active
                    ? const Color(0xFFF07832)
                    : const Color(0xFF172433);
            final darkTile =
                ThemeData.estimateBrightnessForColor(tileColor) ==
                    Brightness.dark;
            final textColor = darkTile ? Colors.white : Colors.black87;
            return GestureDetector(
              key: ValueKey('scene-tile-$i'),
              onTap: () => _selectScene(i),
              onLongPress: () => _showSceneMenu(i),
              child: Container(
                decoration: BoxDecoration(
                  color: tileColor,
                  borderRadius: BorderRadius.circular(ToneRadii.panel),
                  border: Border.all(
                    color: active
                        ? const Color(0xFFFFFFFF)
                        : has
                            ? const Color(0xCCFFFFFF)
                            : Colors.white24,
                    width: active ? 2.5 : 1,
                  ),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(ToneSpacing.xs),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    name,
                    style: TextStyle(
                      color: textColor,
                      fontWeight: active ? FontWeight.w900 : FontWeight.bold,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _body(BuildContext context) {
    final sceneLetter = String.fromCharCode(
      65 + widget.controller.activeScene.clamp(0, 7),
    );
    final hasAnyScene =
        widget.controller.scenes.any((scene) => scene != null);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(ToneSpacing.md),
        child: Stack(
          children: [
            Positioned.fill(
              child: Column(
                children: [
                  if (!hasAnyScene)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Container(
                        key: const ValueKey('scene-empty-state'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(ToneSpacing.sm),
                        decoration: BoxDecoration(
                          color: const Color(0xFF172433),
                          borderRadius: BorderRadius.circular(ToneRadii.panel),
                          border: Border.all(color: const Color(0x33FFFFFF)),
                        ),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'No scenes yet',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: ToneTypeScale.label,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: ToneSpacing.nano),
                                Text(
                                  'Capture the current tone as your first scene.',
                                  style: TextStyle(
                                    color: Color(0xFFC7D2E0),
                                    fontSize: ToneTypeScale.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                            FilledButton.tonalIcon(
                              key: const ValueKey('scene-empty-action'),
                              onPressed: () => _selectScene(
                                widget.controller.activeScene,
                              ),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: Text('Capture Scene $sceneLetter'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(child: _fitGrid(context, spacing: 12)),
                ],
              ),
            ),
            if (widget.fullscreen)
              Positioned(
                top: 0,
                right: 0,
                child: IconButton(
                  key: const ValueKey('scene-mode-fullscreen'),
                  tooltip: 'Exit full-screen',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(
                    Icons.fullscreen_exit_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fullscreen) {
      return Scaffold(body: _body(context));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scene Mode'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            key: const ValueKey('scene-palette-button'),
            tooltip: 'Scene color palette',
            onPressed: () => _modifySceneColor(widget.controller.activeScene),
            icon: const Icon(Icons.palette_rounded),
          ),
          IconButton(
            key: const ValueKey('scene-undo'),
            tooltip: 'Undo scene change',
            onPressed: _historyIndex > 0 ? _undoScene : null,
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            key: const ValueKey('scene-redo'),
            tooltip: 'Redo scene change',
            onPressed: _historyIndex < _history.length - 1 ? _redoScene : null,
            icon: const Icon(Icons.redo_rounded),
          ),
          _sceneExchangeMenu(iconColor: Colors.white),
          IconButton(
            key: const ValueKey('scene-mode-fullscreen'),
            tooltip: 'Full-screen',
            onPressed: _openFullscreen,
            icon: const Icon(Icons.fullscreen_rounded),
          ),
        ],
      ),
      body: _body(context),
    );
  }
}

class StompModeScreen extends StatefulWidget {
  const StompModeScreen({
    super.key,
    required this.controller,
    this.initialChain,
    this.onModeChange,
    this.fullscreen = false,
  });

  final ToneController controller;
  final List<String?>? initialChain;
  final ValueChanged<RigMode>? onModeChange;
  final bool fullscreen;

  @override
  State<StompModeScreen> createState() => _StompModeScreenState();
}

class _StompModeScreenState extends State<StompModeScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rebuild);
    if (widget.initialChain != null) {
      widget.controller.updateRigState(chainLayout: widget.initialChain);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() => setState(() {});

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StompModeScreen(
          controller: widget.controller,
          onModeChange: widget.onModeChange,
          fullscreen: true,
        ),
      ),
    );
  }

  List<String> _blocksForSwitch(int index) {
    final result = <String>[];
    final assignments = index < widget.controller.stompAssignments.length
        ? widget.controller.stompAssignments[index]
        : const <String>[];
    for (final assignment in assignments) {
      for (final slotId in widget.controller.chainLayout) {
        if (slotId == null || result.contains(slotId)) continue;
        final block = _rigBlockById(slotId);
        if (block == null || !block.hasBypass) continue;
        if (_rigAssignmentMatches(assignment, block)) {
          result.add(slotId);
        }
      }
    }
    return result;
  }

  Future<void> _toggle(int index) async {
    final controller = widget.controller;
    final blocks = _blocksForSwitch(index);
    if (blocks.isEmpty) return;
    final enable = blocks.every((id) => !controller.enabled(id));
    for (final id in blocks) {
      await controller.setEnabled(id, enable);
    }
    if (mounted) setState(() {});
  }

  Widget _fitGrid(BuildContext context, {required double spacing}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellW = (constraints.maxWidth - spacing * 3) / 4;
        final cellH = (constraints.maxHeight - spacing) / 2;
        final ratio = cellW <= 0 || cellH <= 0 ? 1.0 : cellW / cellH;
        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: spacing,
            crossAxisSpacing: spacing,
            childAspectRatio: ratio,
          ),
          itemCount: 8,
          itemBuilder: (context, i) {
            final controller = widget.controller;
            final blocks = _blocksForSwitch(i);
            final on = blocks.any((id) => controller.enabled(id));
            final labels = blocks
                .map((id) => _rigBlockById(id)?.name ?? id)
                .join(', ');
            return GestureDetector(
              onTap: () => _toggle(i),
              child: Container(
                decoration: BoxDecoration(
                  color: on
                      ? const Color(0xFF50ACB8)
                      : const Color(0xFF172433),
                  borderRadius: BorderRadius.circular(ToneRadii.panel),
                  border: Border.all(
                    color: on ? const Color(0xFFFFFFFF) : Colors.white24,
                    width: on ? 2 : 1,
                  ),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(ToneSpacing.xxs),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: (cellW - 8).clamp(0.0, double.infinity),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Switch ${String.fromCharCode(65 + i)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: ToneSpacing.xxs),
                        Text(
                          on ? 'ON' : 'OFF',
                          style: TextStyle(
                            color: on ? Colors.white : Colors.white54,
                            fontSize: ToneTypeScale.bodySmall,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (labels.isNotEmpty) ...[
                          const SizedBox(height: ToneSpacing.xxs),
                          Text(
                            labels,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: ToneTypeScale.bodySmall,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _body(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(ToneSpacing.md),
        child: Stack(
          children: [
            Positioned.fill(child: _fitGrid(context, spacing: 12)),
            if (widget.fullscreen)
              Positioned(
                top: 0,
                right: 0,
                child: IconButton(
                  key: const ValueKey('stomp-mode-fullscreen'),
                  tooltip: 'Exit full-screen',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(
                    Icons.fullscreen_exit_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fullscreen) {
      return Scaffold(body: _body(context));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stomp Mode'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            key: const ValueKey('stomp-mode-fullscreen'),
            tooltip: 'Full-screen',
            onPressed: _openFullscreen,
            icon: const Icon(Icons.fullscreen_rounded),
          ),
        ],
      ),
      body: _body(context),
    );
  }
}

class _SceneColorWheel extends StatelessWidget {
  const _SceneColorWheel({
    super.key,
    required this.size,
    required this.hue,
    required this.saturation,
    required this.value,
    required this.onChanged,
  });

  final double size;
  final double hue;
  final double saturation;
  final double value;
  final void Function(double hue, double saturation) onChanged;

  void _pick(Offset local) {
    final radius = size / 2;
    final dx = local.dx - radius;
    final dy = local.dy - radius;
    final distance = math.sqrt(dx * dx + dy * dy);
    final nextSaturation = (distance / radius).clamp(0.0, 1.0).toDouble();
    var nextHue = math.atan2(dy, dx) * 180 / math.pi;
    if (nextHue < 0) nextHue += 360;
    onChanged(nextHue, nextSaturation);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      slider: true,
      label: 'Color wheel',
      value: 'Hue ${hue.round()} degrees, saturation ${(saturation * 100).round()} percent',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanDown: (details) => _pick(details.localPosition),
        onPanUpdate: (details) => _pick(details.localPosition),
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _SceneColorWheelPainter(
              hue: hue,
              saturation: saturation,
              value: value,
            ),
          ),
        ),
      ),
    );
  }
}

class _SceneColorWheelPainter extends CustomPainter {
  const _SceneColorWheelPainter({
    required this.hue,
    required this.saturation,
    required this.value,
  });

  final double hue;
  final double saturation;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = SweepGradient(
          colors: [
            for (var step = 0; step <= 12; step++)
              HSVColor.fromAHSV(1, (step * 30) % 360, 1, 1).toColor(),
          ],
        ).createShader(rect),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white,
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(rect),
    );
    if (value < 0.999) {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = Colors.black.withValues(alpha: 1 - value),
      );
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0x55FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final angle = hue * math.pi / 180;
    final thumb = center +
        Offset(math.cos(angle), math.sin(angle)) * (radius * saturation);
    canvas.drawCircle(
      thumb,
      8,
      Paint()..color = Colors.black.withValues(alpha: 0.65),
    );
    canvas.drawCircle(thumb, 6, Paint()..color = Colors.white);
    canvas.drawCircle(
      thumb,
      4,
      Paint()
        ..color = HSVColor.fromAHSV(1, hue, saturation, value).toColor(),
    );
  }

  @override
  bool shouldRepaint(covariant _SceneColorWheelPainter oldDelegate) =>
      oldDelegate.hue != hue ||
      oldDelegate.saturation != saturation ||
      oldDelegate.value != value;
}
