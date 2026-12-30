import 'package:flutter/material.dart';

import 'ai_pedal_maker.dart';
import 'brand.dart';
import 'name_prompt_dialog.dart';
import 'presets.dart';

const Color _pageBackground = Color(0xFF0B1320);
const Color _pageCard = Color(0xFF111A26);
const Color _pageText = Color(0xFFE9EFF7);
const Color _pageMuted = Color(0xFFA7B5C7);
const Color _pageAccent = toneConquestOrange;
const Color _pageBorder = Color(0x24FFFFFF);

/// Lets the user describe a pedal in words. The AI maker creates a pedal
/// design with custom art, then applies its sound to the rig or saves it.
class AiPedalMakerPage extends StatefulWidget {
  const AiPedalMakerPage({super.key, required this.controller});

  final ToneController controller;

  @override
  State<AiPedalMakerPage> createState() => _AiPedalMakerPageState();
}

class _AiPedalMakerPageState extends State<AiPedalMakerPage> {
  final TextEditingController _promptController = TextEditingController();
  GeneratedPedal? _pedal;
  bool _creating = false;

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  void _create([String? prompt]) {
    if (prompt != null) {
      _promptController.text = prompt;
      _promptController.selection = TextSelection.collapsed(
        offset: _promptController.text.length,
      );
    }
    final text = _promptController.text.trim();
    if (text.isEmpty) {
      _notice('Type what you want in a pedal first.');
      return;
    }
    setState(() {
      _creating = true;
    });
    // A short pause shows the working state. The design itself is local and
    // deterministic, so it never needs a network request.
    Future<void>.delayed(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() {
        _pedal = AiPedalMaker.generate(text);
        _creating = false;
      });
    });
  }

  Future<void> _addToRig(GeneratedPedal pedal) async {
    final controller = widget.controller;
    if (!controller.chainLayout.contains(pedal.blockId)) {
      final added = controller.addBlockToRig(pedal.blockId);
      if (!added) {
        _notice('The rig is full. Remove a block to add this pedal.');
        return;
      }
    }
    await controller.setEnabled(pedal.blockId, true);
    controller.registerAiPedal(pedal);
    for (final entry in pedal.parameters.entries) {
      await controller.setParameter(entry.key, entry.value);
    }
    _notice('Added "${pedal.name}" to the rig.');
  }

  Future<void> _saveAsPreset(GeneratedPedal pedal) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => ToneTextPromptDialog(
        title: 'Save AI pedal preset',
        initialValue: pedal.name,
        confirmLabel: 'Save',
      ),
    );
    if (!mounted || name == null || name.trim().isEmpty) return;
    try {
      final controller = widget.controller;
      if (!controller.chainLayout.contains(pedal.blockId)) {
        final added = controller.addBlockToRig(pedal.blockId);
        if (!added) {
          _notice('The rig is full. Remove a block to save this pedal.');
          return;
        }
      }
      await controller.setEnabled(pedal.blockId, true);
      controller.registerAiPedal(pedal);
      for (final entry in pedal.parameters.entries) {
        await controller.setParameter(entry.key, entry.value);
      }
      await controller.createPreset(name.trim());
      _notice('Saved "${name.trim()}" to your presets.');
    } catch (error) {
      _notice('Could not save the pedal: $error');
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pedal = _pedal;
    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: AppBar(
        backgroundColor: _pageCard,
        foregroundColor: _pageText,
        title: const Text(
          'AI Pedal Maker',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.4),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(ToneSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, color: _pageAccent),
                      SizedBox(width: ToneSpacing.dense),
                      Expanded(
                        child: Text(
                          'Describe your pedal',
                          style: TextStyle(
                            color: _pageText,
                            fontSize: ToneTypeScale.titleEmphasis,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: ToneSpacing.tight),
                  const Text(
                    'Say what sound you want, the mood, and the style. The AI builds a pedal with its own art, then you can add it to the rig or save it as a preset.',
                    style: TextStyle(
                      color: _pageMuted,
                      fontSize: ToneTypeScale.body,
                    ),
                  ),
                  const SizedBox(height: ToneSpacing.sm),
                  TextField(
                    key: const ValueKey('ai-pedal-prompt'),
                    controller: _promptController,
                    minLines: 1,
                    maxLines: 3,
                    maxLength: 200,
                    textInputAction: TextInputAction.done,
                    style: const TextStyle(
                      color: _pageText,
                      fontSize: ToneTypeScale.body,
                    ),
                    decoration: InputDecoration(
                      hintText: 'e.g. warm analog fuzz with long sustain',
                      hintStyle: const TextStyle(color: _pageMuted),
                      counterText: '',
                      filled: true,
                      fillColor: const Color(0xFF0E1722),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(ToneRadii.control),
                        borderSide: const BorderSide(color: _pageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(ToneRadii.control),
                        borderSide: const BorderSide(color: _pageBorder),
                      ),
                    ),
                    onSubmitted: (_) => _create(),
                  ),
                  const SizedBox(height: ToneSpacing.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: const ValueKey('ai-pedal-generate'),
                      onPressed: _creating ? null : _create,
                      icon: _creating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: Text(_creating ? 'Creating…' : 'Create pedal'),
                    ),
                  ),
                  const SizedBox(height: ToneSpacing.md),
                  const Text(
                    'TRY A PROMPT',
                    style: TextStyle(
                      color: _pageMuted,
                      fontSize: ToneTypeScale.caption,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: ToneSpacing.xs),
                  Wrap(
                    spacing: ToneSpacing.xs,
                    runSpacing: ToneSpacing.xs,
                    children: [
                      for (var i = 0; i < AiPedalMaker.promptIdeas.length; i++)
                        ActionChip(
                          key: ValueKey('ai-pedal-idea-$i'),
                          label: Text(AiPedalMaker.promptIdeas[i]),
                          onPressed: _creating
                              ? null
                              : () => _create(AiPedalMaker.promptIdeas[i]),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: ToneSpacing.cardInset),
            if (pedal != null)
              _card(
                key: const ValueKey('ai-pedal-result'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: CustomPedalArt(
                        key: const ValueKey('ai-pedal-art'),
                        pedal: pedal,
                        size: 180,
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.md),
                    Text(
                      pedal.name,
                      key: const ValueKey('ai-pedal-name'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _pageText,
                        fontSize: ToneTypeScale.title,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.xxs),
                    Text(
                      pedal.description,
                      key: const ValueKey('ai-pedal-description'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _pageMuted,
                        fontSize: ToneTypeScale.bodySmall,
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.sm),
                    Text(
                      'Sound engine: ${pedal.hardwareName}',
                      key: const ValueKey('ai-pedal-engine'),
                      style: const TextStyle(
                        color: _pageMuted,
                        fontSize: ToneTypeScale.caption,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.xs),
                    Wrap(
                      spacing: ToneSpacing.xs,
                      runSpacing: ToneSpacing.xs,
                      children: [
                        OutlinedButton.icon(
                          key: const ValueKey('ai-pedal-add'),
                          onPressed: () => _addToRig(pedal),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Add to rig'),
                        ),
                        FilledButton.icon(
                          key: const ValueKey('ai-pedal-save'),
                          onPressed: () => _saveAsPreset(pedal),
                          icon: const Icon(Icons.save_alt_rounded, size: 18),
                          label: const Text('Save as preset'),
                        ),
                      ],
                    ),
                    const SizedBox(height: ToneSpacing.md),
                    const Text(
                      'PEDAL CONTROLS',
                      style: TextStyle(
                        color: _pageMuted,
                        fontSize: ToneTypeScale.caption,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.xs),
                    for (final control in pedal.controls)
                      _ControlBar(control: control),
                  ],
                ),
              )
            else
              _card(
                child: Column(
                  children: const [
                    Icon(
                      Icons.pedal_bike_rounded,
                      size: 42,
                      color: _pageMuted,
                    ),
                    SizedBox(height: ToneSpacing.sm),
                    Text(
                      'Your new pedal will appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _pageMuted,
                        fontSize: ToneTypeScale.body,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _card({Key? key, required Widget child}) {
    return Container(
      key: key,
      padding: const EdgeInsets.all(ToneSpacing.cardInset),
      decoration: BoxDecoration(
        color: _pageCard,
        borderRadius: BorderRadius.circular(ToneRadii.card),
        border: Border.all(color: _pageBorder),
      ),
      child: child,
    );
  }
}

class _ControlBar extends StatelessWidget {
  const _ControlBar({required this.control});

  final PedalControl control;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: ToneSpacing.xs),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              control.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _pageText,
                fontSize: ToneTypeScale.caption,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(ToneRadii.tiny),
              child: LinearProgressIndicator(
                value: (control.value / 100).clamp(0.0, 1.0),
                minHeight: 6,
                color: _pageAccent,
                backgroundColor: const Color(0xFF1B2838),
              ),
            ),
          ),
          SizedBox(
            width: 38,
            child: Text(
              '${control.value.round()}',
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: _pageMuted,
                fontSize: ToneTypeScale.caption,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
