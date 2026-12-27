import 'dart:math' as math;

import 'package:flutter/material.dart';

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

  @override
  State<ToneKnob> createState() => _ToneKnobState();
}

class _ToneKnobState extends State<ToneKnob> {
  double _dragStartValue = 0;
  double _dragDelta = 0;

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
    return Semantics(
      slider: true,
      label: widget.label.isEmpty ? 'Parameter' : widget.label,
      value: _valueText,
      increasedValue: _quantize(widget.value + _step).toString(),
      decreasedValue: _quantize(widget.value - _step).toString(),
      onIncrease: () => _setValue(widget.value + _step),
      onDecrease: () => _setValue(widget.value - _step),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width =
              constraints.hasBoundedWidth ? constraints.maxWidth : 74.0;
          final height =
              constraints.hasBoundedHeight ? constraints.maxHeight : 74.0;
          final inset = widget.compact ? 2.0 : 5.0;
          final diameter = math.max(
            26.0,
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
