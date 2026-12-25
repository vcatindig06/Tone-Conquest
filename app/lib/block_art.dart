import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Returns a custom art widget for a rig block based on its family.
Widget blockArt({
  required String family,
  required String name,
  required Color color,
  double size = 19,
}) {
  switch (family) {
    case 'Amp':
      return AmpHeadArt(color: color, name: name, size: size);
    case 'Cab':
      return CabArt(color: color, name: name, size: size);
    case 'NAM':
      return NamArt(color: color, name: name, size: size);
    default:
      return PedalArt(color: color, name: name, size: size);
  }
}

/// Fits a rect with the given aspect ratio inside [bounds], centered.
Rect _fitRectIn(Rect bounds, double aspect) {
  if (bounds.width <= 0 || bounds.height <= 0) return Rect.zero;
  var w = bounds.width;
  var h = w / aspect;
  if (h > bounds.height) {
    h = bounds.height;
    w = h * aspect;
  }
  return Rect.fromCenter(center: bounds.center, width: w, height: h);
}

Rect _fitRect(Size size, double aspect) =>
    _fitRectIn(Offset.zero & size, aspect);

double _max(double a, double b) => a > b ? a : b;
double _min(double a, double b) => a < b ? a : b;

/// Paints a flat, matte guitar pedal in the UltraRig style: solid colored
/// body, a row of dark knobs with white pointers, a red status LED, a lighter
/// label bar, and a grey footswitch.
void _paintPedal(Canvas canvas, Rect rect, Color color, int knobs, String name) {
  final w = rect.width;
  final h = rect.height;
  if (w <= 0 || h <= 0) return;
  canvas.save();
  canvas.translate(rect.left, rect.top);

  final ink = Color.lerp(color, Colors.black, 0.30)!;
  final shade = Color.lerp(color, Colors.black, 0.10)!;
  final light = Color.lerp(color, Colors.white, 0.38)!;
  final body = RRect.fromRectAndRadius(
    Rect.fromLTWH(0, 0, w, h),
    Radius.circular(w * 0.15),
  );

  // Body: solid matte fill with a subtle bottom shade.
  canvas.drawRRect(
    body,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color, shade],
      ).createShader(Rect.fromLTWH(0, 0, w, h)),
  );
  canvas.drawRRect(
    body,
    Paint()
      ..color = ink.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _max(1.0, _min(2.0, w * 0.035)),
  );

  // Knobs: 2 to 4 dark knobs with white pointers.
  final knobY = h * 0.145;
  final knobRadius = w * 0.082;
  final left = w * 0.20;
  final right = w * 0.80;
  final knobPaint = Paint()..color = const Color(0xFF17191C);
  final pointerPaint = Paint()
    ..color = const Color(0xFFF2F2F2)
    ..strokeWidth = _max(0.9, _min(2.2, knobRadius * 0.34))
    ..strokeCap = StrokeCap.round;
  for (var i = 0; i < knobs; i++) {
    final t = knobs <= 1 ? 0.5 : i / (knobs - 1);
    final center = Offset(left + (right - left) * t, knobY);
    canvas.drawCircle(center, knobRadius, knobPaint);
    final angle = i.isEven ? -0.85 : -2.25;
    final dir = Offset(math.cos(angle), math.sin(angle));
    canvas.drawLine(
      center + dir * (knobRadius * 0.25),
      center + dir * (knobRadius * 0.85),
      pointerPaint,
    );
  }

  // Red status LED.
  canvas.drawCircle(
    Offset(w / 2, h * 0.30),
    w * 0.045,
    Paint()..color = const Color(0xFFE23B32),
  );

  // Lighter horizontal label bar that carries the effect name.
  final barRect = Rect.fromCenter(
    center: Offset(w / 2, h * 0.46),
    width: w * 0.78,
    height: h * 0.11,
  );
  final bar = RRect.fromRectAndRadius(
    barRect,
    Radius.circular(h * 0.03),
  );
  canvas.drawRRect(bar, Paint()..color = light);

  // Effect name painted on the label bar, shrunk to fit inside it.
  final label = name.trim().toUpperCase();
  if (label.isNotEmpty) {
    final maxWidth = barRect.width - w * 0.08;
    final maxHeight = barRect.height * 0.72;
    var fontSize = maxHeight;
    final textColor = Color.lerp(color, Colors.black, 0.78)!;
    TextPainter build() => TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: textColor,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          height: 1.0,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    );
    var tp = build();
    tp.layout();
    if (tp.width > maxWidth && tp.width > 0) {
      fontSize *= maxWidth / tp.width;
      tp = build();
      tp.layout();
    }
    canvas.save();
    canvas.clipRRect(bar);
    tp.paint(
      canvas,
      Offset(
        barRect.center.dx - tp.width / 2,
        barRect.center.dy - tp.height / 2,
      ),
    );
    canvas.restore();
  }

  // Grey footswitch.
  final switchCenter = Offset(w / 2, h * 0.78);
  final outer = w * 0.18;
  canvas.drawCircle(switchCenter, outer, Paint()..color = const Color(0xFFA9AEB2));
  canvas.drawCircle(
    switchCenter,
    outer * 0.78,
    Paint()..color = const Color(0xFFC9CDD0),
  );
  canvas.drawCircle(
    switchCenter,
    outer * 0.55,
    Paint()..color = const Color(0xFF9BA0A5),
  );
  canvas.drawCircle(
    switchCenter - Offset(outer * 0.08, outer * 0.10),
    outer * 0.16,
    Paint()..color = Colors.white.withValues(alpha: 0.70),
  );

  canvas.restore();
}

class PedalArt extends StatelessWidget {
  const PedalArt({
    super.key,
    required this.color,
    required this.name,
    this.size = 19,
  });

  final Color color;
  final String name;
  final double size;

  int get _knobCount {
    var sum = 0;
    for (final unit in name.codeUnits) {
      sum = (sum + unit) & 0x7fffffff;
    }
    return 2 + (sum % 3);
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size * 1.38),
      painter: _PedalArtPainter(color: color, knobs: _knobCount, name: name),
    );
  }
}

class _PedalArtPainter extends CustomPainter {
  const _PedalArtPainter({
    required this.color,
    required this.knobs,
    required this.name,
  });

  final Color color;
  final int knobs;
  final String name;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = _fitRect(size, 0.72);
    if (rect.isEmpty) return;
    _paintPedal(canvas, rect, color, knobs, name);
  }

  @override
  bool shouldRepaint(covariant _PedalArtPainter old) =>
      old.color != color || old.knobs != knobs || old.name != name;
}

void _paintAmpHead(Canvas canvas, Rect rect, Color color, {bool compact = false}) {
  final w = rect.width;
  final h = rect.height;
  if (w <= 0 || h <= 0) return;
  canvas.save();
  canvas.translate(rect.left, rect.top);

  final ink = Color.lerp(color, Colors.black, 0.38)!;
  final body = RRect.fromRectAndRadius(
    Rect.fromLTWH(0, 0, w, h),
    Radius.circular(w * 0.08),
  );
  canvas.drawRRect(
    body,
    Paint()..color = Color.lerp(color, Colors.black, 0.14)!,
  );
  canvas.drawRRect(
    body,
    Paint()
      ..color = ink.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _max(1.0, _min(2.0, w * 0.022)),
  );

  // Dark control faceplate.
  final plate = Rect.fromLTRB(w * 0.06, h * 0.11, w * 0.94, h * 0.57);
  final plateRR = RRect.fromRectAndRadius(plate, Radius.circular(w * 0.04));
  canvas.drawRRect(
    plateRR,
    Paint()..color = Color.lerp(color, Colors.black, 0.56)!,
  );

  final count = compact ? 3 : 4;
  final knobR = _min(w * 0.050, plate.height * 0.20);
  final knobPaint = Paint()..color = const Color(0xFF131518);
  final pointerPaint = Paint()
    ..color = const Color(0xFFF0F0F0)
    ..strokeWidth = _max(0.8, knobR * 0.34)
    ..strokeCap = StrokeCap.round;
  for (var i = 0; i < count; i++) {
    final center = Offset(
      plate.left + plate.width * ((i + 1) / (count + 1)),
      plate.center.dy,
    );
    canvas.drawCircle(center, knobR, knobPaint);
    canvas.drawLine(
      center,
      center + Offset(knobR * 0.65, -knobR * 0.55),
      pointerPaint,
    );
  }

  // Red power LED.
  canvas.drawCircle(
    Offset(plate.right - knobR * 0.9, plate.top + knobR * 0.85),
    knobR * 0.35,
    Paint()..color = const Color(0xFFE23B32),
  );

  // Lower grille strip.
  final grille = Rect.fromLTRB(w * 0.10, h * 0.65, w * 0.90, h * 0.88);
  final grilleRR = RRect.fromRectAndRadius(grille, Radius.circular(w * 0.03));
  canvas.drawRRect(grilleRR, Paint()..color = const Color(0xFF15191D));
  final linePaint = Paint()
    ..color = color.withValues(alpha: 0.30)
    ..strokeWidth = _max(0.8, h * 0.014);
  for (var i = 1; i < 3; i++) {
    final y = grille.top + grille.height * i / 3;
    canvas.drawLine(Offset(grille.left + w * 0.02, y), Offset(grille.right - w * 0.02, y), linePaint);
  }

  canvas.restore();
}

class AmpHeadArt extends StatelessWidget {
  const AmpHeadArt({
    super.key,
    required this.color,
    required this.name,
    this.size = 19,
  });

  final Color color;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.55, size),
      painter: _AmpHeadArtPainter(color: color),
    );
  }
}

class _AmpHeadArtPainter extends CustomPainter {
  const _AmpHeadArtPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = _fitRect(size, 1.55);
    if (rect.isEmpty) return;
    _paintAmpHead(canvas, rect, color);
  }

  @override
  bool shouldRepaint(covariant _AmpHeadArtPainter old) => old.color != color;
}

void _paintCab(Canvas canvas, Rect rect, Color color, {bool compact = false}) {
  final w = rect.width;
  final h = rect.height;
  if (w <= 0 || h <= 0) return;
  canvas.save();
  canvas.translate(rect.left, rect.top);

  final ink = Color.lerp(color, Colors.black, 0.38)!;
  final body = RRect.fromRectAndRadius(
    Rect.fromLTWH(0, 0, w, h),
    Radius.circular(w * 0.07),
  );
  canvas.drawRRect(
    body,
    Paint()..color = Color.lerp(color, Colors.black, 0.10)!,
  );
  canvas.drawRRect(
    body,
    Paint()
      ..color = ink.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _max(1.0, _min(2.0, w * 0.025)),
  );

  // Small brand strip at the top.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w / 2, h * 0.065),
        width: w * 0.28,
        height: _max(1.0, h * 0.024),
      ),
      Radius.circular(h * 0.012),
    ),
    Paint()..color = Color.lerp(color, Colors.white, 0.42)!,
  );

  // Dark grille cloth.
  final grille = Rect.fromLTRB(w * 0.10, h * 0.11, w * 0.90, h * 0.90);
  final grilleRR = RRect.fromRectAndRadius(grille, Radius.circular(w * 0.04));
  canvas.drawRRect(grilleRR, Paint()..color = const Color(0xFF14181C));

  // Two stacked speakers (2x12).
  final speakerR = _min(grille.width * 0.40, grille.height * 0.23);
  for (final slot in const [0.27, 0.73]) {
    final center = Offset(w / 2, grille.top + grille.height * slot);
    canvas.drawCircle(center, speakerR, Paint()..color = const Color(0xFF262B30));
    canvas.drawCircle(
      center,
      speakerR * 0.86,
      Paint()
        ..color = const Color(0xFF5A6268)
        ..style = PaintingStyle.stroke
        ..strokeWidth = _max(0.8, speakerR * 0.10),
    );
    canvas.drawCircle(center, speakerR * 0.64, Paint()..color = const Color(0xFF171A1D));
    canvas.drawCircle(center, speakerR * 0.22, Paint()..color = const Color(0xFF6B737A));
  }

  canvas.restore();
}

class CabArt extends StatelessWidget {
  const CabArt({
    super.key,
    required this.color,
    required this.name,
    this.size = 19,
  });

  final Color color;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.05, size * 1.25),
      painter: _CabArtPainter(color: color),
    );
  }
}

class _CabArtPainter extends CustomPainter {
  const _CabArtPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = _fitRect(size, 0.86);
    if (rect.isEmpty) return;
    _paintCab(canvas, rect, color);
  }

  @override
  bool shouldRepaint(covariant _CabArtPainter old) => old.color != color;
}

class NamArt extends StatelessWidget {
  const NamArt({
    super.key,
    required this.color,
    required this.name,
    this.size = 19,
  });

  final Color color;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.05, size * 1.40),
      painter: _NamArtPainter(color: color),
    );
  }
}

class _NamArtPainter extends CustomPainter {
  const _NamArtPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = _fitRect(size, 0.78);
    if (outer.isEmpty) return;
    final ampArea = Rect.fromLTWH(
      outer.left,
      outer.top,
      outer.width,
      outer.height * 0.42,
    );
    final cabArea = Rect.fromLTWH(
      outer.left,
      outer.top + outer.height * 0.46,
      outer.width,
      outer.height * 0.54,
    );
    final ampRect = _fitRectIn(ampArea, 1.55);
    if (!ampRect.isEmpty) _paintAmpHead(canvas, ampRect, color, compact: true);
    final cabRect = _fitRectIn(cabArea, 0.86);
    if (!cabRect.isEmpty) _paintCab(canvas, cabRect, color, compact: true);
  }

  @override
  bool shouldRepaint(covariant _NamArtPainter old) => old.color != color;
}
