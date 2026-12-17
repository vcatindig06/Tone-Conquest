import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'presets.dart';
import 'routing_stage.dart';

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

  final GlobalKey _presetTriggerKey = GlobalKey();
  String _selectedFamily = 'Dynamics';
  int? _selectedSlot;
  String _draftPresetName = 'Basic Routing';
  String _selectedBank = 'A';
  bool _showAllBanks = false;

  _RigBlock? get _selectedBlock {
    if (_selectedSlot == -1) return _outputBlock;
    if (_selectedSlot == null) return null;
    return _chain[_selectedSlot!];
  }

  void _selectSlot(int index) {
    setState(() => _selectedSlot = index);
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

    var index = preferredSlot != null &&
            preferredSlot >= 0 &&
            preferredSlot < _chain.length &&
            _chain[preferredSlot] == null
        ? preferredSlot
        : _chain.indexWhere((item) => item == null, _initialRig.length);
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

  Future<void> _openFxChooser({int? preferredSlot}) async {
    final block = await showDialog<_RigBlock>(
      context: context,
      builder: (_) => _FxChooserDialog(
        families: _fxFamilies,
        catalog: _fxCatalog,
        initialFamily: _selectedFamily,
      ),
    );
    if (!mounted || block == null) return;
    setState(() => _selectedFamily = block.family);
    _addBlock(block, preferredSlot: preferredSlot);
  }

  List<int> _branchSlots(int group) =>
      group == 0 ? const [6, 7] : const [12, 13, 14, 15];

  bool _branchClosed(int group, ToneController controller) {
    final bypassable = _branchSlots(group)
        .map((slot) => _chain[slot])
        .whereType<_RigBlock>()
        .where((block) => block.hasBypass)
        .toList();
    return bypassable.isNotEmpty &&
        bypassable.every((block) => !controller.enabled(block.id));
  }

  void _toggleBranch(int group) {
    final slots = _branchSlots(group);
    final blocks = slots
        .map((slot) => _chain[slot])
        .whereType<_RigBlock>()
        .toList();
    final bypassable = blocks.where((block) => block.hasBypass).toList();
    final closed = bypassable.isNotEmpty &&
        bypassable.every((block) => !widget.controller.enabled(block.id));

    if (closed) {
      for (final block in bypassable) {
        widget.controller.setEnabled(block.id, true);
      }
      return;
    }

    final previewSlots = slots
        .where((slot) => _chain[slot] != null && !_chain[slot]!.isNative)
        .toList();
    for (final block in bypassable) {
      widget.controller.setEnabled(block.id, false);
    }
    if (previewSlots.isEmpty) return;
    setState(() {
      for (final slot in previewSlots) {
        _chain[slot] = null;
      }
      if (_selectedSlot != null && previewSlots.contains(_selectedSlot)) {
        _selectedSlot = null;
      }
    });
  }

  List<_PresetEntry> _presetEntries(ToneController controller) {
    final entries = <_PresetEntry>[];
    for (var i = 0; i < controller.presets.length; i++) {
      final preset = controller.presets[i];
      final bank = String.fromCharCode(65 + (i % 8));
      entries.add(
        _PresetEntry(
          id: preset.id,
          name: preset.name,
          code: '2$bank',
          bank: bank,
        ),
      );
    }
    final currentId = controller.currentPresetId;
    if (currentId == null) {
      entries.insert(
        0,
        _PresetEntry(
          id: null,
          name: _draftPresetName,
          code: '2A',
          bank: 'A',
        ),
      );
    } else if (!entries.any((entry) => entry.id == currentId)) {
      entries.insert(
        0,
        _PresetEntry(
          id: currentId,
          name: controller.currentPresetName ?? 'Untitled preset',
          code: '2A',
          bank: 'A',
        ),
      );
    }
    return entries;
  }

  _PresetEntry _activeEntry(ToneController controller, List<_PresetEntry> entries) {
    for (final entry in entries) {
      if (entry.id != null && entry.id == controller.currentPresetId) return entry;
    }
    for (final entry in entries) {
      if (entry.id == null) return entry;
    }
    return entries.first;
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
            style: TextStyle(color: _rigMuted, fontSize: 12),
          ),
        ),
      for (final entry in visible)
        PopupMenuItem<_PresetMenuResult>(
          value: _PresetMenuResult.select(entry),
          height: 42,
          padding: EdgeInsets.zero,
          child: SizedBox(
            width: 314,
            child: Row(
              children: [
                const SizedBox(width: 7),
                Container(
                  width: 31,
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF282828),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    entry.code,
                    style: const TextStyle(
                      color: Color(0xFFE8E8E8),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: entry.id == controller.currentPresetId || entry.id == null
                          ? const Color(0xFFF1F1F1)
                          : const Color(0xFFC5C5C5),
                      fontSize: 12.5,
                      fontWeight: entry.id == controller.currentPresetId || entry.id == null
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (entry.id == controller.currentPresetId || entry.id == null)
                  const Padding(
                    padding: EdgeInsets.only(left: 4),
                    child: Icon(Icons.check_rounded, size: 15, color: Color(0xFFF4D21C)),
                  ),
                IconButton(
                  tooltip: 'Rename preset',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                  onPressed: () => Navigator.of(context).pop(_PresetMenuResult.rename(entry)),
                  icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFFBDBDBD)),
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
        borderRadius: BorderRadius.circular(9),
        side: const BorderSide(color: Color(0x24FFFFFF)),
      ),
    );
    if (!mounted || result == null) return;
    if (result.rename) {
      await _renamePreset(result.entry);
    } else {
      await _selectPreset(result.entry);
    }
  }

  Future<void> _selectPreset(_PresetEntry entry) async {
    final id = entry.id;
    if (id == null) return;
    try {
      await widget.controller.loadPreset(id);
      if (!mounted) return;
      setState(() {
        _selectedBank = entry.bank;
        _showAllBanks = false;
      });
      _showRigNotice(context, 'Loaded ${entry.name}.');
    } catch (error) {
      if (mounted) _showRigNotice(context, 'Could not load preset: $error');
    }
  }

  Future<String?> _askPresetName(String title, String initial) {
    return showDialog<String>(
      context: context,
      builder: (_) => _PresetNameDialog(title: title, initialName: initial),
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
      setState(() => _draftPresetName = name);
      return;
    }
    try {
      await widget.controller.renamePreset(entry.id!, name);
      if (!mounted) return;
      _showRigNotice(context, 'Preset renamed.');
    } catch (error) {
      if (mounted) _showRigNotice(context, 'Could not rename preset: $error');
    }
  }

  Future<void> _savePreset() async {
    final controller = widget.controller;
    final entries = _presetEntries(controller);
    final active = _activeEntry(controller, entries);
    try {
      await controller.saveCurrentPreset(active.name);
      if (!mounted) return;
      _showRigNotice(context, 'Preset saved.');
    } catch (error) {
      if (mounted) _showRigNotice(context, 'Could not save preset: $error');
    }
  }

  Future<void> _stepPreset(int delta) async {
    final controller = widget.controller;
    final presets = controller.presets;
    if (presets.isEmpty) return;
    final currentIndex = presets.indexWhere((preset) => preset.id == controller.currentPresetId);
    final targetIndex = currentIndex < 0
        ? (delta > 0 ? 0 : presets.length - 1)
        : (currentIndex + delta + presets.length) % presets.length;
    final entries = _presetEntries(controller);
    final target = entries.firstWhere((entry) => entry.id == presets[targetIndex].id);
    await _selectPreset(target);
  }

  Future<void> _handleMenuAction(String action) async {
    if (action == 'refresh') {
      await widget.controller.loadPresets();
      return;
    }
    if (action == 'rename') {
      final controller = widget.controller;
      final entries = _presetEntries(controller);
      await _renamePreset(_activeEntry(controller, entries));
    }
  }

  RoutingStageBlock _stageBlock(
    _RigBlock block,
    ToneController controller, {
    bool output = false,
    bool selected = false,
    String? id,
  }) {
    return RoutingStageBlock(
      id: id ?? block.id,
      label: block.name,
      color: _routingColor(block),
      enabled: block.hasBypass ? controller.enabled(block.id) : true,
      selected: selected,
      icon: output ? null : block.icon,
      output: output,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final selected = _selectedBlock;
        final entries = _presetEntries(controller);
        final active = _activeEntry(controller, entries);

        return LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 1050;
            final compactLandscape =
                constraints.maxHeight < 620 && constraints.maxWidth > constraints.maxHeight;
            final libraryWidth = compact ? 166.0 : 188.0;
            final parameterHeight =
                (constraints.maxHeight * 0.36).clamp(116.0, 188.0).toDouble();

            final stage = RoutingStage(
              chain: [
                for (final block in _chain)
                  block == null ? null : _stageBlock(block, controller),
              ],
              outputs: [
                _stageBlock(
                  _outputBlock,
                  controller,
                  output: true,
                  selected: _selectedSlot == -1,
                  id: 'output_left',
                ),
                _stageBlock(
                  _outputBlock,
                  controller,
                  output: true,
                  id: 'output_branch_left',
                ),
                _stageBlock(
                  _outputBlock,
                  controller,
                  output: true,
                  id: 'output_right',
                ),
                _stageBlock(
                  _outputBlock,
                  controller,
                  output: true,
                  id: 'output_branch_right',
                ),
              ],
              selectedSlot: _selectedSlot,
              activeCode: active.code,
              activeName: active.name,
              selectedBank: _selectedBank,
              showAllBanks: _showAllBanks,
              triggerKey: _presetTriggerKey,
              branchClosed: [
                _branchClosed(0, controller),
                _branchClosed(1, controller),
              ],
              onSlotTap: _selectSlot,
              onEmptySlotTap: (slot) => _openFxChooser(preferredSlot: slot),
              onOutputTap: () => setState(() => _selectedSlot = -1),
              onAddTap: () => _openFxChooser(),
              onToggleBranch: _toggleBranch,
              onPresetTap: _openPresetMenu,
              onSave: _savePreset,
              onPrevious: () => _stepPreset(-1),
              onNext: () => _stepPreset(1),
              onBankSelected: (bank) => setState(() {
                _selectedBank = bank;
                _showAllBanks = false;
              }),
              onAllBanks: () => setState(() => _showAllBanks = true),
              onMenuAction: _handleMenuAction,
            );

            if (compactLandscape) {
              final overlayHeight =
                  (constraints.maxHeight * 0.48).clamp(154.0, 210.0).toDouble();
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
                            onRemove: !selected.isNative ? _removeSelected : null,
                            onClose: () => setState(() => _selectedSlot = null),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            }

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
                      Expanded(child: stage),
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

class _PresetEntry {
  const _PresetEntry({
    required this.id,
    required this.name,
    required this.code,
    required this.bank,
  });

  final String? id;
  final String name;
  final String code;
  final String bank;
}

class _PresetMenuResult {
  const _PresetMenuResult.select(this.entry) : rename = false;
  const _PresetMenuResult.rename(this.entry) : rename = true;

  final _PresetEntry entry;
  final bool rename;
}

class _PresetNameDialog extends StatefulWidget {
  const _PresetNameDialog({required this.title, required this.initialName});

  final String title;
  final String initialName;

  @override
  State<_PresetNameDialog> createState() => _PresetNameDialogState();
}

class _PresetNameDialogState extends State<_PresetNameDialog> {
  late final TextEditingController _nameController =
      TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_nameController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF171717),
      title: Text(
        widget.title,
        style: const TextStyle(color: _rigText, fontSize: 17, fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 320,
        child: TextField(
          controller: _nameController,
          autofocus: true,
          maxLength: 80,
          style: const TextStyle(color: _rigText),
          decoration: const InputDecoration(hintText: 'Preset name'),
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Rename'),
        ),
      ],
    );
  }
}

Color _routingColor(_RigBlock block) {
  if (block.id == 'input') return const Color(0xFFF4D21C);
  if (block.id == 'output') return const Color(0xFF206CFF);
  // Keep the first lane close to the reference palette: yellow input,
  // orange gate, red compressor, then neutral dynamics blocks.
  if (block.id == 'gate' || block.id.startsWith('gate_')) {
    return const Color(0xFFEB7A24);
  }
  if (block.id == 'compressor') return const Color(0xFFE5322D);
  if (block.id == 'compressor_digital') return const Color(0xFF7B3FE4);
  switch (block.family) {
    case 'Amp':
      return const Color(0xFFEB7A24);
    case 'Cab':
      return const Color(0xFFE5322D);
    case 'Dynamics':
      return const Color(0xFFC9CED3);
    case 'Drive':
      return const Color(0xFFF0B41C);
    case 'EQ':
      return const Color(0xFF7B3FE4);
    case 'Delay':
      return const Color(0xFF1FD7CE);
    case 'Reverb':
      return const Color(0xFF1FC94B);
    case 'Modulation':
      return const Color(0xFF1FC94B);
    case 'Pitch':
      return const Color(0xFFEA5AA8);
    case 'Routing':
      return const Color(0xFFB24BF3);
    default:
      return const Color(0xFFC9CED3);
  }
}

class _FxChooserDialog extends StatefulWidget {
  const _FxChooserDialog({
    required this.families,
    required this.catalog,
    required this.initialFamily,
  });

  final List<_FxFamily> families;
  final Map<String, List<_RigBlock>> catalog;
  final String initialFamily;

  @override
  State<_FxChooserDialog> createState() => _FxChooserDialogState();
}

class _FxChooserDialogState extends State<_FxChooserDialog> {
  static const _familyRowHeight = 48.0;
  static const _familyRowGap = 4.0;

  late String _family = widget.initialFamily;
  final ScrollController _familyScroll = ScrollController();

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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final variants = widget.catalog[_family] ?? const <_RigBlock>[];
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 660;
          final height = math.min(500.0, constraints.maxHeight);
          final familyWidth = compact ? 128.0 : 150.0;
          return SizedBox(
            width: 760,
            height: height,
            child: Container(
              padding: EdgeInsets.all(compact ? 14 : 16),
              decoration: BoxDecoration(
                color: const Color(0xFF0D1520),
                borderRadius: BorderRadius.circular(16),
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
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: _rigCyan,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Add effect',
                              style: TextStyle(
                                color: _rigText,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Choose an effect to place on the routing stage.',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: _rigMuted, fontSize: 11.5),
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
                  const SizedBox(height: 10),
                  const Divider(height: 1, color: Color(0x1AFFFFFF)),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: familyWidth,
                          child: ListView.separated(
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
                                borderRadius: BorderRadius.circular(8),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  key: ValueKey(
                                    'fx-chooser-family-${family.name}',
                                  ),
                                  onTap: () =>
                                      setState(() => _family = family.name),
                                  child: SizedBox(
                                    height: _familyRowHeight,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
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
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              family.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: selected
                                                    ? _rigText
                                                    : _rigMuted,
                                                fontSize: 12.5,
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
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    _family.toUpperCase(),
                                    style: const TextStyle(
                                      color: _rigText,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${variants.length} FX',
                                    style: const TextStyle(
                                      color: _rigMuted,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: ListView.separated(
                                  padding: EdgeInsets.zero,
                                  itemCount: variants.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 5),
                                  itemBuilder: (context, index) {
                                    final block = variants[index];
                                    return Material(
                                      color: _rigCard,
                                      borderRadius: BorderRadius.circular(8),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        key: ValueKey(
                                          'fx-chooser-item-${block.id}',
                                        ),
                                        onTap: () =>
                                            Navigator.of(context).pop(block),
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            minHeight: 52,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 8,
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  block.icon,
                                                  color: _routingColor(block),
                                                  size: 19,
                                                ),
                                                const SizedBox(width: 9),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        block.model.isEmpty
                                                            ? block.name
                                                            : block.model,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          color: _rigText,
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                      if (block.model
                                                              .isNotEmpty &&
                                                          block.model !=
                                                              block.name)
                                                        Text(
                                                          block.name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: const TextStyle(
                                                            color: _rigMuted,
                                                            fontSize: 9.5,
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 3,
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
                                                      fontSize: 8.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      letterSpacing: 0.4,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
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

class _BottomParameterPanel extends StatelessWidget {
  const _BottomParameterPanel({
    required this.block,
    required this.controller,
    required this.onRemove,
    this.onClose,
  });

  final _RigBlock? block;
  final ToneController controller;
  final VoidCallback? onRemove;
  final VoidCallback? onClose;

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
                    if (onClose != null)
                      IconButton(
                        tooltip: 'Close parameters',
                        onPressed: onClose,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 44,
                          height: 44,
                        ),
                        icon: const Icon(Icons.close_rounded, color: _rigMuted, size: 20),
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
