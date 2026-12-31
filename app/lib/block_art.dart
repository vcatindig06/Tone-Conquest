import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Returns the primary artwork color for a rig block, based on the reference
/// design table, falling back to the block's routing color when unknown.
Color blockArtColor({
  required String family,
  required String model,
  required String name,
  required Color fallback,
}) {
  final key = '$model $name'.toLowerCase();
  switch (family) {
    case 'Amp':
      return _ampSpec(key, fallback).body;
    case 'Cab':
      return _cabSpec(key, fallback).body;
    case 'NAM':
      return const Color(0xFF2AB3A6);
    case 'Routing':
      return fallback;
    default:
      return _pedalSpec(key, fallback).body;
  }
}

/// Returns a custom art widget for a rig block based on its family and model.
Widget blockArt({
  required String family,
  required String name,
  required Color color,
  double size = 19,
  String model = '',
}) {
  final resolved = blockArtColor(
    family: family,
    model: model,
    name: name,
    fallback: color,
  );
  switch (family) {
    case 'Amp':
      return AmpHeadArt(color: resolved, name: name, size: size, model: model);
    case 'Cab':
      return CabArt(color: resolved, name: name, size: size, model: model);
    case 'NAM':
      return NamArt(color: resolved, name: name, size: size, model: model);
    default:
      return PedalArt(color: resolved, name: name, size: size, model: model);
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

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

class _PedalSpec {
  const _PedalSpec({
    required this.body,
    this.label = const Color(0xFFFFFFFF),
    this.bar,
    this.knob = const Color(0xFF17191C),
    this.pointer = const Color(0xFFF2F2F2),
    this.led = const Color(0xFFE23B32),
    this.hardware = const Color(0xFFA9AEB2),
    this.knobs,
    this.metal = false,
    this.display = false,
    this.bigKnob = false,
    this.whammy = false,
    this.stars = false,
  });

  final Color body;
  final Color label;
  final Color? bar;
  final Color knob;
  final Color pointer;
  final Color led;
  final Color hardware;
  final int? knobs;
  final bool metal;
  final bool display;
  final bool bigKnob;
  final bool whammy;
  final bool stars;
}

_PedalSpec _pedalSpec(String key, Color fallback) {
  bool has(String s) => key.contains(s);

  // Dynamics.
  if (has('diamond')) {
    return const _PedalSpec(
      body: Color(0xFFBFC4C7),
      label: Color(0xFF1F3B2D),
      bar: Color(0xFFF2F2F0),
      metal: true,
      knobs: 2,
      led: Color(0xFF2E8B57),
      hardware: const Color(0xFF8E959A),
    );
  }
  if (has('dyna comp')) {
    return const _PedalSpec(
      body: Color(0xFFD9272E),
      knobs: 2,
      led: Color(0xFFF2F2F2),
    );
  }
  if (has('empress') && has('comp')) {
    return const _PedalSpec(
      body: Color(0xFFE8E5DC),
      label: Color(0xFF1B1B1B),
      bar: Color(0xFFD6D2C7),
      knobs: 3,
      knob: const Color(0xFF1B1B1B),
    );
  }
  if (has('m76')) {
    return const _PedalSpec(
      body: Color(0xFF393C40),
      label: Color(0xFFF2E9B8),
      bar: Color(0xFF202326),
      knobs: 4,
      led: Color(0xFFF4D21C),
      display: true,
    );
  }
  if (has('pc-2a')) {
    return const _PedalSpec(
      body: Color(0xFFB8BDC0),
      label: Color(0xFF2A2D30),
      bar: Color(0xFFE8E1CF),
      knobs: 3,
      metal: true,
      knob: const Color(0xFF2A2D30),
    );
  }
  if (has('atlas')) {
    return const _PedalSpec(
      body: Color(0xFF202326),
      label: Color(0xFFEAF6FF),
      bar: Color(0xFF14364A),
      knobs: 4,
      led: Color(0xFF35C8FF),
      display: true,
    );
  }
  if (has('decimator')) {
    return const _PedalSpec(
      body: Color(0xFF25272A),
      label: Color(0xFFF0F0F0),
      bar: Color(0xFF3B4045),
      knobs: 2,
      knob: const Color(0xFFB9C0C6),
      pointer: const Color(0xFF17191C),
    );
  }
  if (has('ns-2') || has('noise suppressor')) {
    return const _PedalSpec(
      body: Color(0xFFE6E3D9),
      label: Color(0xFF2C6DB5),
      bar: const Color(0xFFC7D7EC),
      knobs: 2,
    );
  }
  if (has('sentry')) {
    return const _PedalSpec(
      body: Color(0xFFE6E7E5),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFD2E0F2),
      knobs: 2,
      led: const Color(0xFF2C6DB5),
    );
  }
  if (has('zuul')) {
    return const _PedalSpec(
      body: Color(0xFF17191B),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFF2C3034),
      knobs: 1,
      knob: const Color(0xFFB9C0C6),
      pointer: const Color(0xFF17191C),
      led: const Color(0xFFE6E6E6),
    );
  }

  // EQ.
  if (has('eq2')) {
    return const _PedalSpec(
      body: Color(0xFF202326),
      label: Color(0xFFEAF6FF),
      bar: Color(0xFF14364A),
      knobs: 4,
      led: Color(0xFF35C8FF),
      display: true,
    );
  }
  if (has('m-eq')) {
    return const _PedalSpec(
      body: Color(0xFF218B9B),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFFBFD9DD),
      knobs: 4,
      knob: const Color(0xFFC2C8CC),
      pointer: const Color(0xFF218B9B),
      led: const Color(0xFFE23B32),
      metal: true,
    );
  }
  if (has('enieqma')) {
    return const _PedalSpec(
      body: Color(0xFF202326),
      label: Color(0xFFF2F2F2),
      bar: const Color(0xFF2F4A63),
      knobs: 3,
      led: const Color(0xFF35C8FF),
      display: true,
    );
  }
  if (has('eqdeluxe') || has('eqdlx')) {
    return const _PedalSpec(
      body: Color(0xFFBFC4C7),
      label: Color(0xFF1F3B63),
      bar: const Color(0xFFE9EEF2),
      knobs: 5,
      metal: true,
      led: const Color(0xFF2C6DB5),
    );
  }

  // Drive.
  if (has('ts808') || has('tube screamer')) {
    return const _PedalSpec(
      body: Color(0xFF72A98B),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFFCDE3D4),
      knobs: 3,
    );
  }
  if (has('klon')) {
    return const _PedalSpec(
      body: Color(0xFFC49A42),
      label: Color(0xFF2B1E0E),
      bar: const Color(0xFFE6D3A3),
      knobs: 3,
      knob: const Color(0xFF17191C),
      metal: true,
    );
  }
  if (has('timmy')) {
    return const _PedalSpec(
      body: Color(0xFFE8E5DC),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFF2D4D0),
      knobs: 3,
      knob: const Color(0xFF1B1B1B),
      led: const Color(0xFFD9272E),
    );
  }
  if (has('rat')) {
    return const _PedalSpec(
      body: Color(0xFF242424),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFF3A2020),
      knobs: 3,
      led: const Color(0xFFD9272E),
    );
  }
  if (has('big muff')) {
    return const _PedalSpec(
      body: Color(0xFFE6E1D5),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFD9544A),
      knobs: 3,
      knob: const Color(0xFF1B1B1B),
    );
  }
  if (has('rc booster')) {
    return const _PedalSpec(
      body: Color(0xFFB8BDC0),
      label: Color(0xFF1F4FA8),
      bar: const Color(0xFFE3ECF7),
      knobs: 4,
      metal: true,
    );
  }
  if (has('fuzz face')) {
    return const _PedalSpec(
      body: Color(0xFFC0392B),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFFE8C3B8),
      knobs: 2,
    );
  }

  // Reverb.
  if (has('bigsky hall')) {
    return const _PedalSpec(
      body: Color(0xFF243C68),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFFA7B8D6),
      knobs: 4,
      metal: true,
    );
  }
  if (has('empress') && has('reverb')) {
    return const _PedalSpec(
      body: Color(0xFFE8E5DC),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFD6D2C7),
      knobs: 4,
      knob: const Color(0xFF1B1B1B),
      metal: true,
    );
  }
  if (has('frv-1') || has('fender reverb')) {
    return const _PedalSpec(
      body: Color(0xFFE4D8BD),
      label: Color(0xFF5A3A1E),
      bar: const Color(0xFFF0E6CF),
      knobs: 3,
      knob: const Color(0xFF3B2A1A),
    );
  }
  if (has('astral')) {
    return const _PedalSpec(
      body: Color(0xFF49326D),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFF7A58B0),
      knobs: 5,
      led: const Color(0xFFF2A6D8),
      stars: true,
    );
  }
  if (has('cloudburst')) {
    return const _PedalSpec(
      body: Color(0xFF293C61),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFFA7B8D6),
      knobs: 2,
      metal: true,
    );
  }
  if (has('bigsky bloom')) {
    return const _PedalSpec(
      body: Color(0xFF243C68),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFFA7B8D6),
      knobs: 5,
      metal: true,
    );
  }

  // Delay.
  if (has('dd-8')) {
    return const _PedalSpec(
      body: Color(0xFFE6E3DA),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFB9C7D6),
      knobs: 3,
      led: const Color(0xFFD9272E),
    );
  }
  if (has('carbon copy')) {
    return const _PedalSpec(
      body: Color(0xFF24563D),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFF8FC4A4),
      knobs: 3,
    );
  }
  if (has('space echo')) {
    return const _PedalSpec(
      body: Color(0xFFBFC3C5),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFE0A060),
      knobs: 4,
      knob: const Color(0xFF141414),
      metal: true,
    );
  }
  if (has('giga delay') || has('dd-20')) {
    return const _PedalSpec(
      body: Color(0xFFAEB4B8),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFA9D0EA),
      knobs: 4,
      led: const Color(0xFF35C8FF),
      display: true,
      metal: true,
    );
  }
  if (has('belle epoch')) {
    return const _PedalSpec(
      body: Color(0xFFE6D6B8),
      label: Color(0xFF5A3A1E),
      bar: const Color(0xFFE0A060),
      knobs: 3,
      knob: const Color(0xFF3B2A1A),
    );
  }

  // Modulation.
  if (has('ce-2') || has('chorus')) {
    return const _PedalSpec(
      body: Color(0xFF3978A7),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFFA9C6DB),
      knobs: 2,
    );
  }
  if (has('mistress')) {
    return const _PedalSpec(
      body: Color(0xFFAEB5B8),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFE0C9C9),
      knobs: 3,
      metal: true,
      led: const Color(0xFFD9272E),
    );
  }
  if (has('phase 90')) {
    return const _PedalSpec(
      body: Color(0xFFE56D24),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFFF4C9A9),
      knobs: 1,
      bigKnob: true,
    );
  }
  if (has('tremulator')) {
    return const _PedalSpec(
      body: Color(0xFFD9D0B9),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFC8D9C2),
      knobs: 2,
      knob: const Color(0xFF1B1B1B),
      led: const Color(0xFF2E8B57),
    );
  }
  if (has('vb-2')) {
    return const _PedalSpec(
      body: Color(0xFF477BAA),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFFA9C6DB),
      knobs: 2,
    );
  }
  if (has('m68') || has('uni-vibe')) {
    return const _PedalSpec(
      body: Color(0xFF2E8B57),
      label: Color(0xFFFFFFFF),
      bar: Color(0xFF1F6B45),
      knobs: 4,
      led: Color(0xFFF2F2F2),
    );
  }
  if (has('dimension')) {
    return const _PedalSpec(
      body: Color(0xFF2C6DB5),
      label: Color(0xFFFFFFFF),
      bar: Color(0xFF1F5A96),
      knobs: 4,
    );
  }
  if (has('rotary')) {
    return const _PedalSpec(
      body: Color(0xFF2C6DB5),
      label: Color(0xFFFFFFFF),
      bar: Color(0xFF1F5A96),
      knobs: 4,
      led: Color(0xFFE23B32),
    );
  }

  // Pitch.
  if (has('oc-2')) {
    return const _PedalSpec(
      body: Color(0xFFD8B43D),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFF2E3AE),
      knobs: 2,
      knob: const Color(0xFF1B1B1B),
      led: const Color(0xFFD9272E),
    );
  }
  if (has('ps-6')) {
    return const _PedalSpec(
      body: Color(0xFFE6E3DA),
      label: Color(0xFF1B1B1B),
      bar: const Color(0xFFB9C7D6),
      knobs: 3,
      led: const Color(0xFF2C6DB5),
    );
  }
  if (has('whammy')) {
    return const _PedalSpec(
      body: Color(0xFFD52B32),
      label: Color(0xFFFFFFFF),
      bar: const Color(0xFF2A2A2A),
      knobs: 1,
      whammy: true,
    );
  }

  // Additional FX colors.
  if (has('cry baby')) {
    return const _PedalSpec(body: Color(0xFF17191B), label: Color(0xFFFFFFFF), bar: Color(0xFF2C3034), knobs: 1, led: Color(0xFFE23B32));
  }
  if (has('aw-3') || has('auto wah')) {
    return const _PedalSpec(body: Color(0xFF2C6DB5), label: Color(0xFFFFFFFF), bar: Color(0xFF1F5A96), knobs: 5);
  }
  if (has('q-tron')) {
    return const _PedalSpec(body: Color(0xFF2E8B57), label: Color(0xFFFFFFFF), bar: Color(0xFF1F6B45), knobs: 4, led: Color(0xFFF2F2F2));
  }
  if (has('attack decay')) {
    return const _PedalSpec(body: Color(0xFFE8E5DC), label: Color(0xFF1B1B1B), bar: Color(0xFFD6D2C7), knobs: 4);
  }
  if (has('blues driver')) {
    return const _PedalSpec(body: Color(0xFF2C6DB5), label: Color(0xFFFFFFFF), bar: Color(0xFF1F5A96), knobs: 3);
  }
  if (has('bluesbreaker')) {
    return const _PedalSpec(body: Color(0xFFBFD9DD), label: Color(0xFF1B3B63), bar: Color(0xFFE9EEF2), knobs: 3, metal: true);
  }
  if (has('ocd')) {
    return const _PedalSpec(body: Color(0xFFD9A441), label: Color(0xFF1B1B1B), bar: Color(0xFFB8842A), knobs: 4);
  }
  if (has('ds-1') || has('classic distortion')) {
    return const _PedalSpec(body: Color(0xFFD95A1E), label: Color(0xFFFFFFFF), bar: Color(0xFFB84A18), knobs: 3);
  }
  if (has('be-od') || has('amp-in-a-box')) {
    return const _PedalSpec(body: Color(0xFF17191B), label: Color(0xFFFFFFFF), bar: Color(0xFF2C3034), knobs: 4, led: Color(0xFFE23B32));
  }
  if (has('fuzz factory')) {
    return const _PedalSpec(body: Color(0xFF7B3FA0), label: Color(0xFFFFFFFF), bar: Color(0xFF5E2F7D), knobs: 5, led: Color(0xFFE23B32));
  }
  if (has('uni-vibe')) {
    return const _PedalSpec(body: Color(0xFF2E8B57), label: Color(0xFFFFFFFF), bar: Color(0xFF1F6B45), knobs: 4, led: Color(0xFFF2F2F2));
  }
  if (has('dimension')) {
    return const _PedalSpec(body: Color(0xFF2C6DB5), label: Color(0xFFFFFFFF), bar: Color(0xFF1F5A96), knobs: 4);
  }
  if (has('rotary')) {
    return const _PedalSpec(body: Color(0xFF2C6DB5), label: Color(0xFFFFFFFF), bar: Color(0xFF1F5A96), knobs: 4, led: Color(0xFFE23B32));
  }
  if (has('mod 11') || has('harmonic tremolo')) {
    return const _PedalSpec(body: Color(0xFFE8E5DC), label: Color(0xFF1B1B1B), bar: Color(0xFFD6D2C7), knobs: 3);
  }
  if (has('drop')) {
    return const _PedalSpec(body: Color(0xFF17191B), label: Color(0xFFFFFFFF), bar: Color(0xFF2C3034), knobs: 2, led: Color(0xFFE23B32));
  }
  if (has('pog')) {
    return const _PedalSpec(body: Color(0xFF2E8B57), label: Color(0xFFFFFFFF), bar: Color(0xFF1F6B45), knobs: 4, led: Color(0xFFF2F2F2));
  }
  if (has('grand canyon')) {
    return const _PedalSpec(body: Color(0xFF17191B), label: Color(0xFFFFFFFF), bar: Color(0xFF2C3034), knobs: 4, led: Color(0xFFE23B32));
  }
  if (has('particle')) {
    return const _PedalSpec(body: Color(0xFFD9272E), label: Color(0xFFFFFFFF), bar: Color(0xFFB81F26), knobs: 4, led: Color(0xFFF2F2F2));
  }
  if (has('rv-6') || has('room reverb')) {
    return const _PedalSpec(body: Color(0xFF2C6DB5), label: Color(0xFFFFFFFF), bar: Color(0xFF1F5A96), knobs: 3);
  }
  if (has('ventris')) {
    return const _PedalSpec(body: Color(0xFF2C6DB5), label: Color(0xFFFFFFFF), bar: Color(0xFF1F5A96), knobs: 4, led: Color(0xFF35C8FF));
  }
  if (has('context')) {
    return const _PedalSpec(body: Color(0xFFD9272E), label: Color(0xFFFFFFFF), bar: Color(0xFFB81F26), knobs: 4, led: Color(0xFFF2F2F2));
  }
  if (has('freeze')) {
    return const _PedalSpec(body: Color(0xFFE8E5DC), label: Color(0xFF1B1B1B), bar: Color(0xFFD6D2C7), knobs: 2);
  }

  return _PedalSpec(body: fallback);
}

/// Paints a guitar pedal with the reference colors and hardware details.
void _paintPedal(
  Canvas canvas,
  Rect rect,
  _PedalSpec spec,
  int nameKnobs,
) {
  final w = rect.width;
  final h = rect.height;
  if (w <= 0 || h <= 0) return;
  canvas.save();
  canvas.translate(rect.left, rect.top);

  final color = spec.body;
  final ink = _mix(color, Colors.black, 0.30);
  final shade = _mix(color, Colors.black, 0.12);
  final body = RRect.fromRectAndRadius(
    Rect.fromLTWH(0, 0, w, h),
    Radius.circular(w * 0.15),
  );

  canvas.drawRRect(
    body,
    Paint()
      ..shader = LinearGradient(
        begin: spec.metal ? Alignment.topLeft : Alignment.topCenter,
        end: spec.metal ? Alignment.bottomRight : Alignment.bottomCenter,
        colors: spec.metal
            ? [_mix(color, Colors.white, 0.34), color, shade]
            : [color, shade],
      ).createShader(Rect.fromLTWH(0, 0, w, h)),
  );
  if (spec.metal) {
    final brush = Paint()
      ..color = Colors.white.withValues(alpha: 0.10)
      ..strokeWidth = _max(0.6, h * 0.006);
    for (var i = 1; i < 6; i++) {
      final y = h * i / 7;
      canvas.drawLine(Offset(w * 0.08, y), Offset(w * 0.92, y - h * 0.01), brush);
    }
  }
  canvas.drawRRect(
    body,
    Paint()
      ..color = ink.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _max(1.0, _min(2.0, w * 0.035)),
  );

  final count = spec.knobs ?? nameKnobs;
  final knobY = h * 0.15;
  final knobRadius = w * (spec.bigKnob ? 0.13 : 0.082);
  final knobPaint = Paint()..color = spec.knob;
  final pointerPaint = Paint()
    ..color = spec.pointer
    ..strokeWidth = _max(0.9, _min(2.2, knobRadius * 0.34))
    ..strokeCap = StrokeCap.round;
  final left = w * 0.20;
  final right = w * 0.80;
  for (var i = 0; i < count; i++) {
    final t = count <= 1 ? 0.5 : i / (count - 1);
    final center = Offset(left + (right - left) * t, knobY);
    canvas.drawCircle(center, knobRadius, knobPaint);
    canvas.drawCircle(
      center,
      knobRadius,
      Paint()
        ..color = ink.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = _max(0.6, knobRadius * 0.16),
    );
    final angle = i.isEven ? -0.85 : -2.25;
    final dir = Offset(math.cos(angle), math.sin(angle));
    canvas.drawLine(
      center + dir * (knobRadius * 0.25),
      center + dir * (knobRadius * 0.85),
      pointerPaint,
    );
  }

  // Status LED.
  canvas.drawCircle(
    Offset(w / 2, h * 0.285),
    w * 0.045,
    Paint()..color = spec.led,
  );

  if (spec.display) {
    final screen = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w / 2, h * 0.36),
        width: w * 0.62,
        height: h * 0.10,
      ),
      Radius.circular(h * 0.02),
    );
    canvas.drawRRect(screen, Paint()..color = const Color(0xFF07131C));
    final glow = Paint()
      ..color = spec.led.withValues(alpha: 0.85)
      ..strokeWidth = _max(0.7, h * 0.015)
      ..strokeCap = StrokeCap.round;
    final sy = screen.outerRect.center.dy;
    canvas.drawLine(
      Offset(screen.outerRect.left + w * 0.08, sy),
      Offset(screen.outerRect.left + w * 0.28, sy),
      glow,
    );
    canvas.drawLine(
      Offset(screen.outerRect.left + w * 0.34, sy),
      Offset(screen.outerRect.right - w * 0.16, sy),
      glow..color = spec.led.withValues(alpha: 0.45),
    );
  }

  if (spec.stars) {
    final starPaint = Paint();
    const points = [
      [0.24, 0.25, 0.9],
      [0.72, 0.23, 0.7],
      [0.80, 0.34, 0.5],
      [0.17, 0.36, 0.6],
      [0.62, 0.34, 0.8],
    ];
    for (final p in points) {
      starPaint.color = (p[2] > 0.65
              ? const Color(0xFFF2A6D8)
              : Colors.white)
          .withValues(alpha: 0.85);
      canvas.drawCircle(
        Offset(w * p[0], h * p[1]),
        w * 0.018 * p[2],
        starPaint,
      );
    }
  }


  if (spec.whammy) {
    // Expression pedal treadle.
    final treadle = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.16, h * 0.56, w * 0.68, h * 0.36),
      Radius.circular(w * 0.06),
    );
    canvas.drawRRect(treadle, Paint()..color = const Color(0xFF1B1B1B));
    final rib = Paint()
      ..color = const Color(0xFF4A4A4A)
      ..strokeWidth = _max(0.7, h * 0.014);
    for (var i = 1; i < 4; i++) {
      final y = treadle.outerRect.top + treadle.outerRect.height * i / 4;
      canvas.drawLine(
        Offset(treadle.outerRect.left + w * 0.06, y),
        Offset(treadle.outerRect.right - w * 0.06, y),
        rib,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: treadle.outerRect.center,
          width: w * 0.46,
          height: h * 0.08,
        ),
        Radius.circular(h * 0.03),
      ),
      Paint()..color = const Color(0xFFD52B32),
    );
  } else {
    // Footswitch.
    final switchCenter = Offset(w / 2, h * 0.78);
    final outer = w * 0.18;
    canvas.drawCircle(switchCenter, outer, Paint()..color = spec.hardware);
    canvas.drawCircle(
      switchCenter,
      outer * 0.78,
      Paint()..color = _mix(spec.hardware, Colors.white, 0.30),
    );
    canvas.drawCircle(
      switchCenter,
      outer * 0.55,
      Paint()..color = _mix(spec.hardware, Colors.black, 0.10),
    );
    canvas.drawCircle(
      switchCenter - Offset(outer * 0.08, outer * 0.10),
      outer * 0.16,
      Paint()..color = Colors.white.withValues(alpha: 0.70),
    );
  }

  canvas.restore();
}

class PedalArt extends StatelessWidget {
  const PedalArt({
    super.key,
    required this.color,
    required this.name,
    this.size = 19,
    this.model = '',
  });

  final Color color;
  final String name;
  final double size;
  final String model;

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
      painter: _PedalArtPainter(
        spec: _pedalSpec('$model $name'.toLowerCase(), color),
        knobs: _knobCount,
      ),
    );
  }
}

class _PedalArtPainter extends CustomPainter {
  const _PedalArtPainter({
    required this.spec,
    required this.knobs,
  });

  final _PedalSpec spec;
  final int knobs;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = _fitRect(size, 0.72);
    if (rect.isEmpty) return;
    _paintPedal(canvas, rect, spec, knobs);
  }

  @override
  bool shouldRepaint(covariant _PedalArtPainter old) =>
      old.spec.body != spec.body ||
      old.knobs != knobs;
}

class _AmpSpec {
  const _AmpSpec({
    required this.body,
    required this.panel,
    required this.grille,
    this.knob = const Color(0xFF131518),
    this.pointer = const Color(0xFFF0F0F0),
    this.pattern = 'lines',
    this.trim,
  });

  final Color body;
  final Color panel;
  final Color grille;
  final Color knob;
  final Color pointer;
  final String pattern;
  final Color? trim;
}

_AmpSpec _ampSpec(String key, Color fallback) {
  if (key.contains('twin')) {
    return const _AmpSpec(
      body: Color(0xFF222222),
      panel: Color(0xFFC8CDD1),
      grille: Color(0xFFAEB4B8),
      knob: Color(0xFF1A1A1A),
      pointer: Color(0xFFF2F2F2),
      pattern: 'sparkle',
    );
  }
  if (key.contains('matchless')) {
    return const _AmpSpec(
      body: Color(0xFF174B38),
      panel: Color(0xFFE4D6A8),
      grille: Color(0xFFD8CCAE),
      knob: Color(0xFF1A1A1A),
      pointer: Color(0xFFF5EBDD),
      pattern: 'lines',
      trim: Color(0xFFE4D6A8),
    );
  }
  if (key.contains('ac30') || key.contains('vox')) {
    return const _AmpSpec(
      body: Color(0xFF65452E),
      panel: Color(0xFFC9A227),
      grille: Color(0xFFB89B6E),
      knob: Color(0xFF17191C),
      pointer: Color(0xFFF5EBDD),
      pattern: 'diamond',
      trim: Color(0xFFE4D6A8),
    );
  }
  if (key.contains('slo')) {
    return const _AmpSpec(
      body: Color(0xFF174A83),
      panel: Color(0xFF101418),
      grille: Color(0xFF12161A),
      knob: Color(0xFFC8CDD1),
      pointer: Color(0xFF174A83),
      pattern: 'lines',
    );
  }
  return _AmpSpec(
    body: fallback,
    panel: _mix(fallback, Colors.black, 0.56),
    grille: const Color(0xFF15191D),
    pattern: 'lines',
  );
}

void _paintAmpHead(
  Canvas canvas,
  Rect rect,
  _AmpSpec spec, {
  bool compact = false,
}) {
  final w = rect.width;
  final h = rect.height;
  if (w <= 0 || h <= 0) return;
  canvas.save();
  canvas.translate(rect.left, rect.top);

  final ink = _mix(spec.body, Colors.black, 0.38);
  final body = RRect.fromRectAndRadius(
    Rect.fromLTWH(0, 0, w, h),
    Radius.circular(w * 0.08),
  );
  canvas.drawRRect(
    body,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_mix(spec.body, Colors.white, 0.10), spec.body],
      ).createShader(Rect.fromLTWH(0, 0, w, h)),
  );
  canvas.drawRRect(
    body,
    Paint()
      ..color = ink.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _max(1.0, _min(2.0, w * 0.022)),
  );
  if (spec.trim != null) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.02, h * 0.03, w * 0.96, h * 0.94),
        Radius.circular(w * 0.06),
      ),
      Paint()
        ..color = spec.trim!.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = _max(0.8, w * 0.012),
    );
  }

  // Control faceplate.
  final plate = Rect.fromLTRB(w * 0.06, h * 0.11, w * 0.94, h * 0.57);
  final plateRR = RRect.fromRectAndRadius(plate, Radius.circular(w * 0.04));
  canvas.drawRRect(plateRR, Paint()..color = spec.panel);
  canvas.drawRRect(
    plateRR,
    Paint()
      ..color = ink.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _max(0.6, w * 0.010),
  );

  final count = compact ? 3 : 4;
  final knobR = _min(w * 0.050, plate.height * 0.20);
  final knobPaint = Paint()..color = spec.knob;
  final pointerPaint = Paint()
    ..color = spec.pointer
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

  // Lower grille.
  final grille = Rect.fromLTRB(w * 0.10, h * 0.65, w * 0.90, h * 0.88);
  final grilleRR = RRect.fromRectAndRadius(grille, Radius.circular(w * 0.03));
  canvas.drawRRect(grilleRR, Paint()..color = spec.grille);
  canvas.save();
  canvas.clipRRect(grilleRR);
  final linePaint = Paint()
    ..color = _mix(spec.grille, Colors.black, 0.45)
    ..strokeWidth = _max(0.8, h * 0.012);
  if (spec.pattern == 'diamond') {
    for (var i = -4; i < 10; i++) {
      final x = grille.left + grille.width * i / 8;
      canvas.drawLine(
        Offset(x, grille.top),
        Offset(x + grille.width * 0.5, grille.bottom),
        linePaint,
      );
      canvas.drawLine(
        Offset(x, grille.top),
        Offset(x - grille.width * 0.5, grille.bottom),
        linePaint,
      );
    }
  } else if (spec.pattern == 'sparkle') {
    final dot = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = _max(0.7, h * 0.012)
      ..strokeCap = StrokeCap.round;
    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 10; c++) {
        final x = grille.left + grille.width * (c + (r.isEven ? 0.2 : 0.7)) / 10;
        final y = grille.top + grille.height * (r + 0.5) / 3;
        canvas.drawCircle(Offset(x, y), _max(0.5, h * 0.008), dot);
      }
    }
  } else {
    for (var i = 1; i < 3; i++) {
      final y = grille.top + grille.height * i / 3;
      canvas.drawLine(
        Offset(grille.left + w * 0.02, y),
        Offset(grille.right - w * 0.02, y),
        linePaint,
      );
    }
  }
  canvas.restore();

  canvas.restore();
}

class AmpHeadArt extends StatelessWidget {
  const AmpHeadArt({
    super.key,
    required this.color,
    required this.name,
    this.size = 19,
    this.model = '',
  });

  final Color color;
  final String name;
  final double size;
  final String model;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.55, size),
      painter: _AmpHeadArtPainter(
        spec: _ampSpec('$model $name'.toLowerCase(), color),
      ),
    );
  }
}

class _AmpHeadArtPainter extends CustomPainter {
  const _AmpHeadArtPainter({required this.spec});

  final _AmpSpec spec;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = _fitRect(size, 1.55);
    if (rect.isEmpty) return;
    _paintAmpHead(canvas, rect, spec);
  }

  @override
  bool shouldRepaint(covariant _AmpHeadArtPainter old) => old.spec.body != spec.body;
}

class _CabSpec {
  const _CabSpec({
    required this.body,
    required this.grille,
    required this.badge,
    required this.cone,
    this.trim,
    this.speakers = 2,
    this.vertical = true,
    this.pattern = 'diamond',
  });

  final Color body;
  final Color grille;
  final Color badge;
  final Color cone;
  final Color? trim;
  final int speakers;
  final bool vertical;
  final String pattern;
}

_CabSpec _cabSpec(String key, Color fallback) {
  if (key.contains('ac30')) {
    return const _CabSpec(
      body: Color(0xFF684A35),
      grille: Color(0xFFB89B6E),
      badge: Color(0xFFC9A227),
      cone: Color(0xFF2F5FA8),
      speakers: 2,
      vertical: false,
      pattern: 'diamond',
    );
  }
  if (key.contains('deluxe')) {
    return const _CabSpec(
      body: Color(0xFF242424),
      grille: Color(0xFFBFC4C7),
      badge: Color(0xFFD9DEE2),
      cone: Color(0xFF2A2D30),
      speakers: 1,
      pattern: 'sparkle',
    );
  }
  if (key.contains('1960') || key.contains('marshall')) {
    return const _CabSpec(
      body: Color(0xFF252525),
      grille: Color(0xFF17191B),
      badge: Color(0xFFC9A227),
      cone: Color(0xFF2E7D4F),
      speakers: 4,
      vertical: true,
      pattern: 'checker',
    );
  }
  if (key.contains('orange') || key.contains('ppc212')) {
    return const _CabSpec(
      body: Color(0xFFE87520),
      grille: Color(0xFF141414),
      badge: Color(0xFFF0E6D2),
      cone: Color(0xFF2A2A2A),
      trim: Color(0xFFE8DCC0),
      speakers: 2,
      vertical: true,
      pattern: 'basket',
    );
  }
  return _CabSpec(
    body: fallback,
    grille: const Color(0xFF14181C),
    badge: _mix(fallback, Colors.white, 0.42),
    cone: const Color(0xFF262B30),
  );
}

void _paintCab(
  Canvas canvas,
  Rect rect,
  _CabSpec spec, {
  bool compact = false,
}) {
  final w = rect.width;
  final h = rect.height;
  if (w <= 0 || h <= 0) return;
  canvas.save();
  canvas.translate(rect.left, rect.top);

  final ink = _mix(spec.body, Colors.black, 0.38);
  final body = RRect.fromRectAndRadius(
    Rect.fromLTWH(0, 0, w, h),
    Radius.circular(w * 0.07),
  );
  canvas.drawRRect(
    body,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_mix(spec.body, Colors.white, 0.08), spec.body],
      ).createShader(Rect.fromLTWH(0, 0, w, h)),
  );
  canvas.drawRRect(
    body,
    Paint()
      ..color = ink.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _max(1.0, _min(2.0, w * 0.025)),
  );

  // Brand badge strip at the top.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w / 2, h * 0.065),
        width: w * (spec.trim != null ? 0.34 : 0.28),
        height: _max(1.0, h * (spec.trim != null ? 0.04 : 0.024)),
      ),
      Radius.circular(h * 0.012),
    ),
    Paint()..color = spec.badge,
  );

  // Grille area.
  final grille = Rect.fromLTRB(w * 0.10, h * 0.11, w * 0.90, h * 0.90);
  if (spec.trim != null) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(w * 0.07, h * 0.09, w * 0.93, h * 0.92),
        Radius.circular(w * 0.04),
      ),
      Paint()
        ..color = spec.trim!
        ..style = PaintingStyle.stroke
        ..strokeWidth = _max(1.0, w * 0.035),
    );
  }
  final grilleRR = RRect.fromRectAndRadius(grille, Radius.circular(w * 0.04));
  canvas.drawRRect(grilleRR, Paint()..color = spec.grille);
  canvas.save();
  canvas.clipRRect(grilleRR);
  final patternPaint = Paint()
    ..color = _mix(spec.grille, Colors.white, 0.24)
    ..strokeWidth = _max(0.5, w * 0.012);
  if (spec.pattern == 'checker') {
    const cells = 8;
    final cw = grille.width / cells;
    final ch = grille.height / cells;
    for (var r = 0; r < cells; r++) {
      for (var c = 0; c < cells; c++) {
        if ((r + c).isEven) continue;
        canvas.drawRect(
          Rect.fromLTWH(grille.left + c * cw, grille.top + r * ch, cw, ch),
          Paint()..color = _mix(spec.grille, Colors.white, 0.09),
        );
      }
    }
  } else if (spec.pattern == 'basket') {
    for (var r = 0; r < 8; r++) {
      for (var c = 0; c < 8; c++) {
        final cx = grille.left + grille.width * (c + 0.5) / 8;
        final cy = grille.top + grille.height * (r + 0.5) / 8;
        canvas.drawCircle(
          Offset(cx, cy),
          _max(0.5, grille.width * 0.012),
          patternPaint,
        );
      }
    }
  } else if (spec.pattern == 'sparkle') {
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 6; c++) {
        final cx = grille.left + grille.width * (c + (r.isEven ? 0.2 : 0.7)) / 6;
        final cy = grille.top + grille.height * (r + 0.5) / 4;
        canvas.drawCircle(
          Offset(cx, cy),
          _max(0.5, grille.width * 0.010),
          patternPaint,
        );
      }
    }
  } else {
    for (var i = -6; i < 12; i++) {
      final x = grille.left + grille.width * i / 8;
      canvas.drawLine(
        Offset(x, grille.top),
        Offset(x + grille.width * 0.5, grille.bottom),
        patternPaint,
      );
      canvas.drawLine(
        Offset(x, grille.top),
        Offset(x - grille.width * 0.5, grille.bottom),
        patternPaint,
      );
    }
  }
  canvas.restore();

  // Speakers.
  final count = compact && spec.speakers > 2 ? 2 : spec.speakers;
  final centers = <Offset>[];
  double speakerR;
  if (count <= 1) {
    centers.add(grille.center);
    speakerR = _min(grille.width * 0.46, grille.height * 0.40);
  } else if (count == 2 && spec.vertical) {
    centers.add(Offset(grille.center.dx, grille.top + grille.height * 0.27));
    centers.add(Offset(grille.center.dx, grille.top + grille.height * 0.73));
    speakerR = _min(grille.width * 0.40, grille.height * 0.21);
  } else if (count == 2) {
    centers.add(Offset(grille.left + grille.width * 0.27, grille.center.dy));
    centers.add(Offset(grille.left + grille.width * 0.73, grille.center.dy));
    speakerR = _min(grille.width * 0.21, grille.height * 0.36);
  } else {
    for (final fy in const [0.28, 0.72]) {
      for (final fx in const [0.28, 0.72]) {
        centers.add(Offset(
          grille.left + grille.width * fx,
          grille.top + grille.height * fy,
        ));
      }
    }
    speakerR = _min(grille.width * 0.20, grille.height * 0.20);
  }
  for (final center in centers) {
    canvas.drawCircle(center, speakerR, Paint()..color = const Color(0xFF0E1114));
    canvas.drawCircle(
      center,
      speakerR * 0.90,
      Paint()
        ..color = _mix(spec.cone, Colors.black, 0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = _max(0.8, speakerR * 0.10),
    );
    canvas.drawCircle(
      center,
      speakerR * 0.66,
      Paint()..color = _mix(spec.cone, Colors.black, 0.42),
    );
    canvas.drawCircle(
      center,
      speakerR * 0.30,
      Paint()..color = _mix(spec.cone, Colors.black, 0.20),
    );
    canvas.drawCircle(
      center,
      speakerR * 0.16,
      Paint()..color = _mix(spec.cone, Colors.white, 0.28),
    );
  }

  canvas.restore();
}

class CabArt extends StatelessWidget {
  const CabArt({
    super.key,
    required this.color,
    required this.name,
    this.size = 19,
    this.model = '',
  });

  final Color color;
  final String name;
  final double size;
  final String model;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.05, size * 1.25),
      painter: _CabArtPainter(
        spec: _cabSpec('$model $name'.toLowerCase(), color),
      ),
    );
  }
}

class _CabArtPainter extends CustomPainter {
  const _CabArtPainter({required this.spec});

  final _CabSpec spec;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = _fitRect(size, 0.86);
    if (rect.isEmpty) return;
    _paintCab(canvas, rect, spec);
  }

  @override
  bool shouldRepaint(covariant _CabArtPainter old) => old.spec.body != spec.body;
}

class NamArt extends StatelessWidget {
  const NamArt({
    super.key,
    required this.color,
    required this.name,
    this.size = 19,
    this.model = '',
  });

  final Color color;
  final String name;
  final double size;
  final String model;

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
    final ampSpec = _AmpSpec(
      body: color,
      panel: _mix(color, Colors.black, 0.56),
      grille: const Color(0xFF15191D),
      pattern: 'lines',
    );
    final cabSpec = _CabSpec(
      body: _mix(color, Colors.black, 0.25),
      grille: const Color(0xFF14181C),
      badge: _mix(color, Colors.white, 0.42),
      cone: const Color(0xFF262B30),
    );
    // Balance the amp head and the cab: both use the same width, and the
    // amp head stays shorter than the cab.
    final sharedWidth = outer.width * 0.88;
    final ampHeight = outer.height * 0.36;
    final cabHeight = outer.height * 0.54;
    final gap = outer.height * 0.08;
    final totalHeight = ampHeight + gap + cabHeight;
    final top = outer.top + (outer.height - totalHeight) / 2;
    final ampRect = Rect.fromLTWH(
      outer.center.dx - sharedWidth / 2,
      top,
      sharedWidth,
      ampHeight,
    );
    final cabRect = Rect.fromLTWH(
      outer.center.dx - sharedWidth / 2,
      top + ampHeight + gap,
      sharedWidth,
      cabHeight,
    );
    if (!ampRect.isEmpty) _paintAmpHead(canvas, ampRect, ampSpec, compact: true);
    if (!cabRect.isEmpty) _paintCab(canvas, cabRect, cabSpec, compact: true);
  }

  @override
  bool shouldRepaint(covariant _NamArtPainter old) => old.color != color;
}
