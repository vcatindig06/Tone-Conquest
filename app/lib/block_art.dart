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

  @override
  Widget build(BuildContext context) {
    final w = size * 1.1;
    final h = size * 1.4;
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        children: [
          Container(
            width: w,
            height: h,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(size * 0.18),
              border: Border.all(color: color, width: 1.2),
            ),
          ),
          Positioned(
            top: size * 0.1,
            left: size * 0.12,
            child: _screw(color, size * 0.16),
          ),
          Positioned(
            top: size * 0.1,
            right: size * 0.12,
            child: _screw(color, size * 0.16),
          ),
          Positioned(
            top: size * 0.32,
            left: 0,
            right: 0,
            child: Center(child: _knob(color, size * 0.3)),
          ),
          Positioned(
            top: size * 0.22,
            right: size * 0.18,
            child: Container(
              width: size * 0.14,
              height: size * 0.14,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 3),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: size * 0.06,
            left: 0,
            right: 0,
            child: CustomPaint(
              size: Size(size * 1.1, size * 0.25),
              painter: _NamePainter(name: name, color: color, fontSize: size * 0.22),
            ),
          ),

        ],
      ),
    );
  }

  Widget _screw(Color color, double s) => Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.4),
          shape: BoxShape.circle,
        ),
      );

  Widget _knob(Color color, double s) => Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          color: Colors.black54,
          shape: BoxShape.circle,
          border: Border.all(color: color, width: 1.2),
        ),
      );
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
    final w = size * 1.5;
    final h = size * 0.9;
    return SizedBox(
      width: w,
      height: h,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(size * 0.12),
          border: Border.all(color: color, width: 1.2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(
                4,
                (_) => Container(
                  width: size * 0.18,
                  height: size * 0.18,
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 1),
                  ),
                ),
              ),
            ),
            CustomPaint(
              size: Size(size * 1.5, size * 0.25),
              painter: _NamePainter(name: name, color: color, fontSize: size * 0.2),
            ),

          ],
        ),
      ),
    );
  }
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
    final w = size * 1.2;
    final h = size * 1.2;
    return SizedBox(
      width: w,
      height: h,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(size * 0.12),
          border: Border.all(color: color, width: 1.2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _speaker(color, size * 0.32),
                _speaker(color, size * 0.32),
              ],
            ),
            CustomPaint(
              size: Size(size * 1.2, size * 0.22),
              painter: _NamePainter(name: name, color: color, fontSize: size * 0.18),
            ),

          ],
        ),
      ),
    );
  }

  Widget _speaker(Color color, double s) => Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          color: Colors.black54,
          shape: BoxShape.circle,
          border: Border.all(color: color, width: 1.2),
        ),
      );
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AmpHeadArt(color: color, name: '', size: size * 0.7),
        SizedBox(height: size * 0.05),
        CabArt(color: color, name: name, size: size * 0.7),
      ],
    );
  }
}


class _NamePainter extends CustomPainter {
  _NamePainter({required this.name, required this.color, required this.fontSize});

  final String name;
  final Color color;
  final double fontSize;

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    );
    tp.layout(maxWidth: size.width);
    tp.paint(canvas, Offset((size.width - tp.width) / 2, 0));
  }

  @override
  bool shouldRepaint(covariant _NamePainter old) =>
      old.name != name || old.color != color || old.fontSize != fontSize;
}
