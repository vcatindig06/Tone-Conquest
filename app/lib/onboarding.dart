import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'brand.dart';

const String onboardingSeenKey = 'tone_conquest_onboarding_seen_v1';

const Color _bg = Color(0xFF0B1320);
const Color _card = Color(0xFF172433);
const Color _text = Color(0xFFE2E8F0);
const Color _muted = Color(0xFFA7B5C7);
const Color _accent = toneConquestOrange;

Future<bool> hasSeenOnboarding() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(onboardingSeenKey) ?? false;
  } catch (_) {
    // Preview hosts without preferences should not block on onboarding.
    return true;
  }
}

Future<void> markOnboardingSeen() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(onboardingSeenKey, true);
  } catch (_) {
    // Onboarding still closes without a preferences store.
  }
}

/// Shows the onboarding automatically on first launch.
class OnboardingGate extends StatefulWidget {
  const OnboardingGate({super.key, required this.child});

  final Widget child;

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  bool? _seen;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seen = await hasSeenOnboarding();
    if (mounted) setState(() => _seen = seen);
  }

  void _finish() {
    setState(() => _seen = true);
    unawaited(markOnboardingSeen());
  }

  @override
  Widget build(BuildContext context) {
    final seen = _seen;
    if (seen == null) return const ColoredBox(color: _bg);
    if (!seen) return OnboardingScreen(onDone: _finish);
    return widget.child;
  }
}

class _OnboardingPage {
  const _OnboardingPage({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;
}

const List<_OnboardingPage> _pages = [
  _OnboardingPage(
    icon: Icons.cable_rounded,
    title: 'Welcome to Tone Conquest',
    body:
        'Turn your phone into a guitar rig. Connect a USB audio interface, '
        'or open the rig and look around first.',
  ),
  _OnboardingPage(
    icon: Icons.tune_rounded,
    title: 'Preset mode',
    body:
        'Choose a factory or saved preset. Build your chain on the two-row '
        'grid. Tap a block to edit it.',
  ),
  _OnboardingPage(
    icon: Icons.bookmarks_rounded,
    title: 'Scene mode',
    body:
        'Save up to 8 snapshots of your rig on switches A–H. Tap a switch '
        'to recall that sound.',
  ),
  _OnboardingPage(
    icon: Icons.touch_app_rounded,
    title: 'Stomp mode',
    body:
        'Assign effects to switches A–H. Tap a switch to turn its effect '
        'on or off.',
  ),
  _OnboardingPage(
    icon: Icons.check_circle_outline_rounded,
    title: 'You are ready',
    body:
        'Tap Save preset to keep your changes. A * beside the preset name '
        'shows unsaved edits. Open Settings to reconnect audio or see this '
        'guide again.',
  ),
];

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onDone,
    this.showSkip = true,
    this.embedded = false,
    this.finishLabel = 'Get started',
  });

  final VoidCallback onDone;
  final bool showSkip;
  final bool embedded;
  final String finishLabel;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _page = 0;

  bool get _isLast => _page == _pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    _controller.animateToPage(
      page,
      duration: ToneMotion.slow,
      curve: ToneMotion.curve,
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = SafeArea(
      child: LayoutBuilder(
        builder: (context, outer) {
          final compact = outer.maxHeight < 480;
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: outer.maxHeight),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Padding(
                    padding: EdgeInsets.all(
                      compact ? ToneSpacing.sm : ToneSpacing.lg,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (compact)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const ToneConquestMark(size: 26),
                              const SizedBox(width: ToneSpacing.xs),
                              const Text(
                                'TONE CONQUEST',
                                style: TextStyle(
                                  color: toneConquestIvory,
                                  fontFamily: toneBrandFontFamily,
                                  fontSize: ToneTypeScale.body,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ],
                          )
                        else
                          const ToneConquestBrandLockup(
                            markSize: 36,
                            showTagline: true,
                          ),
                        SizedBox(
                          height: compact ? ToneSpacing.tight : ToneSpacing.md,
                        ),
                        SizedBox(
                          height: compact ? 200 : 250,
                          child: PageView.builder(
                            controller: _controller,
                            itemCount: _pages.length,
                            onPageChanged: (page) =>
                                setState(() => _page = page),
                            itemBuilder: (context, index) =>
                                _pageCard(_pages[index], index, compact),
                          ),
                        ),
                        SizedBox(
                          height: compact ? ToneSpacing.tight : ToneSpacing.sm,
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var i = 0; i < _pages.length; i++)
                              AnimatedContainer(
                                duration: ToneMotion.normal,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: ToneSpacing.micro,
                                ),
                                width: i == _page ? 18 : 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: i == _page
                                      ? _accent
                                      : _muted.withValues(alpha: 0.4),
                                  borderRadius: BorderRadius.circular(
                                    ToneRadii.tiny,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        SizedBox(
                          height: compact ? ToneSpacing.tight : ToneSpacing.md,
                        ),
                        Row(
                          children: [
                            if (widget.showSkip && !_isLast)
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    key: const ValueKey('onboarding-skip'),
                                    onPressed: widget.onDone,
                                    child: const Text('Skip'),
                                  ),
                                ),
                              )
                            else
                              const Spacer(),
                            if (_page > 0)
                              TextButton(
                                key: const ValueKey('onboarding-back'),
                                onPressed: () => _goTo(_page - 1),
                                child: const Text('Back'),
                              ),
                            const SizedBox(width: ToneSpacing.xs),
                            FilledButton(
                              key: ValueKey(
                                _isLast
                                    ? 'onboarding-done'
                                    : 'onboarding-next',
                              ),
                              onPressed: _isLast
                                  ? widget.onDone
                                  : () => _goTo(_page + 1),
                              style: FilledButton.styleFrom(
                                backgroundColor: _accent,
                                foregroundColor: const Color(0xFF130C07),
                                minimumSize: const Size(
                                  112,
                                  ToneControlMetrics.minTapTarget,
                                ),
                              ),
                              child: Text(_isLast ? widget.finishLabel : 'Next'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    final content = KeyedSubtree(
      key: const ValueKey('onboarding-screen'),
      child: body,
    );
    if (widget.embedded) {
      return Material(color: Colors.transparent, child: content);
    }
    return Scaffold(backgroundColor: _bg, body: content);
  }

  Widget _pageCard(_OnboardingPage page, int index, bool compact) {
    return SingleChildScrollView(
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(
          compact ? ToneSpacing.sm : ToneSpacing.lg,
        ),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(ToneRadii.card),
          border: Border.all(color: const Color(0xFF2A3A4A)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: compact ? 42 : 52,
              height: compact ? 42 : 52,
              decoration: BoxDecoration(
                color: _accent.withValues(alpha: 0.16),
                shape: BoxShape.circle,
                border: Border.all(color: _accent.withValues(alpha: 0.5)),
              ),
              child: Icon(page.icon, color: _accent, size: compact ? 23 : 27),
            ),
            SizedBox(height: compact ? ToneSpacing.xs : ToneSpacing.sm),
            Text(
              page.title,
              textAlign: TextAlign.center,
              style: ToneTypography.screenTitle.copyWith(
                color: _text,
                fontSize: ToneTypeScale.headline,
                height: 1.15,
              ),
            ),
            const SizedBox(height: ToneSpacing.xs),
            Text(
              page.body,
              textAlign: TextAlign.center,
              style: ToneTypography.description.copyWith(
                color: _muted,
                fontSize: ToneTypeScale.label,
                height: 1.35,
              ),
            ),
            const SizedBox(height: ToneSpacing.xs),
            Text(
              '${index + 1} of ${_pages.length}',
              key: const ValueKey('onboarding-step'),
              style: ToneTypography.parameterLabel.copyWith(
                color: _muted,
                fontSize: ToneTypeScale.caption,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the onboarding guide from Settings without changing the first-run flag.
Future<void> showOnboardingDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final screen = MediaQuery.sizeOf(dialogContext);
      final compact = screen.height < 460;
      return Dialog(
        backgroundColor: const Color(0xFF0B111A),
        insetPadding: EdgeInsets.all(compact ? 8 : ToneSpacing.md),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ToneRadii.expanded),
          side: const BorderSide(color: Color(0x24FFFFFF)),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 760,
            maxHeight: screen.height * (compact ? 0.94 : 0.90),
          ),
          child: OnboardingScreen(
            embedded: true,
            showSkip: false,
            finishLabel: 'Done',
            onDone: () => Navigator.of(dialogContext).pop(),
          ),
        ),
      );
    },
  );
}
