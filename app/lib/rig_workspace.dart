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
  const _FxFamily(this.name, this.accent);

  final String name;
  final Color accent;
}

class _RigBlock {
  const _RigBlock({
    required this.id,
    required this.name,
    required this.family,
    required this.icon,
    this.model = '',
    this.nativeStage,
    this.parameterOnly = false,
    this.parameterIds = const [],
    this.labels = const [],
  });

  final String id;
  final String name;
  final String family;
  final IconData icon;
  final String model;
  final int? nativeStage;
  final bool parameterOnly;
  final List<int> parameterIds;
  final List<String> labels;

  bool get isNative => nativeStage != null || parameterOnly;
  bool get hasBypass => nativeStage != null;
}

const List<_FxFamily> _fxFamilies = [
  _FxFamily('Dynamics', Color(0xFFE6A84E)),
  _FxFamily('Amp', Color(0xFFD88C58)),
  _FxFamily('Cab', Color(0xFFB97855)),
  _FxFamily('EQ', Color(0xFF44B8D5)),
  _FxFamily('Drive', Color(0xFFEF785F)),
  _FxFamily('Reverb', Color(0xFF54B2A5)),
  _FxFamily('Delay', Color(0xFF6498DC)),
  _FxFamily('Modulation', Color(0xFF8A9BD5)),
  _FxFamily('Pitch', Color(0xFFC18AD0)),
  _FxFamily('Routing', Color(0xFF91A6B8)),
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
  parameterIds: [8, 9, 10],
  labels: ['Gain', 'Tone', 'Level'],
);
const _RigBlock _ampBlock = _RigBlock(
  id: 'amp',
  name: 'Amp',
  family: 'Amp',
  icon: Icons.speaker_rounded,
  model: 'Clearroom Clean',
  nativeStage: 5,
  parameterIds: [11, 12, 13, 14, 15, 16],
  labels: ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Level'],
);
const _RigBlock _cabBlock = _RigBlock(
  id: 'cab',
  name: 'Cab',
  family: 'Cab',
  icon: Icons.speaker_group_rounded,
  model: 'Generated Cab IR',
  nativeStage: 6,
  parameterIds: [17],
  labels: ['Level'],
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
  name: 'EQ',
  family: 'EQ',
  icon: Icons.graphic_eq_rounded,
  model: 'Nine-Band Graphic',
  nativeStage: 8,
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
  parameterIds: [27, 28, 29],
  labels: ['Time', 'Feedback', 'Mix'],
);
const _RigBlock _reverbBlock = _RigBlock(
  id: 'reverb',
  name: 'Reverb',
  family: 'Reverb',
  icon: Icons.water_drop_outlined,
  model: 'Room Reverb',
  nativeStage: 10,
  parameterIds: [30, 31, 32],
  labels: ['Room', 'Damping', 'Mix'],
);
const _RigBlock _outputBlock = _RigBlock(
  id: 'output',
  name: 'Output',
  family: 'Routing',
  icon: Icons.call_made_rounded,
  model: 'Master Output',
  parameterOnly: true,
  parameterIds: [33],
  labels: ['Level'],
);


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
    _RigBlock(id: 'amp_edge', name: 'Velvet Edge', family: 'Amp', icon: Icons.speaker_rounded, model: 'Edge-of-breakup amp'),
    _RigBlock(id: 'amp_overdrive', name: 'Copper Drive', family: 'Amp', icon: Icons.speaker_rounded, model: 'Overdriven amp'),
    _RigBlock(id: 'amp_lead', name: 'Iron Lead', family: 'Amp', icon: Icons.speaker_rounded, model: 'Lead amp'),
  ],
  'Cab': [
    _cabBlock,
    _RigBlock(id: 'cab_chime', name: 'Chime 2×12', family: 'Cab', icon: Icons.speaker_group_rounded, model: 'Open-back chime cabinet'),
    _RigBlock(id: 'cab_american', name: 'American 1×12', family: 'Cab', icon: Icons.speaker_group_rounded, model: 'American open-back cabinet'),
    _RigBlock(id: 'cab_british', name: 'British 4×12', family: 'Cab', icon: Icons.speaker_group_rounded, model: 'British closed-back cabinet'),
  ],
  'EQ': [
    _eqBlock,
    _RigBlock(id: 'eq_parametric', name: 'Parametric EQ', family: 'EQ', icon: Icons.graphic_eq_rounded, model: 'Parametric equalizer'),
    _RigBlock(id: 'eq_dynamic', name: 'Dynamic EQ', family: 'EQ', icon: Icons.graphic_eq_rounded, model: 'Dynamic equalizer'),
    _RigBlock(id: 'eq_tonestack', name: 'Tone Stack', family: 'EQ', icon: Icons.graphic_eq_rounded, model: 'Classic tone-stack EQ'),
    _RigBlock(id: 'eq_vintage', name: 'Vintage EQ', family: 'EQ', icon: Icons.graphic_eq_rounded, model: 'Passive vintage equalizer'),
  ],
  'Drive': [
    _driveBlock,
    _RigBlock(id: 'drive_sage', name: 'Sage OD', family: 'Drive', icon: Icons.bolt_rounded, model: 'Mid-focused overdrive'),
    _RigBlock(id: 'drive_gilded', name: 'Gilded OD', family: 'Drive', icon: Icons.bolt_rounded, model: 'Transparent overdrive'),
    _RigBlock(id: 'drive_open_circuit', name: 'Open Circuit', family: 'Drive', icon: Icons.bolt_rounded, model: 'Open-clipping overdrive'),
    _RigBlock(id: 'drive_feral', name: 'Feral Distortion', family: 'Drive', icon: Icons.bolt_rounded, model: 'Hard-clipping distortion'),
    _RigBlock(id: 'drive_velvet_fuzz', name: 'Velvet Fuzz', family: 'Drive', icon: Icons.bolt_rounded, model: 'Vintage fuzz'),
    _RigBlock(id: 'drive_sustain_fuzz', name: 'Sustain Fuzz', family: 'Drive', icon: Icons.bolt_rounded, model: 'Sustaining fuzz'),
    _RigBlock(id: 'drive_clean_lift', name: 'Clean Lift', family: 'Drive', icon: Icons.bolt_rounded, model: 'Clean booster'),
  ],
  'Reverb': [
    _reverbBlock,
    _RigBlock(id: 'reverb_hall', name: 'Grand Hall', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Large hall reverb'),
    _RigBlock(id: 'reverb_plate', name: 'Studio Plate', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Stereo plate reverb'),
    _RigBlock(id: 'reverb_spring', name: 'Twin Spring', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Stereo spring reverb'),
    _RigBlock(id: 'reverb_shimmer', name: 'Harmonic Shimmer', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Shimmer reverb'),
    _RigBlock(id: 'reverb_cloud', name: 'Ambient Cloud', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Cloud reverb'),
    _RigBlock(id: 'reverb_bloom', name: 'Bloom Stereo', family: 'Reverb', icon: Icons.water_drop_outlined, model: 'Blooming stereo reverb'),
  ],
  'Delay': [
    _delayBlock,
    _RigBlock(id: 'delay_warm', name: 'Warm Echo', family: 'Delay', icon: Icons.av_timer_rounded, model: 'Analog-style delay'),
    _RigBlock(id: 'delay_tape', name: 'Vintage Tape', family: 'Delay', icon: Icons.av_timer_rounded, model: 'Tape delay'),
    _RigBlock(id: 'delay_dual', name: 'Dual Echo', family: 'Delay', icon: Icons.av_timer_rounded, model: 'Dual delay'),
    _RigBlock(id: 'delay_slap', name: 'Short Slap', family: 'Delay', icon: Icons.av_timer_rounded, model: 'Slapback delay'),
  ],
  'Modulation': [
    _RigBlock(id: 'mod_chorus', name: 'Wide Chorus', family: 'Modulation', icon: Icons.waves_rounded, model: 'Stereo chorus'),
    _RigBlock(id: 'mod_flanger', name: 'Jet Flange', family: 'Modulation', icon: Icons.waves_rounded, model: 'Flanger'),
    _RigBlock(id: 'mod_phaser', name: 'Phase Sweep', family: 'Modulation', icon: Icons.waves_rounded, model: 'Phaser'),
    _RigBlock(id: 'mod_tremolo', name: 'Pulse Tremolo', family: 'Modulation', icon: Icons.waves_rounded, model: 'Tremolo'),
    _RigBlock(id: 'mod_vibrato', name: 'Pitch Vibrato', family: 'Modulation', icon: Icons.waves_rounded, model: 'Vibrato'),
  ],
  'Pitch': [
    _RigBlock(id: 'pitch_octave', name: 'Octave Engine', family: 'Pitch', icon: Icons.swap_horiz_rounded, model: 'Octave generator'),
    _RigBlock(id: 'pitch_chromatic', name: 'Chromatic Shift', family: 'Pitch', icon: Icons.swap_horiz_rounded, model: 'Pitch shifter'),
    _RigBlock(id: 'pitch_expression', name: 'Expression Pitch', family: 'Pitch', icon: Icons.swap_horiz_rounded, model: 'Expression-controlled pitch'),
  ],
  'Routing': [
    _inputBlock,
    _outputBlock,
    _RigBlock(id: 'route_split', name: 'Signal Split', family: 'Routing', icon: Icons.call_split_rounded, model: 'Splitter'),
    _RigBlock(id: 'route_stereo', name: 'Stereo Merge', family: 'Routing', icon: Icons.call_merge_rounded, model: 'Stereo mixer'),
    _RigBlock(id: 'route_parallel', name: 'Parallel Blend', family: 'Routing', icon: Icons.account_tree_outlined, model: 'Parallel chain'),
    _RigBlock(id: 'route_single', name: 'Single Lane', family: 'Routing', icon: Icons.linear_scale_rounded, model: 'Single-row chain'),
    _RigBlock(id: 'route_send', name: 'Send / Return', family: 'Routing', icon: Icons.alt_route_rounded, model: 'Send and return loop'),
    _RigBlock(id: 'route_multi', name: 'Multi Output', family: 'Routing', icon: Icons.call_made_rounded, model: 'Multi-output router'),
  ],
};

final Map<String, _RigBlock> _blocksById = {
  for (final familyBlocks in _fxCatalog.values)
    for (final block in familyBlocks) block.id: block,
};

Color _familyAccent(String family) {
  for (final item in _fxFamilies) {
    if (item.name == family) return item.accent;
  }
  return _rigCyan;
}

class RigWorkspaceScreen extends StatefulWidget {
  const RigWorkspaceScreen({super.key, required this.controller});

  final ToneController controller;

  @override
  State<RigWorkspaceScreen> createState() => _RigWorkspaceScreenState();
}

class _RigWorkspaceScreenState extends State<RigWorkspaceScreen> {
  int? _selectedSlot;

  List<_RigBlock?> get _chain => List<_RigBlock?>.generate(
        16,
        (index) {
          final id = index < widget.controller.rigSlots.length
              ? widget.controller.rigSlots[index]
              : null;
          return id == null ? null : _blocksById[id];
        },
      );

  void _selectSlot(int index) {
    setState(() => _selectedSlot = index);
    if (_chain[index] == null) {
      _showFxLibrary(preferredSlot: index);
    } else {
      _showBlockEditor(index);
    }
  }

  void _showFxLibrary({int? preferredSlot}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: _rigPanel,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: 0.82,
        child: _FxLibrarySheet(
          families: _fxFamilies,
          catalog: _fxCatalog,
          onAdd: (block) {
            Navigator.of(sheetContext).pop();
            _addBlock(block, preferredSlot: preferredSlot);
          },
        ),
      ),
    );
  }

  void _showBlockEditor(int index) {
    final block = _chain[index];
    if (block == null) {
      _showFxLibrary(preferredSlot: index);
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: _rigDock,
      builder: (sheetContext) {
        final height = (MediaQuery.sizeOf(sheetContext).height * 0.62)
            .clamp(300.0, 520.0)
            .toDouble();
        return SafeArea(
          child: SizedBox(
            height: height,
            child: _BottomParameterPanel(
              block: block,
              controller: widget.controller,
              onRemove: () {
                Navigator.of(sheetContext).pop();
                _removeBlock(index);
              },
            ),
          ),
        );
      },
    );
  }

  void _addBlock(_RigBlock block, {int? preferredSlot}) {
    final slots = widget.controller.rigSlots.toList();

    final existingId = slots.indexOf(block.id);
    if (existingId >= 0) {
      setState(() => _selectedSlot = existingId);
      return;
    }

    final isGateChoice = block.id == 'gate' || block.id.startsWith('gate_');
    if (isGateChoice) {
      final gateIds = ['gate', 'gate_utility', 'gate_adaptive', 'gate_sidechain'];
      final existingGate = slots.indexWhere(
        (id) => id == 'gate' || (id?.startsWith('gate_') ?? false),
      );
      final target = existingGate >= 0
          ? existingGate
          : _findAvailableSlot(slots, preferredSlot);
      if (target < 0) {
        _showRigNotice(context, 'All 16 FX slots are occupied. Remove an effect to make room.');
        return;
      }

      for (final gateId in gateIds) {
        if (gateId != block.id) {
          widget.controller.setEnabled(gateId, false);
        }
      }
      widget.controller.setEnabled(block.id, true);
      slots[target] = block.id;
      widget.controller.setRigSlots(slots);
      setState(() => _selectedSlot = target);
      return;
    }

    if (block.nativeStage != null) {
      final existingStage = slots.indexWhere(
        (id) => id != null && _blocksById[id]?.nativeStage == block.nativeStage,
      );
      if (existingStage >= 0) {
        setState(() => _selectedSlot = existingStage);
        return;
      }
    }

    final target = _findAvailableSlot(slots, preferredSlot);
    if (target < 0) {
      _showRigNotice(context, 'All 16 FX slots are occupied. Remove an effect to make room.');
      return;
    }

    slots[target] = block.id;
    if (block.isNative) {
      widget.controller.setEnabled(block.id, true);
    }
    widget.controller.setRigSlots(slots);
    setState(() => _selectedSlot = target);
  }

  int _findAvailableSlot(List<String?> slots, int? preferredSlot) {
    if (preferredSlot != null &&
        preferredSlot >= 0 &&
        preferredSlot < slots.length &&
        slots[preferredSlot] == null) {
      return preferredSlot;
    }
    return slots.indexOf(null);
  }

  void _removeBlock(int index) {
    final slots = widget.controller.rigSlots.toList();
    final id = index >= 0 && index < slots.length ? slots[index] : null;
    if (id == null) return;

    final block = _blocksById[id];
    if (block?.isNative == true) {
      widget.controller.setEnabled(id, false);
    }
    slots[index] = null;
    widget.controller.setRigSlots(slots);
    setState(() => _selectedSlot = null);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final chain = _chain;
        final activeCount = chain.whereType<_RigBlock>().length;

        return LayoutBuilder(
          builder: (context, constraints) {
            final landscape = constraints.maxWidth > constraints.maxHeight;
            final columns = !landscape
                ? 2
                : constraints.maxWidth >= 1200
                    ? 8
                    : constraints.maxWidth >= 900
                        ? 6
                        : 4;

            return Column(
              children: [
                _RigToolbar(
                  controller: widget.controller,
                  activeCount: activeCount,
                  onAdd: () => _showFxLibrary(),
                ),
                Expanded(
                  child: Container(
                    color: _rigBg,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                    child: GridView.builder(
                      itemCount: 16,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: landscape ? 0.95 : 1.15,
                      ),
                      itemBuilder: (context, index) {
                        final block = chain[index];
                        return _SignalBlockTile(
                          key: ValueKey('rig-slot-$index-${block?.id ?? 'empty'}'),
                          index: index,
                          block: block,
                          selected: _selectedSlot == index,
                          onTap: () => _selectSlot(index),
                        );
                      },
                    ),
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

class _FxLibrarySheet extends StatefulWidget {
  const _FxLibrarySheet({
    required this.families,
    required this.catalog,
    required this.onAdd,
  });

  final List<_FxFamily> families;
  final Map<String, List<_RigBlock>> catalog;
  final ValueChanged<_RigBlock> onAdd;

  @override
  State<_FxLibrarySheet> createState() => _FxLibrarySheetState();
}

class _FxLibrarySheetState extends State<_FxLibrarySheet> {
  String _selectedFamily = 'Dynamics';

  @override
  Widget build(BuildContext context) {
    final blocks = widget.catalog[_selectedFamily] ?? const <_RigBlock>[];
    final accent = _familyAccent(_selectedFamily);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'ADD EFFECT',
                  style: TextStyle(
                    color: _rigText,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              Text(
                '${blocks.length} effects',
                style: const TextStyle(color: _rigMuted, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.families.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final family = widget.families[index];
                final selected = family.name == _selectedFamily;
                return Material(
                  color: selected
                      ? family.accent.withValues(alpha: 0.16)
                      : _rigCard,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: () => setState(() => _selectedFamily = family.name),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 82,
                      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? family.accent
                              : Colors.white.withValues(alpha: 0.06),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _FxCategoryArtwork(
                            family: family.name,
                            accent: family.accent,
                            size: 34,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            family.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: selected ? family.accent : _rigMuted,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 3,
                height: 16,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _selectedFamily.toUpperCase(),
                style: TextStyle(
                  color: accent,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              itemCount: blocks.length,
              separatorBuilder: (_, __) => const SizedBox(height: 7),
              itemBuilder: (context, index) {
                final block = blocks[index];
                final blockAccent = _familyAccent(block.family);
                return Material(
                  color: _rigCard,
                  borderRadius: BorderRadius.circular(13),
                  child: InkWell(
                    onTap: () => widget.onAdd(block),
                    borderRadius: BorderRadius.circular(13),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          _FxCategoryArtwork(
                            family: block.family,
                            accent: blockAccent,
                            size: 46,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  block.model.isEmpty ? block.name : block.model,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _rigText,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  block.model.isEmpty || block.model == block.name
                                      ? block.family
                                      : block.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: _rigMuted, fontSize: 10),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(block.icon, color: blockAccent.withValues(alpha: 0.8), size: 16),
                          const SizedBox(width: 9),
                          Icon(
                            Icons.add_circle_outline_rounded,
                            color: blockAccent,
                            size: 22,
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
  const _RigToolbar({
    required this.controller,
    required this.activeCount,
    required this.onAdd,
  });

  final ToneController controller;
  final int activeCount;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final peak = controller.peak.clamp(0.0, 1.0).toDouble();
    return Container(
      height: 58,
      color: const Color(0xFF0B111A),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          const Icon(Icons.grid_view_rounded, color: _rigCyan, size: 20),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  controller.currentPresetName ?? 'No preset loaded',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _rigText,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '$activeCount / 16 FX SLOTS',
                  style: const TextStyle(
                    color: _rigMuted,
                    fontSize: 8,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const Text(
            'OUT',
            style: TextStyle(color: _rigMuted, fontSize: 8, letterSpacing: 0.7),
          ),
          const SizedBox(width: 7),
          SizedBox(
            width: 60,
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
            '${(peak * 100).round()}%',
            style: const TextStyle(
              color: _rigCyan,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Add FX'),
            style: FilledButton.styleFrom(
              backgroundColor: _rigCyan,
              foregroundColor: _rigBg,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }
}

class _SignalBlockTile extends StatelessWidget {
  const _SignalBlockTile({
    super.key,
    required this.index,
    required this.block,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final _RigBlock? block;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = block == null ? _rigCyan : _familyAccent(block!.family);
    final filled = block != null;
    return Material(
      color: filled
          ? Color.lerp(_rigCard, accent, selected ? 0.17 : 0.07)!
          : const Color(0xFF0A111A),
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: selected ? accent : accent.withValues(alpha: filled ? 0.5 : 0.25),
              width: selected ? 2 : 1.15,
            ),
            boxShadow: selected
                ? [BoxShadow(color: accent.withValues(alpha: 0.12), blurRadius: 16)]
                : const [],
          ),
          child: LayoutBuilder(
            builder: (context, tileConstraints) {
              if (tileConstraints.maxHeight < 132) {
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (filled)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'FX ${index + 1}',
                          style: TextStyle(
                            color: accent,
                            fontSize: 7,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                    const Spacer(),
                    _FxCategoryArtwork(
                      family: filled ? block!.family : 'Add',
                      accent: accent,
                      size: 34,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      filled ? block!.name : 'ADD FX',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _rigText,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      filled
                          ? (block!.isNative ? 'NATIVE DSP' : 'CATALOG PREVIEW')
                          : 'Tap to browse',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: filled ? accent : _rigMuted,
                        fontSize: 7,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                  ],
                );
              }

              return filled
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Text(
                              'FX ${index + 1}',
                              style: TextStyle(
                                color: accent.withValues(alpha: 0.9),
                                fontSize: 8,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.9,
                              ),
                            ),
                            const Spacer(),
                            if (block!.isNative)
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                        const Spacer(),
                        _FxCategoryArtwork(
                          family: block!.family,
                          accent: accent,
                          size: 52,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          block!.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _rigText,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          block!.model.isEmpty ? block!.family : block!.model,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: _rigMuted, fontSize: 9),
                        ),
                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              block!.isNative ? Icons.circle : Icons.remove_red_eye_outlined,
                              size: 6,
                              color: accent,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              block!.isNative ? 'NATIVE DSP' : 'CATALOG PREVIEW',
                              style: TextStyle(
                                color: accent,
                                fontSize: 8,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.55,
                              ),
                            ),
                          ],
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _FxCategoryArtwork(
                          family: 'Add',
                          accent: accent,
                          size: 54,
                        ),
                        const SizedBox(height: 9),
                        const Text(
                          'ADD FX',
                          style: TextStyle(
                            color: _rigText,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Tap to browse effects',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _rigMuted, fontSize: 9),
                        ),
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}

class _FxCategoryArtwork extends StatelessWidget {
  const _FxCategoryArtwork({
    required this.family,
    required this.accent,
    this.size = 40,
  });

  final String family;
  final Color accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (family == 'Add') {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(size * 0.28),
          border: Border.all(color: accent.withValues(alpha: 0.35)),
        ),
        child: Icon(Icons.add_rounded, color: accent, size: size * 0.62),
      );
    }

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.17),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: CustomPaint(
        painter: _FxGlyphPainter(family, accent),
      ),
    );
  }
}

class _FxGlyphPainter extends CustomPainter {
  const _FxGlyphPainter(this.family, this.accent);

  final String family;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = accent.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);

    switch (family) {
      case 'Dynamics':
        final envelope = Path()
          ..moveTo(w * 0.08, h * 0.22)
          ..quadraticBezierTo(w * 0.26, h * 0.22, w * 0.36, h * 0.48)
          ..quadraticBezierTo(w * 0.50, h * 0.82, w * 0.64, h * 0.48)
          ..quadraticBezierTo(w * 0.75, h * 0.22, w * 0.92, h * 0.22);
        canvas.drawPath(envelope, stroke);
        canvas.drawLine(Offset(w * 0.12, h * 0.78), Offset(w * 0.88, h * 0.78), stroke);
        canvas.drawCircle(Offset(w * 0.5, h * 0.78), 2.3, fill);
        break;
      case 'Amp':
        final cabinet = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.08, h * 0.1, w * 0.84, h * 0.8),
          const Radius.circular(5),
        );
        canvas.drawRRect(cabinet, stroke);
        canvas.drawCircle(Offset(w * 0.52, h * 0.53), w * 0.22, stroke);
        canvas.drawCircle(Offset(w * 0.52, h * 0.53), w * 0.07, fill);
        for (var i = 0; i < 3; i++) {
          canvas.drawCircle(Offset(w * (0.25 + i * 0.24), h * 0.22), 1.8, fill);
        }
        break;
      case 'Cab':
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.06, h * 0.09, w * 0.88, h * 0.82),
            const Radius.circular(4),
          ),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.32, h * 0.5), w * 0.19, stroke);
        canvas.drawCircle(Offset(w * 0.32, h * 0.5), w * 0.06, fill);
        canvas.drawCircle(Offset(w * 0.7, h * 0.5), w * 0.19, stroke);
        canvas.drawCircle(Offset(w * 0.7, h * 0.5), w * 0.06, fill);
        break;
      case 'EQ':
        for (var i = 0; i < 3; i++) {
          final x = w * (0.2 + i * 0.3);
          canvas.drawLine(Offset(x, h * 0.1), Offset(x, h * 0.9), stroke);
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(w * 0.2, h * 0.35), width: 8, height: 5),
            const Radius.circular(2),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(w * 0.5, h * 0.68), width: 8, height: 5),
            const Radius.circular(2),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(w * 0.8, h * 0.43), width: 8, height: 5),
            const Radius.circular(2),
          ),
          fill,
        );
        break;
      case 'Drive':
        final bolt = Path()
          ..moveTo(w * 0.57, h * 0.05)
          ..lineTo(w * 0.2, h * 0.56)
          ..lineTo(w * 0.48, h * 0.56)
          ..lineTo(w * 0.39, h * 0.95)
          ..lineTo(w * 0.82, h * 0.38)
          ..lineTo(w * 0.55, h * 0.38)
          ..close();
        canvas.drawPath(bolt, fill);
        canvas.drawPath(bolt, stroke);
        break;
      case 'Reverb':
        for (var i = 0; i < 3; i++) {
          canvas.drawCircle(center, w * (0.16 + i * 0.15), stroke);
        }
        canvas.drawCircle(center, w * 0.07, fill);
        break;
      case 'Delay':
        for (var i = 0; i < 3; i++) {
          final x = w * (0.2 + i * 0.27);
          final height = h * (0.3 + i * 0.16);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, (h - height) / 2, w * 0.12, height),
              const Radius.circular(3),
            ),
            i == 2 ? fill : stroke,
          );
        }
        break;
      case 'Modulation':
        for (var wave = 0; wave < 2; wave++) {
          final path = Path();
          for (var i = 0; i <= 24; i++) {
            final x = w * i / 24;
            final phase = i / 24 * math.pi * 2 + wave * math.pi * 0.65;
            final y = h * (wave == 0 ? 0.34 : 0.67) + math.sin(phase) * h * 0.16;
            if (i == 0) {
              path.moveTo(x, y);
            } else {
              path.lineTo(x, y);
            }
          }
          canvas.drawPath(path, stroke);
        }
        break;
      case 'Pitch':
        canvas.drawLine(Offset(w * 0.28, h * 0.78), Offset(w * 0.28, h * 0.2), stroke);
        canvas.drawLine(Offset(w * 0.28, h * 0.2), Offset(w * 0.13, h * 0.36), stroke);
        canvas.drawLine(Offset(w * 0.28, h * 0.2), Offset(w * 0.43, h * 0.36), stroke);
        canvas.drawLine(Offset(w * 0.72, h * 0.22), Offset(w * 0.72, h * 0.8), stroke);
        canvas.drawLine(Offset(w * 0.72, h * 0.8), Offset(w * 0.57, h * 0.64), stroke);
        canvas.drawLine(Offset(w * 0.72, h * 0.8), Offset(w * 0.87, h * 0.64), stroke);
        break;
      case 'Routing':
        canvas.drawLine(Offset(w * 0.12, h * 0.5), Offset(w * 0.46, h * 0.5), stroke);
        canvas.drawLine(Offset(w * 0.46, h * 0.5), Offset(w * 0.78, h * 0.22), stroke);
        canvas.drawLine(Offset(w * 0.46, h * 0.5), Offset(w * 0.78, h * 0.78), stroke);
        canvas.drawCircle(Offset(w * 0.12, h * 0.5), 3, fill);
        canvas.drawCircle(Offset(w * 0.46, h * 0.5), 3.5, fill);
        canvas.drawCircle(Offset(w * 0.78, h * 0.22), 3, fill);
        canvas.drawCircle(Offset(w * 0.78, h * 0.78), 3, fill);
        break;
      default:
        canvas.drawCircle(center, w * 0.32, stroke);
        canvas.drawLine(Offset(w * 0.5, h * 0.2), Offset(w * 0.5, h * 0.8), stroke);
        canvas.drawLine(Offset(w * 0.2, h * 0.5), Offset(w * 0.8, h * 0.5), stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _FxGlyphPainter oldDelegate) =>
      oldDelegate.family != family || oldDelegate.accent != accent;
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
        : !controller.enabled(block?.id ?? '')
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
                    _FxCategoryArtwork(
                      family: block!.family,
                      accent: _familyAccent(block!.family),
                      size: 36,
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
                        controller.enabled(block!.id) ? 'ACTIVE' : 'BYPASSED',
                        style: const TextStyle(color: _rigMuted, fontSize: 8, letterSpacing: 0.6),
                      ),
                      const SizedBox(width: 4),
                      Switch.adaptive(
                        value: controller.enabled(block!.id),
                        activeTrackColor: _rigCyan,
                        onChanged: (value) => controller.setEnabled(block!.id, value),
                      ),
                    ],
                    if (onRemove != null)
                      IconButton(
                        tooltip: 'Remove effect',
                        onPressed: onRemove,
                        icon: const Icon(Icons.delete_outline_rounded, color: _rigMuted, size: 20),
                        visualDensity: VisualDensity.compact,
                      ),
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
