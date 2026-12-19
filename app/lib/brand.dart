import 'package:flutter/material.dart';

const Color toneConquestOrange = Color(0xFFF07832);
const Color toneConquestIvory = Color(0xFFF5EBDD);
const Color toneConquestCharcoal = Color(0xFF11161C);
const String toneConquestFontFamily = 'Roboto';

/// Shared semantic typography tokens for every application surface.
abstract final class ToneTypeScale {
  static const double micro = 7;
  static const double tiny = 8.5;
  static const double compact = 9;
  static const double overline = 10;
  static const double brandCompact = 10.5;
  static const double caption = 11;
  static const double captionEmphasis = 11.5;
  static const double bodySmall = 12;
  static const double bodyEmphasis = 12.5;
  static const double body = 13;
  static const double label = 14;
  static const double titleSmall = 15;
  static const double title = 16;
  static const double titleEmphasis = 17;
  static const double brand = 20;
  static const double headline = 22;
  static const double displaySmall = 24;
  static const double display = 28;
  static const double emblem = 38;
  static const double meter = 43;
  static const double meterLarge = 54;
}

/// Shared spacing rhythm used by page, card, and parameter layouts.
abstract final class ToneSpacing {
  static const double hairline = 1;
  static const double hairlinePlus = 1.5;
  static const double nano = 2;
  static const double micro = 3;
  static const double xxs = 4;
  static const double fine = 5;
  static const double tight = 6;
  static const double tightPlus = 7;
  static const double xs = 8;
  static const double inline = 9;
  static const double dense = 10;
  static const double densePlus = 11;
  static const double sm = 12;
  static const double smPlus = 13;
  static const double medium = 14;
  static const double mediumPlus = 15;
  static const double md = 16;
  static const double mdPlus = 17;
  static const double cardInset = 18;
  static const double lg = 20;
  static const double wide = 22;
  static const double xl = 24;
  static const double xxl = 28;
  static const double section = 32;
  static const double pageInset = 34;
  static const double xxxl = 40;

  // Stable aliases for repeated page and workspace layout roles.
  static const double compact = xs;
  static const double panel = md;
  static const double fullScreen = xl;
}

/// Shared corner radii for controls, panels, and cards.
abstract final class ToneRadii {
  static const double tiny = 4;
  static const double small = 5;
  static const double compact = 6;
  static const double control = 8;
  static const double tile = 9;
  static const double medium = 10;
  static const double surface = 11;
  static const double panel = 12;
  static const double expanded = 16;
  static const double card = 18;
  static const double pill = 20;
}

/// Minimum touch targets and common rig tile dimensions.
abstract final class ToneControlMetrics {
  static const double minTapTarget = 44;
  static const double iconButton = 44;
  static const double textFieldHeight = 48;
  static const double fxBlockSize = 52;
  static const double endpointWidth = 42;
  static const double endpointHeight = 58;
  static const double modeSegmentWidth = 62;
  static const double modeSegmentHeight = 44;
  static const double navigationItemHeight = 46;
  static const double compactProgressIndicator = 17;
  static const double progressIndicator = 18;

}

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
              fontSize: vertical ? ToneTypeScale.brand : ToneTypeScale.brandCompact,
              fontWeight: FontWeight.w900,
              letterSpacing: vertical ? 2.2 : 1.1,
            )),
            TextSpan(text: 'CONQUEST', style: TextStyle(
              color: toneConquestOrange,
              fontSize: vertical ? ToneTypeScale.brand : ToneTypeScale.brandCompact,
              fontWeight: FontWeight.w900,
              letterSpacing: vertical ? 2.2 : 1.1,
            )),
          ]),
        ),
        if (showTagline) ...[
          const SizedBox(height: ToneSpacing.fine),
          Text(
            'GUITAR TONE WORKSTATION',
            textAlign: vertical ? TextAlign.center : TextAlign.start,
            style: TextStyle(
              color: toneConquestIvory.withValues(alpha: 0.58),
              fontSize: vertical ? ToneTypeScale.tiny : ToneTypeScale.micro,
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
        const SizedBox(height: ToneSpacing.sm),
        wordmark,
      ]);
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      ToneConquestMark(size: markSize),
      const SizedBox(width: ToneSpacing.dense),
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
        fontSize: ToneTypeScale.emblem,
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
