import 'package:flutter/material.dart';

import 'brand.dart';
import 'name_prompt_dialog.dart';
import 'presets.dart';
import 'tone_dna.dart';

const Color _dnaBackground = Color(0xFF0B1320);
const Color _dnaCard = Color(0xFF111A26);
const Color _dnaText = Color(0xFFE9EFF7);
const Color _dnaMuted = Color(0xFFA7B5C7);
const Color _dnaAccent = toneConquestOrange;
const Color _dnaCyan = Color(0xFF4FD1C5);
const Color _dnaTrack = Color(0xFF1B2838);
const Color _dnaBorder = Color(0x24FFFFFF);

/// Shows the user's Tone DNA from saved presets, compares the current rig,
/// and suggests small variations that can be applied or saved as presets.
class ToneDnaPage extends StatefulWidget {
  const ToneDnaPage({super.key, required this.controller});

  final ToneController controller;

  @override
  State<ToneDnaPage> createState() => _ToneDnaPageState();
}

class _ToneDnaPageState extends State<ToneDnaPage> {
  List<TonePreset> _samples = const <TonePreset>[];
  bool _samplesLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadSamples();
  }

  Future<void> _loadSamples() async {
    final samples = await widget.controller.loadToneDnaSamples();
    if (!mounted) return;
    setState(() {
      _samples = samples;
      _samplesLoaded = true;
    });
  }

  Future<void> _apply(ToneDnaVariation variation) async {
    for (final entry in variation.changes.entries) {
      await widget.controller.setParameter(entry.key, entry.value);
    }
    _notice('Applied "${variation.title}" to the rig.');
  }

  Future<void> _saveAsPreset(ToneDnaVariation variation) async {
    final baseName = widget.controller.currentPresetName?.trim();
    final suggested = baseName == null || baseName.isEmpty
        ? variation.title
        : '$baseName - ${variation.title}';
    final initial = suggested.length > 80
        ? suggested.substring(0, 80)
        : suggested;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => ToneTextPromptDialog(
        title: 'Save Tone DNA preset',
        initialValue: initial,
        confirmLabel: 'Save',
      ),
    );
    if (!mounted || name == null || name.trim().isEmpty) return;
    try {
      for (final entry in variation.changes.entries) {
        await widget.controller.setParameter(entry.key, entry.value);
      }
      await widget.controller.createPreset(name.trim());
      await _loadSamples();
      _notice('Saved "$name" to your presets.');
    } catch (error) {
      _notice('Could not save the variation: $error');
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
    return Scaffold(
      backgroundColor: _dnaBackground,
      appBar: AppBar(
        backgroundColor: _dnaCard,
        foregroundColor: _dnaText,
        title: const Text(
          'Tone DNA',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.4),
        ),
      ),
      body: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final controller = widget.controller;
          final parameters = controller.captureParameterState();
          final enabled = controller.captureEnabledState();
          final chain = controller.chainLayout;
          final currentProfile = ToneDna.analyze(
            parameters: parameters,
            enabled: enabled,
            chain: chain,
          );
          final savedProfile = ToneDna.average(
            _samples.map(
              (preset) => ToneDna.analyze(
                parameters: preset.parameters,
                enabled: preset.enabled,
                chain:
                    preset.chainLayout ?? ToneController.defaultChainLayout,
              ),
            ),
          );
          final dnaProfile = savedProfile ?? currentProfile;
          final variations = ToneDna.suggest(
            current: currentProfile,
            favorite: dnaProfile,
            parameters: parameters,
            enabled: enabled,
            chain: chain,
          );

          return SingleChildScrollView(
            padding: const EdgeInsets.all(ToneSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Your tone DNA',
                        style: TextStyle(
                          color: _dnaText,
                          fontSize: ToneTypeScale.titleEmphasis,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: ToneSpacing.tight),
                      Text(
                        'Tone DNA reads your saved tones and compares them with the rig on screen.',
                        style: const TextStyle(
                          color: _dnaMuted,
                          fontSize: ToneTypeScale.body,
                        ),
                      ),
                      const SizedBox(height: ToneSpacing.sm),
                      Text(
                        dnaProfile.summary,
                        key: const ValueKey('tone-dna-summary'),
                        style: const TextStyle(
                          color: _dnaText,
                          fontSize: ToneTypeScale.body,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: ToneSpacing.md),
                      Wrap(
                        spacing: ToneSpacing.md,
                        runSpacing: ToneSpacing.xxs,
                        children: const [
                          _LegendDot(color: _dnaAccent, label: 'Saved tones'),
                          _LegendDot(color: _dnaCyan, label: 'Current rig'),
                        ],
                      ),
                      const SizedBox(height: ToneSpacing.md),
                      for (final trait in ToneDnaTrait.values)
                        _TraitBar(
                          trait: trait,
                          savedScore: dnaProfile.score(trait),
                          currentScore: currentProfile.score(trait),
                        ),
                      if (!_samplesLoaded)
                        const Padding(
                          padding: EdgeInsets.only(top: ToneSpacing.xs),
                          child: Text(
                            'Learning from your saved tones…',
                            style: TextStyle(
                              color: _dnaMuted,
                              fontSize: ToneTypeScale.caption,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: ToneSpacing.cardInset),
                const Text(
                  'Suggested variations',
                  style: TextStyle(
                    color: _dnaText,
                    fontSize: ToneTypeScale.title,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: ToneSpacing.xxs),
                const Text(
                  'Small changes based on your Tone DNA and the rig on screen.',
                  style: TextStyle(
                    color: _dnaMuted,
                    fontSize: ToneTypeScale.bodySmall,
                  ),
                ),
                const SizedBox(height: ToneSpacing.sm),
                for (var i = 0; i < variations.length; i++) ...[
                  _VariationCard(
                    index: i,
                    variation: variations[i],
                    onApply: () => _apply(variations[i]),
                    onSave: () => _saveAsPreset(variations[i]),
                  ),
                  const SizedBox(height: ToneSpacing.dense),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(ToneSpacing.cardInset),
      decoration: BoxDecoration(
        color: _dnaCard,
        borderRadius: BorderRadius.circular(ToneRadii.card),
        border: Border.all(color: _dnaBorder),
      ),
      child: child,
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: ToneSpacing.tight),
        Text(
          label,
          style: const TextStyle(
            color: _dnaMuted,
            fontSize: ToneTypeScale.caption,
          ),
        ),
      ],
    );
  }
}

class _TraitBar extends StatelessWidget {
  const _TraitBar({
    required this.trait,
    required this.savedScore,
    required this.currentScore,
  });

  final ToneDnaTrait trait;
  final int savedScore;
  final int currentScore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: ValueKey('tone-dna-trait-${trait.name}'),
      padding: const EdgeInsets.only(bottom: ToneSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  trait.label.toUpperCase(),
                  style: const TextStyle(
                    color: _dnaText,
                    fontSize: ToneTypeScale.caption,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              Text(
                '$savedScore%',
                key: ValueKey('tone-dna-favorite-${trait.name}'),
                style: const TextStyle(
                  color: _dnaAccent,
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: ToneSpacing.xs),
              Text(
                '$currentScore% now',
                key: ValueKey('tone-dna-current-${trait.name}'),
                style: const TextStyle(
                  color: _dnaCyan,
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: ToneSpacing.xxs),
          ClipRRect(
            borderRadius: BorderRadius.circular(ToneRadii.tiny),
            child: LinearProgressIndicator(
              value: savedScore / 100,
              minHeight: 8,
              color: _dnaAccent,
              backgroundColor: _dnaTrack,
            ),
          ),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(ToneRadii.tiny),
            child: LinearProgressIndicator(
              value: currentScore / 100,
              minHeight: 5,
              color: _dnaCyan,
              backgroundColor: _dnaTrack,
            ),
          ),
        ],
      ),
    );
  }
}

class _VariationCard extends StatelessWidget {
  const _VariationCard({
    required this.index,
    required this.variation,
    required this.onApply,
    required this.onSave,
  });

  final int index;
  final ToneDnaVariation variation;
  final VoidCallback onApply;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('tone-dna-variation-$index'),
      padding: const EdgeInsets.all(ToneSpacing.cardInset),
      decoration: BoxDecoration(
        color: _dnaCard,
        borderRadius: BorderRadius.circular(ToneRadii.card),
        border: Border.all(color: _dnaBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            variation.title,
            style: const TextStyle(
              color: _dnaText,
              fontSize: ToneTypeScale.titleSmall,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: ToneSpacing.xxs),
          Text(
            variation.description,
            style: const TextStyle(
              color: _dnaMuted,
              fontSize: ToneTypeScale.bodySmall,
            ),
          ),
          const SizedBox(height: ToneSpacing.xs),
          Wrap(
            spacing: ToneSpacing.xs,
            runSpacing: ToneSpacing.xs,
            children: [
              OutlinedButton.icon(
                key: ValueKey('tone-dna-apply-$index'),
                onPressed: onApply,
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('Apply'),
              ),
              FilledButton.icon(
                key: ValueKey('tone-dna-save-$index'),
                onPressed: onSave,
                icon: const Icon(Icons.save_alt_rounded, size: 18),
                label: const Text('Save as preset'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
