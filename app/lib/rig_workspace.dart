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
    _RigBlock(id: 'route_split', name: 'Signal Split', family: 'Routing', icon: Icons.call_split_rounded, model: 'Splitter'),
    _RigBlock(id: 'route_stereo', name: 'Stereo Merge', family: 'Routing', icon: Icons.call_merge_rounded, model: 'Stereo mixer'),
    _RigBlock(id: 'route_parallel', name: 'Parallel Blend', family: 'Routing', icon: Icons.account_tree_outlined, model: 'Parallel chain'),
    _RigBlock(id: 'route_single', name: 'Single Lane', family: 'Routing', icon: Icons.linear_scale_rounded, model: 'Single-row chain'),
    _RigBlock(id: 'route_send', name: 'Send / Return', family: 'Routing', icon: Icons.alt_route_rounded, model: 'Send and return loop'),
    _RigBlock(id: 'route_multi', name: 'Multi Output', family: 'Routing', icon: Icons.call_made_rounded, model: 'Multi-output router'),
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
    ...List<_RigBlock?>.filled(3, null),
  ];

  String _selectedFamily = 'Dynamics';
  int? _selectedSlot;

  _RigBlock? get _selectedBlock {
    if (_selectedSlot == -1) return _outputBlock;
    if (_selectedSlot == null) return null;
    return _chain[_selectedSlot!];
  }

  void _selectSlot(int index) {
    setState(() => _selectedSlot = index);
  }

  void _addBlock(_RigBlock block) {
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
        setState(() => _selectedSlot = existing);
        return;
      }
    }

    var index = _chain.indexWhere((item) => item == null, _initialRig.length);
    if (index < 0) index = _chain.indexWhere((item) => item == null);
    if (index < 0) {
      _showRigNotice(context, 'All 16 slots are occupied. Remove a catalog preview block first.');
      return;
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
                  color: _rigCard,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    onTap: () => onAdd(block),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
                      child: Row(
                        children: [
                          Icon(block.icon, color: block.isNative ? _rigTeal : _rigMuted, size: 15),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  block.model.isEmpty ? block.name : block.model,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: _rigText, fontSize: 9, fontWeight: FontWeight.w600),
                                ),
                                if (!block.isNative)
                                  const Text(
                                    'CATALOG',
                                    style: TextStyle(color: _rigMuted, fontSize: 7, letterSpacing: 0.6),
                                  ),
                              ],
                            ),
                          ),
                          Icon(
                            block.isNative ? Icons.check_circle_outline_rounded : Icons.add_circle_outline_rounded,
                            color: block.isNative ? _rigTeal : _rigCyan,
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
  });

  final String label;
  final List<_RigBlock?> blocks;
  final int rowOffset;
  final int? selectedSlot;
  final ToneController controller;
  final ValueChanged<int> onSlotTap;
  final VoidCallback? onOutputTap;

  static const double _tileWidth = 76;
  static const double _tileHeight = 78;
  static const double _gap = 13;
  static const double _boardWidth = _tileWidth * 8 + _gap * 7;

  @override
  Widget build(BuildContext context) {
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
                width: _boardWidth,
                height: _tileHeight,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _SignalWirePainter(
                          width: _boardWidth,
                          height: _tileHeight,
                          tileWidth: _tileWidth,
                          gap: _gap,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < 8; i++) ...[
                          _SignalBlockTile(
                            key: ValueKey('rig-block-' + (blocks[i]?.id ?? 'empty') + '-' + rowOffset.toString() + '-' + i.toString()),
                            block: blocks[i],
                            selected: selectedSlot == rowOffset + i,
                            enabled: blocks[i]?.hasBypass == true
                                ? controller.enabled(blocks[i]!.id)
                                : false,
                            onTap: () => onSlotTap(rowOffset + i),
                          ),
                          if (i != 7) const SizedBox(width: _gap),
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
  });

  final double width;
  final double height;
  final double tileWidth;
  final double gap;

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
    for (var i = 0; i < 7; i++) {
      final x = tileWidth + gap / 2 + i * (tileWidth + gap);
      canvas.drawCircle(Offset(x, y), 2.2, node);
    }
  }

  @override
  bool shouldRepaint(covariant _SignalWirePainter oldDelegate) =>
      oldDelegate.width != width ||
      oldDelegate.height != height ||
      oldDelegate.tileWidth != tileWidth ||
      oldDelegate.gap != gap;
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
                        controller.enabled(block!.id) ? 'ACTIVE' : 'BYPASSED',
                        style: const TextStyle(color: _rigMuted, fontSize: 8, letterSpacing: 0.6),
                      ),
                      const SizedBox(width: 4),
                      Switch.adaptive(
                        value: controller.enabled(block!.id),
                        activeTrackColor: _rigCyan,
                        onChanged: (value) => controller.setEnabled(block!.id, value),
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
