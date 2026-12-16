import 'package:flutter/material.dart';

/// Theme: "Modern DSP / Clean Studio".
/// Slate navy panels, cool grey labels, cyan signal path.
const Color _slate0 = Color(0xFF0B1320); // panel background
const Color _slate1 = Color(0xFF1E293B); // raised panel
const Color _slate2 = Color(0xFF94A3B8); // muted label
const Color _cyan = Color(0xFF38BDF8);   // signal path / accent
const Color _teal = Color(0xFF50ACB8);   // secondary accent

const String _legalNote =
    'Tone Conquest is not affiliated with or endorsed by any amplifier, pedal, '
    'or software maker named in its model metadata.';

void main() {
  runApp(const ToneConquestApp());
}

class ToneConquestApp extends StatelessWidget {
  const ToneConquestApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tone Conquest',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _slate0,
        colorScheme: const ColorScheme.dark(
          surface: _slate0,
          primary: _cyan,
          secondary: _teal,
          onSurface: Color(0xFFE2E8F0),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: _slate1,
          foregroundColor: Color(0xFFE2E8F0),
        ),
        cardTheme: const CardThemeData(
          color: _slate1,
          margin: EdgeInsets.all(12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
        ),
        textTheme: const TextTheme(
          bodySmall: TextStyle(color: _slate2),
          bodyMedium: TextStyle(color: Color(0xFFE2E8F0)),
        ),
      ),
      home: const RigScreen(),
    );
  }
}

/// The first-run state: no files yet, but the default tone is built into the
/// engine (Phase 1-2). For now the screen only shows that the app is up, with
/// the default tone and the disclaimer. The rig strip arrives in Phase 5.
class RigScreen extends StatelessWidget {
  const RigScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tone Conquest',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        color: _cyan,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Default tone: clean amp + generated impulse response',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 16),
                ),
                const SizedBox(height: 24),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Build state',
                          style: Theme.of(context)
                              .textTheme.titleMedium
                              ?.copyWith(color: _cyan),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Phase 0: Flutter app with the app id app.toneconquest.\n'
                          'C++ engine skeleton: JUCE 9, one sample rate, one block size.\n'
                          'Audio path, DSP blocks and the UI strip arrive in later phases.',
                        ),
                        const SizedBox(height: 12),
                        const _StatusRow(label: 'Audio path', done: false),
                        const _StatusRow(label: 'DSP blocks', done: false),
                        const _StatusRow(label: 'Rig strip', done: false),
                        const _StatusRow(label: 'Presets', done: false),
                        const _StatusRow(label: 'Tools', done: false),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _legalNote,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: _slate2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle_outline : Icons.radio_button_unchecked,
            size: 18,
            color: done ? _teal : _slate2,
          ),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: Color(0xFFE2E8F0))),
        ],
      ),
    );
  }
}
