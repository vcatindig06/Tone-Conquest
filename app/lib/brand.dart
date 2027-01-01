import 'package:flutter/material.dart';

const Color toneConquestOrange = Color(0xFFF07832);
const Color toneConquestIvory = Color(0xFFF5EBDD);
const Color toneConquestCharcoal = Color(0xFF11161C);
const String toneBrandFontFamily = 'SpaceGrotesk';
const String toneUiFontFamily = 'Inter';
const String toneMonoFontFamily = 'RobotoMono';
const String toneConquestFontFamily = toneUiFontFamily;

/// Recommended type roles used across Tone Conquest surfaces.
abstract final class ToneTypography {
  static const TextStyle brand = TextStyle(
    fontFamily: toneBrandFontFamily,
    fontWeight: FontWeight.w700,
  );
  static const TextStyle screenTitle = TextStyle(
    fontFamily: toneBrandFontFamily,
    fontWeight: FontWeight.w600,
  );
  static const TextStyle fxBlockName = TextStyle(
    fontFamily: toneBrandFontFamily,
    fontWeight: FontWeight.w600,
  );
  static const TextStyle presetName = TextStyle(
    fontFamily: toneBrandFontFamily,
    fontWeight: FontWeight.w500,
  );
  static const TextStyle navigation = TextStyle(
    fontFamily: toneUiFontFamily,
    fontWeight: FontWeight.w500,
  );
  static const TextStyle parameterLabel = TextStyle(
    fontFamily: toneUiFontFamily,
    fontWeight: FontWeight.w500,
  );
  static const TextStyle button = TextStyle(
    fontFamily: toneUiFontFamily,
    fontWeight: FontWeight.w600,
  );
  static const TextStyle parameterValue = TextStyle(
    fontFamily: toneMonoFontFamily,
    fontWeight: FontWeight.w500,
  );
  static const TextStyle bpm = TextStyle(
    fontFamily: toneMonoFontFamily,
    fontWeight: FontWeight.w700,
  );
  static const TextStyle description = TextStyle(
    fontFamily: toneUiFontFamily,
    fontWeight: FontWeight.w400,
  );
}

/// Shared semantic typography tokens for every application surface.
abstract final class ToneTypeScale {
  static const double micro = 9;
  static const double tiny = 11;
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

/// Shared motion timing and easing for interactive feedback.
abstract final class ToneMotion {
  static const Duration fast = Duration(milliseconds: 90);
  static const Duration normal = Duration(milliseconds: 150);
  static const Duration slow = Duration(milliseconds: 220);
  static const Duration doubleTap = Duration(milliseconds: 350);
  static const Duration hold = Duration(milliseconds: 420);
  static const Duration repeat = Duration(milliseconds: 60);
  static const Duration tooltipDelay = Duration(milliseconds: 420);
  static const Curve curve = Curves.easeOutCubic;
}

/// Minimum touch targets and common rig tile dimensions.
abstract final class ToneControlMetrics {
  static const double minTapTarget = 44;
  static const double iconButton = 44;
  static const double buttonIcon = 17;
  static const double knobSize = 74;
  static const double parameterKnobSize = 64;
  static const double knobMinSize = 26;
  static const double knobInset = 5;
  static const double knobCompactInset = 2;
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
            TextSpan(text: 'TONE', style: TextStyle(
              color: toneConquestIvory,
              fontFamily: toneBrandFontFamily,
              fontSize: vertical ? ToneTypeScale.display : ToneTypeScale.brandCompact,
              fontWeight: FontWeight.w700,
              letterSpacing: vertical ? 4.0 : 1.7,
              height: 1.0,
            )),
            TextSpan(text: vertical ? ' ' : ' ', style: TextStyle(
              fontSize: vertical ? ToneTypeScale.brand : 1,
            )),
            TextSpan(text: 'CONQUEST', style: TextStyle(
              color: toneConquestOrange,
              fontFamily: toneBrandFontFamily,
              fontSize: vertical ? ToneTypeScale.display : ToneTypeScale.brandCompact,
              fontWeight: FontWeight.w700,
              letterSpacing: vertical ? 3.2 : 1.25,
              height: 1.05,
            )),
          ]),
        ),
        if (vertical) ...[
          const SizedBox(height: ToneSpacing.tight),
          Container(
            width: 56,
            height: 2,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: const LinearGradient(
                colors: [toneConquestOrange, Color(0x00F07832)],
              ),
            ),
          ),
        ],
        if (showTagline) ...[
          const SizedBox(height: ToneSpacing.fine),
          Text(
            'GUITAR TONE WORKSTATION',
            textAlign: vertical ? TextAlign.center : TextAlign.start,
            style: TextStyle(
              color: toneConquestIvory.withValues(alpha: 0.64),
              fontFamily: toneUiFontFamily,
              fontSize: vertical ? ToneTypeScale.tiny : ToneTypeScale.micro,
              fontWeight: FontWeight.w400,
              letterSpacing: vertical ? 1.9 : 1.05,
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
      ..moveTo(50, 3)
      ..cubicTo(75, 3, 93, 10, 97, 24)
      ..cubicTo(96, 47, 82, 76, 55, 96)
      ..cubicTo(52, 98, 48, 98, 45, 96)
      ..cubicTo(18, 76, 4, 47, 3, 24)
      ..cubicTo(7, 10, 25, 3, 50, 3)
      ..close();

    // Deep enamel body with a warm edge highlight.
    final bodyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF24303D), Color(0xFF111820), Color(0xFF070B10)],
        stops: [0.0, 0.55, 1.0],
      ).createShader(const Rect.fromLTWH(0, 0, 100, 100));
    canvas.drawShadow(pick, Colors.black.withValues(alpha: 0.55), 2.5, false);
    canvas.drawPath(pick, bodyPaint);

    // Inner bevel line keeps the silhouette crisp at small app-bar sizes.
    canvas.save();
    canvas.clipPath(pick);
    final bevel = Path()
      ..moveTo(50, 7)
      ..cubicTo(73, 7, 88, 13, 91, 25)
      ..cubicTo(90, 45, 78, 70, 54, 89)
      ..cubicTo(52, 90.5, 48, 90.5, 46, 89)
      ..cubicTo(22, 70, 10, 45, 9, 25)
      ..cubicTo(12, 13, 27, 7, 50, 7)
      ..close();
    canvas.drawPath(
      bevel,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [toneConquestIvory, toneConquestOrange],
        ).createShader(const Rect.fromLTWH(0, 0, 100, 100))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
    canvas.drawPath(
      pick,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF5EBDD), toneConquestOrange],
        ).createShader(const Rect.fromLTWH(0, 0, 100, 100))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round,
    );

    // Interlocked custom TC monogram, built from paths so it stays sharp.
    final tPath = Path()
      ..moveTo(22, 37)
      ..lineTo(49, 37)
      ..moveTo(35.5, 37)
      ..lineTo(35.5, 67);
    final cPath = Path()
      ..addArc(
        const Rect.fromLTRB(45, 34, 80, 69),
        0.62,
        5.04,
      );

    final monogramPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFC08A), toneConquestOrange],
      ).createShader(const Rect.fromLTWH(20, 30, 64, 44))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.translate(0, 1.8);
    canvas.drawPath(tPath, shadowPaint);
    canvas.drawPath(cPath, shadowPaint);
    canvas.restore();
    canvas.drawPath(tPath, monogramPaint);
    canvas.drawPath(cPath, monogramPaint);

    // Small signal spark above the monogram echoes a live audio chain.
    canvas.drawCircle(
      const Offset(50, 21),
      2.2,
      Paint()..color = toneConquestIvory.withValues(alpha: 0.9),
    );
    canvas.drawLine(
      const Offset(38, 21),
      const Offset(46, 21),
      Paint()
        ..color = toneConquestOrange.withValues(alpha: 0.75)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      const Offset(54, 21),
      const Offset(62, 21),
      Paint()
        ..color = toneConquestOrange.withValues(alpha: 0.75)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ToneConquestMarkPainter oldDelegate) => false;
}
