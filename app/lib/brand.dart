import 'package:flutter/material.dart';

const Color toneConquestOrange = Color(0xFFF07832);
const Color toneConquestIvory = Color(0xFFF5EBDD);
const Color toneConquestCharcoal = Color(0xFF11161C);

/// Scalable Tone Conquest guitar-pick emblem.
class ToneConquestMark extends StatelessWidget {
  const ToneConquestMark({super.key, this.size = 48});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Tone Conquest',
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: const _ToneConquestMarkPainter()),
    ),
  );
}

/// Reusable horizontal or stacked brand lockup for app chrome and entry screens.
class ToneConquestBrandLockup extends StatelessWidget {
  const ToneConquestBrandLockup({
    super.key,
    this.markSize = 40,
    this.vertical = false,
    this.showTagline = false,
  });

  final double markSize;
  final bool vertical;
  final bool showTagline;

  @override
  Widget build(BuildContext context) {
    final wordmark = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: vertical ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        RichText(
          text: TextSpan(children: [
            TextSpan(text: 'TONE ', style: TextStyle(
              color: toneConquestIvory,
              fontSize: vertical ? 20 : 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: vertical ? 2.2 : 1.1,
            )),
            TextSpan(text: 'CONQUEST', style: TextStyle(
              color: toneConquestOrange,
              fontSize: vertical ? 20 : 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: vertical ? 2.2 : 1.1,
            )),
          ]),
        ),
        if (showTagline) ...[
          const SizedBox(height: 5),
          Text(
            'GUITAR TONE WORKSTATION',
            textAlign: vertical ? TextAlign.center : TextAlign.start,
            style: TextStyle(
              color: toneConquestIvory.withValues(alpha: 0.58),
              fontSize: vertical ? 8.5 : 7,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.15,
            ),
          ),
        ],
      ],
    );

    if (vertical) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        ToneConquestMark(size: markSize),
        const SizedBox(height: 12),
        wordmark,
      ]);
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      ToneConquestMark(size: markSize),
      const SizedBox(width: 10),
      Flexible(child: wordmark),
    ]);
  }
}

class _ToneConquestMarkPainter extends CustomPainter {
  const _ToneConquestMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final pick = Path()
      ..moveTo(50, 4)
      ..cubicTo(76, 4, 94, 11, 97, 26)
      ..cubicTo(94, 57, 77, 83, 53, 97)
      ..cubicTo(51, 98, 49, 98, 47, 97)
      ..cubicTo(23, 83, 6, 57, 3, 26)
      ..cubicTo(6, 11, 24, 4, 50, 4)
      ..close();
    canvas.drawPath(pick, Paint()..color = toneConquestCharcoal);
    canvas.drawPath(pick, Paint()
      ..color = toneConquestIvory
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round);

    final headstock = Path()
      ..moveTo(43, 13)
      ..cubicTo(40, 9, 46, 7, 50, 7)
      ..cubicTo(54, 7, 60, 9, 57, 13)
      ..lineTo(56, 25)
      ..lineTo(53, 31)
      ..lineTo(53, 42)
      ..lineTo(47, 42)
      ..lineTo(47, 31)
      ..lineTo(44, 25)
      ..close();
    canvas.drawPath(headstock, Paint()..color = toneConquestIvory);
    final pegPaint = Paint()
      ..color = toneConquestIvory
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (final y in [15.0, 22.0, 29.0]) {
      canvas.drawLine(Offset(43, y), Offset(38, y), pegPaint);
      canvas.drawLine(Offset(57, y), Offset(62, y), pegPaint);
      canvas.drawCircle(Offset(37, y), 2.3, Paint()..color = toneConquestIvory);
      canvas.drawCircle(Offset(63, y), 2.3, Paint()..color = toneConquestIvory);
    }

    final monogram = TextPainter(
      text: const TextSpan(text: 'TC', style: TextStyle(
        color: toneConquestIvory,
        fontSize: 38,
        fontWeight: FontWeight.w900,
        letterSpacing: -4.5,
        height: 1,
      )),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: 78);
    monogram.paint(canvas, Offset((100 - monogram.width) / 2, 35));

    final signalPaint = Paint()
      ..color = toneConquestOrange
      ..strokeWidth = 2.7
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(15, 62), const Offset(85, 62), signalPaint);
    const bars = <(double, double)>[
      (23, 5), (30, 9), (37, 14), (44, 8), (50, 19),
      (56, 8), (63, 14), (70, 9), (77, 5),
    ];
    for (final bar in bars) {
      canvas.drawLine(
        Offset(bar.$1, 62 - bar.$2),
        Offset(bar.$1, 62 + bar.$2),
        signalPaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ToneConquestMarkPainter oldDelegate) => false;
}
