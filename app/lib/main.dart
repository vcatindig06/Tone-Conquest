import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'brand.dart';

import 'rig_workspace.dart' as rig;

import 'audio_sampler.dart';
import 'engine.dart';
import 'midi.dart';
import 'midi_learn_dialog.dart';
import 'name_prompt_dialog.dart';
import 'onboarding.dart';
import 'presets.dart';
import 'tone_knob.dart';
import 'tone3000_page.dart';
import 'tone_dna_page.dart';

const Color _slate0 = Color(0xFF0B1320);
const Color _slate1 = Color(0xFF1E293B);
const Color _slate2 = Color(0xFFA7B5C7);
const Color _cyan = toneConquestOrange;
const Color _teal = Color(0xFF50ACB8);
const Color _white = Color(0xFFE2E8F0);
const String _legalNote =
    'Tone Conquest is not affiliated with or endorsed by any amplifier, pedal, '
    'or software maker named in its model metadata.';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['Cabinet impulse responses (Vox, Fender, Marshall)'],
      'IR: CabImpulse by Roger Chen.\n'
      'The Vox AC30 2x12, Fender Deluxe 1x12 and Marshall 1960 4x12 responses are '
      'measured SM57 impulse responses from the CabImpulse project: '
      'https://github.com/DCisHurt/CabImpulse\n'
      'MIT License\n'
      'Copyright (c) 2024 Roger Chen\n'
      'Permission is hereby granted, free of charge, to any person obtaining a copy '
      'of this software and associated documentation files (the "Software"), to '
      'deal in the Software without restriction, including without limitation the '
      'rights to use, copy, modify, merge, publish, distribute, sublicense, and/or '
      'sell copies of the Software, and to permit persons to whom the Software is '
      'furnished to do so, subject to the following conditions:\n'
      'The above copyright notice and this permission notice shall be included in '
      'all copies or substantial portions of the Software.\n'
      'THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR '
      'IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, '
      'FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE '
      'AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER '
      'LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, '
      'OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE '
      'SOFTWARE.\n'
      'Changes: converted from 24-bit PCM to 16-bit PCM and embedded in the engine.',
    );
    yield const LicenseEntryWithLineBreaks(
      ['Cabinet impulse response (Orange)'],
      "IR: Darwin's Cat, darwinscat.com.\n"
      'The Orange PPC212V 2x12 response is a measured impulse response from the '
      "Darwin's Cat Orange PPC212V pack (Event Horizon).\n"
      'Licensed under CC BY 4.0: https://creativecommons.org/licenses/by/4.0/\n'
      'Changes: converted from 24-bit WAV to 16-bit PCM and embedded in the engine.',
    );
  });
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const ToneConquestApp());
}

class ToneConquestApp extends StatefulWidget {
  const ToneConquestApp({super.key});

  @override
  State<ToneConquestApp> createState() => _ToneConquestAppState();
}

class _ToneConquestAppState extends State<ToneConquestApp> {
  late final ToneController _controller = ToneController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tone Conquest',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: toneConquestFontFamily,
        scaffoldBackgroundColor: _slate0,
        focusColor: _cyan.withValues(alpha: 0.22),
        hoverColor: _white.withValues(alpha: 0.06),
        colorScheme: const ColorScheme.dark(
          surface: _slate0,
          surfaceContainerHigh: Color(0xFF182433),
          primary: _cyan,
          onPrimary: Color(0xFF130C07),
          secondary: _teal,
          onSurface: _white,
          onSurfaceVariant: Color(0xFFB2C0D0),
        ),
        textTheme: const TextTheme(
          titleLarge: TextStyle(fontSize: ToneTypeScale.headline, fontWeight: FontWeight.w800),
          titleMedium: TextStyle(fontSize: ToneTypeScale.title, fontWeight: FontWeight.w700),
          titleSmall: TextStyle(fontSize: ToneTypeScale.label, fontWeight: FontWeight.w700),
          bodyLarge: TextStyle(fontSize: ToneTypeScale.label),
          bodyMedium: TextStyle(fontSize: ToneTypeScale.body),
          bodySmall: TextStyle(fontSize: ToneTypeScale.bodySmall),
          labelLarge: TextStyle(fontSize: ToneTypeScale.label, fontWeight: FontWeight.w700),
          labelMedium: TextStyle(fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w600),
          labelSmall: TextStyle(fontSize: ToneTypeScale.caption, fontWeight: FontWeight.w600),
        ),
        visualDensity: VisualDensity.standard,
        filledButtonTheme: FilledButtonThemeData(
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(0, ToneControlMetrics.minTapTarget)),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: ToneSpacing.md)),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(0, ToneControlMetrics.minTapTarget)),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: ToneSpacing.md)),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(0, ToneControlMetrics.minTapTarget)),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: ToneSpacing.sm)),
          ),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size.square(ToneControlMetrics.iconButton)),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: _slate0,
          foregroundColor: _white,
          elevation: 0,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: _slate1,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ToneRadii.card),
            side: BorderSide(color: _white.withValues(alpha: 0.06)),
          ),
        ),
        tooltipTheme: const TooltipThemeData(
          waitDuration: Duration(milliseconds: 450),
          decoration: BoxDecoration(
            color: Color(0xFF172231),
            borderRadius: BorderRadius.all(Radius.circular(6)),
          ),
          textStyle: TextStyle(
            color: _white,
            fontSize: ToneTypeScale.bodySmall,
            fontWeight: FontWeight.w600,
          ),
        ),
        dividerTheme: const DividerThemeData(
          color: Color(0x1FFFFFFF),
          thickness: 1,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF0E1724),
          labelStyle: const TextStyle(color: _slate2),
          prefixIconColor: _slate2,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ToneRadii.panel),
            borderSide: BorderSide(color: _white.withValues(alpha: 0.09)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ToneRadii.panel),
            borderSide: BorderSide(color: _white.withValues(alpha: 0.09)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ToneRadii.panel),
            borderSide: const BorderSide(color: _cyan, width: 1.4),
          ),
        ),
      ),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(
              minScaleFactor: 0.9,
              maxScaleFactor: 1.25,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: OnboardingGate(
        child: StartupScreen(controller: _controller),
      ),
    );
  }
}

/// The only entry screen: connect an instrument or enter the rig directly.
/// No account, sign-in, or registration flow is required.
class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key, required this.controller});

  final ToneController controller;

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  static const String _guideHiddenPrefsKey = 'tone_conquest_startup_guide_hidden';
  bool _guideExpanded = true;

  @override
  void initState() {
    super.initState();
    widget.controller.refreshStatus();
    _loadGuidePreference();
  }

  Future<void> _loadGuidePreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hidden = prefs.getBool(_guideHiddenPrefsKey) ?? false;
      if (!mounted || !hidden) return;
      setState(() => _guideExpanded = false);
    } catch (_) {
      // Keep the guide visible when preferences are unavailable.
    }
  }

  Future<void> _toggleGuide() async {
    final next = !_guideExpanded;
    setState(() => _guideExpanded = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_guideHiddenPrefsKey, !next);
    } catch (_) {
      // The toggle still works for this session.
    }
  }

  Future<void> _connect() async {
    final connected = await widget.controller.connect();
    if (!mounted) return;
    if (connected) {
      _openRig();
    } else {
      _showNotice(context, 'Could not open the audio device. You can still open the rig and retry in Settings.');
    }
  }

  void _openRig() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ToneConquestShell(controller: widget.controller),
      ),
    );
  }

  void _openAudioSettings() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ToneConquestShell(
          controller: widget.controller,
          initialTabIndex: 3,
        ),
      ),
    );
  }

  Future<void> _refreshAudio() async {
    widget.controller.markAudioSearching();
    await widget.controller.refreshStatus();
    await EngineChannel.refreshAudioDevices();
    await widget.controller.refreshAudioDevices();
    if (!mounted) return;
    _showNotice(context, 'Audio status refreshed.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0B1320), Color(0xFF101D2D)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tight = constraints.maxHeight < 420;
              final compact = constraints.maxHeight < 680;
              final wide = constraints.maxWidth >= 820 && constraints.maxHeight >= 400;
              final verticalPadding = tight ? 8.0 : ToneSpacing.md;
              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: ToneSpacing.md,
                  vertical: verticalPadding,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: math.max(0, constraints.maxHeight - verticalPadding * 2),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 940 : 540),
                      child: AnimatedBuilder(
                        animation: widget.controller,
                        builder: (context, _) {
                          final status = widget.controller.status;
                          final connected = status?.audioOpen == true;
                          final hasInput = (status?.inputChannels ?? 0) > 0;
                          final info = _audioStatusInfo(status, connected, hasInput);
                          if (wide) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ToneConquestBrandLockup(
                                        markSize: tight ? 54 : (compact ? 64 : 78),
                                        vertical: false,
                                        showTagline: true,
                                      ),
                                      SizedBox(height: tight ? 10 : 18),
                                      _StartupHeading(
                                        size: tight ? 23 : (compact ? 26 : ToneTypeScale.display),
                                        align: TextAlign.start,
                                      ),
                                      SizedBox(height: tight ? 6 : 8),
                                      Text(
                                        'Plug in a USB audio interface, or open the rig and play with the screen controls.',
                                        style: TextStyle(
                                          color: _slate2,
                                          fontSize: tight ? ToneTypeScale.caption : ToneTypeScale.body,
                                          height: 1.35,
                                        ),
                                      ),
                                      SizedBox(height: tight ? 8 : 12),
                                      _StartupSetupGuide(
                                        expanded: _guideExpanded,
                                        onToggle: _toggleGuide,
                                        onOpenAudioSettings: _openAudioSettings,
                                      ),
                                      if (!tight) ...[
                                        const SizedBox(height: 12),
                                        const _StartupFeatures(),
                                      ],
                                    ],
                                  ),
                                ),
                                SizedBox(width: tight ? 16 : 28),
                                Expanded(
                                  flex: 4,
                                  child: _StartupConnectionCard(
                                    tight: tight,
                                    connected: connected,
                                    busy: widget.controller.busy,
                                    info: info,
                                    onPrimary: connected ? _openRig : _connect,
                                    onSecondary: _openRig,
                                    onRefresh: widget.controller.busy ? null : _refreshAudio,
                                    primaryFullWidth: true,
                                  ),
                                ),
                              ],
                            );
                          }
                          final markSize = tight ? 54.0 : (compact ? 68.0 : 84.0);
                          final logoGap = tight ? 8.0 : (compact ? 12.0 : ToneSpacing.wide);
                          final sectionGap = tight ? 6.0 : (compact ? 8.0 : ToneSpacing.sm);
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ToneConquestBrandLockup(
                                markSize: markSize,
                                vertical: true,
                                showTagline: true,
                              ),
                              SizedBox(height: logoGap),
                              _StartupHeading(
                                size: tight ? 23 : (compact ? 25 : ToneTypeScale.display),
                                align: TextAlign.center,
                              ),
                              SizedBox(height: sectionGap),
                              _StartupConnectionCard(
                                tight: tight,
                                connected: connected,
                                busy: widget.controller.busy,
                                info: info,
                                onPrimary: connected ? _openRig : _connect,
                                onSecondary: _openRig,
                                onRefresh: widget.controller.busy ? null : _refreshAudio,
                                primaryFullWidth: false,
                              ),
                              SizedBox(height: tight ? 8 : 12),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 460),
                                child: _StartupSetupGuide(
                                  expanded: _guideExpanded,
                                  onToggle: _toggleGuide,
                                  onOpenAudioSettings: _openAudioSettings,
                                ),
                              ),
                              if (!tight && !compact) ...[
                                const SizedBox(height: 12),
                                const _StartupFeatures(),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  ({String title, String detail, IconData icon, Color color}) _audioStatusInfo(
    EngineStatus? status,
    bool connected,
    bool hasInput,
  ) {
    if (status == null || widget.controller.audioSearching) {
      return (
        title: 'Checking audio connection',
        detail: 'Looking for your audio interface.',
        icon: Icons.sync_rounded,
        color: _slate2,
      );
    }
    if (!status.available) {
      return (
        title: 'Audio engine unavailable',
        detail: 'You can still open the rig and edit tones.',
        icon: Icons.error_outline_rounded,
        color: const Color(0xFFFF8B80),
      );
    }
    final device = status.deviceName.trim().isNotEmpty
        ? status.deviceName.trim()
        : 'Audio interface';
    if (connected && hasInput) {
      final rate = status.sampleRate > 0
          ? '${(status.sampleRate / 1000).toStringAsFixed(status.sampleRate % 1000 == 0 ? 0 : 1)} kHz · '
          : '';
      return (
        title: '$device ready',
        detail: '${rate}Guitar input found.',
        icon: Icons.check_circle_rounded,
        color: const Color(0xFF34C759),
      );
    }
    if (connected) {
      return (
        title: '$device connected',
        detail: 'No guitar input found. Check the cable or input setting.',
        icon: Icons.warning_amber_rounded,
        color: const Color(0xFFF5A524),
      );
    }
    return (
      title: 'Waiting for an audio interface',
      detail: 'Plug in a USB interface, then tap Connect guitar.',
      icon: Icons.cable_rounded,
      color: _slate2,
    );
  }
}

class _StartupHeading extends StatelessWidget {
  const _StartupHeading({required this.size, required this.align});

  final double size;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        'Connect your guitar',
        textAlign: align,
        style: TextStyle(
          color: _white,
          fontSize: size,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          height: 1.1,
        ),
      ),
    );
  }
}

class _StartupConnectionCard extends StatelessWidget {
  const _StartupConnectionCard({
    required this.tight,
    required this.connected,
    required this.busy,
    required this.info,
    required this.onPrimary,
    required this.onSecondary,
    required this.onRefresh,
    required this.primaryFullWidth,
  });

  final bool tight;
  final bool connected;
  final bool busy;
  final ({String title, String detail, IconData icon, Color color}) info;
  final VoidCallback onPrimary;
  final VoidCallback onSecondary;
  final VoidCallback? onRefresh;
  final bool primaryFullWidth;

  @override
  Widget build(BuildContext context) {
    final buttonHeight = tight ? ToneControlMetrics.minTapTarget : 48.0;
    final primary = SizedBox(
      width: primaryFullWidth ? double.infinity : 270,
      height: buttonHeight,
      child: FilledButton.icon(
        key: const ValueKey('startup-connect-button'),
        onPressed: busy ? null : onPrimary,
        icon: busy
            ? const SizedBox(
                width: ToneControlMetrics.compactProgressIndicator,
                height: ToneControlMetrics.compactProgressIndicator,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _slate0,
                ),
              )
            : Icon(connected ? Icons.arrow_forward_rounded : Icons.cable_rounded),
        label: Text(
          busy
              ? 'Connecting…'
              : connected
                  ? 'Open Rig'
                  : 'Connect guitar',
        ),
        style: FilledButton.styleFrom(
          backgroundColor: _cyan,
          foregroundColor: _slate0,
          padding: EdgeInsets.zero,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ToneRadii.surface),
          ),
        ),
      ),
    );
    final secondary = TextButton(
      key: const ValueKey('startup-open-rig-button'),
      onPressed: onSecondary,
      style: TextButton.styleFrom(
        minimumSize: Size(0, buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.sm),
        foregroundColor: _white,
      ),
      child: const Text('Open Rig without connecting'),
    );
    final statusRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Semantics(
            container: true,
            liveRegion: true,
            label: 'Audio status: ${info.title}. ${info.detail}',
            excludeSemantics: true,
            child: Row(
              children: [
                Container(
                  width: tight ? 30 : 34,
                  height: tight ? 30 : 34,
                  decoration: BoxDecoration(
                    color: info.color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: info.color.withValues(alpha: 0.35)),
                  ),
                  child: Icon(info.icon, color: info.color, size: tight ? 17 : 19),
                ),
                const SizedBox(width: ToneSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        info.title,
                        key: const ValueKey('startup-audio-status'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _white,
                          fontSize: tight ? ToneTypeScale.bodySmall : ToneTypeScale.label,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: ToneSpacing.nano),
                      Text(
                        info.detail,
                        key: const ValueKey('startup-audio-status-detail'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _slate2,
                          fontSize: ToneTypeScale.caption,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: ToneSpacing.xxs),
        IconButton(
          key: const ValueKey('startup-refresh-button'),
          tooltip: 'Refresh audio',
          onPressed: onRefresh,
          constraints: BoxConstraints.tightFor(
            width: ToneControlMetrics.minTapTarget,
            height: ToneControlMetrics.minTapTarget,
          ),
          icon: const Icon(Icons.refresh_rounded, color: _slate2, size: 20),
        ),
      ],
    );
    final card = Container(
      key: const ValueKey('startup-connection-card'),
      padding: EdgeInsets.all(tight ? ToneSpacing.dense : ToneSpacing.medium),
      decoration: BoxDecoration(
        color: const Color(0xFF111B28).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(ToneRadii.expanded),
        border: Border.all(color: const Color(0x1FFFFFFF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          statusRow,
          SizedBox(height: tight ? ToneSpacing.xs : ToneSpacing.sm),
          Center(child: primary),
          SizedBox(height: tight ? 0 : ToneSpacing.xxs),
          Center(child: secondary),
        ],
      ),
    );
    return card;
  }
}

class _StartupSetupGuide extends StatelessWidget {
  const _StartupSetupGuide({
    required this.expanded,
    required this.onToggle,
    required this.onOpenAudioSettings,
  });

  static const _steps = [
    'Plug your USB audio interface into your phone or tablet with a USB cable or adapter.',
    'Connect your guitar to the interface input. Turn on the interface if it has a power switch.',
    'Tap Connect guitar. To pick your interface or guitar input, open Settings → Audio connection.',
  ];

  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onOpenAudioSettings;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'First-time setup guide',
      child: Container(
        key: const ValueKey('startup-setup-guide'),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
        decoration: BoxDecoration(
          color: const Color(0xFF111B28).withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(ToneRadii.control),
          border: Border.all(color: const Color(0x1FFFFFFF)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.menu_book_outlined, color: _teal, size: 18),
                const SizedBox(width: ToneSpacing.xs),
                const Expanded(
                  child: Text(
                    'First-time setup',
                    style: TextStyle(
                      color: _white,
                      fontSize: ToneTypeScale.bodySmall,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Tooltip(
                  message: expanded ? 'Hide setup guide' : 'Show setup guide',
                  child: Semantics(
                    button: true,
                    expanded: expanded,
                    label: expanded ? 'Hide setup guide' : 'Show setup guide',
                    child: TextButton(
                      key: const ValueKey('startup-guide-toggle'),
                      onPressed: onToggle,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, ToneControlMetrics.minTapTarget),
                        padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.xs),
                        foregroundColor: _teal,
                      ),
                      child: Text(expanded ? 'Hide' : 'Show'),
                    ),
                  ),
                ),
              ],
            ),
            if (expanded) ...[
              const SizedBox(height: 2),
              for (var i = 0; i < _steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(top: ToneSpacing.tight),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Container(
                          width: 20,
                          height: 20,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _teal.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              color: _teal,
                              fontSize: ToneTypeScale.caption,
                              fontWeight: FontWeight.w800,
                              height: 1.0,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: ToneSpacing.xs),
                      Expanded(
                        child: Text(
                          _steps[i],
                          key: ValueKey('startup-guide-step-${i + 1}'),
                          style: const TextStyle(
                            color: _slate2,
                            fontSize: ToneTypeScale.caption,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 2),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('startup-open-audio-settings'),
                  onPressed: onOpenAudioSettings,
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: const Text('Open Settings audio connection'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, ToneControlMetrics.minTapTarget),
                    padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.xs),
                    foregroundColor: _teal,
                    textStyle: const TextStyle(
                      fontSize: ToneTypeScale.caption,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const Text(
                'No interface? Tap Open Rig without connecting to try the rig now.',
                style: TextStyle(
                  color: Color(0xFF8FA3BA),
                  fontSize: ToneTypeScale.caption,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StartupFeatures extends StatelessWidget {
  const _StartupFeatures();

  static const _items = [
    (Icons.person_off_outlined, 'No account needed'),
    (Icons.offline_bolt_outlined, 'Works offline'),
    (Icons.tune_rounded, 'Tuner · Metronome · Backing track'),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: ToneSpacing.xs,
      runSpacing: ToneSpacing.xs,
      children: [
        for (final item in _items)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: ToneSpacing.xs,
              vertical: ToneSpacing.tightPlus,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFF142132),
              borderRadius: BorderRadius.circular(ToneRadii.pill),
              border: Border.all(color: const Color(0x1FFFFFFF)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(item.$1, color: _teal, size: 15),
                const SizedBox(width: ToneSpacing.tight),
                Text(
                  item.$2,
                  style: const TextStyle(
                    color: _slate2,
                    fontSize: ToneTypeScale.caption,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class ToneConquestShell extends StatefulWidget {
  const ToneConquestShell({
    super.key,
    required this.controller,
    this.initialChain,
    this.initialTabIndex = 0,
  });

  final ToneController controller;
  final List<String?>? initialChain;
  final int initialTabIndex;

  @override
  State<ToneConquestShell> createState() => _ToneConquestShellState();
}

enum _RigView { workspace, practice, gig }

class _ToneConquestShellState extends State<ToneConquestShell> {
  static const _labels = ['Rig', 'Community', 'Library', 'Settings'];
  int _selectedIndex = 0;
  rig.RigMode _rigMode = rig.RigMode.preset;
  rig.RigMode _gigMode = rig.RigMode.preset;
  _RigView _rigView = _RigView.workspace;

  @override
  void initState() {
    super.initState();
    if (widget.initialTabIndex >= 0 && widget.initialTabIndex < _labels.length) {
      _selectedIndex = widget.initialTabIndex;
    }
    if (widget.initialChain != null) {
      widget.controller.updateRigState(chainLayout: widget.initialChain);
    }
    EngineChannel.installAudioDeviceListener(_handleAudioDevicesChanged);
    widget.controller.midi.onCommand = _handleMidiCommand;
    unawaited(widget.controller.midi.refreshDevices(silent: true));
    widget.controller.refreshStatus();
    _restoreSession();
  }

  @override
  void dispose() {
    widget.controller.midi.onCommand = null;
    EngineChannel.removeAudioDeviceListener(_handleAudioDevicesChanged);
    super.dispose();
  }

  Future<void> _stepPresetMidi(int delta) async {
    final presets = widget.controller.presets;
    if (presets.isEmpty) return;
    final current = presets.indexWhere(
      (preset) => preset.id == widget.controller.currentPresetId,
    );
    final next = current < 0
        ? 0
        : (current + delta + presets.length) % presets.length;
    await widget.controller.loadPresetAt(next);
  }

  Future<void> _handleMidiCommand(MidiCommand command) async {
    if (!mounted) return;
    final controller = widget.controller;
    switch (command.type) {
      case MidiCommandType.programChange:
        final slot = command.program ?? 0;
        if (slot >= 0 && slot < 10) {
          await controller.loadPresetAt(slot);
        }
      case MidiCommandType.nrpn:
        final id = command.paramId;
        if (id != null) await controller.setParameter(id, command.normalized);
      case MidiCommandType.controlChange:
        final cc = command.controller ?? -1;
        final value = command.value;
        if (cc == 0) {
          final mode = value == 0
              ? rig.RigMode.preset
              : value == 1
                  ? rig.RigMode.scene
                  : rig.RigMode.stomp;
          setState(() {
            _rigMode = mode;
            _gigMode = mode;
            _rigView = _RigView.workspace;
          });
        } else if (cc == 1) {
          await controller.selectScene(value.clamp(0, 7));
        } else if (cc == 2) {
          await _stepPresetMidi(-1);
        } else if (cc == 3) {
          await _stepPresetMidi(1);
        } else if (cc == 5 && value >= 64) {
          controller.tapTempo();
        } else if (cc >= 20 && cc <= 27 && value >= 64) {
          await controller.toggleStompSwitch(cc - 20);
        }
    }
  }

  Future<void> _handleAudioDevicesChanged() async {
    if (!mounted) return;
    await widget.controller.refreshStatus();
  }

  Future<void> _restoreSession() async {
    await widget.controller.loadPresets();
    if (widget.initialChain != null) {
      await widget.controller.restoreLastSession();
      return;
    }
    await widget.controller.restoreStartupPreset();
  }

  Widget _audioStatusDot(bool compact, bool online) {
    final size = compact ? 10.0 : 12.0;
    final color = online
        ? const Color(0xFF34C759)
        : const Color(0xFFE5484D);
    return Container(
      key: const ValueKey('audio-status-indicator'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.45),
            blurRadius: 6,
          ),
        ],
      ),
    );
  }

  void _selectDestination(int index, bool isWide) {
    setState(() => _selectedIndex = index);
    if (!isWide) Navigator.of(context).pop();
  }

  Future<void> _openToolDialog(String tool) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final screen = MediaQuery.sizeOf(dialogContext);
        final compact = screen.height < 460;
        return Dialog(
          backgroundColor: const Color(0xFF0B111A),
          insetPadding: EdgeInsets.all(compact ? 8 : ToneSpacing.md),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0x24FFFFFF)),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 920,
              maxHeight: screen.height * (compact ? 0.94 : 0.90),
            ),
            child: ToolsScreen(
              controller: widget.controller,
              active: true,
              tool: tool,
            ),
          ),
        );
      },
    );
  }

  Future<void> _toggleRigRecording() async {
    final controller = widget.controller;
    if (controller.recording) {
      final stopped = await controller.stopRecording();
      if (!mounted) return;
      final path = controller.recordingPath;
      _showNotice(
        context,
        stopped
            ? (path != null && path.isNotEmpty
                ? 'Recording saved to $path.'
                : 'Recording stopped.')
            : 'Recording could not be stopped.',
      );
    } else {
      final started = await controller.startRecording();
      if (!mounted) return;
      _showNotice(
        context,
        started
            ? 'Recording started.'
            : 'Recording could not start. Start the audio engine first.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isLandscape = screen.width > screen.height;
    final isWide = screen.width >= 700 || isLandscape;
    final shortLandscape = isLandscape && screen.height < 520;
    final compactMeters = screen.width < 720;

    final narrow = screen.width < 700;
    final showMeters = screen.width >= 560;
    final onModeChange = (rig.RigMode mode) => setState(() {
          _rigMode = mode;
          _gigMode = mode;
          _rigView = _RigView.workspace;
        });
    final workspacePage = switch (_rigMode) {
      rig.RigMode.preset => rig.RigWorkspaceScreen(
          controller: widget.controller,
          mode: rig.RigMode.preset,
          initialChain: widget.controller.chainLayout,
          onModeChange: onModeChange,
        ),
      rig.RigMode.scene => rig.SceneModeScreen(
          controller: widget.controller,
          initialChain: widget.controller.chainLayout,
          onModeChange: onModeChange,
        ),
      rig.RigMode.stomp => rig.StompModeScreen(
          controller: widget.controller,
          initialChain: widget.controller.chainLayout,
          onModeChange: onModeChange,
        ),
    };
    final rigPage = switch (_rigView) {
      _RigView.workspace => workspacePage,
      _RigView.practice => rig.PracticeModeScreen(
          controller: widget.controller,
          onExit: () => setState(() => _rigView = _RigView.workspace),
          onGigView: () => setState(() {
            _rigMode = _gigMode;
            _rigView = _RigView.gig;
          }),
          onOpenTool: (tool) => _openToolDialog(tool),
          onToggleRecord: () => unawaited(_toggleRigRecording()),
        ),
      _RigView.gig => rig.GigViewScreen(
          controller: widget.controller,
          mode: _gigMode,
          onModeChanged: (mode) => setState(() {
            _gigMode = mode;
            _rigMode = mode;
          }),
          onExit: () => setState(() => _rigView = _RigView.workspace),
          onPractice: () => setState(() => _rigView = _RigView.practice),
        ),
    };
    final pages = <Widget>[
      rigPage,
      CommunityScreen(controller: widget.controller),
      LibraryScreen(controller: widget.controller),
      SettingsScreen(controller: widget.controller),
    ];

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final audioReady = widget.controller.status?.audioOpen ?? false;
        return Scaffold(
          appBar: AppBar(
            toolbarHeight: shortLandscape ? 48 : kToolbarHeight,
            titleSpacing: narrow ? 0 : null,
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ToneConquestMark(size: shortLandscape ? 21 : 25),
                if (!narrow || _selectedIndex != 0) ...[
                  const SizedBox(width: ToneSpacing.inline),
                  Text(
                    _labels[_selectedIndex],
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: shortLandscape ? 15 : null,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              if (_selectedIndex == 0) ...[
                _RigModeSwitch(
                  mode: _rigView == _RigView.workspace ? _rigMode : _gigMode,
                  compact: narrow,
                  onChanged: (mode) => setState(() {
                    _rigMode = mode;
                    _gigMode = mode;
                    _rigView = _RigView.workspace;
                  }),
                ),
                const SizedBox(width: ToneSpacing.xxs),
                _RigQuickTools(
                  compact: screen.width < 1000,
                  recording: widget.controller.recording,
                  recordingBusy: widget.controller.recordingBusy,
                  bpm: widget.controller.bpm,
                  practiceActive: _rigView == _RigView.practice,
                  gigActive: _rigView == _RigView.gig,
                  onTapTempo: () => widget.controller.tapTempo(),
                  onPractice: () => setState(() {
                    _rigView = _rigView == _RigView.practice
                        ? _RigView.workspace
                        : _RigView.practice;
                  }),
                  onGig: () => setState(() {
                    if (_rigView == _RigView.gig) {
                      _rigView = _RigView.workspace;
                    } else {
                      _gigMode = _rigMode;
                      _rigView = _RigView.gig;
                    }
                  }),
                  onTuner: () => _openToolDialog('tuner'),
                  onMetronome: () => _openToolDialog('metronome'),
                  onRecord: _toggleRigRecording,
                ),
                SizedBox(width: shortLandscape ? 4 : 8),
              ],
              if (showMeters) ...[
                _LiveSystemMeters(
                  controller: widget.controller,
                  compact: compactMeters,
                ),
                SizedBox(width: shortLandscape ? 6 : 10),
              ],
              Padding(
                padding: EdgeInsets.only(
                  right: shortLandscape
                      ? ToneSpacing.tight
                      : narrow
                          ? ToneSpacing.sm
                          : ToneSpacing.cardInset,
                ),
                child: audioReady
                    ? Tooltip(
                        message: 'Audio online',
                        child: Semantics(
                          label: 'Audio online',
                          child: _audioStatusDot(shortLandscape, true),
                        ),
                      )
                    : Semantics(
                        button: true,
                        label: 'Audio offline. Connect audio',
                        child: Tooltip(
                          message: 'Connect audio',
                          excludeFromSemantics: true,
                          child: InkWell(
                            key: const ValueKey('audio-connect-button'),
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => widget.controller.connect(),
                            child: SizedBox(
                              width: ToneControlMetrics.minTapTarget,
                              height: ToneControlMetrics.minTapTarget,
                              child: Center(
                                child: _audioStatusDot(shortLandscape, false),
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
          drawer: isWide
              ? null
              : Drawer(
                  backgroundColor: _slate1,
                  child: _Sidebar(
                    selectedIndex: _selectedIndex,
                    onSelected: (index) => _selectDestination(index, isWide),
                  ),
                ),
          body: isWide
              ? Row(
                  children: [
                    _Sidebar(
                      selectedIndex: _selectedIndex,
                      onSelected: (index) => _selectDestination(index, isWide),
                    ),
                    const VerticalDivider(width: 1, color: Color(0x1AFFFFFF)),
                    Expanded(
                      child: IndexedStack(
                        index: _selectedIndex,
                        children: pages,
                      ),
                    ),
                  ],
                )
              : IndexedStack(
                  index: _selectedIndex,
                  children: pages,
                ),
        );
      },
    );
  }
}

class _RigQuickTools extends StatelessWidget {
  const _RigQuickTools({
    this.compact = false,
    required this.recording,
    required this.recordingBusy,
    required this.bpm,
    required this.practiceActive,
    required this.gigActive,
    required this.onTapTempo,
    required this.onPractice,
    required this.onGig,
    required this.onTuner,
    required this.onMetronome,
    required this.onRecord,
  });

  final bool compact;
  final bool recording;
  final bool recordingBusy;
  final double bpm;
  final bool practiceActive;
  final bool gigActive;
  final VoidCallback onTapTempo;
  final VoidCallback onPractice;
  final VoidCallback onGig;
  final VoidCallback onTuner;
  final VoidCallback onMetronome;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    Widget tool({
      required Key key,
      required String tooltip,
      required IconData icon,
      required Color color,
      required VoidCallback? onPressed,
    }) {
      return IconButton(
        key: key,
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(
          width: ToneControlMetrics.minTapTarget,
          height: ToneControlMetrics.minTapTarget,
        ),
        iconSize: 20,
        onPressed: onPressed,
        icon: Icon(icon, color: color),
      );
    }

    if (compact) {
      // Narrow app bars keep the tuner and metronome visible and fold the
      // other tools into one 44 px menu.
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tool(
            key: const ValueKey('rig-tuner-button'),
            tooltip: 'Tuner',
            icon: Icons.speed_rounded,
            color: _slate2,
            onPressed: onTuner,
          ),
          tool(
            key: const ValueKey('rig-metronome-button'),
            tooltip: 'Metronome',
            icon: Icons.av_timer_rounded,
            color: _slate2,
            onPressed: onMetronome,
          ),
          SizedBox(
            width: ToneControlMetrics.minTapTarget,
            height: ToneControlMetrics.minTapTarget,
            child: PopupMenuButton<String>(
              key: const ValueKey('rig-tools-menu'),
              tooltip: 'More rig tools',
              padding: EdgeInsets.zero,
              color: const Color(0xFF1B1B1B),
              position: PopupMenuPosition.under,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ToneRadii.control),
              ),
              icon: Icon(
                Icons.more_horiz_rounded,
                color: practiceActive || gigActive || recording ? _cyan : _slate2,
                size: 20,
              ),
              onSelected: (value) {
                switch (value) {
                  case 'tap':
                    onTapTempo();
                  case 'practice':
                    onPractice();
                  case 'gig':
                    onGig();
                  case 'record':
                    onRecord();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem<String>(
                  key: const ValueKey('rig-tap-tempo-menu'),
                  value: 'tap',
                  height: 44,
                  child: Text('Tap tempo · ${bpm.round()} BPM'),
                ),
                PopupMenuItem<String>(
                  key: const ValueKey('rig-practice-menu'),
                  value: 'practice',
                  height: 44,
                  child: Text(practiceActive ? 'Exit Practice Mode' : 'Practice Mode'),
                ),
                PopupMenuItem<String>(
                  key: const ValueKey('rig-gig-menu'),
                  value: 'gig',
                  height: 44,
                  child: Text(gigActive ? 'Exit Gig View' : 'Gig View'),
                ),
                PopupMenuItem<String>(
                  key: const ValueKey('rig-record-menu'),
                  value: 'record',
                  enabled: !recordingBusy,
                  height: 44,
                  child: Text(recording ? 'Stop recording' : 'Record'),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: 'Tap tempo · ${bpm.round()} BPM',
          child: Semantics(
            button: true,
            label: 'Tap tempo, ${bpm.round()} beats per minute',
            child: InkWell(
              key: const ValueKey('rig-tap-tempo-button'),
              borderRadius: BorderRadius.circular(8),
              onTap: onTapTempo,
              child: SizedBox(
                width: 46,
                height: ToneControlMetrics.minTapTarget,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'TAP',
                      style: TextStyle(
                        color: _slate2,
                        fontSize: ToneTypeScale.caption,
                        fontWeight: FontWeight.w800,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${bpm.round()}',
                      key: const ValueKey('rig-bpm-value'),
                      style: const TextStyle(
                        color: _white,
                        fontSize: ToneTypeScale.bodySmall,
                        fontWeight: FontWeight.w800,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        tool(
          key: const ValueKey('rig-practice-button'),
          tooltip: practiceActive ? 'Exit Practice Mode' : 'Practice Mode',
          icon: Icons.school_outlined,
          color: practiceActive ? _cyan : _slate2,
          onPressed: onPractice,
        ),
        tool(
          key: const ValueKey('rig-gig-button'),
          tooltip: gigActive ? 'Exit Gig View' : 'Gig View',
          icon: Icons.fullscreen_rounded,
          color: gigActive ? _cyan : _slate2,
          onPressed: onGig,
        ),
        tool(
          key: const ValueKey('rig-tuner-button'),
          tooltip: 'Tuner',
          icon: Icons.speed_rounded,
          color: _slate2,
          onPressed: onTuner,
        ),
        tool(
          key: const ValueKey('rig-metronome-button'),
          tooltip: 'Metronome',
          icon: Icons.av_timer_rounded,
          color: _slate2,
          onPressed: onMetronome,
        ),
        tool(
          key: const ValueKey('rig-record-button'),
          tooltip: recording ? 'Stop recording' : 'Record',
          icon: recording
              ? Icons.stop_circle_rounded
              : Icons.fiber_manual_record_rounded,
          color: recording ? const Color(0xFFE5484D) : _slate2,
          onPressed: recordingBusy ? null : onRecord,
        ),
      ],
    );
  }
}

class _RigModeSwitch extends StatelessWidget {
  const _RigModeSwitch({
    required this.mode,
    required this.onChanged,
    this.compact = false,
  });

  final rig.RigMode mode;
  final ValueChanged<rig.RigMode> onChanged;
  final bool compact;

  static const _modes = [
    (rig.RigMode.preset, 'PRESET', 'rig-mode-preset', Icons.layers_rounded),
    (rig.RigMode.scene, 'SCENE', 'rig-mode-scene', Icons.photo_library_outlined),
    (rig.RigMode.stomp, 'STOMP', 'rig-mode-stomp', Icons.grid_view_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(ToneSpacing.nano),
      decoration: BoxDecoration(
        color: _slate1.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(ToneRadii.control),
        border: Border.all(color: _white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in _modes)
            Tooltip(
              message: '${entry.$2} mode',
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: mode == entry.$1
                      ? _cyan.withValues(alpha: 0.18)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(ToneRadii.compact),
                  border: mode == entry.$1
                      ? Border.all(color: _cyan.withValues(alpha: 0.28))
                      : null,
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(ToneRadii.compact),
                  child: InkWell(
                    key: ValueKey(entry.$3),
                    onTap: () => onChanged(entry.$1),
                    borderRadius: BorderRadius.circular(ToneRadii.compact),
                    child: SizedBox(
                      width: compact
                          ? ToneControlMetrics.minTapTarget
                          : ToneControlMetrics.modeSegmentWidth,
                      height: compact
                          ? ToneControlMetrics.minTapTarget
                          : ToneControlMetrics.modeSegmentHeight,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            entry.$4,
                            size: compact ? 15 : 11,
                            color: mode == entry.$1 ? _cyan : _slate2,
                          ),
                          if (!compact) ...[
                            const SizedBox(width: ToneSpacing.xxs),
                            Flexible(
                              child: Text(
                                entry.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: mode == entry.$1 ? _white : _slate2,
                                  fontSize: ToneTypeScale.caption,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _items = [
    ('Rig', Icons.tune_rounded),
    ('Community', Icons.people_alt_outlined),
    ('Library', Icons.library_music_outlined),
    ('Settings', Icons.settings_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 1100;
    return Container(
      width: compact ? 58 : 188,
      color: const Color(0xFF080D15),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? ToneSpacing.xs : ToneSpacing.md, ToneSpacing.sm, compact ? ToneSpacing.xs : ToneSpacing.md, ToneSpacing.cardInset),
              child: compact
                  ? const ToneConquestMark(size: 40)
                  : const ToneConquestBrandLockup(
                      markSize: 34,
                      showTagline: true,
                    ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                  for (var i = 0; i < _items.length; i++)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: compact ? ToneSpacing.xs : ToneSpacing.dense, vertical: ToneSpacing.micro),
                      child: Semantics(
                        button: true,
                        selected: selectedIndex == i,
                        label: _items[i].$1,
                        child: Tooltip(
                        message: _items[i].$1,
                        excludeFromSemantics: true,
                        child: Material(
                          color: selectedIndex == i
                              ? _cyan.withValues(alpha: 0.13)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(ToneRadii.surface),
                          child: InkWell(
                            onTap: () => onSelected(i),
                            borderRadius: BorderRadius.circular(ToneRadii.surface),
                            child: SizedBox(
                              height: ToneControlMetrics.navigationItemHeight,
                              child: Padding(
                                padding: EdgeInsets.symmetric(horizontal: compact ? ToneSpacing.xs : ToneSpacing.sm),
                                child: compact
                                    ? Center(
                                        child: Icon(
                                          _items[i].$2,
                                          color: selectedIndex == i ? _cyan : _slate2,
                                          size: 22,
                                        ),
                                      )
                                    : Row(
                                        children: [
                                          Icon(
                                            _items[i].$2,
                                            color: selectedIndex == i ? _cyan : _slate2,
                                            size: 20,
                                          ),
                                          const SizedBox(width: ToneSpacing.densePlus),
                                          Text(
                                            _items[i].$1,
                                            style: TextStyle(
                                              color: selectedIndex == i ? _white : _slate2,
                                              fontSize: ToneTypeScale.bodySmall,
                                              fontWeight: selectedIndex == i
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                            ),
                                          ),
                                          const Spacer(),
                                          if (selectedIndex == i)
                                            Container(
                                              width: 5,
                                              height: 5,
                                              decoration: const BoxDecoration(
                                                color: _cyan,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      ),
                    ),
      
                  ],
                ),
              ),
            ),
            if (!compact)
              const Padding(
                padding: EdgeInsets.only(bottom: ToneSpacing.md),
                child: Text(
                  'ANDROID · LANDSCAPE',
                  style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption, letterSpacing: 0.8),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key, required this.controller});

  final ToneController controller;

  Future<void> _import(BuildContext context) async {
    try {
      final imported = await controller.importPreset();
      if (!imported || !context.mounted) return;
      _showNotice(context, 'Preset imported into your Library.');
    } catch (error) {
      if (!context.mounted) return;
      _showNotice(context, 'Import failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(ToneSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionHeading(eyebrow: 'PRESET EXCHANGE', title: 'Community'),
              const SizedBox(height: ToneSpacing.cardInset),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ToneSpacing.cardInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.biotech_rounded, color: _cyan),
                          SizedBox(width: ToneSpacing.dense),
                          Text(
                            'Tone DNA',
                            style: TextStyle(
                              color: _white,
                              fontSize: ToneTypeScale.titleEmphasis,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: ToneSpacing.tight),
                      const Text(
                        'Learn your favorite tones from your saved presets and get new variations for the rig on screen. Apply a change or save it as a new preset.',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.body),
                      ),
                      const SizedBox(height: ToneSpacing.md),
                      FilledButton.icon(
                        key: const ValueKey('community-open-tone-dna'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ToneDnaPage(controller: controller),
                          ),
                        ),
                        icon: const Icon(Icons.biotech_rounded),
                        label: const Text('Open Tone DNA'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ToneSpacing.cardInset),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ToneSpacing.cardInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.language_rounded, color: _cyan),
                          SizedBox(width: ToneSpacing.dense),
                          Text(
                            'TONE3000',
                            style: TextStyle(
                              color: _white,
                              fontSize: ToneTypeScale.titleEmphasis,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: ToneSpacing.tight),
                      const Text(
                        'Browse the TONE3000 website inside the app. Sign in, download NAM captures into your library, and upload your own captures and tones.',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.body),
                      ),
                      const SizedBox(height: ToneSpacing.md),
                      FilledButton.icon(
                        key: const ValueKey('community-open-tone3000'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => Tone3000Page(
                              onLibraryChanged: controller.refreshNamModels,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.open_in_new_rounded),
                        label: const Text('Open TONE3000'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ToneSpacing.cardInset),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ToneSpacing.cardInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Preset exchange',
                        style: TextStyle(
                          color: _white,
                          fontSize: ToneTypeScale.titleEmphasis,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: ToneSpacing.tight),
                      const Text(
                        'Import a Tone Conquest preset file, export or share a saved preset, or share the rig on screen with its scenes and routing. Scenes can also be sent from Scene Mode, and IRs and NAM captures from Library.',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.body),
                      ),
                      const SizedBox(height: ToneSpacing.md),
                      Wrap(
                        spacing: ToneSpacing.dense,
                        runSpacing: ToneSpacing.dense,
                        children: [
                          FilledButton.icon(
                            key: const ValueKey('community-import-preset'),
                            onPressed: () => _import(context),
                            icon: const Icon(Icons.file_upload_outlined),
                            label: const Text('Import preset'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('community-export-current-rig'),
                            onPressed: () => _runPresetAction(
                              context,
                              controller.exportCurrentRig,
                              'Current rig exported.',
                              silentSuccess: false,
                            ),
                            icon: const Icon(Icons.download_rounded),
                            label: const Text('Export current rig'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('community-share-current-rig'),
                            onPressed: () => _runPresetAction(
                              context,
                              controller.shareCurrentRig,
                              'Share sheet opened.',
                              silentSuccess: false,
                            ),
                            icon: const Icon(Icons.ios_share_rounded),
                            label: const Text('Share current rig'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => controller.loadPresets(),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Refresh'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ToneSpacing.cardInset),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Your shareable presets',
                      style: TextStyle(
                        color: _white,
                        fontSize: ToneTypeScale.title,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${controller.presets.length}',
                    style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.bodySmall),
                  ),
                ],
              ),
              const SizedBox(height: ToneSpacing.dense),
              if (controller.presets.isEmpty)
                _EmptyState(
                  icon: Icons.people_outline_rounded,
                  title: 'No presets to share',
                  description: 'Import a preset or save a tone in Library first.',
                  actionLabel: 'Save a tone',
                  onAction: () => controller.saveCurrentPreset(
                    controller.currentPresetName ?? 'My Rig',
                  ),
                )
              else
                for (final preset in controller.presets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: ToneSpacing.inline),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.graphic_eq_rounded, color: _cyan),
                        title: Text(preset.name, style: const TextStyle(color: _white)),
                        subtitle: const Text(
                          'Local preset · ready to share',
                          style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                        ),
                        trailing: Wrap(
                          spacing: ToneSpacing.nano,
                          children: [
                            IconButton(
                              tooltip: 'Export JSON',
                              onPressed: () => _runPresetAction(
                                context,
                                () => controller.exportPreset(preset.id),
                                'Preset exported.',
                              ),
                              icon: const Icon(Icons.download_rounded, color: _cyan),
                            ),
                            IconButton(
                              tooltip: 'Share preset',
                              onPressed: () => _runPresetAction(
                                context,
                                () => controller.sharePreset(preset.id),
                                'Share sheet opened.',
                              ),
                              icon: const Icon(Icons.ios_share_rounded, color: _cyan),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.controller});

  final ToneController controller;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

enum _LibraryCategory { amp, cab, nam }

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _search = TextEditingController();
  _LibraryCategory _category = _LibraryCategory.amp;

  @override
  void initState() {
    super.initState();
    widget.controller.refreshNamModels();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _runNamLibraryAction(
    Future<bool> Function() action,
    String successMessage,
  ) async {
    final succeeded = await action();
    if (!mounted) return;
    if (succeeded) {
      _showNotice(context, successMessage);
    } else {
      final error = widget.controller.namModelError;
      if (error != null && error.isNotEmpty) _showNotice(context, error);
    }
  }

  Future<void> _importNamModel() async {
    await _runNamLibraryAction(
      widget.controller.selectNamModel,
      'NAM capture imported and selected.',
    );
  }

  Future<void> _importAmpModel() async {
    await _runNamLibraryAction(
      widget.controller.selectNamModel,
      'Amp capture loaded and selected.',
    );
  }

  void _loadLibraryBlock(rig.ToneLibraryBlock block) {
    final added = widget.controller.addBlockToRig(block.id);
    _showNotice(
      context,
      added
          ? 'Added ${block.name} to the rig.'
          : 'The rig has no empty slot. Remove a block first.',
    );
  }

  Future<void> _loadIr() async {
    final loaded = await widget.controller.selectIr();
    if (!mounted) return;
    if (loaded) {
      final name = widget.controller.irName;
      _showNotice(
        context,
        name == null || name.isEmpty
            ? 'Impulse response loaded.'
            : 'Loaded impulse response $name.',
      );
    } else {
      final error = widget.controller.irError;
      if (error != null && error.isNotEmpty) _showNotice(context, error);
    }
  }

  Future<void> _unloadIr() async {
    final unloaded = await widget.controller.unloadIr();
    if (!mounted) return;
    if (unloaded) {
      _showNotice(context, 'Built-in cabinet impulse restored.');
    } else {
      final error = widget.controller.irError;
      if (error != null && error.isNotEmpty) _showNotice(context, error);
    }
  }

  Future<void> _exportIr() async {
    final exported = await widget.controller.exportIr();
    if (!mounted) return;
    if (exported) {
      _showNotice(context, 'Impulse response exported.');
    } else {
      final error = widget.controller.irError;
      if (error != null && error.isNotEmpty) _showNotice(context, error);
    }
  }

  Future<void> _shareIr() async {
    final shared = await widget.controller.shareIr();
    if (!mounted) return;
    if (shared) {
      _showNotice(context, 'Share sheet opened.');
    } else {
      final error = widget.controller.irError;
      if (error != null && error.isNotEmpty) _showNotice(context, error);
    }
  }

  Future<void> _loadNamModel(NamModelSummary model) async {
    await _runNamLibraryAction(
      () => widget.controller.loadNamModel(model.id),
      'Loaded ${model.name}.',
    );
  }

  Future<void> _showNamModelDetails(NamModelSummary model) async {
    final compatibility = await widget.controller.probeNamModel(model.id);
    if (!mounted || compatibility == null) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('NAM model details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _InfoRow(label: 'Capture', value: model.name),
            const SizedBox(height: ToneSpacing.smPlus),
            _InfoRow(label: 'Model sample rate', value: compatibility.sampleRateLabel),
            const SizedBox(height: ToneSpacing.smPlus),
            _InfoRow(label: 'Channels', value: compatibility.channelLabel),
            const SizedBox(height: ToneSpacing.smPlus),
            _InfoRow(
              label: 'Arbitrary rates',
              value: compatibility.supportsArbitrarySampleRate ? 'Supported' : 'No',
            ),
            const SizedBox(height: ToneSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  compatibility.compatible ? Icons.check_circle_rounded : Icons.error_rounded,
                  color: compatibility.compatible ? _cyan : const Color(0xFFFF8B80),
                ),
                const SizedBox(width: ToneSpacing.sm),
                Expanded(
                  child: Text(
                    compatibility.compatibilityLabel,
                    style: TextStyle(
                      color: compatibility.compatible ? _white : const Color(0xFFFF8B80),
                      fontSize: ToneTypeScale.bodySmall,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteNamModel(NamModelSummary model) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete NAM capture?'),
        content: Text(
          model.loaded
              ? 'Delete "${model.name}"? The loaded capture will be unloaded first.'
              : model.selected
                  ? 'Delete "${model.name}"? This removes the selected capture from this device.'
                  : 'Delete "${model.name}" from this device?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('delete-nam-model-confirm'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runNamLibraryAction(
      () => widget.controller.deleteNamModel(model.id),
      'NAM capture deleted.',
    );
  }

  Future<void> _saveCurrent() async {
    final name = await _promptForText(context, 'Save preset', 'My tone');
    if (name == null) return;
    await _runPresetAction(
      context,
      () => widget.controller.saveCurrentPreset(name),
      'Preset saved to Library.',
      silentSuccess: true,
    );
  }

  Future<void> _rename(PresetSummary preset) async {
    final name = await _promptForText(context, 'Rename preset', preset.name);
    if (name == null) return;
    await _runPresetAction(
      context,
      () => widget.controller.renamePreset(preset.id, name),
      'Preset renamed.',
      silentSuccess: true,
    );
  }

  Future<bool> _confirmDiscardEdits() async {
    if (!widget.controller.hasUnsavedChanges) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        content: const Text(
          'This preset has edits that are not saved. If you switch presets, these edits will be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('discard-edits-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _reset(PresetSummary preset) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset preset?'),
        content: Text(
          'Reset "${preset.name}" to factory settings? Edits, scenes, and stomp setup for this preset will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('preset-reset-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _runPresetAction(
      context,
      () => widget.controller.resetBuiltinPreset(preset.id),
      'Preset reset to factory settings.',
      silentSuccess: true,
    );
  }

  Future<void> _delete(PresetSummary preset) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete preset?'),
        content: Text('Delete "${preset.name}" from this device?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _runPresetAction(
      context,
      () => widget.controller.deletePreset(preset.id),
      'Preset deleted.',
      silentSuccess: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final query = _search.text.trim().toLowerCase();
        final presets = widget.controller.presets
            .where((preset) => preset.name.toLowerCase().contains(query))
            .toList();

        return SingleChildScrollView(
          padding: const EdgeInsets.all(ToneSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: _SectionHeading(eyebrow: 'YOUR SOUNDS', title: 'Library'),
                  ),
                  FilledButton.icon(
                    onPressed: _saveCurrent,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Save tone'),
                  ),
                ],
              ),
              const SizedBox(height: ToneSpacing.md),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Search presets',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: ToneSpacing.medium),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Saved presets',
                      style: TextStyle(color: _white, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    '${presets.length} presets',
                    style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.bodySmall),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: widget.controller.loadPresets,
                    icon: const Icon(Icons.refresh_rounded, color: _slate2),
                  ),
                ],
              ),
              const SizedBox(height: ToneSpacing.fine),
              if (presets.isEmpty)
                _EmptyState(
                  icon: Icons.library_music_outlined,
                  title: 'No saved presets',
                  description: 'Save your current rig to keep it in this Library.',
                  actionLabel: 'Save current tone',
                  onAction: _saveCurrent,
                )
              else
                for (final preset in presets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: ToneSpacing.inline),
                    child: Card(
                      child: ListTile(
                        onTap: () async {
                          if (!await _confirmDiscardEdits() || !mounted) return;
                          await _runPresetAction(
                            context,
                            () => widget.controller.loadPreset(preset.id),
                            'Loaded ${preset.name}.',
                            silentSuccess: true,
                          );
                        },
                        leading: const Icon(Icons.graphic_eq_rounded, color: _cyan),
                        title: Text(
                          preset.name,
                          style: const TextStyle(color: _white, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Updated ${_formatDate(preset.updatedAt)}',
                          style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                        ),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Preset actions',
                          onSelected: (action) {
                            switch (action) {
                              case 'rename':
                                _rename(preset);
                              case 'export':
                                _runPresetAction(
                                  context,
                                  () => widget.controller.exportPreset(preset.id),
                                  'Preset exported.',
                                );
                              case 'share':
                                _runPresetAction(
                                  context,
                                  () => widget.controller.sharePreset(preset.id),
                                  'Share sheet opened.',
                                );
                              case 'delete':
                                _delete(preset);
                              case 'reset':
                                _reset(preset);
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(value: 'rename', child: Text('Rename')),
                            const PopupMenuItem(value: 'export', child: Text('Export JSON')),
                            const PopupMenuItem(value: 'share', child: Text('Share')),
                            if (ToneController.isBuiltinPresetId(preset.id))
                              const PopupMenuItem(
                                key: ValueKey('library-preset-reset'),
                                value: 'reset',
                                child: Text('Reset to factory'),
                              ),
                            const PopupMenuItem(value: 'delete', child: Text('Delete')),
                          ],
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: ToneSpacing.mediumPlus),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(
                        ToneSpacing.cardInset,
                        ToneSpacing.cardInset,
                        ToneSpacing.cardInset,
                        ToneSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.category_rounded, color: _cyan),
                          SizedBox(width: ToneSpacing.dense),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'AMP / CAB / NAM',
                                  style: TextStyle(
                                    color: _white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: ToneTypeScale.title,
                                  ),
                                ),
                                SizedBox(height: ToneSpacing.nano),
                                Text(
                                  'Choose one sound source to see only its captures.',
                                  style: TextStyle(
                                    color: _slate2,
                                    fontSize: ToneTypeScale.caption,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        ToneSpacing.cardInset,
                        0,
                        ToneSpacing.cardInset,
                        ToneSpacing.sm,
                      ),
                      child: _LibraryTabs(
                        selected: _category,
                        onChanged: (value) => setState(() => _category = value),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0x1AFFFFFF)),
                    if (_category == _LibraryCategory.amp) ...[
                      ListTile(
                        leading: const Icon(Icons.speaker_rounded, color: _cyan),
                        title: const Text('Amp captures'),
                        subtitle: const Text(
                          'Load a NAM or AIDA-X amp capture (.nam, .aidax or .json).',
                          style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                        ),
                        trailing: FilledButton.tonalIcon(
                          key: const ValueKey('amp-upload-button'),
                          onPressed: widget.controller.namModelBusy
                              ? null
                              : _importAmpModel,
                          icon: const Icon(Icons.file_upload_outlined, size: 17),
                          label: const Text('Load'),
                        ),
                      ),
                      if (widget.controller.namModelBusy)
                        const LinearProgressIndicator(minHeight: 2),
                      const Divider(height: 1, color: Color(0x1AFFFFFF)),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(
                          ToneSpacing.cardInset,
                          ToneSpacing.sm,
                          ToneSpacing.cardInset,
                          ToneSpacing.xxs,
                        ),
                        child: Text(
                          'BUILT-IN AMP MODELS',
                          style: TextStyle(
                            color: _slate2,
                            fontSize: ToneTypeScale.caption,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      for (final model in rig.toneLibraryAmpModels())
                        ListTile(
                          key: ValueKey('library-amp-row-${model.id}'),
                          leading: const Icon(Icons.speaker_rounded, color: _cyan),
                          title: Text(
                            model.name,
                            style: const TextStyle(color: _white, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            model.model,
                            style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                          ),
                          trailing: FilledButton.tonal(
                            key: ValueKey('library-amp-load-${model.id}'),
                            onPressed: () => _loadLibraryBlock(model),
                            child: const Text('Load'),
                          ),
                        ),
                    ],
                    if (_category == _LibraryCategory.cab) ...[
                      ListTile(
                        leading: const Icon(Icons.waves_rounded, color: _cyan),
                      title: const Text('Cab impulse response'),
                      subtitle: Text(
                        widget.controller.irStatusLabel,
                        style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                      ),
                      trailing: Wrap(
                        spacing: ToneSpacing.tight,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilledButton.tonalIcon(
                            key: const ValueKey('ir-load-button'),
                            onPressed: widget.controller.irBusy ? null : _loadIr,
                            icon: const Icon(Icons.file_upload_outlined, size: 17),
                            label: const Text('Load'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('ir-unload-button'),
                            onPressed: (!widget.controller.irBusy &&
                                    (widget.controller.irLoaded ||
                                        widget.controller.irName != null))
                                ? _unloadIr
                                : null,
                            icon: const Icon(Icons.restart_alt_rounded, size: 17),
                            label: const Text('Use built-in'),
                          ),
                          IconButton(
                            key: const ValueKey('ir-export-button'),
                            tooltip: 'Export IR',
                            onPressed: (!widget.controller.irBusy &&
                                    (widget.controller.irLoaded ||
                                        widget.controller.irName != null))
                                ? _exportIr
                                : null,
                            icon: const Icon(
                              Icons.download_rounded,
                              color: _cyan,
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('ir-share-button'),
                            tooltip: 'Share IR',
                            onPressed: (!widget.controller.irBusy &&
                                    (widget.controller.irLoaded ||
                                        widget.controller.irName != null))
                                ? _shareIr
                                : null,
                            icon: const Icon(
                              Icons.ios_share_rounded,
                              color: _cyan,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.controller.irBusy)
                      const LinearProgressIndicator(minHeight: 2),
                    if (widget.controller.irError != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          ToneSpacing.cardInset,
                          ToneSpacing.tight,
                          ToneSpacing.cardInset,
                          ToneSpacing.tight,
                        ),
                        child: Text(
                          widget.controller.irError!,
                          key: const ValueKey('ir-error'),
                          style: const TextStyle(
                            color: Color(0xFFFF8B80),
                            fontSize: ToneTypeScale.caption,
                          ),
                        ),
                      ),
                      for (final model in rig.toneLibraryCabModels())
                        ListTile(
                          key: ValueKey('library-cab-row-${model.id}'),
                          leading: const Icon(Icons.waves_rounded, color: _cyan),
                          title: Text(
                            model.name,
                            style: const TextStyle(color: _white, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            model.model,
                            style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                          ),
                          trailing: FilledButton.tonal(
                            key: ValueKey('library-cab-load-${model.id}'),
                            onPressed: () => _loadLibraryBlock(model),
                            child: const Text('Load'),
                          ),
                        ),
                    ],
                    if (_category == _LibraryCategory.nam) ...[
                      ListTile(
                        leading: const Icon(Icons.graphic_eq_rounded, color: _cyan),
                        title: const Text('NAM captures'),
                      subtitle: Text(
                        '${widget.controller.namModels.length} installed · .nam, .aidax and .json models',
                        style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                      ),
                      trailing: Wrap(
                        spacing: ToneSpacing.tight,
                        children: [
                          IconButton(
                            key: const ValueKey('nam-model-refresh'),
                            tooltip: 'Refresh NAM library',
                            onPressed: widget.controller.namModelBusy
                                ? null
                                : widget.controller.refreshNamModels,
                            icon: const Icon(Icons.refresh_rounded, color: _slate2),
                          ),
                          FilledButton.tonalIcon(
                            key: const ValueKey('nam-model-import'),
                            onPressed: widget.controller.namModelBusy
                                ? null
                                : _importNamModel,
                            icon: const Icon(Icons.file_upload_outlined, size: 17),
                            label: const Text('Load'),
                          ),
                        ],
                      ),
                    ),
                    if (widget.controller.namModelBusy)
                      const LinearProgressIndicator(minHeight: 2),
                    if (widget.controller.namModelError != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          ToneSpacing.cardInset,
                          ToneSpacing.tight,
                          ToneSpacing.cardInset,
                          ToneSpacing.tight,
                        ),
                        child: Text(
                          widget.controller.namModelError!,
                          key: const ValueKey('nam-model-error'),
                          style: const TextStyle(
                            color: Color(0xFFFF8B80),
                            fontSize: ToneTypeScale.caption,
                          ),
                        ),
                      ),
                    const Divider(height: 1, color: Color(0x1AFFFFFF)),
                    if (widget.controller.namModels.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(ToneSpacing.cardInset),
                        child: _EmptyState(
                          icon: Icons.graphic_eq_rounded,
                          title: 'No NAM captures yet',
                          description: 'Import a .nam or AIDA-X .aidax/.json file to keep it on this device and load it into the NAM block.',
                        ),
                      )
                    else
                      for (final model in widget.controller.namModels)
                        ListTile(
                          key: ValueKey('nam-model-row-${model.id}'),
                          leading: Icon(
                            model.loaded
                                ? Icons.check_circle_rounded
                                : model.selected
                                    ? Icons.pending_outlined
                                    : Icons.memory_rounded,
                            color: model.loaded
                                ? _cyan
                                : model.selected
                                    ? const Color(0xFFFFC36B)
                                    : _slate2,
                          ),
                          title: Text(
                            model.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _white, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${_formatBytes(model.sizeBytes)} · Added ${_formatDate(model.updatedAt)}'
                            '${model.loaded ? ' · Active' : model.selected ? ' · Selected, not loaded' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                          ),
                          trailing: Wrap(
                            spacing: ToneSpacing.nano,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              IconButton(
                                key: ValueKey('nam-model-info-${model.id}'),
                                tooltip: 'NAM model details',
                                onPressed: widget.controller.namModelBusy
                                    ? null
                                    : () => _showNamModelDetails(model),
                                icon: const Icon(
                                  Icons.info_outline_rounded,
                                  color: _slate2,
                                ),
                              ),
                              if (!model.loaded)
                                TextButton(
                                  key: ValueKey('nam-model-load-${model.id}'),
                                  onPressed: widget.controller.namModelBusy
                                      ? null
                                      : () => _loadNamModel(model),
                                  child: const Text('Load'),
                                )
                              else
                                const Text(
                                  'LOADED',
                                  style: TextStyle(
                                    color: _cyan,
                                    fontSize: ToneTypeScale.micro,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              IconButton(
                                key: ValueKey('nam-model-export-${model.id}'),
                                tooltip: 'Export NAM capture',
                                onPressed: widget.controller.namModelBusy
                                    ? null
                                    : () => _runNamLibraryAction(
                                          () => widget.controller
                                              .exportNamModel(model.id),
                                          'NAM capture exported.',
                                        ),
                                icon: const Icon(Icons.download_rounded, color: _cyan),
                              ),
                              IconButton(
                                key: ValueKey('nam-model-share-${model.id}'),
                                tooltip: 'Share NAM capture',
                                onPressed: widget.controller.namModelBusy
                                    ? null
                                    : () => _runNamLibraryAction(
                                          () => widget.controller
                                              .shareNamModel(model.id),
                                          'Share sheet opened.',
                                        ),
                                icon: const Icon(Icons.ios_share_rounded, color: _cyan),
                              ),
                              IconButton(
                                key: ValueKey('nam-model-delete-${model.id}'),
                                tooltip: 'Delete NAM capture',
                                onPressed: widget.controller.namModelBusy
                                    ? null
                                    : () => _deleteNamModel(model),
                                icon: const Icon(Icons.delete_outline_rounded, color: _slate2),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}


class _LibraryTabs extends StatelessWidget {
  const _LibraryTabs({required this.selected, required this.onChanged});

  final _LibraryCategory selected;
  final ValueChanged<_LibraryCategory> onChanged;

  static const _items = [
    (_LibraryCategory.amp, 'AMP', 'amp'),
    (_LibraryCategory.cab, 'CAB', 'cab'),
    (_LibraryCategory.nam, 'NAM', 'nam'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1724),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Row(
        children: [
          for (final item in _items)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Semantics(
                  button: true,
                  selected: selected == item.$1,
                  label: '${item.$2} library',
                  child: Material(
                    color: selected == item.$1
                        ? _cyan.withValues(alpha: 0.20)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: ValueKey('library-tab-${item.$3}'),
                      onTap: () => onChanged(item.$1),
                      child: SizedBox(
                        height: 44,
                        child: Center(
                          child: Text(
                            item.$2,
                            style: TextStyle(
                              color: selected == item.$1 ? _white : _slate2,
                              fontSize: ToneTypeScale.bodySmall,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({
    super.key,
    required this.controller,
    required this.active,
    this.tool,
  });

  final ToneController controller;
  final bool active;

  /// When set to 'tuner' or 'metronome', shows only that tool in a compact
  /// dialog opened from the Rig workspace.
  final String? tool;

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  Timer? _pollTimer;
  bool _pollPending = false;
  bool _metronomeBusy = false;
  bool _metronomeEnabled = false;
  double _bpm = 120;
  double _level = 25;
  double _frequencyHz = 0;
  double _a4Reference = 440;
  bool _tunerMute = true;
  int _beatCount = 0;

  static const _a4ReferencePrefsKey = 'tone_conquest_a4_reference';
  static const _tunerMutePrefsKey = 'tone_conquest_tuner_mute';

  bool get _tunerActive => widget.active && widget.tool != 'metronome';

  @override
  void initState() {
    super.initState();
    _bpm = widget.controller.bpm;
    _loadA4Reference();
    _loadTunerMute();
    _syncTuner(_tunerActive);
  }

  Future<void> _loadA4Reference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(_a4ReferencePrefsKey);
      if (!mounted || saved == null || !saved.isFinite) return;
      setState(() => _a4Reference = saved.clamp(430.0, 450.0).toDouble());
    } catch (_) {
      // Keep the standard 440 Hz reference when preferences are unavailable.
    }
  }

  void _changeA4Reference(double value) {
    setState(() => _a4Reference = value.clamp(430.0, 450.0).toDouble());
    unawaited(_persistA4Reference());
  }

  Future<void> _persistA4Reference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_a4ReferencePrefsKey, _a4Reference);
    } catch (_) {
      // Calibration still works for this session without stored preferences.
    }
  }

  Future<void> _loadTunerMute() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(_tunerMutePrefsKey);
      if (!mounted || saved == null) return;
      setState(() => _tunerMute = saved);
      await EngineChannel.setTunerOutputMuted(saved && widget.active);
    } catch (_) {
      // Keep the default mute setting when preferences are unavailable.
    }
  }

  void _setTunerMute(bool muted) {
    setState(() => _tunerMute = muted);
    unawaited(EngineChannel.setTunerOutputMuted(muted && widget.active));
    unawaited(_persistTunerMute());
  }

  Future<void> _persistTunerMute() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_tunerMutePrefsKey, _tunerMute);
    } catch (_) {
      // Mute still works for this session without stored preferences.
    }
  }

  @override
  void didUpdateWidget(covariant ToolsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active || oldWidget.tool != widget.tool) {
      _syncTuner(_tunerActive);
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    EngineChannel.setTunerEnabled(false);
    EngineChannel.setTunerOutputMuted(false);
    EngineChannel.setMetronome(
      bpm: _bpm,
      level: _level / 100,
      enabled: false,
    );
    super.dispose();
  }

  Future<void> _syncTuner(bool active) async {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (active) {
      await EngineChannel.setTunerOutputMuted(_tunerMute);
      await EngineChannel.setTunerEnabled(true);
    } else {
      await EngineChannel.setTunerEnabled(false);
      await EngineChannel.setTunerOutputMuted(false);
    }
    if (!mounted || !active) {
      if (mounted) setState(() => _frequencyHz = 0);
      return;
    }
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 33),
      (_) => _pollTools(),
    );
  }

  Future<void> _pollTools() async {
    if (_pollPending || !_tunerActive) return;
    _pollPending = true;
    try {
      final frequency = await EngineChannel.tunerFrequencyHz();
      final beat = _metronomeEnabled
          ? await EngineChannel.metronomeBeatCount()
          : _beatCount;
      if (!mounted) return;
      if ((frequency - _frequencyHz).abs() > 0.1 || beat != _beatCount) {
        setState(() {
          _frequencyHz = frequency;
          _beatCount = beat;
        });
      }
    } finally {
      _pollPending = false;
    }
  }

  Future<bool> _ensureAudio() async {
    if (widget.controller.isRunning) return true;
    final started = await widget.controller.connect();
    if (!mounted) return false;
    if (!started) {
      _showNotice(context, 'Connect an audio interface or enable an input before using Tools.');
    }
    return started;
  }

  Future<void> _publishMetronome({bool? enabled}) async {
    await EngineChannel.setMetronome(
      bpm: _bpm,
      level: _level / 100,
      enabled: enabled ?? _metronomeEnabled,
    );
  }

  Future<void> _toggleMetronome() async {
    if (_metronomeBusy) return;
    setState(() => _metronomeBusy = true);
    try {
      final nextEnabled = !_metronomeEnabled;
      if (nextEnabled) {
        final connected = await _ensureAudio();
        if (!connected) return;
      }
      final success = await EngineChannel.setMetronome(
        bpm: _bpm,
        level: _level / 100,
        enabled: nextEnabled,
      );
      if (!mounted) return;
      if (success) {
        setState(() {
          _metronomeEnabled = nextEnabled;
          if (nextEnabled) _beatCount = 0;
        });
      } else {
        _showNotice(context, 'The metronome could not be updated.');
      }
    } finally {
      if (mounted) setState(() => _metronomeBusy = false);
    }
  }

  void _changeBpm(double value) {
    final next = value.round().clamp(40, 240).toDouble();
    setState(() => _bpm = next);
    widget.controller.setBpm(next);
    if (_metronomeEnabled) _publishMetronome();
  }

  void _changeLevel(double value) {
    setState(() => _level = value.clamp(0, 100).toDouble());
    if (_metronomeEnabled) _publishMetronome();
  }

  void _tapTempo() {
    widget.controller.tapTempo();
    setState(() => _bpm = widget.controller.bpm);
    if (_metronomeEnabled) _publishMetronome();
    HapticFeedback.selectionClick();
  }

  ({String note, double cents})? get _pitch {
    if (!_frequencyHz.isFinite || _frequencyHz < 40 || _frequencyHz > 1200) {
      return null;
    }
    const notes = [
      'C', 'C♯', 'D', 'D♯', 'E', 'F',
      'F♯', 'G', 'G♯', 'A', 'A♯', 'B',
    ];
    final midi =
        (69 + 12 * math.log(_frequencyHz / _a4Reference) / math.ln2).round();
    if (midi < 28 || midi > 96) return null;
    final reference =
        _a4Reference * math.pow(2, (midi - 69) / 12);
    final cents = 1200 * math.log(_frequencyHz / reference) / math.ln2;
    return (note: notes[midi % 12] + (midi ~/ 12 - 1).toString(), cents: cents);
  }

  Widget _buildTunerCard() {
    final pitch = _pitch;
    final cents = pitch?.cents ?? 0.0;
    final inTune = pitch != null && cents.abs() < 5;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(ToneSpacing.cardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.graphic_eq_rounded, color: _cyan),
                SizedBox(width: ToneSpacing.inline),
                Text('TUNER', style: TextStyle(
                  color: _white, fontSize: ToneTypeScale.body, fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                )),
              ],
            ),
            const SizedBox(height: ToneSpacing.cardInset),
            Text(
              pitch?.note ?? '—',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _white, fontSize: ToneTypeScale.meterLarge, height: 1.05,
                fontWeight: FontWeight.w800, letterSpacing: -1.5,
              ),
            ),
            const SizedBox(height: ToneSpacing.tight),
            Text(
              pitch == null
                  ? 'Play a note to tune'
                  : _frequencyHz.toStringAsFixed(1) + ' Hz  ·  ' +
                      (cents >= 0 ? '+' : '') + cents.toStringAsFixed(1) + ' cents',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.bodySmall),
            ),
            const SizedBox(height: ToneSpacing.smPlus),
            SizedBox(
              height: ToneSpacing.xxl,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final dotLeft = ((cents.clamp(-50.0, 50.0) + 50) / 100 *
                          (constraints.maxWidth - 12))
                      .clamp(0.0, constraints.maxWidth - 12);
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        child: Container(
                          height: 5,
                          decoration: BoxDecoration(
                            color: _slate0,
                            borderRadius: BorderRadius.circular(ToneRadii.small),
                          ),
                        ),
                      ),
                      Container(width: 2, height: 19, color: _slate2),
                      if (pitch != null)
                        Positioned(
                          left: dotLeft,
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: inTune ? _teal : _cyan,
                              shape: BoxShape.circle,
                              border: Border.all(color: _white, width: 1.5),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('FLAT', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
                Text('IN TUNE', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
                Text('SHARP', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
              ],
            ),
            const SizedBox(height: ToneSpacing.medium),
            Row(
              children: [
                const Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'REFERENCE PITCH',
                      style: TextStyle(
                        color: _slate2,
                        fontSize: ToneTypeScale.caption,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: ToneSpacing.xs),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'A4 · ${_a4Reference.round()} Hz',
                      key: const ValueKey('tuner-a4-value'),
                      style: const TextStyle(
                        color: _cyan,
                        fontSize: ToneTypeScale.caption,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: TextButton(
                      key: const ValueKey('tuner-a4-reset'),
                      onPressed: _a4Reference == 440
                          ? null
                          : () => _changeA4Reference(440),
                      child: const Text('Reset'),
                    ),
                  ),
                ),
              ],
            ),
            Center(
              child: SizedBox(
                width: 60,
                height: 60,
                child: ToneKnob(
                  key: const ValueKey('tuner-a4-reference'),
                  value: _a4Reference,
                  min: 430,
                  max: 450,
                  divisions: 20,
                  color: _cyan,
                  label: 'Reference pitch',
                  defaultValue: 440,
                  semanticValue: '${_a4Reference.round()} hertz',
                  onChanged: _changeA4Reference,
                ),
              ),
            ),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('430 Hz', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
                Text('450 Hz', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
              ],
            ),
            const SizedBox(height: ToneSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'MUTE OUTPUT',
                        style: TextStyle(
                          color: _slate2,
                          fontSize: ToneTypeScale.caption,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: ToneSpacing.micro),
                      Text(
                        _tunerMute
                            ? 'Silences output while tuning.'
                            : 'Output stays on while tuning.',
                        style: const TextStyle(
                          color: _slate2,
                          fontSize: ToneTypeScale.caption,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: const ValueKey('tuner-mute-toggle'),
                  value: _tunerMute,
                  onChanged: _setTunerMute,
                ),
              ],
            ),
            const SizedBox(height: ToneSpacing.xs),
            if (!widget.controller.isRunning)
              OutlinedButton.icon(
                onPressed: () => _ensureAudio(),
                icon: const Icon(Icons.cable_rounded, size: 17),
                label: const Text('Connect audio'),
              )
            else
              Text(
                pitch == null
                    ? 'Listening to the selected guitar input'
                    : inTune
                        ? 'IN TUNE'
                        : cents < 0
                            ? 'Tune up'
                            : 'Tune down',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: inTune ? _teal : _slate2,
                  fontWeight: FontWeight.w800,
                  fontSize: ToneTypeScale.caption,
                  letterSpacing: 0.8,
                ),
              ),
            const SizedBox(height: ToneSpacing.xxs),
            const Text(
              'Pitch is measured from the selected input before gate, amp, and effects.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetronomeCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(ToneSpacing.cardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.timer_outlined, color: _cyan),
                SizedBox(width: ToneSpacing.inline),
                Text('METRONOME', style: TextStyle(
                  color: _white, fontSize: ToneTypeScale.body, fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                )),
              ],
            ),
            const SizedBox(height: ToneSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _bpm.round().toString(),
                          style: const TextStyle(
                            color: _white, fontSize: ToneTypeScale.meter, height: 1,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(left: ToneSpacing.tightPlus, bottom: ToneSpacing.fine),
                          child: Text('BPM', style: TextStyle(
                            color: _slate2, fontSize: ToneTypeScale.caption, fontWeight: FontWeight.w700,
                          )),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: ToneSpacing.xs),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: OutlinedButton.icon(
                      onPressed: _tapTempo,
                      icon: const Icon(Icons.touch_app_rounded, size: 16),
                      label: const Text('Tap tempo'),
                    ),
                  ),
                ),
              ],
            ),
            Center(
              child: SizedBox(
                width: 60,
                height: 60,
                child: ToneKnob(
                  key: const ValueKey('metronome-bpm-knob'),
                  value: _bpm,
                  min: 40,
                  max: 240,
                  divisions: 200,
                  color: _cyan,
                  label: 'Tempo',
                  defaultValue: 120,
                  semanticValue: '${_bpm.round()} BPM',
                  onChanged: _changeBpm,
                ),
              ),
            ),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('40', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
                Text('240 BPM', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
              ],
            ),
            const SizedBox(height: ToneSpacing.mediumPlus),
            Row(
              children: [
                const Text('CLICK LEVEL', style: TextStyle(
                  color: _slate2, fontSize: ToneTypeScale.caption, fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                )),
                const Spacer(),
                Text(_level.round().toString() + '%', style: const TextStyle(
                  color: _cyan, fontSize: ToneTypeScale.caption, fontWeight: FontWeight.w800,
                )),
              ],
            ),
            Center(
              child: SizedBox(
                width: 60,
                height: 60,
                child: ToneKnob(
                  key: const ValueKey('metronome-level-knob'),
                  value: _level,
                  min: 0,
                  max: 100,
                  color: _teal,
                  label: 'Click level',
                  defaultValue: 25,
                  semanticValue: '${_level.round()}%',
                  onChanged: _changeLevel,
                ),
              ),
            ),
            const SizedBox(height: ToneSpacing.inline),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var beat = 0; beat < 4; beat++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 90),
                    width: beat == 0 ? 13 : 10,
                    height: beat == 0 ? 13 : 10,
                    margin: const EdgeInsets.symmetric(horizontal: ToneSpacing.xs),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _metronomeEnabled && _beatCount % 4 == beat
                          ? _cyan
                          : _slate0,
                      border: Border.all(
                        color: beat == 0 ? _teal : _slate2.withValues(alpha: 0.4),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: ToneSpacing.mdPlus),
            FilledButton.icon(
              key: const ValueKey('metronome-toggle'),
              onPressed: _metronomeBusy ? null : _toggleMetronome,
              icon: Icon(_metronomeEnabled
                  ? Icons.stop_rounded
                  : Icons.play_arrow_rounded),
              label: Text(_metronomeBusy
                  ? 'Please wait'
                  : _metronomeEnabled
                      ? 'Stop'
                      : 'Start'),
            ),
            const SizedBox(height: ToneSpacing.tightPlus),
            const Text(
              'The click is mixed after the rig, so it does not pass through your guitar effects.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTunerDialogCard() {
    final pitch = _pitch;
    final cents = pitch?.cents ?? 0.0;
    final inTune = pitch != null && cents.abs() < 5;
    final noteText = Text(
      pitch?.note ?? '—',
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: _white,
        fontSize: 128,
        height: 0.92,
        fontWeight: FontWeight.w900,
        letterSpacing: -4,
      ),
    );
    final subtitle = Text(
      pitch == null
          ? 'Play a note to tune'
          : '${_frequencyHz.toStringAsFixed(1)} Hz  ·  '
              '${cents >= 0 ? '+' : ''}${cents.toStringAsFixed(1)} cents',
      textAlign: TextAlign.center,
      style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.bodySmall),
    );
    final meter = SizedBox(
      height: 46,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final dotLeft = ((cents.clamp(-50.0, 50.0) + 50) / 100 *
                  (constraints.maxWidth - 16))
              .clamp(0.0, constraints.maxWidth - 16);
          return Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 0,
                right: 0,
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: _slate0,
                    borderRadius: BorderRadius.circular(ToneRadii.small),
                  ),
                ),
              ),
              Container(width: 3, height: 30, color: _slate2),
              if (pitch != null)
                Positioned(
                  left: dotLeft,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: inTune ? _teal : _cyan,
                      shape: BoxShape.circle,
                      border: Border.all(color: _white, width: 2),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
    final meterLabels = const Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('FLAT', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
        Text('IN TUNE', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
        Text('SHARP', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
      ],
    );
    final reference = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 42,
          height: 42,
          child: ToneKnob(
            key: const ValueKey('tuner-a4-reference'),
            value: _a4Reference,
            min: 430,
            max: 450,
            divisions: 20,
            color: _cyan,
            label: 'Reference pitch',
            defaultValue: 440,
            compact: true,
            semanticValue: '${_a4Reference.round()} hertz',
            onChanged: _changeA4Reference,
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'REFERENCE PITCH',
                        maxLines: 1,
                        style: TextStyle(
                          color: _slate2,
                          fontSize: ToneTypeScale.caption,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'A4 · ${_a4Reference.round()} Hz',
                        key: const ValueKey('tuner-a4-value'),
                        maxLines: 1,
                        style: const TextStyle(
                          color: _cyan,
                          fontSize: ToneTypeScale.caption,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  const Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('430 Hz', style: TextStyle(color: _slate2, fontSize: 11)),
                          SizedBox(width: 4),
                          Text('450 Hz', style: TextStyle(color: _slate2, fontSize: 11)),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 26,
                    child: TextButton(
                      key: const ValueKey('tuner-a4-reset'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 26),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _a4Reference == 440
                          ? null
                          : () => _changeA4Reference(440),
                      child: const Text('Reset', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
    final mute = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'MUTE OUTPUT',
                style: TextStyle(
                  color: _slate2,
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              Text(
                _tunerMute
                    ? 'Silences output while tuning.'
                    : 'Output stays on while tuning.',
                style: const TextStyle(
                  color: _slate2,
                  fontSize: ToneTypeScale.caption,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 34,
          child: FittedBox(
            fit: BoxFit.contain,
            child: Switch(
              key: const ValueKey('tuner-mute-toggle'),
              value: _tunerMute,
              onChanged: _setTunerMute,
            ),
          ),
        ),
      ],
    );
    final action = !widget.controller.isRunning
        ? OutlinedButton.icon(
            onPressed: () => _ensureAudio(),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: const Icon(Icons.cable_rounded, size: 17),
            label: const Text('Connect audio'),
          )
        : Text(
            pitch == null
                ? 'Listening to the selected guitar input'
                : inTune
                    ? 'IN TUNE'
                    : cents < 0
                        ? 'Tune up'
                        : 'Tune down',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: inTune ? _teal : _slate2,
              fontWeight: FontWeight.w800,
              fontSize: ToneTypeScale.caption,
              letterSpacing: 0.8,
            ),
          );
    final footer = const Text(
      'Pitch is measured from the selected input before gate, amp, and effects.',
      textAlign: TextAlign.center,
      style: TextStyle(color: _slate2, fontSize: 12, height: 1.15),
    );
    final header = const Row(
      children: [
        Icon(Icons.graphic_eq_rounded, color: _cyan, size: 20),
        SizedBox(width: ToneSpacing.inline),
        Text(
          'TUNER',
          style: TextStyle(
            color: _white,
            fontSize: ToneTypeScale.body,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.1,
          ),
        ),
      ],
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 520) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        header,
                        Expanded(
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: noteText,
                            ),
                          ),
                        ),
                        subtitle,
                        const SizedBox(height: 8),
                        meter,
                        meterLabels,
                      ],
                    ),
                  ),
                  const SizedBox(width: 22),
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        reference,
                        const Spacer(),
                        mute,
                        const SizedBox(height: 3),
                        action,
                        const SizedBox(height: 4),
                        footer,
                      ],
                    ),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: noteText,
                    ),
                  ),
                ),
                subtitle,
                const SizedBox(height: 8),
                meter,
                meterLabels,
                const SizedBox(height: 12),
                reference,
                const SizedBox(height: 8),
                mute,
                const SizedBox(height: 6),
                action,
                const SizedBox(height: 4),
                footer,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMetronomeDialogCard() {
    final bpmRow = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.bottomLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _bpm.round().toString(),
                  key: const ValueKey('metronome-bpm-value'),
                  style: const TextStyle(
                    color: _white,
                    fontSize: 96,
                    height: 0.9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -3,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 7),
                  child: Text(
                    'BPM',
                    style: TextStyle(
                      color: _slate2,
                      fontSize: ToneTypeScale.caption,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          height: 42,
          child: OutlinedButton.icon(
            key: const ValueKey('metronome-tap-tempo'),
            onPressed: _tapTempo,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 42),
            ),
            icon: const Icon(Icons.touch_app_rounded, size: 17),
            label: const Text('Tap tempo'),
          ),
        ),
      ],
    );
    final bpmKnob = Row(
      children: [
        SizedBox(
          width: 44,
          height: 44,
          child: ToneKnob(
            key: const ValueKey('metronome-bpm-slider'),
            value: _bpm,
            min: 40,
            max: 240,
            divisions: 200,
            color: _cyan,
            label: 'Tempo',
            defaultValue: 120,
            compact: true,
            semanticValue: '${_bpm.round()} BPM',
            onChanged: _changeBpm,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Text(
                    'TEMPO',
                    style: TextStyle(
                      color: _slate2,
                      fontSize: ToneTypeScale.caption,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${_bpm.round()} BPM',
                    style: const TextStyle(
                      color: _cyan,
                      fontSize: ToneTypeScale.caption,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('40', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
                  Text('240 BPM', style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
    final level = Row(
      children: [
        SizedBox(
          width: 44,
          height: 44,
          child: ToneKnob(
            key: const ValueKey('metronome-level-slider'),
            value: _level,
            min: 0,
            max: 100,
            color: _teal,
            label: 'Click level',
            defaultValue: 25,
            compact: true,
            semanticValue: '${_level.round()}%',
            onChanged: _changeLevel,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'CLICK LEVEL',
                style: TextStyle(
                  color: _slate2,
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${_level.round()}%',
                style: const TextStyle(
                  color: _cyan,
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final beats = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var beat = 0; beat < 4; beat++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 90),
            width: beat == 0 ? 16 : 12,
            height: beat == 0 ? 16 : 12,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _metronomeEnabled && _beatCount % 4 == beat
                  ? _cyan
                  : _slate0,
              border: Border.all(
                color: beat == 0 ? _teal : _slate2.withValues(alpha: 0.4),
              ),
            ),
          ),
      ],
    );
    final start = FilledButton.icon(
      key: const ValueKey('metronome-toggle'),
      onPressed: _metronomeBusy ? null : _toggleMetronome,
      style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
      icon: Icon(_metronomeEnabled
          ? Icons.stop_rounded
          : Icons.play_arrow_rounded),
      label: Text(_metronomeBusy
          ? 'Please wait'
          : _metronomeEnabled
              ? 'Stop'
              : 'Start'),
    );
    final footer = const Text(
      'The click is mixed after the rig, so it does not pass through your guitar effects.',
      textAlign: TextAlign.center,
      style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption, height: 1.35),
    );
    final header = const Row(
      children: [
        Icon(Icons.timer_outlined, color: _cyan, size: 20),
        SizedBox(width: ToneSpacing.inline),
        Text(
          'METRONOME',
          style: TextStyle(
            color: _white,
            fontSize: ToneTypeScale.body,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.1,
          ),
        ),
      ],
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 520) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        header,
                        const SizedBox(height: 6),
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: bpmRow,
                          ),
                        ),
                        const SizedBox(height: 4),
                        bpmKnob,
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        level,
                        const SizedBox(height: 10),
                        beats,
                        const Spacer(),
                        start,
                        const SizedBox(height: 8),
                        footer,
                      ],
                    ),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 8),
                SizedBox(height: 86, child: bpmRow),
                bpmKnob,
                const SizedBox(height: 12),
                level,
                const SizedBox(height: 8),
                beats,
                const SizedBox(height: 12),
                start,
                const SizedBox(height: 6),
                footer,
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        if (widget.tool != null) {
          final title = widget.tool == 'tuner' ? 'Tuner' : 'Metronome';
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: _white,
                            fontSize: ToneTypeScale.title,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close_rounded, color: _slate2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: widget.tool == 'tuner'
                      ? _buildTunerDialogCard()
                      : _buildMetronomeDialogCard(),
                ),
              ],
            ),
          );
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 760;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(ToneSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _SectionHeading(eyebrow: 'PERFORMANCE', title: 'Tools'),
                  const SizedBox(height: ToneSpacing.cardInset),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _buildTunerCard()),
                        const SizedBox(width: ToneSpacing.md),
                        Expanded(child: _buildMetronomeCard()),
                      ],
                    )
                  else ...[
                    _buildTunerCard(),
                    const SizedBox(height: ToneSpacing.medium),
                    _buildMetronomeCard(),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final ToneController controller;

  Future<void> _refresh(BuildContext context) async {
    controller.markAudioSearching();
    await controller.refreshStatus();
    await EngineChannel.refreshAudioDevices();
    await controller.refreshAudioDevices();
    if (!context.mounted) return;
    _showNotice(context, 'Audio status refreshed.');
  }

  Future<void> _changeInput(BuildContext context, int? channel) async {
    if (channel == null) return;
    final changed = await EngineChannel.setInputChannel(channel);
    await controller.refreshStatus();
    if (!context.mounted) return;
    _showNotice(
      context,
      changed ? 'Input selection updated.' : 'Input selection could not be changed.',
    );
  }

  Future<void> _loadBackingTrack(BuildContext context) async {
    final loaded = await controller.selectBackingTrack();
    if (!context.mounted) return;
    if (loaded) {
      final name = controller.backingTrackName;
      _showNotice(
        context,
        name == null || name.isEmpty
            ? 'Backing track loaded.'
            : 'Loaded backing track $name.',
      );
    } else {
      final error = controller.backingTrackError;
      if (error != null && error.isNotEmpty) _showNotice(context, error);
    }
  }

  Future<void> _unloadBackingTrack(BuildContext context) async {
    final unloaded = await controller.unloadBackingTrack();
    if (!context.mounted) return;
    if (unloaded) {
      _showNotice(context, 'Backing track removed.');
    } else {
      final error = controller.backingTrackError;
      if (error != null && error.isNotEmpty) _showNotice(context, error);
    }
  }

  Future<void> _toggleBackingTrack(BuildContext context) async {
    final changed = await controller.toggleBackingTrack();
    if (!context.mounted) return;
    if (!changed) _showNotice(context, 'Backing track playback could not be changed.');
  }

  Future<void> _toggleRecording(BuildContext context) async {
    if (controller.recording) {
      final stopped = await controller.stopRecording();
      if (!context.mounted) return;
      final path = controller.recordingPath;
      _showNotice(
        context,
        stopped
            ? (path != null && path.isNotEmpty
                ? 'Recording saved to $path.'
                : 'Recording stopped.')
            : 'Recording could not be stopped.',
      );
    } else {
      final started = await controller.startRecording();
      if (!context.mounted) return;
      _showNotice(
        context,
        started
            ? 'Recording started.'
            : 'Recording could not start. Start the audio engine first.',
      );
    }
  }

  Future<void> _changeBufferMode(BuildContext context, int? mode) async {
    if (mode == null) return;
    final changed = await controller.setAudioBufferMode(mode);
    if (!context.mounted) return;
    _showNotice(
      context,
      changed
          ? 'Latency / buffer updated.'
          : 'Latency / buffer could not be changed.',
    );
  }

  Future<void> _fixGlitches(BuildContext context) async {
    final fixed = await controller.fixAudioGlitches();
    if (!context.mounted) return;
    _showNotice(
      context,
      fixed
          ? 'Glitch fix applied with the largest device buffer.'
          : 'Glitch fix could not be applied.',
    );
  }

  Future<void> _changeDevices(
    BuildContext context, {
    int? inputId,
    int? outputId,
  }) async {
    final status = controller.status;
    final nextInput = inputId ?? status?.inputDeviceId ?? -1;
    final nextOutput = outputId ?? status?.outputDeviceId ?? -1;
    final changed = await controller.setAudioDevices(
      inputId: nextInput,
      outputId: nextOutput,
    );
    if (!context.mounted) return;
    _showNotice(
      context,
      changed ? 'Audio device selection updated.' : 'Audio device selection could not be changed.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([controller, controller.midi]),
      builder: (context, _) {
        final status = controller.status;
        final inputChannels = status?.inputChannels ?? 0;
        final currentChannel = status?.inputChannel ?? -1;
        final selectedChannel = currentChannel >= inputChannels ? -1 : currentChannel;
        final deviceName = status != null && status.deviceName.isNotEmpty
            ? status.deviceName
            : 'Not connected';
        final inputs = controller.audioInputs;
        final outputs = controller.audioOutputs;
        int deviceValue(List<AudioDevice> devices, int? pinned) {
          if (pinned == null) return -1;
          return devices.any((device) => device.id == pinned) ? pinned : -1;
        }
        final selectedInput = deviceValue(inputs, status?.inputDeviceId);
        final selectedOutput = deviceValue(outputs, status?.outputDeviceId);
        final rawBufferMode = status?.bufferMode ?? 1;
        final selectedBufferMode =
            rawBufferMode >= 0 && rawBufferMode <= 3 ? rawBufferMode : 1;
        final bufferSize = status?.bufferSize ?? 0;
        final bufferLatency = status?.bufferLatencyMs ?? 0;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(ToneSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionHeading(eyebrow: 'PREFERENCES', title: 'Settings'),
              const SizedBox(height: ToneSpacing.cardInset),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ToneSpacing.cardInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.usb_rounded, color: _cyan),
                          SizedBox(width: ToneSpacing.dense),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Audio connection',
                                style: TextStyle(
                                  color: _white,
                                  fontSize: ToneTypeScale.title,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: ToneSpacing.cardInset),
                      _AudioConnectionStateCard(
                        controller: controller,
                        onConnect: () async {
                          final connected = await controller.connect();
                          if (!context.mounted) return;
                          _showNotice(
                            context,
                            connected
                                ? 'Audio engine started.'
                                : 'Could not start the audio engine. Check the interface and retry.',
                          );
                        },
                        onSearch: () => _refresh(context),
                      ),
                      const SizedBox(height: ToneSpacing.mdPlus),
                      _InfoRow(
                        label: 'Engine',
                        value: status == null
                            ? 'Checking'
                            : !status.available
                                ? 'Unavailable'
                                : status.running
                                    ? 'Running'
                                    : 'Stopped',
                      ),
                      const SizedBox(height: ToneSpacing.smPlus),
                      _InfoRow(label: 'Device', value: deviceName),
                      const SizedBox(height: ToneSpacing.smPlus),
                      _InfoRow(
                        label: 'Sample rate',
                        value: status != null && status.sampleRate > 0
                            ? '${status.sampleRate} Hz'
                            : '—',
                      ),
                      const SizedBox(height: ToneSpacing.smPlus),
                      _InfoRow(
                        label: 'Buffer',
                        value: bufferSize > 0
                            ? '$bufferSize frames · ${bufferLatency.toStringAsFixed(1)} ms'
                            : '—',
                      ),
                      const SizedBox(height: ToneSpacing.smPlus),
                      _InfoRow(label: 'Input channels', value: inputChannels.toString()),
                      const SizedBox(height: ToneSpacing.mdPlus),
                      const Text(
                        'Input device',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: ToneSpacing.micro),
                      DropdownButton<int>(
                        key: const ValueKey('audio-input-device'),
                        value: selectedInput,
                        isExpanded: true,
                        dropdownColor: _slate1,
                        underline: Container(height: 1, color: _slate2),
                        items: [
                          const DropdownMenuItem(
                            value: -1,
                            child: Text('Automatic (prefer USB)'),
                          ),
                          for (final device in inputs)
                            DropdownMenuItem(
                              value: device.id,
                              child: Text(device.label),
                            ),
                        ],
                        onChanged: (value) => _changeDevices(context, inputId: value),
                      ),
                      const SizedBox(height: ToneSpacing.xs),
                      const Text(
                        'Output device',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: ToneSpacing.micro),
                      DropdownButton<int>(
                        key: const ValueKey('audio-output-device'),
                        value: selectedOutput,
                        isExpanded: true,
                        dropdownColor: _slate1,
                        underline: Container(height: 1, color: _slate2),
                        items: [
                          const DropdownMenuItem(
                            value: -1,
                            child: Text('Automatic (prefer USB)'),
                          ),
                          for (final device in outputs)
                            DropdownMenuItem(
                              value: device.id,
                              child: Text(device.label),
                            ),
                        ],
                        onChanged: (value) => _changeDevices(context, outputId: value),
                      ),
                      const SizedBox(height: ToneSpacing.mdPlus),
                      const Text(
                        'Guitar input',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: ToneSpacing.micro),
                      DropdownButton<int>(
                        value: selectedChannel,
                        isExpanded: true,
                        dropdownColor: _slate1,
                        underline: Container(height: 1, color: _slate2),
                        items: [
                          const DropdownMenuItem(
                            value: -1,
                            child: Text('Auto — follow strongest input'),
                          ),
                          for (var i = 0; i < inputChannels; i++)
                            DropdownMenuItem(
                              value: i,
                              child: Text('Input ${i + 1}'),
                            ),
                        ],
                        onChanged: status?.running == true && inputChannels > 0
                            ? (channel) => _changeInput(context, channel)
                            : null,
                      ),
                      const SizedBox(height: ToneSpacing.xs),
                      const Text(
                        'Latency / buffer',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.bodySmall, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: ToneSpacing.micro),
                      DropdownButton<int>(
                        key: const ValueKey('audio-buffer-mode'),
                        value: selectedBufferMode,
                        isExpanded: true,
                        dropdownColor: _slate1,
                        underline: Container(height: 1, color: _slate2),
                        items: const [
                          DropdownMenuItem(
                            value: 0,
                            child: Text('Low latency (smallest buffer)'),
                          ),
                          DropdownMenuItem(
                            value: 1,
                            child: Text('Balanced (default)'),
                          ),
                          DropdownMenuItem(
                            value: 2,
                            child: Text('Safe (larger buffer)'),
                          ),
                          DropdownMenuItem(
                            value: 3,
                            child: Text('Glitch fix (largest buffer)'),
                          ),
                        ],
                        onChanged: (mode) => _changeBufferMode(context, mode),
                      ),
                      const SizedBox(height: ToneSpacing.xs),
                      const Text(
                        'Changing this reopens the audio device. Use Fix glitches if the sound drops out or crackles.',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                      ),
                      const SizedBox(height: ToneSpacing.xs),
                      Wrap(
                        spacing: ToneSpacing.dense,
                        runSpacing: ToneSpacing.xs,
                        children: [
                          OutlinedButton.icon(
                            key: const ValueKey('audio-fix-glitches-button'),
                            onPressed: () => _fixGlitches(context),
                            icon: const Icon(Icons.healing_rounded, size: 17),
                            label: const Text('Fix glitches'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _refresh(context),
                            icon: const Icon(Icons.refresh_rounded, size: 17),
                            label: const Text('Refresh'),
                          ),
                          if (status?.running == true)
                            OutlinedButton.icon(
                              onPressed: () => _runPresetAction(
                                context,
                                controller.disconnect,
                                'Audio engine stopped.',
                              ),
                              icon: const Icon(Icons.stop_circle_outlined, size: 17),
                              label: const Text('Stop engine'),
                            )
                          else
                            FilledButton.icon(
                              onPressed: () async {
                                final connected = await controller.connect();
                                if (context.mounted) {
                                  _showNotice(
                                    context,
                                    connected ? 'Audio engine started.' : 'Could not start audio engine.',
                                  );
                                }
                              },
                              icon: const Icon(Icons.play_arrow_rounded, size: 17),
                              label: const Text('Start engine'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ToneSpacing.md),
              Card(
                key: const ValueKey('midi-settings-card'),
                child: Padding(
                  padding: const EdgeInsets.all(ToneSpacing.cardInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.music_note_rounded, color: _cyan),
                          const SizedBox(width: ToneSpacing.dense),
                          const Expanded(
                            child: Text(
                              'MIDI control',
                              style: TextStyle(
                                color: _white,
                                fontSize: ToneTypeScale.title,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Container(
                            key: const ValueKey('midi-status'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: ToneSpacing.xs,
                              vertical: ToneSpacing.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: controller.midi.connected
                                  ? const Color(0xFF34C759).withValues(alpha: 0.16)
                                  : const Color(0x1FFFFFFF),
                              borderRadius: BorderRadius.circular(ToneRadii.tiny),
                            ),
                            child: Text(
                              controller.midi.connected
                                  ? 'Connected · ${controller.midi.connectedName ?? 'MIDI'}'
                                  : 'Not connected',
                              style: const TextStyle(
                                color: _white,
                                fontSize: ToneTypeScale.caption,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: ToneSpacing.xs),
                      const Text(
                        'Connect a USB MIDI controller to change presets, scenes, stomp switches, and parameters.',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.bodySmall),
                      ),
                      const SizedBox(height: ToneSpacing.sm),
                      Wrap(
                        spacing: ToneSpacing.xs,
                        runSpacing: ToneSpacing.xs,
                        children: [
                          OutlinedButton.icon(
                            key: const ValueKey('midi-refresh-button'),
                            onPressed: controller.midi.busy
                                ? null
                                : () => controller.midi.refreshDevices(),
                            icon: const Icon(Icons.refresh_rounded, size: 17),
                            label: const Text('Refresh MIDI devices'),
                          ),
                          if (controller.midi.connected)
                            OutlinedButton.icon(
                              key: const ValueKey('midi-disconnect-button'),
                              onPressed: controller.midi.disconnect,
                              icon: const Icon(Icons.link_off_rounded, size: 17),
                              label: const Text('Disconnect'),
                            ),
                          FilledButton.tonalIcon(
                            key: const ValueKey('midi-learn-button'),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => MidiLearnDialog(controller: controller),
                            ),
                            icon: const Icon(Icons.tune_rounded, size: 17),
                            label: const Text('MIDI Learn'),
                          ),
                        ],
                      ),
                      if (controller.midi.error != null) ...[
                        const SizedBox(height: ToneSpacing.xs),
                        Text(
                          controller.midi.error!,
                          key: const ValueKey('midi-error'),
                          style: const TextStyle(
                            color: Color(0xFFFF8B80),
                            fontSize: ToneTypeScale.caption,
                          ),
                        ),
                      ],
                      const SizedBox(height: ToneSpacing.sm),
                      if (controller.midi.devices.isEmpty)
                        const Text(
                          'No USB MIDI devices found. Connect a controller, then tap Refresh.',
                          style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                        )
                      else
                        for (final device in controller.midi.devices)
                          ListTile(
                            key: ValueKey('midi-device-${device.id}'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.cable_rounded,
                              color: device.connected ? const Color(0xFF34C759) : _slate2,
                            ),
                            title: Text(
                              device.name,
                              style: const TextStyle(color: _white),
                            ),
                            subtitle: Text(
                              '${device.inputPorts} in · ${device.outputPorts} out',
                              style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                            ),
                            trailing: device.connected
                                ? const Icon(Icons.check_circle_rounded, color: Color(0xFF34C759))
                                : FilledButton.tonal(
                                    key: ValueKey('midi-connect-${device.id}'),
                                    onPressed: controller.midi.busy
                                        ? null
                                        : () => controller.midi.connect(device),
                                    child: const Text('Connect'),
                                  ),
                          ),
                      const SizedBox(height: ToneSpacing.sm),
                      const Text(
                        'MIDI MAP',
                        style: TextStyle(
                          color: _slate2,
                          fontSize: ToneTypeScale.caption,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: ToneSpacing.xxs),
                      for (final line in midiMappingHelp)
                        Padding(
                          padding: const EdgeInsets.only(bottom: ToneSpacing.xxs),
                          child: Text(
                            line,
                            style: const TextStyle(
                              color: _slate2,
                              fontSize: ToneTypeScale.caption,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ToneSpacing.md),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ToneSpacing.cardInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.fiber_manual_record_rounded, color: _cyan),
                          SizedBox(width: ToneSpacing.dense),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Output recording',
                                style: TextStyle(
                                  color: _white,
                                  fontSize: ToneTypeScale.title,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: ToneSpacing.cardInset),
                      ValueListenableBuilder<int>(
                        valueListenable: controller.meterRevision,
                        builder: (context, _, __) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _InfoRow(
                              label: 'Status',
                              value: controller.recording
                                  ? 'Recording · ${controller.recordingFrames > 0 && (status?.sampleRate ?? 0) > 0 ? '${(controller.recordingFrames / status!.sampleRate).toStringAsFixed(1)} s' : 'active'}'
                                  : (controller.recordingPath != null &&
                                          controller.recordingPath!.isNotEmpty
                                      ? 'Saved · ${controller.recordingPath!.split('/').last}'
                                      : 'Idle'),
                            ),
                            if (controller.recording) ...[
                              const SizedBox(height: ToneSpacing.smPlus),
                              _RecordingMonitor(peak: controller.peak),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: ToneSpacing.mdPlus),
                      Wrap(
                        spacing: ToneSpacing.dense,
                        runSpacing: ToneSpacing.xs,
                        children: [
                          FilledButton.tonalIcon(
                            key: const ValueKey('recording-toggle-button'),
                            onPressed: controller.recordingBusy
                                ? null
                                : () => _toggleRecording(context),
                            icon: Icon(
                              controller.recording
                                  ? Icons.stop_rounded
                                  : Icons.fiber_manual_record_rounded,
                              size: 17,
                            ),
                            label: Text(
                              controller.recording
                                  ? 'Stop recording'
                                  : 'Start recording',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: ToneSpacing.smPlus),
                      const Text(
                        'Records the processed stereo output to a 16-bit WAV file in app storage. The audio callback queues blocks and a dedicated disk thread writes the file.',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ToneSpacing.md),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ToneSpacing.cardInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.shield_rounded, color: _cyan),
                          SizedBox(width: ToneSpacing.dense),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Real-time safety',
                                style: TextStyle(
                                  color: _white,
                                  fontSize: ToneTypeScale.title,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: ToneSpacing.cardInset),
                      _InfoRow(
                        label: 'Output limiter',
                        value: controller.safetyLimiterEnabled
                            ? 'On · tanh soft clip at 0 dBFS'
                            : 'Off',
                      ),
                      ValueListenableBuilder<int>(
                        valueListenable: controller.meterRevision,
                        builder: (context, _, __) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _InfoRow(
                              label: 'Input peak',
                              value: '${(controller.inputPeak * 100).toStringAsFixed(0)}%'
                                  '${controller.inputPeak >= 0.99 ? ' · CLIP' : ''}',
                            ),
                            _InfoRow(
                              label: 'Output peak',
                              value: '${(controller.peak * 100).toStringAsFixed(0)}%'
                                  '${controller.peak >= 0.99 ? ' · CLIP' : ''}',
                            ),
                            _InfoRow(
                              label: 'Feedback risk',
                              value: controller.feedbackLevel >= 0.75
                                  ? 'High'
                                  : controller.feedbackLevel >= 0.35
                                      ? 'Possible'
                                      : 'Low',
                            ),
                            if (controller.inputPeak >= 0.99 ||
                                controller.peak >= 0.99 ||
                                controller.feedbackLevel >= 0.75) ...[
                              const SizedBox(height: ToneSpacing.smPlus),
                              Text(
                                controller.inputPeak >= 0.99
                                    ? 'Input is clipping. Lower input gain or move the mic.'
                                    : controller.feedbackLevel >= 0.75
                                        ? 'Possible feedback. Lower volume or move away from speakers.'
                                        : 'Output is clipping. Lower master or drive level.',
                                key: const ValueKey('safety-warning'),
                                style: const TextStyle(
                                  color: Color(0xFFFF8B80),
                                  fontSize: ToneTypeScale.caption,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: ToneSpacing.mdPlus),
                      Row(
                        children: [
                          const Text(
                            'Output limiter',
                            style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                          ),
                          const SizedBox(width: ToneSpacing.xs),
                          Switch(
                            key: const ValueKey('safety-limiter-switch'),
                            value: controller.safetyLimiterEnabled,
                            onChanged: (value) =>
                                controller.setSafetyLimiter(value),
                          ),
                        ],
                      ),
                      const SizedBox(height: ToneSpacing.smPlus),
                      const Text(
                        'The limiter prevents the final output from exceeding 0 dBFS. Input clipping and feedback are detected from live audio levels.',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                      ),
                                          ],
                  ),
                ),
              ),
                              if (!kReleaseMode) ...[
                const SizedBox(height: ToneSpacing.md),
                StatefulBuilder(
                  builder: (context, setLocalState) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(ToneSpacing.cardInset),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.bug_report_rounded, color: _cyan),
                            SizedBox(width: ToneSpacing.dense),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'Debug audio sampler',
                                  style: TextStyle(
                                    color: _white,
                                    fontSize: ToneTypeScale.title,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: ToneSpacing.cardInset),
                        Text(
                          'Records one row of audio metrics per second to a CSV file in app storage.',
                          style: const TextStyle(
                            color: _slate2,
                            fontSize: ToneTypeScale.caption,
                          ),
                        ),
                        const SizedBox(height: ToneSpacing.smPlus),
                        Wrap(
                          spacing: ToneSpacing.sm,
                          runSpacing: ToneSpacing.sm,
                          children: [
                            FilledButton(
                              onPressed: () => setLocalState(() {
                                AudioSampler.instance.start();
                              }),
                              child: const Text('Start'),
                            ),
                            OutlinedButton(
                              onPressed: AudioSampler.instance.isRunning
                                  ? () async {
                                      final path =
                                          await AudioSampler.instance.stop();
                                      if (!context.mounted) return;
                                      _showNotice(
                                        context,
                                        path == null
                                            ? 'Could not save the CSV file.'
                                            : 'Saved sampler CSV to $path',
                                      );
                                      setLocalState(() {});
                                    }
                                  : null,
                              child: const Text('Stop and save'),
                            ),
                          ],
                        ),
                        const SizedBox(height: ToneSpacing.smPlus),
                        Text(
                          'Samples: ${AudioSampler.instance.sampleCount}'
                          '${AudioSampler.instance.lastPath == null ? '' : '\n${AudioSampler.instance.lastPath}'}',
                          style: const TextStyle(
                            color: _slate2,
                            fontSize: ToneTypeScale.caption,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                ),
              ],
              const SizedBox(height: ToneSpacing.md),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(ToneSpacing.cardInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.library_music_rounded, color: _cyan),
                          SizedBox(width: ToneSpacing.dense),
                          Text(
                            'Backing track',
                            style: TextStyle(
                              color: _white,
                              fontSize: ToneTypeScale.title,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: ToneSpacing.cardInset),
                      _InfoRow(
                        label: 'Track',
                        value: controller.backingTrackStatusLabel,
                      ),
                      if (controller.backingTrackBusy) ...[
                        const SizedBox(height: ToneSpacing.smPlus),
                        const LinearProgressIndicator(minHeight: 2),
                      ],
                      if (controller.backingTrackError != null) ...[
                        const SizedBox(height: ToneSpacing.smPlus),
                        Text(
                          controller.backingTrackError!,
                          key: const ValueKey('backing-track-error'),
                          style: const TextStyle(
                            color: Color(0xFFFF8B80),
                            fontSize: ToneTypeScale.caption,
                          ),
                        ),
                      ],
                      if (controller.backingTrackLoaded) ...[
                        const SizedBox(height: ToneSpacing.smPlus),
                        ValueListenableBuilder<int>(
                          valueListenable: controller.meterRevision,
                          builder: (context, _, __) => LinearProgressIndicator(
                            key: const ValueKey('backing-track-progress'),
                            value: controller.backingTrackProgress,
                            minHeight: 3,
                          ),
                        ),
                      ],
                      const SizedBox(height: ToneSpacing.mdPlus),
                      Wrap(
                        spacing: ToneSpacing.dense,
                        runSpacing: ToneSpacing.xs,
                        children: [
                          FilledButton.tonalIcon(
                            key: const ValueKey('backing-track-load-button'),
                            onPressed: controller.backingTrackBusy
                                ? null
                                : () => _loadBackingTrack(context),
                            icon: const Icon(Icons.file_upload_outlined, size: 17),
                            label: Text(
                              controller.backingTrackName == null
                                  ? 'Load .wav'
                                  : 'Change .wav',
                            ),
                          ),
                          if (controller.backingTrackLoaded)
                            FilledButton.tonalIcon(
                              key: const ValueKey('backing-track-play-button'),
                              onPressed: controller.backingTrackBusy
                                  ? null
                                  : () => _toggleBackingTrack(context),
                              icon: Icon(
                                controller.backingTrackPlaying
                                    ? Icons.stop_rounded
                                    : Icons.play_arrow_rounded,
                                size: 17,
                              ),
                              label: Text(
                                controller.backingTrackPlaying ? 'Stop' : 'Play',
                              ),
                            ),
                          if (controller.backingTrackLoaded ||
                              controller.backingTrackName != null)
                            OutlinedButton.icon(
                              key: const ValueKey('backing-track-unload-button'),
                              onPressed: controller.backingTrackBusy
                                  ? null
                                  : () => _unloadBackingTrack(context),
                              icon: const Icon(Icons.restart_alt_rounded, size: 17),
                              label: const Text('Remove'),
                            ),
                        ],
                      ),
                      if (controller.backingTrackLoaded) ...[
                        const SizedBox(height: ToneSpacing.smPlus),
                        Row(
                          children: [
                            const Text(
                              'Loop',
                              style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                            ),
                            const SizedBox(width: ToneSpacing.xs),
                            Switch(
                              key: const ValueKey('backing-track-loop-switch'),
                              value: controller.backingTrackLoop,
                              onChanged: (value) => controller.setBackingTrackLoop(value),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            const Text(
                              'Volume',
                              style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                            ),
                            const SizedBox(width: ToneSpacing.xs),
                            SizedBox(
                              width: 44,
                              height: 44,
                              child: ToneKnob(
                                key: const ValueKey('backing-track-volume-slider'),
                                value: controller.backingTrackVolume * 100,
                                min: 0,
                                max: 100,
                                color: _cyan,
                                label: 'Backing track volume',
                                defaultValue: 80,
                                compact: true,
                                semanticValue:
                                    '${(controller.backingTrackVolume * 100).round()}%',
                                onChanged: (value) =>
                                    controller.setBackingTrackVolume(value / 100),
                              ),
                            ),
                            const SizedBox(width: ToneSpacing.xs),
                            Text(
                              '${(controller.backingTrackVolume * 100).round()}%',
                              style: const TextStyle(
                                color: _slate2,
                                fontSize: ToneTypeScale.caption,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: ToneSpacing.smPlus),
                      const Text(
                        'Load a mono or stereo PCM/float .wav file up to 10 minutes long. The track is resampled to the device rate and mixed into the output after the rig and metronome.',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: ToneSpacing.md),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.storage_rounded, color: _cyan),
                      title: const Text('Local preset storage'),
                      subtitle: const Text(
                        'Saved in the app-private device storage. No account or cloud connection required.',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                      ),
                      trailing: Text(
                        controller.presets.length.toString(),
                        style: const TextStyle(color: _cyan, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0x1AFFFFFF)),
                    ListTile(
                      key: const ValueKey('settings-show-onboarding'),
                      leading: const Icon(Icons.school_outlined, color: _cyan),
                      title: const Text('Show onboarding'),
                      subtitle: const Text(
                        'See the quick guide to the rig, presets, scenes, and stomp switches.',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, color: _slate2),
                      onTap: () => showOnboardingDialog(context),
                    ),
                    const Divider(height: 1, color: Color(0x1AFFFFFF)),
                    ListTile(
                      leading: const ToneConquestMark(size: 38),
                      title: const Text('About Tone Conquest'),
                      subtitle: const Text(
                        'Version 1.0.0',
                        style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, color: _slate2),
                      onTap: () => showAboutDialog(
                        context: context,
                        applicationIcon: const ToneConquestMark(size: 64),
                        applicationName: 'Tone Conquest',
                        applicationVersion: '1.0.0',
                        applicationLegalese: _legalNote,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: ToneSpacing.medium),
              const Text(
                _legalNote,
                style: TextStyle(color: _slate2, fontSize: ToneTypeScale.caption),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.eyebrow, required this.title});

  final String eyebrow;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: const TextStyle(
            color: _slate2,
            fontSize: ToneTypeScale.caption,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: ToneSpacing.tight),
        Text(
          title,
          style: const TextStyle(
            color: _white,
            fontSize: ToneTypeScale.displaySmall,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.wide, vertical: ToneSpacing.pageInset),
        child: Column(
          children: [
            Icon(icon, color: _slate2, size: 34),
            const SizedBox(height: ToneSpacing.smPlus),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _white,
                fontWeight: FontWeight.w700,
                fontSize: ToneTypeScale.titleSmall,
              ),
            ),
            const SizedBox(height: ToneSpacing.tight),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _slate2, fontSize: ToneTypeScale.bodySmall),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: ToneSpacing.md),
              FilledButton.tonal(
                key: const ValueKey('empty-state-action'),
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LiveSystemMeters extends StatelessWidget {
  const _LiveSystemMeters({
    required this.controller,
    required this.compact,
  });

  final ToneController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: controller.meterRevision,
      builder: (context, _, __) => _SystemMeters(
        input: controller.inputPeak,
        output: controller.peak,
        cpu: controller.cpuLoad,
        memory: controller.memoryUsage,
        compact: compact,
      ),
    );
  }
}

class _SystemMeters extends StatelessWidget {
  const _SystemMeters({
    required this.input,
    required this.output,
    required this.cpu,
    required this.memory,
    required this.compact,
  });

  final double input;
  final double output;
  final double cpu;
  final double memory;
  final bool compact;

  static const Color _hot = Color(0xFFFF8B80);

  static double _unit(double value) =>
      value.isFinite ? value.clamp(0.0, 1.0).toDouble() : 0.0;

  static String _percent(double value) =>
      '${(_unit(value) * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final inputFill = _unit(input);
    final outputFill = _unit(output);
    final cpuFill = _unit(cpu / 100);
    final memoryFill = _unit(memory / 100);
    final width = compact ? 26.0 : 40.0;
    final gap = compact ? ToneSpacing.xxs : ToneSpacing.tight;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? ToneSpacing.xxs : ToneSpacing.tight,
        vertical: ToneSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: _slate1.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(ToneRadii.control),
        border: Border.all(color: _white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SystemMeter(
            id: 'in',
            label: 'IN',
            width: width,
            value: inputFill,
            color: inputFill >= 0.99 ? _hot : _teal,
            readout: 'IN ${_percent(inputFill)}',
          ),
          SizedBox(width: gap),
          _SystemMeter(
            id: 'out',
            label: 'OUT',
            width: width,
            value: outputFill,
            color: outputFill >= 0.99 ? _hot : _teal,
            readout: 'OUT ${_percent(outputFill)}',
          ),
          SizedBox(width: gap),
          _SystemMeter(
            id: 'cpu',
            label: 'CPU',
            width: width,
            value: cpuFill,
            color: cpuFill >= 0.85 ? _hot : _cyan,
            readout: 'CPU ${_percent(cpuFill)}',
          ),
          SizedBox(width: gap),
          _SystemMeter(
            id: 'memory',
            label: 'MEM',
            width: width,
            value: memoryFill,
            color: memoryFill >= 0.9 ? _hot : _cyan,
            readout: 'MEMORY ${_percent(memoryFill)}',
          ),
        ],
      ),
    );
  }
}

class _SystemMeter extends StatelessWidget {
  const _SystemMeter({
    required this.id,
    required this.label,
    required this.width,
    required this.value,
    required this.color,
    required this.readout,
  });

  final String id;
  final String label;
  final double width;
  final double value;
  final Color color;
  final String readout;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      key: ValueKey('meter-$id'),
      message: readout,
      child: Semantics(
        label: readout,
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  color: _slate2,
                  fontSize: ToneTypeScale.micro,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: ToneSpacing.nano),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: SizedBox(
                  height: 4,
                  child: ColoredBox(
                    color: const Color(0xFF0B1320),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: value,
                      heightFactor: 1,
                      child: ColoredBox(color: color),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: ToneSpacing.nano),
              Text(
                readout.split(' ').last,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _slate2,
                  fontSize: ToneTypeScale.micro,
                  fontWeight: FontWeight.w700,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordingMonitor extends StatefulWidget {
  const _RecordingMonitor({required this.peak});

  final double peak;

  @override
  State<_RecordingMonitor> createState() => _RecordingMonitorState();
}

class _RecordingMonitorState extends State<_RecordingMonitor> {
  static const _barCount = 56;
  final List<double> _levels =
      List<double>.filled(_barCount, 0, growable: true);
  double _heldPeak = 0;

  @override
  void initState() {
    super.initState();
    _append(widget.peak);
  }

  @override
  void didUpdateWidget(covariant _RecordingMonitor oldWidget) {
    super.didUpdateWidget(oldWidget);
    _append(widget.peak);
  }

  void _append(double peak) {
    final next = peak.isFinite ? peak.clamp(0.0, 1.0).toDouble() : 0.0;
    _levels.removeAt(0);
    _levels.add(next);
    _heldPeak = math.max(next, _heldPeak * 0.94);
  }

  @override
  Widget build(BuildContext context) {
    final peak = widget.peak.isFinite
        ? widget.peak.clamp(0.0, 1.0).toDouble()
        : 0.0;
    final peakDb = peak > 0.0001 ? 20 * math.log(peak) / math.ln10 : -96.0;
    final clipping = peak >= 0.99;
    return Container(
      key: const ValueKey('recording-monitor'),
      padding: const EdgeInsets.all(ToneSpacing.sm),
      decoration: BoxDecoration(
        color: _slate0,
        borderRadius: BorderRadius.circular(ToneRadii.tile),
        border: Border.all(color: const Color(0x24FFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.graphic_eq_rounded, color: _teal, size: 16),
              const SizedBox(width: ToneSpacing.tight),
              const Text(
                'LIVE OUTPUT',
                style: TextStyle(
                  color: _slate2,
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              Text(
                '${peakDb.toStringAsFixed(1)} dBFS',
                key: const ValueKey('recording-peak-readout'),
                style: TextStyle(
                  color: clipping ? const Color(0xFFFF8B80) : _teal,
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: ToneSpacing.xs),
              Container(
                key: const ValueKey('recording-clip-indicator'),
                padding: const EdgeInsets.symmetric(
                  horizontal: ToneSpacing.tight,
                  vertical: ToneSpacing.nano,
                ),
                decoration: BoxDecoration(
                  color: clipping
                      ? const Color(0xFFFF8B80).withValues(alpha: 0.18)
                      : _slate1,
                  borderRadius: BorderRadius.circular(ToneRadii.tiny),
                  border: Border.all(
                    color: clipping
                        ? const Color(0xFFFF8B80)
                        : const Color(0x24FFFFFF),
                  ),
                ),
                child: Text(
                  clipping ? 'CLIP' : 'PEAK',
                  style: TextStyle(
                    color: clipping ? const Color(0xFFFF8B80) : _slate2,
                    fontSize: ToneTypeScale.micro,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: ToneSpacing.xs),
          SizedBox(
            height: 52,
            child: CustomPaint(
              key: const ValueKey('recording-waveform'),
              painter: _RecordingWaveformPainter(
                levels: List<double>.unmodifiable(_levels),
                heldPeak: _heldPeak,
                clipping: clipping,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordingWaveformPainter extends CustomPainter {
  const _RecordingWaveformPainter({
    required this.levels,
    required this.heldPeak,
    required this.clipping,
  });

  final List<double> levels;
  final double heldPeak;
  final bool clipping;

  @override
  void paint(Canvas canvas, Size size) {
    final background = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(6),
    );
    canvas.drawRRect(background, Paint()..color = const Color(0xFF0A121C));
    final midY = size.height / 2;
    canvas.drawLine(
      Offset(0, midY),
      Offset(size.width, midY),
      Paint()
        ..color = const Color(0xFF263345)
        ..strokeWidth = 1,
    );
    if (levels.isEmpty) return;
    final barWidth = size.width / levels.length;
    final maxAmplitude = size.height / 2 - 6;
    for (var i = 0; i < levels.length; i++) {
      final level = levels[i];
      final amplitude = math.max(1.0, level * maxAmplitude);
      final color = level >= 0.99
          ? const Color(0xFFFF8B80)
          : level >= 0.75
              ? _cyan
              : _teal;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            i * barWidth + barWidth * 0.18,
            midY - amplitude,
            math.max(1.0, barWidth * 0.64),
            amplitude * 2,
          ),
          const Radius.circular(1),
        ),
        Paint()..color = color.withValues(alpha: 0.86),
      );
    }
    if (heldPeak > 0.001) {
      final heldY = 4 + (1 - heldPeak) * (size.height - 8);
      canvas.drawLine(
        Offset(0, heldY),
        Offset(size.width, heldY),
        Paint()
          ..color = clipping ? const Color(0xFFFF8B80) : _cyan.withValues(alpha: 0.75)
          ..strokeWidth = 1.2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RecordingWaveformPainter oldDelegate) {
    if (oldDelegate.heldPeak != heldPeak ||
        oldDelegate.clipping != clipping ||
        oldDelegate.levels.length != levels.length) {
      return true;
    }
    for (var i = 0; i < levels.length; i++) {
      if (oldDelegate.levels[i] != levels[i]) return true;
    }
    return false;
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: const TextStyle(color: _slate2),
          ),
        ),
        const SizedBox(width: ToneSpacing.inline),
        Expanded(
          flex: 3,
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: const TextStyle(color: _white, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _AudioConnectionStateCard extends StatelessWidget {
  const _AudioConnectionStateCard({
    required this.controller,
    required this.onConnect,
    required this.onSearch,
  });

  final ToneController controller;
  final VoidCallback onConnect;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final state = controller.audioConnectionState;
    final (icon, color) = switch (state) {
      AudioConnectionState.disconnected => (
          Icons.cable_rounded,
          const Color(0xFFFFB86B),
        ),
      AudioConnectionState.searching => (
          Icons.sync_rounded,
          _teal,
        ),
      AudioConnectionState.permissionRequired => (
          Icons.lock_outline_rounded,
          const Color(0xFFFFC36B),
        ),
      AudioConnectionState.connected => (
          Icons.usb_rounded,
          _teal,
        ),
      AudioConnectionState.initializing => (
          Icons.hourglass_bottom_rounded,
          _teal,
        ),
      AudioConnectionState.ready => (
          Icons.check_circle_rounded,
          const Color(0xFF34C759),
        ),
      AudioConnectionState.unsupported => (
          Icons.error_outline_rounded,
          const Color(0xFFFF8B80),
        ),
      AudioConnectionState.connectionLost => (
          Icons.link_off_rounded,
          const Color(0xFFFF8B80),
        ),
      AudioConnectionState.audioError => (
          Icons.warning_amber_rounded,
          const Color(0xFFFF8B80),
        ),
    };
    final busy = state == AudioConnectionState.searching ||
        state == AudioConnectionState.initializing ||
        state == AudioConnectionState.connected;
    final actionable = state != AudioConnectionState.searching &&
        state != AudioConnectionState.initializing &&
        state != AudioConnectionState.connected;
    final connectAction = state == AudioConnectionState.permissionRequired ||
        state == AudioConnectionState.connectionLost ||
        state == AudioConnectionState.audioError;
    return Container(
      key: const ValueKey('audio-connection-state'),
      padding: const EdgeInsets.all(ToneSpacing.smPlus),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(ToneRadii.tile),
        border: Border.all(color: color.withValues(alpha: 0.36)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: ToneSpacing.tight),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      controller.audioConnectionTitle,
                      style: TextStyle(
                        color: color,
                        fontSize: ToneTypeScale.bodySmall,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: ToneSpacing.nano),
                    Text(
                      controller.audioConnectionDetail,
                      style: const TextStyle(
                        color: _white,
                        fontSize: ToneTypeScale.caption,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (actionable) ...[
            const SizedBox(height: ToneSpacing.tightPlus),
            Align(
              alignment: Alignment.centerRight,
              child: connectAction
                  ? FilledButton.tonalIcon(
                      key: const ValueKey('audio-connection-action'),
                      onPressed: busy ? null : onConnect,
                      icon: const Icon(Icons.cable_rounded, size: 16),
                      label: Text(controller.audioConnectionRecovery),
                    )
                  : OutlinedButton.icon(
                      key: const ValueKey('audio-connection-action'),
                      onPressed: busy ? null : onSearch,
                      icon: const Icon(Icons.search_rounded, size: 16),
                      label: Text(controller.audioConnectionRecovery),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

Future<String?> _promptForText(
  BuildContext context,
  String title,
  String initial,
) async {
  final result = await showDialog<String>(
    context: context,
    builder: (context) => ToneTextPromptDialog(
      title: title,
      initialValue: initial,
      confirmLabel: 'Save',
      fieldLabel: 'Preset name',
    ),
  );
  return result?.trim().isEmpty == true ? null : result;
}

Future<void> _runPresetAction(
  BuildContext context,
  Future<void> Function() action,
  String successMessage, {
  bool silentSuccess = true,
}) async {
  try {
    await action();
    if (!context.mounted || silentSuccess) return;
    _showNotice(context, successMessage);
  } catch (error) {
    if (!context.mounted) return;
    _showNotice(context, 'Operation failed: $error');
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '${bytes} B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}

void _showNotice(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
