import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'brand.dart';

/// Dark rotary knob with a 270-degree value arc.
///
/// Drag vertically to change the value. The [min] and [max] range can be any
/// span, and [divisions] snaps the value to discrete steps when set.
class ToneKnob extends StatefulWidget {
  const ToneKnob({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.divisions,
    this.color = const Color(0xFF4DD0E1),
    this.label = '',
    this.semanticValue,
    this.compact = false,
    this.defaultValue,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final int? divisions;
  final Color color;
  final String label;
  final String? semanticValue;
  final bool compact;

  /// Value used by a double-tap reset. When null, double-tap does nothing.
  final double? defaultValue;

  @override
  State<ToneKnob> createState() => _ToneKnobState();
}

class _ToneKnobState extends State<ToneKnob> {
  double _dragStartValue = 0;
  double _dragDelta = 0;
  DateTime? _lastTap;

  void _handleTap() {
    final reset = widget.defaultValue;
    if (reset == null) return;
    final now = DateTime.now();
    final last = _lastTap;
    if (last != null && now.difference(last) <= ToneMotion.doubleTap) {
      _lastTap = null;
      _setValue(reset);
    } else {
      _lastTap = now;
    }
  }

  double get _span => widget.max - widget.min;

  double _quantize(double value) {
    final clamped = value.clamp(widget.min, widget.max).toDouble();
    final divisions = widget.divisions;
    if (divisions == null || divisions <= 0) return clamped;
    final step = _span / divisions;
    if (step <= 0) return clamped;
    final snapped =
        ((clamped - widget.min) / step).round() * step + widget.min;
    return snapped.clamp(widget.min, widget.max).toDouble();
  }

  double get _step {
    final divisions = widget.divisions;
    if (divisions != null && divisions > 0) return _span / divisions;
    return 1.0;
  }

  void _setValue(double value) {
    final next = _quantize(value);
    if (next != widget.value) widget.onChanged(next);
  }

  String get _valueText {
    if (widget.semanticValue != null) return widget.semanticValue!;
    final value = widget.value;
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final fraction = _span <= 0
        ? 0.0
        : ((widget.value - widget.min) / _span).clamp(0.0, 1.0).toDouble();
    final knobLabel = widget.label.isEmpty ? 'Parameter' : widget.label;
    return Semantics(
      slider: true,
      label: knobLabel,
      hint: 'Drag to change. Double-tap to reset. Long-press to type a value.',
      value: _valueText,
      increasedValue: _quantize(widget.value + _step).toString(),
      decreasedValue: _quantize(widget.value - _step).toString(),
      onIncrease: () => _setValue(widget.value + _step),
      onDecrease: () => _setValue(widget.value - _step),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : ToneControlMetrics.knobSize;
          final height = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : ToneControlMetrics.knobSize;
          final inset = widget.compact
              ? ToneControlMetrics.knobCompactInset
              : ToneControlMetrics.knobInset;
          final diameter = math.max(
            ToneControlMetrics.knobMinSize,
            math.min(width, height) - inset,
          );
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (_) {
              _dragStartValue = widget.value;
              _dragDelta = 0;
            },
            onVerticalDragUpdate: (details) {
              _dragDelta += details.primaryDelta ?? details.delta.dy;
              _setValue(_dragStartValue - _dragDelta * 0.006 * _span);
            },
            onTap: widget.defaultValue == null ? null : _handleTap,
            onLongPress: () async {
              final next = await showKnobValueDialog(
                context,
                label: knobLabel,
                value: widget.value,
                min: widget.min,
                max: widget.max,
                divisions: widget.divisions,
              );
              if (next != null) _setValue(next);
            },
            child: Center(
              child: SizedBox(
                width: diameter,
                height: diameter,
                child: CustomPaint(
                  painter: _ToneKnobPainter(
                    fraction: fraction,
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

/// Formats a knob value without trailing zeros.
String formatKnobNumber(double value) => value == value.roundToDouble()
    ? value.round().toString()
    : value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');

/// Opens a dialog that lets the user type an exact knob value.
///
/// Returns the typed value, clamped to the knob range, or null on cancel.
Future<double?> showKnobValueDialog(
  BuildContext context, {
  required String label,
  required double value,
  required double min,
  required double max,
  int? divisions,
}) {
  return showDialog<double>(
    context: context,
    builder: (dialogContext) => _KnobValueDialog(
      label: label,
      value: value,
      min: min,
      max: max,
      divisions: divisions,
    ),
  );
}

class _KnobValueDialog extends StatefulWidget {
  const _KnobValueDialog({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int? divisions;

  @override
  State<_KnobValueDialog> createState() => _KnobValueDialogState();
}

class _KnobValueDialogState extends State<_KnobValueDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: formatKnobNumber(widget.value));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final raw = _controller.text.trim().replaceAll(',', '.');
    final parsed = double.tryParse(raw);
    if (parsed == null || !parsed.isFinite) {
      setState(() => _error = 'Enter a number.');
      return;
    }
    if (parsed < widget.min || parsed > widget.max) {
      setState(() => _error =
          'Enter a value from ${formatKnobNumber(widget.min)} to ${formatKnobNumber(widget.max)}.');
      return;
    }
    var next = parsed;
    final divisions = widget.divisions;
    if (divisions != null && divisions > 0) {
      final step = (widget.max - widget.min) / divisions;
      if (step > 0) {
        next = (((parsed - widget.min) / step).round() * step + widget.min)
            .clamp(widget.min, widget.max)
            .toDouble();
      }
    }
    Navigator.of(context).pop(next);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboardOpen = media.viewInsets.bottom > 0;
    final availableHeight = media.size.height - media.viewInsets.bottom;
    final compact = keyboardOpen || availableHeight < 320;
    return Dialog(
      backgroundColor: const Color(0xFF101922),
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 20,
        vertical: compact ? 6 : 16,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ToneRadii.expanded),
        side: const BorderSide(color: Color(0x24FFFFFF)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: EdgeInsets.all(compact ? 10 : 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Set ${widget.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ToneTypography.screenTitle.copyWith(
                    color: const Color(0xFFE2E8F0),
                    fontSize: compact
                        ? ToneTypeScale.label
                        : ToneTypeScale.titleEmphasis,
                    height: 1.1,
                  ),
                ),
                SizedBox(height: compact ? 6 : 12),
                TextField(
                  key: const ValueKey('knob-value-input'),
                  controller: _controller,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  style: ToneTypography.parameterValue.copyWith(
                    color: Color(0xFFE2E8F0),
                    fontSize: ToneTypeScale.label,
                  ),
                  decoration: InputDecoration(
                    labelText: widget.label,
                    errorText: _error,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                ),
                SizedBox(height: compact ? 4 : 8),
                Text(
                  'Range ${formatKnobNumber(widget.min)} to ${formatKnobNumber(widget.max)}',
                  style: ToneTypography.description.copyWith(
                    fontSize: ToneTypeScale.bodySmall,
                    color: Color(0xFF9AA7B8),
                  ),
                ),
                SizedBox(height: compact ? 6 : 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(
                          0,
                          ToneControlMetrics.minTapTarget,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: ToneSpacing.sm,
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: ToneSpacing.xs),
                    FilledButton(
                      key: const ValueKey('knob-value-set'),
                      onPressed: _submit,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(
                          0,
                          ToneControlMetrics.minTapTarget,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: ToneSpacing.md,
                        ),
                      ),
                      child: const Text('Set'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints a dark metal knob with a 270-degree illuminated value arc and
/// pointer, following the Quad Cortex parameter-editor knob design.
class _ToneKnobPainter extends CustomPainter {
  const _ToneKnobPainter({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final valueFraction = fraction.clamp(0.0, 1.0).toDouble();
    const startAngle = math.pi * 0.75;
    const sweepAngle = math.pi * 1.5;
    final bodyRadius = radius * 0.72;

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

    final arcRect = Rect.fromCircle(center: center, radius: radius - 2);
    final trackWidth = math.max(2.0, size.width * 0.055);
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
    if (valueFraction > 0.001) {
      canvas.drawArc(
        arcRect,
        startAngle,
        sweepAngle * valueFraction,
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
        sweepAngle * valueFraction,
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

    final angle = startAngle + sweepAngle * valueFraction;
    final direction = Offset(math.cos(angle), math.sin(angle));
    final pointerStart = center + direction * (bodyRadius * 0.34);
    final pointerEnd = center + direction * (bodyRadius * 0.86);
    canvas.drawLine(
      pointerStart,
      pointerEnd,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..strokeWidth = math.max(2.0, size.width * 0.052)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      pointerStart,
      pointerEnd,
      Paint()
        ..color = const Color(0xFFF8FAFC)
        ..strokeWidth = math.max(1.4, size.width * 0.034)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      center,
      math.max(1.5, bodyRadius * 0.10),
      Paint()..color = color.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(covariant _ToneKnobPainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.color != color;
}
