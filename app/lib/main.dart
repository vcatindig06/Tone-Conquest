import 'package:flutter/material.dart';

import 'engine.dart';
import 'presets.dart';

const Color _slate0 = Color(0xFF0B1320);
const Color _slate1 = Color(0xFF1E293B);
const Color _slate2 = Color(0xFF94A3B8);
const Color _cyan = Color(0xFF38BDF8);
const Color _teal = Color(0xFF50ACB8);
const Color _white = Color(0xFFE2E8F0);
const String _legalNote =
    'Tone Conquest is not affiliated with or endorsed by any amplifier, pedal, '
    'or software maker named in its model metadata.';

void main() {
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
        scaffoldBackgroundColor: _slate0,
        colorScheme: const ColorScheme.dark(
          surface: _slate0,
          primary: _cyan,
          secondary: _teal,
          onSurface: _white,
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
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: _white.withValues(alpha: 0.06)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _slate0,
          labelStyle: const TextStyle(color: _slate2),
          prefixIconColor: _slate2,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: BorderSide(color: _white.withValues(alpha: 0.09)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: BorderSide(color: _white.withValues(alpha: 0.09)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: _cyan, width: 1.4),
          ),
        ),
      ),
      home: StartupScreen(controller: _controller),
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
  @override
  void initState() {
    super.initState();
    widget.controller.refreshStatus();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: AnimatedBuilder(
                animation: widget.controller,
                builder: (context, _) {
                  final status = widget.controller.status;
                  final connected = status?.audioOpen == true;
                  final hasInput = (status?.inputChannels ?? 0) > 0;

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(
                          color: _cyan.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: _cyan.withValues(alpha: 0.22)),
                        ),
                        child: const Icon(Icons.graphic_eq_rounded, color: _cyan, size: 36),
                      ),
                      const SizedBox(height: 38),
                      Container(
                        width: 172,
                        height: 172,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _cyan.withValues(alpha: 0.06),
                          border: Border.all(color: _cyan.withValues(alpha: 0.2), width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: _cyan.withValues(alpha: 0.08),
                              blurRadius: 46,
                              spreadRadius: 8,
                            ),
                          ],
                        ),
                        child: Center(
                          child: Container(
                            width: 112,
                            height: 112,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _slate1,
                              border: Border.all(color: _cyan.withValues(alpha: 0.28)),
                            ),
                            child: Icon(
                              connected && hasInput
                                  ? Icons.cable_rounded
                                  : Icons.settings_input_component_rounded,
                              color: connected && hasInput ? _teal : _cyan,
                              size: 48,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 30),
                      const Text(
                        'Connect your guitar',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _white,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.6,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: connected ? _teal : _slate2,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Flexible(
                            child: Text(
                              status == null
                                  ? 'Checking audio connection'
                                  : !status.available
                                      ? 'Audio engine unavailable'
                                      : connected && hasInput
                                          ? '${status.deviceName} · guitar input ready'
                                          : connected
                                              ? '${status.deviceName} · no guitar input found'
                                              : 'Waiting for an audio interface',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: _slate2, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: 250,
                        child: FilledButton.icon(
                          onPressed: widget.controller.busy
                              ? null
                              : connected
                                  ? _openRig
                                  : _connect,
                          icon: widget.controller.busy
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _slate0,
                                  ),
                                )
                              : Icon(connected ? Icons.arrow_forward_rounded : Icons.cable_rounded),
                          label: Text(
                            widget.controller.busy
                                ? 'Connecting…'
                                : connected
                                    ? 'Open Rig'
                                    : 'Connect guitar',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: _cyan,
                            foregroundColor: _slate0,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            textStyle: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _openRig,
                        child: const Text('Open Rig without connecting'),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ToneConquestShell extends StatefulWidget {
  const ToneConquestShell({super.key, required this.controller});

  final ToneController controller;

  @override
  State<ToneConquestShell> createState() => _ToneConquestShellState();
}

class _ToneConquestShellState extends State<ToneConquestShell> {
  static const _labels = ['Rig', 'Community', 'Library', 'Settings'];
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.refreshStatus();
    widget.controller.loadPresets();
  }

  void _selectDestination(int index, bool isWide) {
    setState(() => _selectedIndex = index);
    if (!isWide) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    final pages = <Widget>[
      RigWorkspaceScreen(controller: widget.controller),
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
            title: Text(
              _labels[_selectedIndex],
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 18),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    color: _slate1,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.circle,
                        color: audioReady ? _teal : _slate2,
                        size: 8,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        audioReady ? 'Audio ready' : 'Audio offline',
                        style: const TextStyle(color: _slate2, fontSize: 12),
                      ),
                    ],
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

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _destinations = [
    _NavDestination('Rig', Icons.tune_rounded),
    _NavDestination('Community', Icons.people_alt_outlined),
    _NavDestination('Library', Icons.library_music_outlined),
    _NavDestination('Settings', Icons.settings_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 248,
      color: _slate1,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 18, 24),
              child: Row(
                children: [
                  Container(
                    width: 39,
                    height: 39,
                    decoration: BoxDecoration(
                      color: _cyan.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.graphic_eq_rounded, color: _cyan),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'TONE CONQUEST',
                      style: TextStyle(
                        color: _white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'WORKSPACE',
                style: TextStyle(
                  color: _slate2,
                  fontSize: 10,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < _destinations.length; i++)
              _SidebarItem(
                destination: _destinations[i],
                selected: selectedIndex == i,
                onTap: () => onSelected(i),
              ),
            const Spacer(),
            const Divider(color: Color(0x1AFFFFFF), height: 1),
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 17, 22, 19),
              child: Text(
                'TONE CONQUEST',
                style: TextStyle(
                  color: _slate2,
                  fontSize: 10,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavDestination {
  const _NavDestination(this.label, this.icon);

  final String label;
  final IconData icon;
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _NavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Material(
        color: selected ? _cyan.withValues(alpha: 0.13) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
            child: Row(
              children: [
                Icon(destination.icon, color: selected ? _cyan : _slate2, size: 21),
                const SizedBox(width: 13),
                Text(
                  destination.label,
                  style: TextStyle(
                    color: selected ? _white : _slate2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                const Spacer(),
                if (selected)
                  Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(color: _cyan, shape: BoxShape.circle),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RigBlock {
  const _RigBlock({
    required this.id,
    required this.name,
    required this.icon,
    required this.parameterIds,
    this.labels = const [],
  });

  final String id;
  final String name;
  final IconData icon;
  final List<int> parameterIds;
  final List<String> labels;
}

const List<_RigBlock> _rigBlocks = [
  _RigBlock(id: 'input', name: 'Input', icon: Icons.input_rounded, parameterIds: [0], labels: ['Gain']),
  _RigBlock(id: 'gate', name: 'Gate', icon: Icons.shield_outlined, parameterIds: [1], labels: ['Threshold']),
  _RigBlock(id: 'drive', name: 'Drive', icon: Icons.bolt_rounded, parameterIds: [2, 3, 4], labels: ['Gain', 'Tone', 'Level']),
  _RigBlock(id: 'amp', name: 'Amp', icon: Icons.speaker_rounded, parameterIds: [5, 6, 7, 8, 9, 10], labels: ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Level']),
  _RigBlock(id: 'cab', name: 'Cab', icon: Icons.speaker_group_rounded, parameterIds: [11], labels: ['Level']),
  _RigBlock(id: 'eq', name: 'EQ', icon: Icons.graphic_eq_rounded, parameterIds: [12, 13, 14, 15, 16, 17, 18, 19, 20], labels: ['63 Hz', '125 Hz', '250 Hz', '500 Hz', '1 kHz', '2 kHz', '4 kHz', '8 kHz', '12 kHz']),
  _RigBlock(id: 'delay', name: 'Delay', icon: Icons.av_timer_rounded, parameterIds: [21, 22, 23], labels: ['Time', 'Feedback', 'Mix']),
  _RigBlock(id: 'reverb', name: 'Reverb', icon: Icons.water_drop_outlined, parameterIds: [24, 25, 26], labels: ['Room', 'Damping', 'Mix']),
];

class RigWorkspaceScreen extends StatefulWidget {
  const RigWorkspaceScreen({super.key, required this.controller});

  final ToneController controller;

  @override
  State<RigWorkspaceScreen> createState() => _RigWorkspaceScreenState();
}

class _RigWorkspaceScreenState extends State<RigWorkspaceScreen> {
  String _selectedId = 'drive';

  _RigBlock get _selected =>
      _rigBlocks.firstWhere((block) => block.id == _selectedId);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final status = controller.status;
        final selected = _selected;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PEDALBOARD',
                          style: TextStyle(
                            color: _slate2,
                            fontSize: 10,
                            letterSpacing: 1.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Signal chain',
                          style: TextStyle(
                            color: _white,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    decoration: BoxDecoration(
                      color: _slate1,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      '2 × 8',
                      style: TextStyle(color: _cyan, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.route_rounded, color: _cyan, size: 19),
                          const SizedBox(width: 9),
                          const Expanded(
                            child: Text(
                              'Effect slots',
                              style: TextStyle(
                                color: _white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            status?.audioOpen == true ? 'ENGINE ON' : 'ENGINE OFF',
                            style: TextStyle(
                              color: status?.audioOpen == true ? _teal : _slate2,
                              fontSize: 10,
                              letterSpacing: 1,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: 8 * (109 + 8),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  for (final block in _rigBlocks.take(4))
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: _PedalTile(
                                        block: block,
                                        enabled: controller.enabled(block.id),
                                        selected: block.id == _selectedId,
                                        onTap: () => setState(() => _selectedId = block.id),
                                        onToggle: () => controller.setEnabled(
                                          block.id,
                                          !controller.enabled(block.id),
                                        ),
                                      ),
                                    ),
                                  for (var i = 0; i < 4; i++)
                                    const Padding(
                                      padding: EdgeInsets.only(right: 8),
                                      child: _EmptyPedalSlot(),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  for (final block in _rigBlocks.skip(4))
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: _PedalTile(
                                        block: block,
                                        enabled: controller.enabled(block.id),
                                        selected: block.id == _selectedId,
                                        onTap: () => setState(() => _selectedId = block.id),
                                        onToggle: () => controller.setEnabled(
                                          block.id,
                                          !controller.enabled(block.id),
                                        ),
                                      ),
                                    ),
                                  for (var i = 0; i < 4; i++)
                                    const Padding(
                                      padding: EdgeInsets.only(right: 8),
                                      child: _EmptyPedalSlot(),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 11),
                      const Text(
                        'Eight active DSP stages are available in this engine build. Empty positions are reserved for additional modules.',
                        style: TextStyle(color: _slate2, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 17),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: _cyan.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(selected.icon, color: _cyan, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  selected.name,
                                  style: const TextStyle(
                                    color: _white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 17,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                const Text(
                                  'DSP parameters',
                                  style: TextStyle(color: _slate2, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            controller.enabled(selected.id) ? 'ACTIVE' : 'BYPASSED',
                            style: const TextStyle(
                              color: _slate2,
                              fontSize: 10,
                              letterSpacing: 1,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Switch.adaptive(
                            value: controller.enabled(selected.id),
                            activeTrackColor: _cyan,
                            onChanged: (value) => controller.setEnabled(selected.id, value),
                          ),
                        ],
                      ),
                      const Divider(height: 28, color: Color(0x1AFFFFFF)),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth >= 720 ? 3 : 2;
                          final itemWidth = (constraints.maxWidth - (columns - 1) * 18) / columns;
                          return Wrap(
                            spacing: 18,
                            runSpacing: 16,
                            children: [
                              for (var i = 0; i < selected.parameterIds.length; i++)
                                SizedBox(
                                  width: itemWidth,
                                  child: _ParameterSlider(
                                    id: selected.parameterIds[i],
                                    label: selected.labels[i],
                                    value: controller.parameter(selected.parameterIds[i]),
                                    onChanged: (value) => controller.setParameter(selected.parameterIds[i], value),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _OutputCard(controller: controller),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.graphic_eq_rounded, color: _cyan, size: 19),
                          const SizedBox(width: 9),
                          const Expanded(
                            child: Text(
                              'Output meter',
                              style: TextStyle(color: _white, fontWeight: FontWeight.w700),
                            ),
                          ),
                          Text(
                            '${(controller.peak * 100).round()}%',
                            style: const TextStyle(color: _cyan, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: controller.peak,
                          minHeight: 8,
                          backgroundColor: _slate0,
                          color: controller.peak >= 0.92 ? Colors.orangeAccent : _teal,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (controller.currentPresetName != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Loaded preset · ${controller.currentPresetName}',
                  style: const TextStyle(color: _slate2, fontSize: 12),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _PedalTile extends StatelessWidget {
  const _PedalTile({
    required this.block,
    required this.enabled,
    required this.selected,
    required this.onTap,
    required this.onToggle,
  });

  final _RigBlock block;
  final bool enabled;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 109,
      height: 91,
      child: Material(
        color: selected ? const Color(0xFF183248) : _slate0,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            padding: const EdgeInsets.fromLTRB(9, 8, 7, 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: selected ? _cyan : _white.withValues(alpha: 0.09),
                width: selected ? 1.4 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(block.icon, size: 18, color: enabled ? _cyan : _slate2),
                    const Spacer(),
                    InkWell(
                      onTap: onToggle,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          Icons.power_settings_new_rounded,
                          size: 16,
                          color: enabled ? _teal : _slate2,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  block.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: enabled ? _white : _slate2,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  height: 3,
                  decoration: BoxDecoration(
                    color: enabled ? _cyan : _slate2.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyPedalSlot extends StatelessWidget {
  const _EmptyPedalSlot();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 109,
      height: 91,
      child: Container(
        decoration: BoxDecoration(
          color: _slate0.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: _white.withValues(alpha: 0.07),
            style: BorderStyle.solid,
          ),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, color: _slate2, size: 19),
            SizedBox(height: 5),
            Text(
              'Empty slot',
              style: TextStyle(color: _slate2, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

class _ParameterSlider extends StatelessWidget {
  const _ParameterSlider({
    required this.id,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final int id;
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  String _formatValue() {
    if (id == 0) return '${((value - 50) * 0.48).toStringAsFixed(1)} dB';
    if (id == 1) return '${(-60 + value * 0.5).toStringAsFixed(1)} dB';
    if ((id >= 6 && id <= 9) || (id >= 12 && id <= 20)) {
      return '${((value - 50) * 0.24).toStringAsFixed(1)} dB';
    }
    if (id == 21) return '${(40 + value * 9.6).round()} ms';
    return '${value.round()}%';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: _white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              _formatValue(),
              style: const TextStyle(
                color: _cyan,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        Slider(
          value: value,
          min: 0,
          max: 100,
          divisions: 100,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _OutputCard extends StatelessWidget {
  const _OutputCard({required this.controller});

  final ToneController controller;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.volume_up_rounded, color: _cyan, size: 20),
                SizedBox(width: 10),
                Text(
                  'Master output',
                  style: TextStyle(color: _white, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _ParameterSlider(
              id: 27,
              label: 'Level',
              value: controller.parameter(27),
              onChanged: (value) => controller.setParameter(27, value),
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
      await controller.importPreset();
      _showNotice(context, 'Preset imported into your Library.');
    } catch (error) {
      _showNotice(context, 'Import failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionHeading(eyebrow: 'PRESET EXCHANGE', title: 'Community'),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Preset exchange',
                        style: TextStyle(
                          color: _white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Import a Tone Conquest preset file, export your own, or share a preset with another player.',
                        style: TextStyle(color: _slate2, fontSize: 13),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: () => _import(context),
                            icon: const Icon(Icons.file_upload_outlined),
                            label: const Text('Import preset'),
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
              const SizedBox(height: 18),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Your shareable presets',
                      style: TextStyle(
                        color: _white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${controller.presets.length}',
                    style: const TextStyle(color: _slate2, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (controller.presets.isEmpty)
                const _EmptyState(
                  icon: Icons.people_outline_rounded,
                  title: 'No presets to share',
                  description: 'Import a preset or save a tone in Library first.',
                )
              else
                for (final preset in controller.presets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.graphic_eq_rounded, color: _cyan),
                        title: Text(preset.name, style: const TextStyle(color: _white)),
                        subtitle: const Text(
                          'Local preset · ready to share',
                          style: TextStyle(color: _slate2, fontSize: 11),
                        ),
                        trailing: Wrap(
                          spacing: 2,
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

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _saveCurrent() async {
    final name = await _promptForText(context, 'Save preset', 'My tone');
    if (name == null) return;
    await _runPresetAction(
      context,
      () => widget.controller.saveCurrentPreset(name),
      'Preset saved to Library.',
    );
  }

  Future<void> _rename(PresetSummary preset) async {
    final name = await _promptForText(context, 'Rename preset', preset.name);
    if (name == null) return;
    await _runPresetAction(
      context,
      () => widget.controller.renamePreset(preset.id, name),
      'Preset renamed.',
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
          padding: const EdgeInsets.all(22),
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
              const SizedBox(height: 16),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Search presets',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 14),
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
                    style: const TextStyle(color: _slate2, fontSize: 12),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: widget.controller.loadPresets,
                    icon: const Icon(Icons.refresh_rounded, color: _slate2),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              if (presets.isEmpty)
                const _EmptyState(
                  icon: Icons.library_music_outlined,
                  title: 'No saved presets',
                  description: 'Save your current rig to keep it in this Library.',
                )
              else
                for (final preset in presets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Card(
                      child: ListTile(
                        onTap: () => _runPresetAction(
                          context,
                          () => widget.controller.loadPreset(preset.id),
                          'Loaded ${preset.name}.',
                        ),
                        leading: const Icon(Icons.graphic_eq_rounded, color: _cyan),
                        title: Text(
                          preset.name,
                          style: const TextStyle(color: _white, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Updated ${_formatDate(preset.updatedAt)}',
                          style: const TextStyle(color: _slate2, fontSize: 11),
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
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(value: 'rename', child: Text('Rename')),
                            PopupMenuItem(value: 'export', child: Text('Export JSON')),
                            PopupMenuItem(value: 'share', child: Text('Share')),
                            PopupMenuItem(value: 'delete', child: Text('Delete')),
                          ],
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: 15),
              Card(
                child: Column(
                  children: [
                    const ListTile(
                      leading: Icon(Icons.graphic_eq_rounded, color: _cyan),
                      title: Text('NAM models'),
                      subtitle: Text(
                        'Model file management is not part of the current native engine API.',
                        style: TextStyle(color: _slate2, fontSize: 11),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0x1AFFFFFF)),
                    const ListTile(
                      leading: Icon(Icons.waves_rounded, color: _cyan),
                      title: Text('Impulse responses'),
                      subtitle: Text(
                        'The current engine uses its built-in cabinet impulse response.',
                        style: TextStyle(color: _slate2, fontSize: 11),
                      ),
                    ),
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

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final ToneController controller;

  Future<void> _refresh(BuildContext context) async {
    await controller.refreshStatus();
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final status = controller.status;
        final inputChannels = status?.inputChannels ?? 0;
        final currentChannel = status?.inputChannel ?? -1;
        final selectedChannel = currentChannel >= inputChannels ? -1 : currentChannel;
        final deviceName = status != null && status.deviceName.isNotEmpty
            ? status.deviceName
            : 'Not connected';

        return SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionHeading(eyebrow: 'PREFERENCES', title: 'Settings'),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.usb_rounded, color: _cyan),
                          SizedBox(width: 10),
                          Text(
                            'Audio connection',
                            style: TextStyle(
                              color: _white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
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
                      const SizedBox(height: 13),
                      _InfoRow(label: 'Device', value: deviceName),
                      const SizedBox(height: 13),
                      _InfoRow(
                        label: 'Sample rate',
                        value: status != null && status.sampleRate > 0
                            ? '${status.sampleRate} Hz'
                            : '—',
                      ),
                      const SizedBox(height: 13),
                      _InfoRow(label: 'Input channels', value: inputChannels.toString()),
                      const SizedBox(height: 17),
                      const Text(
                        'Guitar input',
                        style: TextStyle(color: _slate2, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 3),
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
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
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
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.storage_rounded, color: _cyan),
                      title: const Text('Local preset storage'),
                      subtitle: const Text(
                        'Saved in the app-private device storage. No account or cloud connection required.',
                        style: TextStyle(color: _slate2, fontSize: 11),
                      ),
                      trailing: Text(
                        controller.presets.length.toString(),
                        style: const TextStyle(color: _cyan, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0x1AFFFFFF)),
                    ListTile(
                      leading: const Icon(Icons.info_outline_rounded, color: _cyan),
                      title: const Text('About Tone Conquest'),
                      subtitle: const Text(
                        'Version 1.0.0',
                        style: TextStyle(color: _slate2, fontSize: 11),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, color: _slate2),
                      onTap: () => showAboutDialog(
                        context: context,
                        applicationName: 'Tone Conquest',
                        applicationVersion: '1.0.0',
                        applicationLegalese: _legalNote,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                _legalNote,
                style: TextStyle(color: _slate2, fontSize: 11),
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
            fontSize: 10,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: const TextStyle(
            color: _white,
            fontSize: 24,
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
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 34),
        child: Column(
          children: [
            Icon(icon, color: _slate2, size: 34),
            const SizedBox(height: 13),
            Text(
              title,
              style: const TextStyle(
                color: _white,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _slate2, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(color: _slate2))),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(color: _white, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

Future<String?> _promptForText(
  BuildContext context,
  String title,
  String initial,
) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 80,
        decoration: const InputDecoration(labelText: 'Preset name'),
        onSubmitted: (value) => Navigator.pop(context, value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result?.trim().isEmpty == true ? null : result;
}

Future<void> _runPresetAction(
  BuildContext context,
  Future<void> Function() action,
  String successMessage,
) async {
  try {
    await action();
    if (!context.mounted) return;
    _showNotice(context, successMessage);
  } catch (error) {
    if (!context.mounted) return;
    _showNotice(context, 'Operation failed: $error');
  }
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
