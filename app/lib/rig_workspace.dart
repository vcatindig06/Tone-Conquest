import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'presets.dart';

const Color _rigBg = Color(0xFF05080D);
const Color _rigPanel = Color(0xFF0A1019);
const Color _rigCard = Color(0xFF111B28);
const Color _rigDock = Color(0xFF151C27);
const Color _rigText = Color(0xFFE2E8F0);
const Color _rigMuted = Color(0xFF94A3B8);
const Color _rigCyan = Color(0xFF38BDF8);
const Color _rigTeal = Color(0xFF50ACB8);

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
    this.nativeId,
    this.variantParameterId,
    this.variantValue = 0,
    this.parameterOnly = false,
    this.layoutAction = false,
    this.parameterIds = const [],
    this.labels = const [],
  });

  final String id;
  final String name;
  final String family;
  final IconData icon;
  final String model;
  final int? nativeStage;
  final String? nativeId;
  final int? variantParameterId;
  final double variantValue;
  final bool parameterOnly;
  final bool layoutAction;
  final List<int> parameterIds;
  final List<String> labels;

  String get controllerId => nativeId ?? id;
  bool get isNative => nativeStage != null || parameterOnly;
  bool get hasBypass => nativeStage != null || nativeId == 'routing';
}

const List<_FxFamily> _fxFamilies = [
  _FxFamily('Dynamics', Icons.compress_rounded),
  _FxFamily('Amp', Icons.speaker_rounded),
  _FxFamily('Cab', Icons.speaker_group_rounded),
  _FxFamily('EQ', Icons.graphic_eq_rounded),
  _FxFamily('Drive', Icons.bolt_rounded),
  _FxFamily('Reverb', Icons.water_drop_outlined),
  _FxFamily('Delay', Icons.av_timer_rounded),
  _FxFamily('Modulation', Icons.waves_rounded),
  _FxFamily('Pitch', Icons.swap_horiz_rounded),
  _FxFamily('Routing', Icons.alt_route_rounded),
];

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
const _RigBlock _gateBlock = _RigBlock(
  id: 'gate',
  name: 'Gate',
  family: 'Dynamics',
  icon: Icons.shield_outlined,
  model: 'Simple Gate',
  nativeStage: 1,
  parameterIds: [1],
  labels: ['Threshold'],
);
const _RigBlock _utilityGateBlock = _RigBlock(
  id: 'gate_utility',
  name: 'Utility Gate',
  family: 'Dynamics',
  icon: Icons.shield_outlined,
  model: 'Utility Gate',
  nativeStage: 14,
  parameterIds: [66, 67, 68, 69, 70, 71],
  labels: ['Threshold', 'Attack', 'Hold', 'Release', 'Range', 'Hysteresis'],
);
const _RigBlock _adaptiveGateBlock = _RigBlock(
  id: 'gate_adaptive',
  name: 'Adaptive Gate',
  family: 'Dynamics',
  icon: Icons.shield_outlined,
  model: 'Adaptive Gate',
  nativeStage: 15,
  parameterIds: [72, 73, 74, 75, 76, 77],
  labels: ['Base Threshold', 'Sensitivity', 'Attack', 'Hold', 'Release', 'Range'],
);
const _RigBlock _sidechainGateBlock = _RigBlock(
  id: 'gate_sidechain',
  name: 'Sidechain Gate',
  family: 'Dynamics',
  icon: Icons.shield_outlined,
  model: 'Sidechain Gate',
  nativeStage: 16,
  parameterIds: [78, 79, 80, 81, 82, 83],
  labels: ['Threshold', 'SC HPF', 'Attack', 'Hold', 'Release', 'Range'],
);
const _RigBlock _compressorBlock = _RigBlock(
  id: 'compressor',
  name: 'Compressor',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'Optical Compressor',
  nativeStage: 2,
  parameterIds: [2, 3, 4, 5, 6, 7],
  labels: ['Threshold', 'Ratio', 'Attack', 'Release', 'Makeup', 'Mix'],
);
const _RigBlock _vintageCompressorBlock = _RigBlock(
  id: 'compressor_vintage',
  name: 'Vintage Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'Vintage Compressor',
  nativeStage: 3,
  parameterIds: [34, 35, 36, 37, 38, 39],
  labels: ['Threshold', 'Ratio', 'Attack', 'Release', 'Makeup', 'Mix'],
);
const _RigBlock _vcaCompressorBlock = _RigBlock(
  id: 'compressor_vca',
  name: 'VCA Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'VCA Compressor',
  nativeStage: 11,
  parameterIds: [46, 47, 48, 49, 50, 51],
  labels: ['Threshold', 'Ratio', 'Attack', 'Release', 'Makeup', 'Mix'],
);
const _RigBlock _tubeCompressorBlock = _RigBlock(
  id: 'compressor_tube',
  name: 'Tube Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'Tube Compressor',
  nativeStage: 12,
  parameterIds: [52, 53, 54, 55, 56, 57],
  labels: ['Threshold', 'Ratio', 'Attack', 'Release', 'Makeup', 'Mix'],
);
const _RigBlock _digitalCompressorBlock = _RigBlock(
  id: 'compressor_digital',
  name: 'Digital Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'Digital Compressor',
  nativeStage: 13,
  parameterIds: [58, 59, 60, 61, 62, 63, 64, 65],
  labels: ['Threshold', 'Ratio', 'Attack', 'Release', 'Makeup', 'Mix', 'Detector', 'Knee'],
);
const _RigBlock _driveBlock = _RigBlock(
  id: 'drive',
  name: 'Drive',
  family: 'Drive',
  icon: Icons.bolt_rounded,
  model: 'Soft-Clip Drive',
  nativeStage: 4,
  variantParameterId: 84,
  variantValue: 0,
  parameterIds: [8, 9, 10],
  labels: ['Gain', 'Tone', 'Level'],
);
const _RigBlock _verdantDriveBlock = _RigBlock(
  id: 'drive_verdant',
  name: 'Verdant OD',
  family: 'Drive',
  icon: Icons.bolt_rounded,
  model: 'Mid-focused overdrive',
  nativeStage: 4,
  nativeId: 'drive',
  variantParameterId: 84,
  variantValue: 1,
  parameterIds: [8, 9, 10],
  labels: ['Gain', 'Tone', 'Level'],
);
const _RigBlock _gildedDriveBlock = _RigBlock(
  id: 'drive_gilded',
  name: 'Gilded Drive',
  family: 'Drive',
  icon: Icons.bolt_rounded,
  model: 'Transparent overdrive',
  nativeStage: 4,
  nativeId: 'drive',
  variantParameterId: 84,
  variantValue: 2,
  parameterIds: [8, 9, 10],
  labels: ['Gain', 'Tone', 'Level'],
);
const _RigBlock _openCircuitDriveBlock = _RigBlock(
  id: 'drive_open_circuit',
  name: 'Open Circuit',
  family: 'Drive',
  icon: Icons.bolt_rounded,
  model: 'Asymmetric overdrive',
  nativeStage: 4,
  nativeId: 'drive',
  variantParameterId: 84,
  variantValue: 3,
  parameterIds: [8, 9, 10],
  labels: ['Gain', 'Tone', 'Level'],
);
const _RigBlock _redlineDriveBlock = _RigBlock(
  id: 'drive_redline',
  name: 'Redline Distortion',
  family: 'Drive',
  icon: Icons.bolt_rounded,
  model: 'Hard-clipping distortion',
  nativeStage: 4,
  nativeId: 'drive',
  variantParameterId: 84,
  variantValue: 4,
  parameterIds: [8, 9, 10],
  labels: ['Gain', 'Tone', 'Level'],
);
const _RigBlock _feralFuzzBlock = _RigBlock(
  id: 'drive_feral',
  name: 'Feral Fuzz',
  family: 'Drive',
  icon: Icons.bolt_rounded,
  model: 'Gated-style fuzz voicing',
  nativeStage: 4,
  nativeId: 'drive',
  variantParameterId: 84,
  variantValue: 5,
  parameterIds: [8, 9, 10],
  labels: ['Gain', 'Tone', 'Level'],
);
const _RigBlock _velvetSustainBlock = _RigBlock(
  id: 'drive_velvet_sustain',
  name: 'Velvet Sustain',
  family: 'Drive',
  icon: Icons.bolt_rounded,
  model: 'Sustaining fuzz voicing',
  nativeStage: 4,
  nativeId: 'drive',
  variantParameterId: 84,
  variantValue: 6,
  parameterIds: [8, 9, 10],
  labels: ['Gain', 'Tone', 'Level'],
);
const _RigBlock _cleanLiftBlock = _RigBlock(
  id: 'drive_clean_lift',
  name: 'Clean Lift',
  family: 'Drive',
  icon: Icons.bolt_rounded,
  model: 'Clean booster',
  nativeStage: 4,
  nativeId: 'drive',
  variantParameterId: 84,
  variantValue: 7,
  parameterIds: [8, 9, 10],
  labels: ['Gain', 'Tone', 'Level'],
);
const _RigBlock _ampBlock = _RigBlock(
  id: 'amp',
  name: 'Fender Clean',
  family: 'Amp',
  icon: Icons.speaker_rounded,
  model: 'Clean amp voicing',
  nativeStage: 5,
  variantParameterId: 85,
  variantValue: 0,
  parameterIds: [11, 12, 13, 14, 15, 16],
  labels: ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Level'],
);
const _RigBlock _edgeAmpBlock = _RigBlock(
  id: 'amp_edge',
  name: 'Fender Edge',
  family: 'Amp',
  icon: Icons.speaker_rounded,
  model: 'Edge-of-breakup voicing',
  nativeStage: 5,
  nativeId: 'amp',
  variantParameterId: 85,
  variantValue: 1,
  parameterIds: [11, 12, 13, 14, 15, 16],
  labels: ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Level'],
);
const _RigBlock _copperAmpBlock = _RigBlock(
  id: 'amp_overdrive',
  name: 'Vox Overdriven',
  family: 'Amp',
  icon: Icons.speaker_rounded,
  model: 'Overdriven amp voicing',
  nativeStage: 5,
  nativeId: 'amp',
  variantParameterId: 85,
  variantValue: 2,
  parameterIds: [11, 12, 13, 14, 15, 16],
  labels: ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Level'],
);
const _RigBlock _ironLeadAmpBlock = _RigBlock(
  id: 'amp_lead',
  name: 'Marshall Lead',
  family: 'Amp',
  icon: Icons.speaker_rounded,
  model: 'Lead amp voicing',
  nativeStage: 5,
  nativeId: 'amp',
  variantParameterId: 85,
  variantValue: 3,
  parameterIds: [11, 12, 13, 14, 15, 16],
  labels: ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Level'],
);
const _RigBlock _namAmpBlock = _RigBlock(
  id: 'amp_nam',
  name: 'NAM Model',
  family: 'Amp',
  icon: Icons.speaker_rounded,
  model: 'Load a Neural Amp Modeler .nam file',
  nativeStage: 5,
  nativeId: 'amp',
  variantParameterId: 85,
  variantValue: 4,
  parameterIds: [110, 111],
  labels: ['Input Trim', 'Output Trim'],
);
const _RigBlock _cabBlock = _RigBlock(
  id: 'cab',
  name: 'Cab',
  family: 'Cab',
  icon: Icons.speaker_group_rounded,
  model: 'Open Stage 1×12',
  nativeStage: 6,
  variantParameterId: 86,
  variantValue: 1,
  parameterIds: [17, 104, 105],
  labels: ['Level', 'Low Cut', 'High Cut'],
);
const _RigBlock _silverChimeCabBlock = _RigBlock(
  id: 'cab_chime',
  name: 'Silver Chime 2×12',
  family: 'Cab',
  icon: Icons.speaker_group_rounded,
  model: 'Bright open-back cabinet response',
  nativeStage: 6,
  nativeId: 'cab',
  variantParameterId: 86,
  variantValue: 0,
  parameterIds: [17, 104, 105],
  labels: ['Level', 'Low Cut', 'High Cut'],
);
const _RigBlock _ironStackCabBlock = _RigBlock(
  id: 'cab_stack',
  name: 'Iron Cab 4x12',
  family: 'Cab',
  icon: Icons.speaker_group_rounded,
  model: 'Tight closed-back cabinet response',
  nativeStage: 6,
  nativeId: 'cab',
  variantParameterId: 86,
  variantValue: 2,
  parameterIds: [17, 104, 105],
  labels: ['Level', 'Low Cut', 'High Cut'],
);
const _RigBlock _studioCompressorBlock = _RigBlock(
  id: 'compressor_studio',
  name: 'Studio Comp',
  family: 'Dynamics',
  icon: Icons.compress_rounded,
  model: 'Studio Compressor',
  nativeStage: 7,
  parameterIds: [40, 41, 42, 43, 44, 45],
  labels: ['Threshold', 'Ratio', 'Attack', 'Release', 'Makeup', 'Mix'],
);
const _RigBlock _eqBlock = _RigBlock(
  id: 'eq',
  name: '9-Band EQ',
  family: 'EQ',
  icon: Icons.graphic_eq_rounded,
  model: 'Nine-band graphic equalizer',
  nativeStage: 8,
  variantParameterId: 87,
  variantValue: 0,
  parameterIds: [18, 19, 20, 21, 22, 23, 24, 25, 26],
  labels: ['63 Hz', '125 Hz', '250 Hz', '500 Hz', '1 kHz', '2 kHz', '4 kHz', '8 kHz', '12 kHz'],
);
const _RigBlock _parametricEqBlock = _RigBlock(
  id: 'eq_parametric',
  name: 'Parametric EQ',
  family: 'EQ',
  icon: Icons.graphic_eq_rounded,
  model: 'Q-shaped parametric contour',
  nativeStage: 8,
  nativeId: 'eq',
  variantParameterId: 87,
  variantValue: 1,
  parameterIds: [101, 18, 102, 22, 103, 26, 106],
  labels: ['Low Freq', 'Low Gain', 'Mid Freq', 'Mid Gain', 'High Freq', 'High Gain', 'Q'],
);
const _RigBlock _dynamicEqBlock = _RigBlock(
  id: 'eq_dynamic',
  name: 'Dynamic EQ',
  family: 'EQ',
  icon: Icons.graphic_eq_rounded,
  model: 'Level-dependent EQ',
  nativeStage: 8,
  nativeId: 'eq',
  variantParameterId: 87,
  variantValue: 2,
  parameterIds: [18, 19, 20, 21, 22, 23, 24, 25, 26, 107, 108],
  labels: ['63 Hz', '125 Hz', '250 Hz', '500 Hz', '1 kHz', '2 kHz', '4 kHz', '8 kHz', '12 kHz', 'Threshold', 'Range'],
);
const _RigBlock _toneStackEqBlock = _RigBlock(
  id: 'eq_tonestack',
  name: 'Tone-Stack EQ',
  family: 'EQ',
  icon: Icons.graphic_eq_rounded,
  model: 'Three-control tone stack',
  nativeStage: 8,
  nativeId: 'eq',
  variantParameterId: 87,
  variantValue: 3,
  parameterIds: [18, 22, 26],
  labels: ['Bass', 'Mid', 'Treble'],
);
const _RigBlock _vintageEqBlock = _RigBlock(
  id: 'eq_vintage',
  name: 'Heritage EQ',
  family: 'EQ',
  icon: Icons.graphic_eq_rounded,
  model: 'Broad vintage EQ contour',
  nativeStage: 8,
  nativeId: 'eq',
  variantParameterId: 87,
  variantValue: 4,
  parameterIds: [18, 19, 20, 21, 22, 23, 24, 25, 26],
  labels: ['63 Hz', '125 Hz', '250 Hz', '500 Hz', '1 kHz', '2 kHz', '4 kHz', '8 kHz', '12 kHz'],
);
const _RigBlock _delayBlock = _RigBlock(
  id: 'delay',
  name: 'Delay',
  family: 'Delay',
  icon: Icons.av_timer_rounded,
  model: 'Digital Echo',
  nativeStage: 9,
  variantParameterId: 89,
  variantValue: 0,
  parameterIds: [27, 28, 29],
  labels: ['Time', 'Feedback', 'Mix'],
);
const _RigBlock _analogDelayBlock = _RigBlock(
  id: 'delay_analog',
  name: 'Warm Echo',
  family: 'Delay',
  icon: Icons.av_timer_rounded,
  model: 'Analog-style repeats',
  nativeStage: 9,
  nativeId: 'delay',
  variantParameterId: 89,
  variantValue: 1,
  parameterIds: [27, 28, 29],
  labels: ['Time', 'Feedback', 'Mix'],
);
const _RigBlock _tapeDelayBlock = _RigBlock(
  id: 'delay_tape',
  name: 'Tape Echo',
  family: 'Delay',
  icon: Icons.av_timer_rounded,
  model: 'Saturated tape-style repeats',
  nativeStage: 9,
  nativeId: 'delay',
  variantParameterId: 89,
  variantValue: 2,
  parameterIds: [27, 28, 29],
  labels: ['Time', 'Feedback', 'Mix'],
);
const _RigBlock _dualDelayBlock = _RigBlock(
  id: 'delay_dual',
  name: 'Dual Echo',
  family: 'Delay',
  icon: Icons.av_timer_rounded,
  model: 'Offset stereo repeats',
  nativeStage: 9,
  nativeId: 'delay',
  variantParameterId: 89,
  variantValue: 3,
  parameterIds: [27, 28, 29],
  labels: ['Time', 'Feedback', 'Mix'],
);
const _RigBlock _slapDelayBlock = _RigBlock(
  id: 'delay_slap',
  name: 'Short Slap',
  family: 'Delay',
  icon: Icons.av_timer_rounded,
  model: 'Short single-repeat echo',
  nativeStage: 9,
  nativeId: 'delay',
  variantParameterId: 89,
  variantValue: 4,
  parameterIds: [27, 28, 29],
  labels: ['Time', 'Feedback', 'Mix'],
);
const _RigBlock _reverbBlock = _RigBlock(
  id: 'reverb',
  name: 'Reverb',
  family: 'Reverb',
  icon: Icons.water_drop_outlined,
  model: 'Grand Hall',
  nativeStage: 10,
  variantParameterId: 88,
  variantValue: 0,
  parameterIds: [30, 31, 32],
  labels: ['Room', 'Damping', 'Mix'],
);
const _RigBlock _plateReverbBlock = _RigBlock(
  id: 'reverb_plate',
  name: 'Silver Plate ST',
  family: 'Reverb',
  icon: Icons.water_drop_outlined,
  model: 'Stereo plate voicing',
  nativeStage: 10,
  nativeId: 'reverb',
  variantParameterId: 88,
  variantValue: 1,
  parameterIds: [30, 31, 32],
  labels: ['Room', 'Damping', 'Mix'],
);
const _RigBlock _springReverbBlock = _RigBlock(
  id: 'reverb_spring',
  name: 'Twin Spring ST',
  family: 'Reverb',
  icon: Icons.water_drop_outlined,
  model: 'Stereo spring voicing',
  nativeStage: 10,
  nativeId: 'reverb',
  variantParameterId: 88,
  variantValue: 2,
  parameterIds: [30, 31, 32],
  labels: ['Room', 'Damping', 'Mix'],
);
const _RigBlock _shimmerReverbBlock = _RigBlock(
  id: 'reverb_shimmer',
  name: 'Harmonic Shimmer',
  family: 'Reverb',
  icon: Icons.water_drop_outlined,
  model: 'Octave-rich reverb excitation',
  nativeStage: 10,
  nativeId: 'reverb',
  variantParameterId: 88,
  variantValue: 3,
  parameterIds: [30, 31, 32],
  labels: ['Room', 'Damping', 'Mix'],
);
const _RigBlock _cloudReverbBlock = _RigBlock(
  id: 'reverb_cloud',
  name: 'Ambient Cloud',
  family: 'Reverb',
  icon: Icons.water_drop_outlined,
  model: 'Long diffuse reverb voicing',
  nativeStage: 10,
  nativeId: 'reverb',
  variantParameterId: 88,
  variantValue: 4,
  parameterIds: [30, 31, 32],
  labels: ['Room', 'Damping', 'Mix'],
);
const _RigBlock _blossomReverbBlock = _RigBlock(
  id: 'reverb_blossom',
  name: 'Blooming Stereo',
  family: 'Reverb',
  icon: Icons.water_drop_outlined,
  model: 'Long blooming stereo ambience',
  nativeStage: 10,
  nativeId: 'reverb',
  variantParameterId: 88,
  variantValue: 5,
  parameterIds: [30, 31, 32],
  labels: ['Room', 'Damping', 'Mix'],
);
const _RigBlock _modulationBlock = _RigBlock(
  id: 'modulation',
  name: 'Modulation',
  family: 'Modulation',
  icon: Icons.waves_rounded,
  model: 'Wide Chorus',
  nativeStage: 17,
  variantParameterId: 90,
  variantValue: 0,
  parameterIds: [91, 92, 93],
  labels: ['Rate', 'Depth', 'Mix'],
);
const _RigBlock _flangerBlock = _RigBlock(
  id: 'mod_flanger',
  name: 'Jet Flange',
  family: 'Modulation',
  icon: Icons.waves_rounded,
  model: 'Short modulated delay',
  nativeStage: 17,
  nativeId: 'modulation',
  variantParameterId: 90,
  variantValue: 1,
  parameterIds: [91, 92, 93],
  labels: ['Rate', 'Depth', 'Mix'],
);
const _RigBlock _phaserBlock = _RigBlock(
  id: 'mod_phaser',
  name: 'Phase Sweep',
  family: 'Modulation',
  icon: Icons.waves_rounded,
  model: 'Four-stage all-pass phaser',
  nativeStage: 17,
  nativeId: 'modulation',
  variantParameterId: 90,
  variantValue: 2,
  parameterIds: [91, 92, 93],
  labels: ['Rate', 'Depth', 'Mix'],
);
const _RigBlock _tremoloBlock = _RigBlock(
  id: 'mod_tremolo',
  name: 'Pulse Tremolo',
  family: 'Modulation',
  icon: Icons.waves_rounded,
  model: 'Amplitude modulation',
  nativeStage: 17,
  nativeId: 'modulation',
  variantParameterId: 90,
  variantValue: 3,
  parameterIds: [91, 92, 93],
  labels: ['Rate', 'Depth', 'Mix'],
);
const _RigBlock _vibratoBlock = _RigBlock(
  id: 'mod_vibrato',
  name: 'Pitch Vibrato',
  family: 'Modulation',
  icon: Icons.waves_rounded,
  model: 'Modulated pitch delay',
  nativeStage: 17,
  nativeId: 'modulation',
  variantParameterId: 90,
  variantValue: 4,
  parameterIds: [91, 92, 93],
  labels: ['Rate', 'Depth', 'Mix'],
);
const _RigBlock _pitchBlock = _RigBlock(
  id: 'pitch',
  name: 'Pitch',
  family: 'Pitch',
  icon: Icons.swap_horiz_rounded,
  model: 'Octave Forge',
  nativeStage: 18,
  variantParameterId: 94,
  variantValue: 0,
  parameterIds: [95, 96],
  labels: ['Shift', 'Mix'],
);
const _RigBlock _chromaticPitchBlock = _RigBlock(
  id: 'pitch_chromatic',
  name: 'Chromatic Shift',
  family: 'Pitch',
  icon: Icons.swap_horiz_rounded,
  model: 'Dual-head granular pitch shift',
  nativeStage: 18,
  nativeId: 'pitch',
  variantParameterId: 94,
  variantValue: 1,
  parameterIds: [95, 96],
  labels: ['Shift', 'Mix'],
);
const _RigBlock _sweepPitchBlock = _RigBlock(
  id: 'pitch_expression',
  name: 'Sweep Pedal',
  family: 'Pitch',
  icon: Icons.swap_horiz_rounded,
  model: 'Manual expression-style sweep',
  nativeStage: 18,
  nativeId: 'pitch',
  variantParameterId: 94,
  variantValue: 2,
  parameterIds: [95, 96],
  labels: ['Shift', 'Mix'],
);
const _RigBlock _routingBlock = _RigBlock(
  id: 'routing',
  name: 'Routing',
  family: 'Routing',
  icon: Icons.account_tree_outlined,
  model: 'Stereo Split',
  nativeId: 'routing',
  parameterOnly: true,
  variantParameterId: 97,
  variantValue: 0,
  parameterIds: [98, 99, 100],
  labels: ['Balance', 'Width', 'Parallel Mix'],
);
const _busMixerBlock = _RigBlock(
  id: 'route_mixer',
  name: 'Bus Mixer',
  family: 'Routing',
  icon: Icons.tune_rounded,
  model: 'Stereo balance and width',
  nativeId: 'routing',
  parameterOnly: true,
  variantParameterId: 97,
  variantValue: 1,
  parameterIds: [98, 99, 100],
  labels: ['Balance', 'Width', 'Parallel Mix'],
);
const _parallelBlendBlock = _RigBlock(
  id: 'route_parallel',
  name: 'Parallel Blend',
  family: 'Routing',
  icon: Icons.account_tree_outlined,
  model: 'Pre-time-FX / wet-return blend',
  nativeId: 'routing',
  parameterOnly: true,
  variantParameterId: 97,
  variantValue: 2,
  parameterIds: [98, 99, 100],
  labels: ['Balance', 'Width', 'Parallel Mix'],
);
const _singleRowLayoutBlock = _RigBlock(
  id: 'route_single',
  name: 'Single-row Chain',
  family: 'Routing',
  icon: Icons.view_agenda_outlined,
  model: 'Change the rig layout to one row',
  layoutAction: true,
);
const _outputBlock = _RigBlock(
  id: 'output',
  name: 'Output',
  family: 'Routing',
  icon: Icons.call_made_rounded,
  model: 'Master Output · Stereo Routing',
  nativeId: 'routing',
  parameterOnly: true,
  variantParameterId: 97,
  variantValue: 0,
  parameterIds: [33, 98, 99, 100],
  labels: ['Master Level', 'Balance', 'Width', 'Parallel Mix'],
);

const List<_RigBlock> _initialRig = [
  _inputBlock,
  _gateBlock,
  _compressorBlock,
  _vintageCompressorBlock,
  _vcaCompressorBlock,
  _tubeCompressorBlock,
  _digitalCompressorBlock,
  _driveBlock,
  _ampBlock,
  _cabBlock,
  _studioCompressorBlock,
  _eqBlock,
  _delayBlock,
  _reverbBlock,
];

const Map<String, List<_RigBlock>> _fxCatalog = {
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
  ],
  'Amp': [
    _ampBlock,
    _edgeAmpBlock,
    _copperAmpBlock,
    _ironLeadAmpBlock,
    _namAmpBlock,
  ],
  'Cab': [
    _silverChimeCabBlock,
    _cabBlock,
    _ironStackCabBlock,
  ],
  'EQ': [
    _eqBlock,
    _parametricEqBlock,
    _dynamicEqBlock,
    _toneStackEqBlock,
    _vintageEqBlock,
  ],
  'Drive': [
    _driveBlock,
    _verdantDriveBlock,
    _gildedDriveBlock,
    _openCircuitDriveBlock,
    _redlineDriveBlock,
    _feralFuzzBlock,
    _velvetSustainBlock,
    _cleanLiftBlock,
  ],
  'Reverb': [
    _reverbBlock,
    _plateReverbBlock,
    _springReverbBlock,
    _shimmerReverbBlock,
    _cloudReverbBlock,
    _blossomReverbBlock,
  ],
  'Delay': [
    _delayBlock,
    _analogDelayBlock,
    _tapeDelayBlock,
    _dualDelayBlock,
    _slapDelayBlock,
  ],
  'Modulation': [
    _modulationBlock,
    _flangerBlock,
    _phaserBlock,
    _tremoloBlock,
    _vibratoBlock,
  ],
  'Pitch': [
    _pitchBlock,
    _chromaticPitchBlock,
    _sweepPitchBlock,
  ],
  'Routing': [
    _routingBlock,
    _busMixerBlock,
    _parallelBlendBlock,
    _singleRowLayoutBlock,
    _inputBlock,
  ],
};

class RigWorkspaceScreen extends StatefulWidget {
  const RigWorkspaceScreen({super.key, required this.controller});

  final ToneController controller;

  @override
  State<RigWorkspaceScreen> createState() => _RigWorkspaceScreenState();
}

class _RigWorkspaceScreenState extends State<RigWorkspaceScreen> {
  late final List<_RigBlock?> _chain = [
    ..._initialRig,
    ...List<_RigBlock?>.filled(2, null),
  ];

  String _selectedFamily = 'Dynamics';
  int? _selectedSlot;
  bool _singleRowLayout = false;

  _RigBlock? get _selectedBlock {
    if (_selectedSlot == -1) return _outputBlock;
    if (_selectedSlot == null) return null;
    return _chain[_selectedSlot!];
  }

  void _selectSlot(int index) {
    setState(() => _selectedSlot = index);
  }

  void _addBlock(_RigBlock block) {
    // Routing is a master/output stage, not another insert slot in the 2x8 chain.
    if (block.controllerId == 'routing') {
      if (block.variantParameterId != null) {
        widget.controller.setParameter(
          block.variantParameterId!,
          block.variantValue,
        );
      }
      widget.controller.setEnabled('routing', true);
      setState(() => _selectedSlot = -1);
      return;
    }

    if (block.layoutAction) {
      setState(() => _singleRowLayout = !_singleRowLayout);
      _showRigNotice(
        context,
        _singleRowLayout ? 'Rig arranged as one horizontal row.' : 'Rig restored to two rows.',
      );
      return;
    }

    // Gate variants are alternatives in the existing Gate slot. Selecting one
    // swaps the active gate without consuming another position in the 2x8 grid.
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
        });
        return;
      }
    }

    final nativeStage = block.nativeStage;
    if (nativeStage != null) {
      final existing = _chain.indexWhere((item) => item?.nativeStage == nativeStage);
      if (existing >= 0) {
        if (block.variantParameterId != null) {
          widget.controller.setParameter(
            block.variantParameterId!,
            block.variantValue,
          );
        }
        widget.controller.setEnabled(block.controllerId, true);
        setState(() {
          _chain[existing] = block;
          _selectedSlot = existing;
        });
        return;
      }
    }

    var index = _chain.indexWhere((item) => item == null, _initialRig.length);
    if (index < 0) index = _chain.indexWhere((item) => item == null);
    if (index < 0) {
      _showRigNotice(context, 'All 16 slots are occupied. Remove a nonessential block first.');
      return;
    }

    if (block.variantParameterId != null) {
      widget.controller.setParameter(
        block.variantParameterId!,
        block.variantValue,
      );
    }
    if (block.hasBypass) {
      widget.controller.setEnabled(block.controllerId, true);
    }
    setState(() {
      _chain[index] = block;
      _selectedSlot = index;
    });
  }

  void _removeSelected() {
    final index = _selectedSlot;
    if (index == null || index < 0) return;
    final block = _chain[index];
    if (block == null || block.isNative) return;
    setState(() {
      _chain[index] = null;
      _selectedSlot = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final selected = _selectedBlock;

        return LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 1050;
            final libraryWidth = compact ? 166.0 : 188.0;
            final parameterHeight =
                (constraints.maxHeight * 0.36).clamp(116.0, 188.0).toDouble();

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: libraryWidth,
                  child: _FxLibraryPanel(
                    families: _fxFamilies,
                    catalog: _fxCatalog,
                    selectedFamily: _selectedFamily,
                    compact: compact,
                    onFamilySelected: (family) => setState(() => _selectedFamily = family),
                    onAdd: _addBlock,
                  ),
                ),
                const VerticalDivider(width: 1, color: Color(0x1AFFFFFF)),
                Expanded(
                  child: Column(
                    children: [
                      _RigToolbar(controller: controller),
                      Expanded(
                        child: Container(
                          color: _rigBg,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                                child: Row(
                                  children: [
                                    const Icon(Icons.account_tree_rounded, size: 16, color: _rigCyan),
                                    const SizedBox(width: 8),
                                    const Text(
                                      'GRID',
                                      style: TextStyle(
                                        color: _rigText,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.3,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      _chain.whereType<_RigBlock>().length.toString() + ' / 16 SLOTS',
                                      style: const TextStyle(
                                        color: _rigMuted,
                                        fontSize: 9,
                                        letterSpacing: 1,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Center(
                                  child: SingleChildScrollView(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        if (_singleRowLayout)
                                          _SignalChainRow(
                                            label: 'IN 1',
                                            blocks: _chain.take(16).toList(),
                                            rowOffset: 0,
                                            columns: 16,
                                            selectedSlot: _selectedSlot,
                                            controller: controller,
                                            onSlotTap: _selectSlot,
                                            onOutputTap: () => setState(() => _selectedSlot = -1),
                                          )
                                        else ...[
                                          _SignalChainRow(
                                            label: 'IN 1',
                                            blocks: _chain.take(8).toList(),
                                            rowOffset: 0,
                                            selectedSlot: _selectedSlot,
                                            controller: controller,
                                            onSlotTap: _selectSlot,
                                            onOutputTap: () => setState(() => _selectedSlot = -1),
                                          ),
                                          const SizedBox(height: 14),
                                          _SignalChainRow(
                                            label: 'ROW 2',
                                            blocks: _chain.skip(8).take(8).toList(),
                                            rowOffset: 8,
                                            selectedSlot: _selectedSlot,
                                            controller: controller,
                                            onSlotTap: _selectSlot,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                                child: Row(
                                  children: [
                                    const Icon(Icons.circle, size: 6, color: _rigTeal),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'NATIVE DSP',
                                      style: TextStyle(color: _rigMuted, fontSize: 9, letterSpacing: 0.7),
                                    ),
                                    const SizedBox(width: 14),
                                    Icon(Icons.circle, size: 6, color: Colors.amber.shade700),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'CATALOG PREVIEW',
                                      style: TextStyle(color: _rigMuted, fontSize: 9, letterSpacing: 0.7),
                                    ),
                                    const Spacer(),
                                    Text(
                                      controller.status?.audioOpen == true ? 'ENGINE RUNNING' : 'ENGINE STOPPED',
                                      style: TextStyle(
                                        color: controller.status?.audioOpen == true ? _rigTeal : _rigMuted,
                                        fontSize: 9,
                                        letterSpacing: 0.7,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        height: parameterHeight,
                        child: _BottomParameterPanel(
                          block: selected,
                          controller: controller,
                          onRemove: selected != null && !selected.isNative ? _removeSelected : null,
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
    );
  }
}

class _FxLibraryPanel extends StatelessWidget {
  const _FxLibraryPanel({
    required this.families,
    required this.catalog,
    required this.selectedFamily,
    required this.compact,
    required this.onFamilySelected,
    required this.onAdd,
  });

  final List<_FxFamily> families;
  final Map<String, List<_RigBlock>> catalog;
  final String selectedFamily;
  final bool compact;
  final ValueChanged<String> onFamilySelected;
  final ValueChanged<_RigBlock> onAdd;

  @override
  Widget build(BuildContext context) {
    final variants = catalog[selectedFamily] ?? const <_RigBlock>[];

    return Container(
      color: _rigPanel,
      padding: EdgeInsets.fromLTRB(compact ? 8 : 12, 10, compact ? 8 : 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'FX LIBRARY',
            style: TextStyle(
              color: _rigMuted,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            flex: 5,
            child: GridView.builder(
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: compact ? 32 : 36,
                crossAxisSpacing: 5,
                mainAxisSpacing: 5,
              ),
              itemCount: families.length,
              itemBuilder: (context, index) {
                final family = families[index];
                final selected = family.name == selectedFamily;
                return Tooltip(
                  message: family.name,
                  child: Material(
                    key: ValueKey('fx-family-${family.name}'),
                    color: selected ? _rigCyan.withValues(alpha: 0.16) : _rigCard,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      onTap: () => onFamilySelected(family.name),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Row(
                          children: [
                            Icon(family.icon, size: 14, color: selected ? _rigCyan : _rigMuted),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                family.name.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: selected ? _rigText : _rigMuted,
                                  fontSize: 9,
                                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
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
          const Divider(height: 12, color: Color(0x1AFFFFFF)),
          Row(
            children: [
              Expanded(
                child: Text(
                  selectedFamily.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _rigText,
                    fontSize: 10,
                    letterSpacing: 0.9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(variants.length.toString(), style: const TextStyle(color: _rigMuted, fontSize: 9)),
            ],
          ),
          const SizedBox(height: 5),
          Expanded(
            flex: 7,
            child: ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: variants.length,
              separatorBuilder: (_, __) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                final block = variants[index];
                return Material(
                  key: ValueKey('fx-catalog-item-${block.id}'),
                  color: _rigCard,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    onTap: () => onAdd(block),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
                      child: Row(
                        children: [
                          Icon(
                            block.icon,
                            color: block.isNative
                                ? _rigTeal
                                : block.layoutAction
                                    ? _rigCyan
                                    : _rigMuted,
                            size: 15,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  block.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: _rigText, fontSize: 9, fontWeight: FontWeight.w700),
                                ),
                                if (block.model.isNotEmpty)
                                  Text(
                                    block.model,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: _rigMuted, fontSize: 7),
                                  ),
                                if (block.layoutAction)
                                  const Text(
                                    'LAYOUT',
                                    style: TextStyle(color: _rigCyan, fontSize: 7, letterSpacing: 0.6),
                                  )
                                else if (!block.isNative)
                                  const Text(
                                    'CATALOG',
                                    style: TextStyle(color: _rigMuted, fontSize: 7, letterSpacing: 0.6),
                                  ),
                              ],
                            ),
                          ),
                          Icon(
                            block.layoutAction
                                ? Icons.view_agenda_outlined
                                : block.isNative
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.add_circle_outline_rounded,
                            color: block.isNative || block.layoutAction ? _rigTeal : _rigCyan,
                            size: 15,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RigToolbar extends StatelessWidget {
  const _RigToolbar({required this.controller});

  final ToneController controller;

  @override
  Widget build(BuildContext context) {
    final peak = controller.peak.clamp(0.0, 1.0).toDouble();
    return Container(
      height: 45,
      color: const Color(0xFF0B111A),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          const Text(
            'TONE CONQUEST',
            style: TextStyle(color: _rigText, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.2),
          ),
          const SizedBox(width: 13),
          Container(width: 1, height: 21, color: const Color(0x22FFFFFF)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              controller.currentPresetName ?? 'Unsaved Rig',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _rigMuted, fontSize: 11),
            ),
          ),
          const Text(
            'OUT',
            style: TextStyle(color: _rigMuted, fontSize: 8, letterSpacing: 0.7),
          ),
          const SizedBox(width: 7),
          SizedBox(
            width: 76,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: peak,
                minHeight: 5,
                backgroundColor: const Color(0xFF263345),
                color: peak > 0.92 ? Colors.orangeAccent : _rigTeal,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            (peak * 100).round().toString() + '%',
            style: const TextStyle(color: _rigCyan, fontSize: 9, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 14),
          Icon(Icons.circle, size: 7, color: controller.status?.audioOpen == true ? _rigTeal : _rigMuted),
          const SizedBox(width: 5),
          Text(
            controller.status?.audioOpen == true ? 'AUDIO ON' : 'AUDIO OFF',
            style: const TextStyle(color: _rigMuted, fontSize: 8, letterSpacing: 0.6),
          ),
        ],
      ),
    );
  }
}

class _SignalChainRow extends StatelessWidget {
  const _SignalChainRow({
    required this.label,
    required this.blocks,
    required this.rowOffset,
    required this.selectedSlot,
    required this.controller,
    required this.onSlotTap,
    this.onOutputTap,
    this.columns = 8,
  });

  final String label;
  final List<_RigBlock?> blocks;
  final int rowOffset;
  final int? selectedSlot;
  final ToneController controller;
  final ValueChanged<int> onSlotTap;
  final VoidCallback? onOutputTap;
  final int columns;

  static const double _tileWidth = 76;
  static const double _tileHeight = 78;
  static const double _gap = 13;

  @override
  Widget build(BuildContext context) {
    final boardWidth = _tileWidth * columns + _gap * (columns - 1);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 46,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _rigMuted, fontSize: 9, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Icon(Icons.circle, color: label == 'IN 1' ? _rigTeal : _rigMuted, size: 6),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: boardWidth,
                height: _tileHeight,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _SignalWirePainter(
                          width: boardWidth,
                          height: _tileHeight,
                          tileWidth: _tileWidth,
                          gap: _gap,
                          columns: columns,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < columns; i++) ...[
                          _SignalBlockTile(
                            key: ValueKey('rig-block-' + (blocks[i]?.id ?? 'empty') + '-' + rowOffset.toString() + '-' + i.toString()),
                            block: blocks[i],
                            selected: selectedSlot == rowOffset + i,
                            enabled: blocks[i]?.hasBypass == true
                                ? controller.enabled(blocks[i]!.controllerId)
                                : false,
                            onTap: () => onSlotTap(rowOffset + i),
                          ),
                          if (i != columns - 1) const SizedBox(width: _gap),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: 48,
            child: onOutputTap == null
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Text('ROW 2', style: TextStyle(color: _rigMuted, fontSize: 8, fontWeight: FontWeight.w800)),
                      SizedBox(height: 3),
                      Icon(Icons.circle, color: _rigMuted, size: 6),
                    ],
                  )
                : Tooltip(
                    message: 'Master output parameters',
                    child: InkWell(
                      onTap: onOutputTap,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
                        decoration: BoxDecoration(
                          color: selectedSlot == -1 ? _rigCyan.withValues(alpha: 0.12) : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: selectedSlot == -1 ? _rigCyan : Colors.transparent),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.call_made_rounded, color: _rigCyan, size: 16),
                            SizedBox(height: 3),
                            Text('OUT', style: TextStyle(color: _rigMuted, fontSize: 8, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SignalWirePainter extends CustomPainter {
  const _SignalWirePainter({
    required this.width,
    required this.height,
    required this.tileWidth,
    required this.gap,
    required this.columns,
  });

  final double width;
  final double height;
  final double tileWidth;
  final double gap;
  final int columns;

  @override
  void paint(Canvas canvas, Size size) {
    final y = height * 0.48;
    final wire = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeWidth = 1.7
      ..style = PaintingStyle.stroke;
    final node = Paint()
      ..color = const Color(0xFF94A3B8)
      ..style = PaintingStyle.fill;

    canvas.drawLine(Offset(0, y), Offset(width, y), wire);
    for (var i = 0; i < columns - 1; i++) {
      final x = tileWidth + gap / 2 + i * (tileWidth + gap);
      canvas.drawCircle(Offset(x, y), 2.2, node);
    }
  }

  @override
  bool shouldRepaint(covariant _SignalWirePainter oldDelegate) =>
      oldDelegate.width != width ||
      oldDelegate.height != height ||
      oldDelegate.tileWidth != tileWidth ||
      oldDelegate.gap != gap ||
      oldDelegate.columns != columns;
}

class _SignalBlockTile extends StatelessWidget {
  const _SignalBlockTile({
    super.key,
    required this.block,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final _RigBlock? block;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isNative = block?.isNative == true;
    final borderColor = selected
        ? _rigCyan
        : isNative
            ? (enabled ? _rigTeal : _rigMuted)
            : const Color(0xFF475569);

    return SizedBox(
      width: 76,
      height: 78,
      child: Material(
        color: selected ? const Color(0xFF142A3B) : const Color(0xFF0E1722),
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Container(
            padding: const EdgeInsets.fromLTRB(5, 7, 5, 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: borderColor.withValues(alpha: selected ? 1 : 0.75), width: selected ? 1.7 : 1.1),
            ),
            child: block == null
                ? const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_rounded, color: _rigMuted, size: 19),
                      SizedBox(height: 3),
                      Text('Empty slot', style: TextStyle(color: _rigMuted, fontSize: 8, letterSpacing: 0.1)),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(block!.icon, color: isNative ? (enabled ? _rigTeal : _rigMuted) : _rigMuted, size: 24),
                      const SizedBox(height: 5),
                      Text(
                        block!.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isNative ? _rigText : _rigMuted,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isNative ? 'DSP' : 'PREVIEW',
                        style: TextStyle(
                          color: isNative ? _rigTeal : Colors.amber.shade700,
                          fontSize: 7,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _BottomParameterPanel extends StatelessWidget {
  const _BottomParameterPanel({
    required this.block,
    required this.controller,
    required this.onRemove,
  });

  final _RigBlock? block;
  final ToneController controller;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final isGateBlock =
        block?.id == 'gate' || (block?.id.startsWith('gate_') ?? false);
    final gateReductionDb = controller.gateGainReductionDb.clamp(0.0, 80.0);
    final gateStatus = !controller.isRunning
        ? 'IDLE'
        : !controller.enabled(block?.controllerId ?? '')
            ? 'BYPASSED'
            : gateReductionDb < 1.0
                ? 'OPEN'
                : 'REDUCING';
    return Container(
      color: _rigDock,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      child: block == null
          ? const Row(
              children: [
                Icon(Icons.tune_rounded, color: _rigMuted, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Select an effect block to show its parameters here.',
                    style: TextStyle(color: _rigMuted, fontSize: 11),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 29,
                      height: 29,
                      decoration: BoxDecoration(
                        color: _rigCyan.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(block!.icon, color: _rigCyan, size: 17),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            block!.model.isEmpty ? block!.name : block!.model,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _rigText, fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            block!.isNative ? 'NATIVE DSP PARAMETERS' : 'CATALOG PREVIEW · DSP NOT CONNECTED',
                            style: TextStyle(
                              color: block!.isNative ? _rigTeal : Colors.amber.shade700,
                              fontSize: 8,
                              letterSpacing: 0.7,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (block!.hasBypass) ...[
                      Text(
                        controller.enabled(block!.controllerId) ? 'ACTIVE' : 'BYPASSED',
                        style: const TextStyle(color: _rigMuted, fontSize: 8, letterSpacing: 0.6),
                      ),
                      const SizedBox(width: 4),
                      Switch.adaptive(
                        value: controller.enabled(block!.controllerId),
                        activeTrackColor: _rigCyan,
                        onChanged: (value) => controller.setEnabled(block!.controllerId, value),
                      ),
                    ] else if (!block!.isNative) ...[
                      IconButton(
                        tooltip: 'Remove preview block',
                        onPressed: onRemove,
                        icon: const Icon(Icons.delete_outline_rounded, color: _rigMuted, size: 18),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ],
                ),
                const Divider(height: 10, color: Color(0x1AFFFFFF)),
                if (isGateBlock)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      children: [
                        const Text(
                          'GATE REDUCTION',
                          style: TextStyle(
                            color: _rigMuted,
                            fontSize: 8,
                            letterSpacing: 0.6,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: gateStatus == 'OPEN' || gateStatus == 'REDUCING'
                                  ? gateReductionDb / 80.0
                                  : 0.0,
                              minHeight: 5,
                              backgroundColor: const Color(0xFF263345),
                              color: _rigTeal,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          gateStatus == 'OPEN' || gateStatus == 'REDUCING'
                              ? '${gateReductionDb.toStringAsFixed(1)} dB'
                              : '-- dB',
                          style: const TextStyle(
                            color: _rigCyan,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          gateStatus,
                          style: const TextStyle(
                            color: _rigMuted,
                            fontSize: 8,
                            letterSpacing: 0.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (block!.id == 'gate_sidechain') ...[
                  const Padding(
                    padding: EdgeInsets.only(bottom: 5),
                    child: Text(
                      'INTERNAL SIDECHAIN DETECTOR · HPF APPLIES TO DETECTION ONLY',
                      style: TextStyle(color: _rigMuted, fontSize: 8, letterSpacing: 0.4, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
                if (block!.id == 'gate_adaptive') ...[
                  const Padding(
                    padding: EdgeInsets.only(bottom: 5),
                    child: Text(
                      'ADAPTIVE NOISE-FLOOR TRACKING',
                      style: TextStyle(color: _rigMuted, fontSize: 8, letterSpacing: 0.4, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
                if (block!.id == 'amp_nam') ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      children: [
                        Icon(
                          controller.namModelLoaded
                              ? Icons.check_circle_rounded
                              : controller.namModelFailed
                                  ? Icons.error_outline_rounded
                                  : Icons.circle_outlined,
                          color: controller.namModelLoaded
                              ? _rigTeal
                              : controller.namModelFailed
                                  ? Colors.orangeAccent
                                  : _rigMuted,
                          size: 13,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            controller.namModelLoading
                                ? 'PREPARING MODEL…'
                                : controller.namModelLoaded
                                    ? controller.namModelName
                                    : controller.namModelFailed
                                        ? 'MODEL LOAD FAILED · BUILT-IN AMP ACTIVE'
                                        : 'BUILT-IN AMP · NO MODEL LOADED',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _rigMuted,
                              fontSize: 8,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.25,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: controller.namModelLoading
                              ? null
                              : () { controller.importNamModel(); },
                          icon: const Icon(Icons.folder_open_rounded, size: 13),
                          label: const Text('LOAD .NAM'),
                          style: TextButton.styleFrom(
                            foregroundColor: _rigCyan,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: const Size(0, 27),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            textStyle: const TextStyle(fontSize: 8, fontWeight: FontWeight.w800),
                          ),
                        ),
                        TextButton(
                          onPressed: controller.namModelLoaded || controller.namModelLoading
                              ? () { controller.unloadNamModel(); }
                              : null,
                          style: TextButton.styleFrom(
                            foregroundColor: _rigMuted,
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            minimumSize: const Size(0, 27),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            textStyle: const TextStyle(fontSize: 8, fontWeight: FontWeight.w800),
                          ),
                          child: const Text('UNLOAD'),
                        ),
                      ],
                    ),
                  ),
                  if (controller.namModelFailed && controller.namModelError.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text(
                        controller.namModelError,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.orangeAccent, fontSize: 8),
                      ),
                    ),
                ],
                if (block!.id == 'compressor_studio') ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      children: [
                        const Text(
                          'GAIN REDUCTION',
                          style: TextStyle(color: _rigMuted, fontSize: 8, letterSpacing: 0.7, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (controller.studioGainReductionDb / 24).clamp(0.0, 1.0),
                              minHeight: 5,
                              backgroundColor: const Color(0xFF263345),
                              color: _rigTeal,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          controller.studioGainReductionDb.toStringAsFixed(1) + ' dB',
                          style: const TextStyle(color: _rigCyan, fontSize: 9, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ],
                Expanded(
                  child: block!.isNative
                      ? block!.parameterIds.isEmpty
                          ? const Center(
                              child: Text('No editable parameters for this stage.', style: TextStyle(color: _rigMuted, fontSize: 10)),
                            )
                          : ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: block!.parameterIds.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 12),
                              itemBuilder: (context, index) {
                                final id = block!.parameterIds[index];
                                return SizedBox(
                                  width: block!.parameterIds.length > 6 ? 112 : 138,
                                  child: _BottomParameter(
                                    id: id,
                                    label: block!.labels[index],
                                    value: controller.parameter(id),
                                    onChanged: (value) => controller.setParameter(id, value),
                                  ),
                                );
                              },
                            )
                      : const Row(
                          children: [
                            Icon(Icons.info_outline_rounded, color: Colors.amber, size: 17),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'This effect is in the block catalog. Its audio-processing module has not been implemented in the native engine yet.',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: _rigMuted, fontSize: 10),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
    );
  }
}

class _BottomParameter extends StatelessWidget {
  const _BottomParameter({
    required this.id,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final int id;
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  String get _displayValue {
    if (id == 0) return ((value - 50) * 0.48).toStringAsFixed(1) + ' dB';
    if (id == 1) return (-60 + value * 0.5).toStringAsFixed(1) + ' dB';
    if (id == 8) {
      final gainDb = 20 * math.log(1 + value * 0.075) / math.ln10;
      return gainDb.toStringAsFixed(1) + ' dB';
    }
    if (id == 9) {
      final cutoffKhz = (1100 + value * 69) / 1000;
      return cutoffKhz.toStringAsFixed(1) + ' kHz';
    }
    if (id == 10) {
      final outputGain = value / 50 * 0.80;
      if (outputGain <= 0) return '−∞ dB';
      final levelDb = 20 * math.log(outputGain) / math.ln10;
      return levelDb.toStringAsFixed(1) + ' dB';
    }
    if (id == 2) return (-42 + value * 0.36).toStringAsFixed(1) + ' dB';
    if (id == 3) return (1 + value * 0.09).toStringAsFixed(1) + ':1';
    if (id == 4) return (0.5 + value * 1.495).toStringAsFixed(1) + ' ms';
    if (id == 5) return (20 + value * 4.8).round().toString() + ' ms';
    if (id == 6 || id == 38) return (value * 0.12).toStringAsFixed(1) + ' dB';
    if (id == 34) return (-42 + value * 0.36).toStringAsFixed(1) + ' dB';
    if (id == 35) return (1 + value * 0.07).toStringAsFixed(1) + ':1';
    if (id == 36) return (1 + value * 0.79).toStringAsFixed(1) + ' ms';
    if (id == 37) return (60 + value * 5).round().toString() + ' ms';
    if (id == 40) return (-42 + value * 0.36).toStringAsFixed(1) + ' dB';
    if (id == 41) return (1 + value * 0.09).toStringAsFixed(1) + ':1';
    if (id == 42) return (0.1 + value * 0.799).toStringAsFixed(1) + ' ms';
    if (id == 43) return (10 + value * 3.9).round().toString() + ' ms';
    if (id == 44 || id == 50) return (value * 0.12).toStringAsFixed(1) + ' dB';
    if (id == 46) return (-42 + value * 0.36).toStringAsFixed(1) + ' dB';
    if (id == 47) return (1 + value * 0.19).toStringAsFixed(1) + ':1';
    if (id == 48) return (0.05 + value * 0.2995).toStringAsFixed(2) + ' ms';
    if (id == 49) return (5 + value * 2.95).round().toString() + ' ms';
    if (id == 52) return (-42 + value * 0.36).toStringAsFixed(1) + ' dB';
    if (id == 53) return (1.25 + value * 0.035).toStringAsFixed(2) + ':1+';
    if (id == 54) return (2 + value * 0.48).toStringAsFixed(1) + ' ms';
    if (id == 55) return (80 + value * 8.2).round().toString() + ' ms';
    if (id == 56) return (value * 0.12).toStringAsFixed(1) + ' dB';
    if (id == 58) return (-48 + value * 0.42).toStringAsFixed(1) + ' dB';
    if (id == 59) return (1 + value * 0.19).toStringAsFixed(1) + ':1';
    if (id == 60) return (0.1 + value * 0.499).toStringAsFixed(1) + ' ms';
    if (id == 61) return (10 + value * 9.9).round().toString() + ' ms';
    if (id == 62) return (value * 0.18).toStringAsFixed(1) + ' dB';
    if (id == 64 || id == 65) return '';
    if (id == 66 || id == 72 || id == 78) return (-72 + value * 0.5).toStringAsFixed(1) + ' dB';
    if (id == 67 || id == 74 || id == 80) return (0.2 + value * 0.198).toStringAsFixed(1) + ' ms';
    if (id == 68 || id == 75) return (5 + value * 2.95).round().toString() + ' ms';
    if (id == 81) return (5 + value * 5.95).round().toString() + ' ms';
    if (id == 69 || id == 76) return (10 + value * 4.9).round().toString() + ' ms';
    if (id == 82) return (10 + value * 9.9).round().toString() + ' ms';
    if (id == 70 || id == 77 || id == 83) return (-80 + value * 0.8).toStringAsFixed(1) + ' dB';
    if (id == 71) return (2 + value * 0.18).toStringAsFixed(1) + ' dB';
    if (id == 73) return value.round().toString() + '%';
    if (id == 79) return (50 * math.pow(80, value / 100)).round().toString() + ' Hz';
    if ((id >= 12 && id <= 15) || (id >= 18 && id <= 26)) {
      return ((value - 50) * 0.24).toStringAsFixed(1) + ' dB';
    }
    if (id == 27) return (40 + value * 9.6).round().toString() + ' ms';
    if (id == 91) return (0.08 + value * 0.0792).toStringAsFixed(2) + ' Hz';
    if (id == 92 || id == 93 || id == 96 || id == 100) return value.round().toString() + '%';
    if (id == 95) return (-12 + value * 0.24).toStringAsFixed(1) + ' st';
    if (id == 98) {
      final pan = ((value - 50) * 2).round();
      return pan == 0 ? 'CENTER' : pan < 0 ? 'L${pan.abs()}%' : 'R${pan}%';
    }
    if (id == 99) return (value * 2).round().toString() + '%';
    if (id == 101) return (60 * math.pow(10, value / 100)).round().toString() + ' Hz';
    if (id == 102) return (250 * math.pow(10, value / 100)).round().toString() + ' Hz';
    if (id == 103) return (1000 * math.pow(10, value / 100)).round().toString() + ' Hz';
    if (id == 104) return (25 + value * 1.55).round().toString() + ' Hz';
    if (id == 105) return (3500 + value * 75).round().toString() + ' Hz';
    if (id == 106) return (0.55 + value * 0.0445).toStringAsFixed(2);
    if (id == 107) return (-48 + value * 0.42).toStringAsFixed(1) + ' dB';
    if (id == 108) return (value * 0.12).toStringAsFixed(1) + ' dB';
    if (id == 110 || id == 111) return ((value - 50) * 0.48).toStringAsFixed(1) + ' dB';
    return value.round().toString() + '%';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _rigMuted, fontSize: 9, fontWeight: FontWeight.w800),
              ),
            ),
            Text(_displayValue, style: const TextStyle(color: _rigCyan, fontSize: 9, fontWeight: FontWeight.w800)),
          ],
        ),
        Expanded(
          child: id == 64 || id == 65
              ? Center(
                  child: ToggleButtons(
                    isSelected: [value < 50, value >= 50],
                    onPressed: (index) => onChanged(index == 0 ? 0 : 100),
                    constraints: const BoxConstraints(minWidth: 43, minHeight: 28),
                    borderRadius: BorderRadius.circular(7),
                    borderColor: const Color(0x334B6178),
                    selectedBorderColor: _rigCyan,
                    selectedColor: _rigText,
                    color: _rigMuted,
                    fillColor: _rigCyan.withValues(alpha: 0.16),
                    textStyle: const TextStyle(fontSize: 8, fontWeight: FontWeight.w800),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Text(id == 64 ? 'PEAK' : 'HARD'),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Text(id == 64 ? 'RMS' : 'SOFT'),
                      ),
                    ],
                  ),
                )
              : Slider(
                  value: value,
                  min: 0,
                  max: 100,
                  onChanged: onChanged,
                ),
        ),
      ],
    );
  }
}

void _showRigNotice(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
