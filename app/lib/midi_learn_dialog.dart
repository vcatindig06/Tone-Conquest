import 'package:flutter/material.dart';

import 'brand.dart';
import 'midi.dart';
import 'presets.dart';
import 'rig_workspace.dart';

/// Settings dialog that maps a MIDI CC knob or fader to a rig parameter.
///
/// The user picks a parameter, starts learn, then moves a control on the MIDI
/// device. The next non-reserved CC is saved for that parameter.
class MidiLearnDialog extends StatefulWidget {
  const MidiLearnDialog({super.key, required this.controller});

  final ToneController controller;

  @override
  State<MidiLearnDialog> createState() => _MidiLearnDialogState();
}

class _MidiLearnDialogState extends State<MidiLearnDialog> {
  static const Color _panel = Color(0xFF0B111A);
  static const Color _card = Color(0xFF172433);
  static const Color _text = Color(0xFFE2E8F0);
  static const Color _muted = Color(0xFFA7B5C7);
  static const Color _accent = toneConquestOrange;

  late final List<ToneParameterChoice> _choices = toneRigParameterChoices();
  int? _selectedParamId;
  bool _learning = false;
  String? _status;
  int? _incomingCc;
  int? _incomingValue;

  @override
  void initState() {
    super.initState();
    widget.controller.midi.addMessageListener(_onMidiMessage);
  }

  @override
  void dispose() {
    widget.controller.midi.removeMessageListener(_onMidiMessage);
    super.dispose();
  }

  ToneParameterChoice? _choiceFor(int? id) {
    if (id == null) return null;
    for (final choice in _choices) {
      if (choice.id == id) return choice;
    }
    return null;
  }

  Future<void> _onMidiMessage(MidiCommand command) async {
    if (!mounted || !_learning) return;
    if (command.type != MidiCommandType.controlChange) return;
    final cc = command.controller;
    if (cc == null) return;
    setState(() {
      _incomingCc = cc;
      _incomingValue = command.value;
    });
    if (ToneController.isReservedMidiCc(cc)) {
      setState(() {
        _status = 'CC $cc is used by the app map. Move another control.';
      });
      return;
    }
    final paramId = _selectedParamId;
    if (paramId == null) return;
    await widget.controller.mapMidiCc(cc, paramId);
    if (!mounted) return;
    final choice = _choiceFor(paramId);
    setState(() {
      _learning = false;
      _status =
          'Mapped CC $cc to ${choice?.displayLabel ?? 'parameter $paramId'}.';
    });
  }

  void _cancelLearn() {
    if (!_learning) return;
    setState(() {
      _learning = false;
      _status = 'Learn cancelled. Waiting stopped.';
    });
  }

  Future<void> _pickParameter() async {
    final picked = await showDialog<int>(
      context: context,
      builder: (_) => _ParameterPickerDialog(choices: _choices),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _selectedParamId = picked;
      _learning = false;
      _status = null;
    });
  }

  void _toggleLearn() {
    if (_learning) {
      setState(() {
        _learning = false;
        _status = 'Learn stopped.';
      });
      return;
    }
    if (_selectedParamId == null) return;
    setState(() {
      _learning = true;
      _incomingCc = null;
      _incomingValue = null;
      _status = 'Move a knob or fader on your MIDI controller now.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(ToneSpacing.sm),
      child: Container(
        key: const ValueKey('midi-learn-dialog'),
        width: 560,
        constraints: BoxConstraints(maxHeight: screen.height * 0.92),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(ToneRadii.expanded),
          border: Border.all(color: const Color(0x24FFFFFF)),
        ),
        child: AnimatedBuilder(
          animation: Listenable.merge([widget.controller, widget.controller.midi]),
          builder: (context, _) {
            final mappings = widget.controller.midiLearnMap.entries.toList()
              ..sort((a, b) => a.key.compareTo(b.key));
            final selected = _choiceFor(_selectedParamId);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Row(
                    children: [
                      const Icon(Icons.tune_rounded, color: _accent),
                      const SizedBox(width: ToneSpacing.xs),
                      const Expanded(
                        child: Text(
                          'MIDI Learn',
                          style: TextStyle(
                            color: _text,
                            fontSize: ToneTypeScale.titleEmphasis,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('midi-learn-close'),
                        tooltip: 'Close MIDI Learn',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, color: _muted),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0x1AFFFFFF)),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          '1. Pick a parameter.  2. Start learn.  3. Move a knob or fader on your MIDI controller.',
                          style: TextStyle(color: _muted, fontSize: ToneTypeScale.bodySmall),
                        ),
                        const SizedBox(height: ToneSpacing.sm),
                        Material(
                          color: _card,
                          borderRadius: BorderRadius.circular(ToneRadii.control),
                          child: InkWell(
                            key: const ValueKey('midi-learn-parameter'),
                            borderRadius: BorderRadius.circular(ToneRadii.control),
                            onTap: _pickParameter,
                            child: Container(
                              height: ToneControlMetrics.minTapTarget,
                              padding: const EdgeInsets.symmetric(
                                horizontal: ToneSpacing.sm,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(ToneRadii.control),
                                border: Border.all(color: const Color(0x24FFFFFF)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      selected?.displayLabel ?? 'Choose a parameter',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: selected == null ? _muted : _text,
                                        fontSize: ToneTypeScale.bodySmall,
                                        fontWeight:
                                            selected == null ? FontWeight.w500 : FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.search_rounded,
                                    color: _muted,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: ToneSpacing.sm),
                        Wrap(
                          spacing: ToneSpacing.xs,
                          runSpacing: ToneSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FilledButton.icon(
                              key: const ValueKey('midi-learn-start'),
                              onPressed: _selectedParamId == null || _learning
                                  ? null
                                  : _toggleLearn,
                              icon: Icon(
                                _learning
                                    ? Icons.sensors_rounded
                                    : Icons.play_arrow_rounded,
                                size: 18,
                              ),
                              label: Text(
                                _learning
                                    ? 'Waiting for control…'
                                    : 'Start learn',
                              ),
                            ),
                            if (_learning)
                              OutlinedButton.icon(
                                key: const ValueKey('midi-learn-cancel'),
                                onPressed: _cancelLearn,
                                icon: const Icon(Icons.stop_rounded, size: 18),
                                label: const Text('Cancel'),
                              ),
                            if (mappings.isNotEmpty)
                              TextButton(
                                key: const ValueKey('midi-learn-clear-all'),
                                onPressed: _learning
                                    ? null
                                    : () => widget.controller.clearMidiLearnMap(),
                                child: const Text('Clear all'),
                              ),
                          ],
                        ),
                        if (selected != null) ...[
                          const SizedBox(height: ToneSpacing.xs),
                          Text(
                            'Selected: ${selected.displayLabel}',
                            key: const ValueKey('midi-learn-selected'),
                            style: const TextStyle(
                              color: _muted,
                              fontSize: ToneTypeScale.caption,
                            ),
                          ),
                        ],
                        if (_incomingCc != null && _incomingValue != null) ...[
                          const SizedBox(height: ToneSpacing.xs),
                          Container(
                            key: const ValueKey('midi-learn-incoming'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: ToneSpacing.xs,
                              vertical: ToneSpacing.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: _card,
                              borderRadius: BorderRadius.circular(ToneRadii.tiny),
                              border: Border.all(color: const Color(0x24FFFFFF)),
                            ),
                            child: Text(
                              'Incoming: CC $_incomingCc · value $_incomingValue',
                              style: const TextStyle(
                                color: _accent,
                                fontSize: ToneTypeScale.bodySmall,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                        if (_status != null) ...[
                          const SizedBox(height: ToneSpacing.xs),
                          Text(
                            _status!,
                            key: const ValueKey('midi-learn-status'),
                            style: TextStyle(
                              color: _learning ? _accent : _text,
                              fontSize: ToneTypeScale.bodySmall,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                        const SizedBox(height: ToneSpacing.md),
                        const Text(
                          'MAPPED CONTROLS',
                          style: TextStyle(
                            color: _muted,
                            fontSize: ToneTypeScale.caption,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: ToneSpacing.xs),
                        if (mappings.isEmpty)
                          const Text(
                            'No MIDI controls mapped yet.',
                            style: TextStyle(color: _muted, fontSize: ToneTypeScale.caption),
                          )
                        else
                          for (final entry in mappings)
                            ListTile(
                              key: ValueKey('midi-mapping-${entry.key}'),
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: ToneSpacing.xs,
                                  vertical: ToneSpacing.xxs,
                                ),
                                decoration: BoxDecoration(
                                  color: _accent.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(ToneRadii.tiny),
                                ),
                                child: Text(
                                  'CC ${entry.key}',
                                  style: const TextStyle(
                                    color: _accent,
                                    fontSize: ToneTypeScale.caption,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              title: Text(
                                _choiceFor(entry.value)?.displayLabel ??
                                    'Parameter ${entry.value}',
                                style: const TextStyle(color: _text),
                              ),
                              trailing: IconButton(
                                key: ValueKey('midi-unmap-${entry.key}'),
                                tooltip: 'Remove mapping',
                                onPressed: () =>
                                    widget.controller.removeMidiCc(entry.key),
                                icon: const Icon(Icons.delete_outline_rounded, color: _muted),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ParameterPickerDialog extends StatefulWidget {
  const _ParameterPickerDialog({required this.choices});

  final List<ToneParameterChoice> choices;

  @override
  State<_ParameterPickerDialog> createState() => _ParameterPickerDialogState();
}

class _ParameterPickerDialogState extends State<_ParameterPickerDialog> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.choices
        : widget.choices
            .where((choice) => choice.displayLabel.toLowerCase().contains(query))
            .toList(growable: false);
    return Dialog(
      backgroundColor: const Color(0xFF0B111A),
      insetPadding: const EdgeInsets.all(ToneSpacing.sm),
      child: Container(
        key: const ValueKey('midi-learn-parameter-dialog'),
        width: 460,
        constraints: const BoxConstraints(maxHeight: 460),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Pick a parameter',
                    style: TextStyle(
                      color: Color(0xFFE2E8F0),
                      fontSize: ToneTypeScale.title,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close parameter list',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFFA7B5C7)),
                ),
              ],
            ),
            const SizedBox(height: ToneSpacing.xs),
            TextField(
              key: const ValueKey('midi-learn-search'),
              controller: _search,
              autofocus: true,
              onChanged: (value) => setState(() => _query = value),
              style: const TextStyle(color: Color(0xFFE2E8F0)),
              decoration: const InputDecoration(
                hintText: 'Search parameter, effect or category',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
            ),
            const SizedBox(height: ToneSpacing.xs),
            Flexible(
              child: filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(ToneSpacing.md),
                      child: Text(
                        'No matching parameter.',
                        style: TextStyle(color: Color(0xFFA7B5C7)),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final choice = filtered[index];
                        return ListTile(
                          key: ValueKey('midi-learn-param-${choice.id}'),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            choice.label,
                            style: const TextStyle(
                              color: Color(0xFFE2E8F0),
                              fontSize: ToneTypeScale.bodySmall,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            '${choice.family} · ${choice.blockName}',
                            style: const TextStyle(
                              color: Color(0xFFA7B5C7),
                              fontSize: ToneTypeScale.caption,
                            ),
                          ),
                          onTap: () => Navigator.of(context).pop(choice.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
