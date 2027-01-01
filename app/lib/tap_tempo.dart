import 'dart:async';

import 'package:flutter/material.dart';

import 'brand.dart';

/// Tap tempo control with a beat glow, like the Quad Cortex tempo switch.
///
/// The glow pulses at the set BPM as soon as the control is visible.
/// Each beat starts a short glow swell that fades between beats.
class TapTempoControl extends StatefulWidget {
  const TapTempoControl({
    super.key,
    required this.bpm,
    required this.onTap,
    required this.buttonKey,
    this.bpmKey,
    this.width = ToneControlMetrics.minTapTarget,
    this.large = false,
    this.hint = false,
  });

  final double bpm;
  final VoidCallback onTap;
  final Key buttonKey;
  final Key? bpmKey;
  final double width;
  final bool large;
  final bool hint;

  @override
  State<TapTempoControl> createState() => _TapTempoControlState();
}

class _TapTempoControlState extends State<TapTempoControl>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  Timer? _beatTimer;

  static Duration _beatDuration(double bpm) {
    final safe = bpm.isFinite && bpm > 0 ? bpm.clamp(40.0, 240.0) : 120.0;
    return Duration(milliseconds: (60000 / safe).round());
  }

  static Duration _swellDuration(Duration beat) {
    final ms = (beat.inMilliseconds * 0.45).round().clamp(90, 240);
    return Duration(milliseconds: ms);
  }

  @override
  void initState() {
    super.initState();
    final beat = _beatDuration(widget.bpm);
    _pulse = AnimationController(
      vsync: this,
      duration: _swellDuration(beat),
    )..forward(from: 0);
    _startBeat(beat);
  }

  void _startBeat(Duration beat) {
    _beatTimer?.cancel();
    _beatTimer = Timer.periodic(beat, (_) {
      if (mounted) {
        _pulse.forward(from: 0);
      }
    });
  }

  @override
  void didUpdateWidget(covariant TapTempoControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bpm != widget.bpm) {
      final beat = _beatDuration(widget.bpm);
      _pulse.duration = _swellDuration(beat);
      _startBeat(beat);
      _pulse.forward(from: 0);
    }
  }

  void _handleTap() {
    _pulse.forward(from: 0);
    widget.onTap();
  }

  @override
  void dispose() {
    _beatTimer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.large ? 14.0 : 8.0;
    return Semantics(
      button: true,
      label: 'Tap tempo, ${widget.bpm.round()} beats per minute',
      child: Tooltip(
        message: 'Tap tempo · ${widget.bpm.round()} BPM',
        excludeFromSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: widget.buttonKey,
            onTap: _handleTap,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) {
                // Peak glow on every beat, dim glow between beats.
                final wave =
                    0.25 + 0.75 * (1 - Curves.easeOut.transform(_pulse.value));
                final fill = Color.lerp(
                  const Color(0xFF172433),
                  const Color(0xFF3B2A1C),
                  wave * 0.7,
                )!;
                final content = widget.large
                    ? _largeContent(wave)
                    : _barContent(wave);
                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(
                      color: Color.lerp(
                        const Color(0xFF2A3A4A),
                        toneConquestOrange,
                        0.25 + 0.75 * wave,
                      )!.withValues(alpha: 0.55 + 0.45 * wave),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: toneConquestOrange.withValues(
                          alpha: 0.10 + 0.55 * wave,
                        ),
                        blurRadius: 4 + 14 * wave,
                        spreadRadius: 0.5 + 1.5 * wave,
                      ),
                    ],
                  ),
                  child: content,
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _barContent(double wave) {
    return SizedBox(
      width: widget.width,
      height: ToneControlMetrics.minTapTarget,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'TAP',
                  style: TextStyle(
                    color: Color(0xFFA7B5C7),
                    fontFamily: toneUiFontFamily,
                    fontSize: ToneTypeScale.caption,
                    fontWeight: FontWeight.w600,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: ToneSpacing.nano),
                Text(
                  '${widget.bpm.round()}',
                  key: widget.bpmKey,
                  style: TextStyle(
                    color: Color.lerp(
                      const Color(0xFFE2E8F0),
                      const Color(0xFFFFC08A),
                      wave,
                    ),
                    fontFamily: toneMonoFontFamily,
                    fontSize: ToneTypeScale.bodySmall,
                    fontWeight: FontWeight.w700,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _largeContent(double wave) {
    return SizedBox.expand(
      child: Padding(
        padding: const EdgeInsets.all(ToneSpacing.sm),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'TAP TEMPO',
                  style: TextStyle(
                    color: Color(0xFFA7B5C7),
                    fontFamily: toneUiFontFamily,
                    fontSize: ToneTypeScale.caption,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: ToneSpacing.xxs),
                Text(
                  '${widget.bpm.round()} BPM',
                  key: widget.bpmKey,
                  style: TextStyle(
                    color: Color.lerp(
                      const Color(0xFFF07832),
                      const Color(0xFFFFD7AD),
                      wave,
                    ),
                    fontFamily: toneMonoFontFamily,
                    fontSize: ToneTypeScale.display,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (widget.hint) ...[
                  const SizedBox(height: ToneSpacing.xxs),
                  const Text(
                    'Tap two or more times to set the tempo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFA7B5C7),
                      fontFamily: toneUiFontFamily,
                      fontSize: ToneTypeScale.caption,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
