import 'package:flutter/material.dart';

import 'engine.dart';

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

class ToneConquestApp extends StatelessWidget {
  const ToneConquestApp({super.key});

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
      home: const StartupScreen(),
    );
  }
}

/// Minimal entry screen: guitar connection and account access only.
/// Authentication actions remain presentation-only until an auth provider is
/// configured for the project.
class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key});

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  EngineStatus? _status;
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    _refreshConnection();
  }

  Future<void> _refreshConnection() async {
    final status = await EngineChannel.probe();
    if (!mounted) return;
    setState(() => _status = status);
  }

  Future<void> _toggleConnection() async {
    if (_connecting) return;
    setState(() => _connecting = true);

    final wasRunning = _status?.running ?? false;
    final succeeded = wasRunning
        ? await EngineChannel.stop()
        : await EngineChannel.start();
    final status = await EngineChannel.probe();

    if (!mounted) return;
    setState(() {
      _status = status;
      _connecting = false;
    });

    if (!succeeded) {
      _showNotice(
        context,
        wasRunning
            ? 'The audio engine could not be stopped.'
            : 'The audio engine could not be started. Check the audio connection.',
      );
    } else if (!wasRunning && status.inputChannels == 0) {
      _showNotice(
        context,
        'The audio device opened, but no guitar input channel was found.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          final connection = _ConnectionPanel(
            status: _status,
            connecting: _connecting,
            onPressed: _toggleConnection,
          );
          final auth = const _AuthPanel();

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 28,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight > 56
                          ? constraints.maxHeight - 56
                          : 0,
                    ),
                    child: isWide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(flex: 6, child: connection),
                              const SizedBox(width: 64),
                              const SizedBox(width: 410, child: auth),
                            ],
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              connection,
                              const SizedBox(height: 36),
                              auth,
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
  }
}

class _ConnectionPanel extends StatelessWidget {
  const _ConnectionPanel({
    required this.status,
    required this.connecting,
    required this.onPressed,
  });

  final EngineStatus? status;
  final bool connecting;
  final VoidCallback onPressed;

  String get _connectionLabel {
    if (status == null) return 'Checking connection';
    if (!status!.available) return 'Audio engine unavailable';
    if (status!.audioOpen && status!.inputChannels > 0) {
      return 'Guitar input available';
    }
    if (status!.audioOpen) return 'Audio device open';
    return 'Waiting for guitar';
  }

  bool get _isReady =>
      status?.audioOpen == true && (status?.inputChannels ?? 0) > 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: _cyan.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(Icons.graphic_eq_rounded, color: _cyan),
            ),
            const SizedBox(width: 12),
            const Text(
              'TONE CONQUEST',
              style: TextStyle(
                color: _white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: 2.2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 48),
        Container(
          width: 176,
          height: 176,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _cyan.withValues(alpha: 0.07),
            border: Border.all(color: _cyan.withValues(alpha: 0.18), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: _cyan.withValues(alpha: 0.08),
                blurRadius: 42,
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
                _isReady
                    ? Icons.cable_rounded
                    : Icons.settings_input_component_rounded,
                color: _isReady ? _teal : _cyan,
                size: 48,
              ),
            ),
          ),
        ),
        const SizedBox(height: 28),
        const Text(
          'Connect your guitar',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _white,
            fontSize: 29,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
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
                color: _isReady ? _teal : _slate2,
              ),
            ),
            const SizedBox(width: 9),
            Text(
              _connectionLabel,
              style: const TextStyle(color: _slate2, fontSize: 14),
            ),
          ],
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: 230,
          child: FilledButton.icon(
            onPressed: connecting ? null : onPressed,
            icon: connecting
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _slate0,
                    ),
                  )
                : Icon(
                    status?.running == true
                        ? Icons.link_off_rounded
                        : Icons.cable_rounded,
                  ),
            label: Text(
              connecting
                  ? 'Connecting…'
                  : status?.running == true
                      ? 'Disconnect'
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
      ],
    );
  }
}

class _AuthPanel extends StatefulWidget {
  const _AuthPanel();

  @override
  State<_AuthPanel> createState() => _AuthPanelState();
}

class _AuthPanelState extends State<_AuthPanel> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _signUp = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    _showNotice(
      context,
      'Authentication is not connected yet. Your details have not been sent.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: _slate0,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _AuthTab(
                      label: 'Log in',
                      selected: !_signUp,
                      onTap: () => setState(() => _signUp = false),
                    ),
                  ),
                  Expanded(
                    child: _AuthTab(
                      label: 'Sign up',
                      selected: _signUp,
                      onTap: () => setState(() => _signUp = true),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            Text(
              _signUp ? 'Create your account' : 'Welcome back',
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w700,
                color: _white,
              ),
            ),
            const SizedBox(height: 19),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (!email.contains('@') || !email.contains('.')) {
                        return 'Enter a valid email address';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 13),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    autofillHints: _signUp
                        ? const [AutofillHints.newPassword]
                        : const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    validator: (value) {
                      if ((value ?? '').length < 8) {
                        return 'Use at least 8 characters';
                      }
                      return null;
                    },
                  ),
                  if (_signUp) ...[
                    const SizedBox(height: 13),
                    TextFormField(
                      controller: _confirmController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Confirm password',
                        prefixIcon: Icon(Icons.lock_outline_rounded),
                      ),
                      validator: (value) {
                        if (value != _passwordController.text) {
                          return 'Passwords do not match';
                        }
                        return null;
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: _cyan,
                foregroundColor: _slate0,
                padding: const EdgeInsets.symmetric(vertical: 15),
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
              child: Text(_signUp ? 'Create account' : 'Log in'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthTab extends StatelessWidget {
  const _AuthTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? _slate1 : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? _white : _slate2,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class ToneConquestShell extends StatefulWidget {
  const ToneConquestShell({super.key});

  @override
  State<ToneConquestShell> createState() => _ToneConquestShellState();
}

class _ToneConquestShellState extends State<ToneConquestShell> {
  static const _labels = ['Rig', 'Community', 'Library', 'Settings'];
  static const _pages = <Widget>[
    RigWorkspaceScreen(),
    CommunityScreen(),
    LibraryScreen(),
    SettingsScreen(),
  ];

  int _selectedIndex = 0;

  void _selectDestination(int index, bool isWide) {
    setState(() => _selectedIndex = index);
    if (!isWide) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;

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
              child: const Row(
                children: [
                  Icon(Icons.circle, color: _slate2, size: 8),
                  SizedBox(width: 7),
                  Text(
                    'Audio',
                    style: TextStyle(color: _slate2, fontSize: 12),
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
                    children: _pages,
                  ),
                ),
              ],
            )
          : IndexedStack(
              index: _selectedIndex,
              children: _pages,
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
                Icon(
                  destination.icon,
                  color: selected ? _cyan : _slate2,
                  size: 21,
                ),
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
    );
  }
}

class RigWorkspaceScreen extends StatefulWidget {
  const RigWorkspaceScreen({super.key});

  @override
  State<RigWorkspaceScreen> createState() => _RigWorkspaceScreenState();
}

class _RigWorkspaceScreenState extends State<RigWorkspaceScreen> {
  static const List<_FxBlock> _blocks = [
    _FxBlock('input', 'Input', Icons.input_rounded),
    _FxBlock('gate', 'Gate', Icons.shield_outlined),
    _FxBlock('compressor', 'Compressor', Icons.compress_rounded),
    _FxBlock('drive1', 'Drive 1', Icons.flash_on_rounded),
    _FxBlock('drive2', 'Drive 2', Icons.bolt_rounded),
    _FxBlock('amp', 'Amp', Icons.speaker_rounded),
    _FxBlock('cab', 'Cab', Icons.speaker_group_rounded),
    _FxBlock('eq', 'EQ', Icons.graphic_eq_rounded),
    _FxBlock('mod', 'Modulation', Icons.waves_rounded),
    _FxBlock('chorus', 'Chorus', Icons.multitrack_audio_rounded),
    _FxBlock('delay', 'Delay', Icons.av_timer_rounded),
    _FxBlock('reverb', 'Reverb', Icons.water_drop_outlined),
    _FxBlock('pitch', 'Pitch', Icons.music_note_rounded),
    _FxBlock('volume', 'Volume', Icons.volume_up_rounded),
    _FxBlock('tuner', 'Tuner', Icons.tune_rounded),
    _FxBlock('output', 'Output', Icons.output_rounded),
  ];

  final Map<String, bool> _enabled = {};
  final Map<String, double> _values = {};
  String _selectedId = 'drive1';

  @override
  void initState() {
    super.initState();
    for (final block in _blocks) {
      _enabled[block.id] = true;
      for (final parameter in _parametersFor(block)) {
        _values[_valueKey(block, parameter)] = 50;
      }
    }
  }

  String _valueKey(_FxBlock block, String parameter) =>
      block.id + '.' + parameter;

  List<String> _parametersFor(_FxBlock block) {
    switch (block.id) {
      case 'input':
        return ['Gain', 'Level'];
      case 'gate':
        return ['Threshold', 'Release'];
      case 'compressor':
        return ['Sustain', 'Attack', 'Blend', 'Level'];
      case 'drive1':
      case 'drive2':
        return ['Gain', 'Tone', 'Level'];
      case 'amp':
        return ['Gain', 'Bass', 'Mid', 'Treble', 'Presence', 'Level'];
      case 'cab':
        return ['Low cut', 'High cut', 'Level'];
      case 'eq':
        return ['Low', 'Low mid', 'High mid', 'High'];
      case 'delay':
        return ['Time', 'Feedback', 'Mix'];
      case 'reverb':
        return ['Decay', 'Tone', 'Mix'];
      case 'output':
      case 'volume':
        return ['Level'];
      default:
        return ['Rate', 'Depth', 'Mix'];
    }
  }

  _FxBlock get _selectedBlock =>
      _blocks.firstWhere((block) => block.id == _selectedId);

  @override
  Widget build(BuildContext context) {
    final selected = _selectedBlock;
    final parameters = _parametersFor(selected);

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
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: _slate1,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  '2 × 8',
                  style: TextStyle(
                    color: _cyan,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 19),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.route_rounded, color: _cyan, size: 19),
                      SizedBox(width: 9),
                      Text(
                        'Effect slots',
                        style: TextStyle(
                          color: _white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: 8 * 118 + 7 * 9,
                      child: Column(
                        children: [
                          Row(
                            children: _blocks
                                .take(8)
                                .map(
                                  (block) => Padding(
                                    padding: const EdgeInsets.only(right: 9),
                                    child: _PedalTile(
                                      block: block,
                                      enabled: _enabled[block.id] ?? true,
                                      selected: block.id == _selectedId,
                                      onTap: () => setState(
                                        () => _selectedId = block.id,
                                      ),
                                      onToggle: () => setState(
                                        () => _enabled[block.id] =
                                            !(_enabled[block.id] ?? true),
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                          const SizedBox(height: 9),
                          Row(
                            children: _blocks
                                .skip(8)
                                .map(
                                  (block) => Padding(
                                    padding: const EdgeInsets.only(right: 9),
                                    child: _PedalTile(
                                      block: block,
                                      enabled: _enabled[block.id] ?? true,
                                      selected: block.id == _selectedId,
                                      onTap: () => setState(
                                        () => _selectedId = block.id,
                                      ),
                                      onToggle: () => setState(
                                        () => _enabled[block.id] =
                                            !(_enabled[block.id] ?? true),
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Swipe horizontally to view all 16 slots.',
                    style: TextStyle(color: _slate2, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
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
                              'Effect controls',
                              style: TextStyle(
                                color: _slate2,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Text(
                        'BYPASS',
                        style: TextStyle(
                          color: _slate2,
                          fontSize: 10,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Switch.adaptive(
                        value: _enabled[selected.id] ?? true,
                        activeTrackColor: _cyan,
                        onChanged: (value) =>
                            setState(() => _enabled[selected.id] = value),
                      ),
                    ],
                  ),
                  const Divider(height: 28, color: Color(0x1AFFFFFF)),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final itemWidth = (constraints.maxWidth - 18) / 2;
                      return Wrap(
                        spacing: 18,
                        runSpacing: 15,
                        children: parameters.map((parameter) {
                          final key = _valueKey(selected, parameter);
                          final value = _values[key] ?? 50;
                          return SizedBox(
                            width: itemWidth,
                            child: _ParameterSlider(
                              label: parameter,
                              value: value,
                              onChanged: (next) =>
                                  setState(() => _values[key] = next),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FxBlock {
  const _FxBlock(this.id, this.name, this.icon);

  final String id;
  final String name;
  final IconData icon;
}

class _PedalTile extends StatelessWidget {
  const _PedalTile({
    required this.block,
    required this.enabled,
    required this.selected,
    required this.onTap,
    required this.onToggle,
  });

  final _FxBlock block;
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
                color: selected
                    ? _cyan
                    : _white.withValues(alpha: 0.09),
                width: selected ? 1.4 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      block.icon,
                      size: 18,
                      color: enabled ? _cyan : _slate2,
                    ),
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

class _ParameterSlider extends StatelessWidget {
  const _ParameterSlider({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;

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
              value.round().toString(),
              style: const TextStyle(
                color: _cyan,
                fontSize: 12,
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

class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionHeading(
            eyebrow: 'PRESET EXCHANGE',
            title: 'Community',
          ),
          const SizedBox(height: 19),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Presets',
                    style: TextStyle(
                      color: _white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Bring in a tone or share one with other players.',
                    style: TextStyle(color: _slate2, fontSize: 13),
                  ),
                  const SizedBox(height: 17),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _showNotice(
                          context,
                          'Preset import will be enabled with local preset storage.',
                        ),
                        icon: const Icon(Icons.file_upload_outlined),
                        label: const Text('Import preset'),
                      ),
                      FilledButton.icon(
                        onPressed: () => _showNotice(
                          context,
                          'Preset export and sharing will be enabled with the community service.',
                        ),
                        icon: const Icon(Icons.ios_share_rounded),
                        label: const Text('Export preset'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          const _EmptyState(
            icon: Icons.people_outline_rounded,
            title: 'Community presets',
            description: 'Shared presets will appear here.',
          ),
        ],
      ),
    );
  }
}

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionHeading(
            eyebrow: 'YOUR SOUNDS',
            title: 'Library',
          ),
          const SizedBox(height: 19),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Presets',
                          style: TextStyle(
                            color: _white,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Your saved tones',
                          style: TextStyle(color: _slate2, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _showNotice(
                      context,
                      'Preset storage and import are not connected yet.',
                    ),
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Add'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const _EmptyState(
            icon: Icons.library_music_outlined,
            title: 'No saved presets',
            description: 'Your saved tones will be collected here.',
          ),
          const SizedBox(height: 18),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.graphic_eq_rounded, color: _cyan),
                  title: const Text('NAM models'),
                  subtitle: const Text(
                    'Amp model files',
                    style: TextStyle(color: _slate2),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: _slate2,
                  ),
                  onTap: () => _showNotice(
                    context,
                    'NAM model file management is not connected yet.',
                  ),
                ),
                const Divider(height: 1, color: Color(0x1AFFFFFF)),
                ListTile(
                  leading: const Icon(Icons.waves_rounded, color: _cyan),
                  title: const Text('Impulse responses'),
                  subtitle: const Text(
                    'Cabinet IR files',
                    style: TextStyle(color: _slate2),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: _slate2,
                  ),
                  onTap: () => _showNotice(
                    context,
                    'Impulse response file management is not connected yet.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  EngineStatus? _status;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final status = await EngineChannel.probe();
    if (!mounted) return;
    setState(() => _status = status);
  }

  Future<void> _changeInput(int? channel) async {
    if (channel == null) return;
    final succeeded = await EngineChannel.setInputChannel(channel);
    await _refresh();
    if (!mounted) return;
    if (!succeeded) {
      _showNotice(context, 'The input channel could not be changed.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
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
          const _SectionHeading(
            eyebrow: 'PREFERENCES',
            title: 'Settings',
          ),
          const SizedBox(height: 19),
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
                        : status.available
                            ? status.running
                                ? 'Running'
                                : 'Stopped'
                            : 'Unavailable',
                  ),
                  const SizedBox(height: 13),
                  _InfoRow(label: 'Device', value: deviceName),
                  const SizedBox(height: 13),
                  _InfoRow(
                    label: 'Sample rate',
                    value: status != null && status.sampleRate > 0
                        ? status.sampleRate.toString() + ' Hz'
                        : '—',
                  ),
                  const SizedBox(height: 13),
                  _InfoRow(
                    label: 'Input channels',
                    value: inputChannels.toString(),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Input selection',
                    style: TextStyle(
                      color: _slate2,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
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
                          child: Text('Input ' + (i + 1).toString()),
                        ),
                    ],
                    onChanged: status?.running == true && inputChannels > 0
                        ? _changeInput
                        : null,
                  ),
                  const SizedBox(height: 5),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('Refresh'),
                    ),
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
                  leading: const Icon(Icons.person_outline_rounded, color: _cyan),
                  title: const Text('Account'),
                  subtitle: const Text(
                    'Sign-in and profile',
                    style: TextStyle(color: _slate2),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: _slate2),
                  onTap: () => _showNotice(
                    context,
                    'Account settings will be available after authentication is configured.',
                  ),
                ),
                const Divider(height: 1, color: Color(0x1AFFFFFF)),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded, color: _cyan),
                  title: const Text('About Tone Conquest'),
                  subtitle: const Text(
                    'Version 1.0.0',
                    style: TextStyle(color: _slate2),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: _slate2),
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
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.eyebrow,
    required this.title,
  });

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
        Expanded(
          child: Text(label, style: const TextStyle(color: _slate2)),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: _white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

void _showNotice(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
