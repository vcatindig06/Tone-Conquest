import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tone_conquest/main.dart';
import 'package:tone_conquest/presets.dart';

const MethodChannel _engineChannel = MethodChannel('app.toneconquest/engine');
final List<MethodCall> _engineCalls = [];

void main() {
  setUp(() {
    _engineCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      _engineCalls.add(call);
      switch (call.method) {
        case 'version':
          return '0.1.0';
        case 'apiVersion':
          return 12;
        case 'juceVersion':
          return 'JUCE test';
        case 'isRunning':
          return false;
        case 'audioDeviceName':
          return '';
        case 'audioSampleRate':
          return 0;
        case 'inputChannels':
          return 0;
        case 'inputChannel':
          return -1;
        case 'listPresets':
          return <Map<String, Object?>>[];
        case 'setParameter':
        case 'setBypass':
        case 'stop':
        case 'setOrientationPreference':
          return true;
        case 'getOrientationPreference':
          return 'portrait';
        case 'takePeakLevel':
        case 'takeStudioGainReductionDb':
        case 'gateGainReductionDb':
          return 0.0;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, null);
  });

  testWidgets('startup offers guitar connection and direct rig entry',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.pump();

    expect(find.text('Connect your guitar'), findsOneWidget);
    expect(find.text('Connect guitar'), findsOneWidget);
    expect(find.text('Open Rig without connecting'), findsOneWidget);
    expect(find.text('Log in'), findsNothing);
  });

  testWidgets('new rig starts with an empty FX grid and no library panel',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.tap(find.text('Open Rig without connecting'));
    await tester.pumpAndSettle();

    expect(find.text('No preset loaded'), findsOneWidget);
    expect(find.text('0 / 16 FX SLOTS'), findsOneWidget);
    expect(find.text('Add FX'), findsOneWidget);
    expect(find.text('FX LIBRARY'), findsNothing);
    expect(find.text('Soft-Clip Drive'), findsNothing);
  });

  testWidgets('FX grid adapts columns for portrait and wide landscape',
      (WidgetTester tester) async {
    final controller = ToneController();

    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pumpAndSettle();

    var grid = tester.widget<GridView>(find.byType(GridView).first);
    var delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 8);

    tester.view.physicalSize = const Size(900, 1200);
    await tester.pumpAndSettle();
    grid = tester.widget<GridView>(find.byType(GridView).first);
    delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 2);

    controller.dispose();
  });

  testWidgets('empty grid opens the FX library only when an effect is added',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('ADD EFFECT'), findsNothing);
    await tester.tap(find.text('Add FX'));
    await tester.pumpAndSettle();

    expect(find.text('ADD EFFECT'), findsOneWidget);
    expect(find.text('Dynamics'), findsOneWidget);
    expect(find.text('FX LIBRARY'), findsNothing);

    await tester.tap(find.text('Drive').first);
    await tester.pumpAndSettle();
    expect(find.text('Soft-Clip Drive'), findsOneWidget);

    await tester.tap(find.text('Soft-Clip Drive'));
    await tester.pumpAndSettle();
    expect(controller.rigSlots.first, 'drive');
    expect(find.text('ADD EFFECT'), findsNothing);

    controller.dispose();
  });

  testWidgets('native FX is removable and its controls open from its grid tile',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pumpAndSettle();

    await _addEffect(tester, 'Drive', 'Soft-Clip Drive');
    expect(controller.rigSlots.first, 'drive');
    expect(controller.enabled('drive'), isTrue);

    await tester.tap(find.byKey(const ValueKey('rig-slot-0-drive')));
    await tester.pumpAndSettle();
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('GAIN'), findsOneWidget);
    expect(find.byTooltip('Remove effect'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove effect'));
    await tester.pumpAndSettle();

    expect(controller.rigSlots.first, isNull);
    expect(controller.enabled('drive'), isFalse);
    expect(find.text('Drive'), findsNothing);
    controller.dispose();
  });

  testWidgets('Gate variants replace each other in one FX slot',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pumpAndSettle();

    await _addEffect(tester, 'Dynamics', 'Utility Gate');
    expect(controller.rigSlots.first, 'gate_utility');
    expect(controller.enabled('gate_utility'), isTrue);
    expect(controller.enabled('gate'), isFalse);

    await _addEffect(tester, 'Dynamics', 'Adaptive Gate');
    expect(controller.rigSlots.first, 'gate_adaptive');
    expect(controller.enabled('gate_adaptive'), isTrue);
    expect(controller.enabled('gate_utility'), isFalse);

    await _addEffect(tester, 'Dynamics', 'Sidechain Gate');
    expect(controller.rigSlots.first, 'gate_sidechain');
    expect(controller.enabled('gate_sidechain'), isTrue);
    expect(controller.enabled('gate_adaptive'), isFalse);

    await tester.tap(find.byKey(const ValueKey('rig-slot-0-gate_sidechain')));
    await tester.pumpAndSettle();
    expect(find.text('GATE REDUCTION'), findsOneWidget);
    expect(find.text('SC HPF'), findsOneWidget);
    expect(find.byTooltip('Remove effect'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('orientation can be switched in Settings',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Display orientation'), findsOneWidget);
    expect(find.text('Portrait'), findsOneWidget);
    expect(find.text('Landscape'), findsOneWidget);

    await tester.tap(find.text('Landscape'));
    await tester.pumpAndSettle();

    final orientationControl =
        tester.widget<SegmentedButton<AppOrientation>>(
      find.byType(SegmentedButton<AppOrientation>),
    );
    expect(orientationControl.selected, {AppOrientation.landscape});
    expect(
      _engineCalls.any(
        (call) =>
            call.method == 'setOrientationPreference' &&
            (call.arguments as Map<Object?, Object?>)['orientation'] == 'landscape',
      ),
      isTrue,
    );
    expect(find.text('Display orientation'), findsOneWidget);
    controller.dispose();
  });

  test('new controllers start with empty slots and inactive FX stages', () {
    final controller = ToneController();

    expect(controller.rigSlots, everyElement(isNull));
    expect(controller.rigSlots, hasLength(16));
    expect(controller.enabled('input'), isTrue);
    for (final id in [
      'gate',
      'compressor',
      'drive',
      'amp',
      'cab',
      'eq',
      'delay',
      'reverb',
    ]) {
      expect(controller.enabled(id), isFalse, reason: '$id must start inactive');
    }

    controller.dispose();
  });

  test('version-9 presets round-trip their 16-slot layout', () {
    final now = DateTime.utc(2026, 12, 16);
    final preset = TonePreset(
      name: 'Grid tone',
      parameters: const {8: 72, 9: 54},
      enabled: const {'drive': true},
      createdAt: now,
      updatedAt: now,
      rigSlots: const ['drive', 'amp', null, 'reverb'],
    );

    final restored = TonePreset.fromJson(preset.toJson());
    expect(restored.rigSlots, ['drive', 'amp', null, 'reverb', ...List<String?>.filled(12, null)]);
    expect(restored.parameters[8], 72);
    expect(restored.enabled['drive'], isTrue);
    expect(preset.toJson(), contains('"schemaVersion":9'));
  });

  test('legacy presets retain the previous default rig layout', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":8,"name":"Legacy layout","parameters":{},"bypass":{"drive":false}}',
    );

    expect(preset.rigSlots.take(4), ['input', 'gate', 'compressor', 'compressor_vintage']);
    expect(preset.rigSlots[13], 'reverb');
    expect(preset.rigSlots[14], isNull);
    expect(preset.rigSlots, hasLength(16));
  });

  test('version-1 presets migrate their parameter ids and emit schema 9', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":1,"name":"Legacy tone","createdAt":"2025-01-01T00:00:00.000Z",'
      '"updatedAt":"2025-01-02T00:00:00.000Z","parameters":{"2":81,"5":62,"11":73,"21":44,"27":91},'
      '"bypass":{"drive":false}}',
    );

    expect(preset.parameters[8], 81);
    expect(preset.parameters[11], 62);
    expect(preset.parameters[17], 73);
    expect(preset.parameters[27], 44);
    expect(preset.parameters[33], 91);
    expect(preset.parameters.containsKey(2), isFalse);
    expect(preset.enabled['drive'], isTrue);
    expect(preset.toJson(), contains('"schemaVersion":9'));
  });

  test('loading a legacy preset keeps newly introduced FX variants bypassed', () async {
    const legacyPreset =
        '{"schemaVersion":8,"name":"Older Gate Preset","parameters":{},'
        '"bypass":{"gate":false}}';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'loadPreset':
          return legacyPreset;
        case 'setParameter':
        case 'setBypass':
          return true;
        default:
          return null;
      }
    });

    final controller = ToneController();
    await controller.loadPreset('legacy');
    expect(controller.enabled('gate'), isTrue);
    expect(controller.enabled('gate_utility'), isFalse);
    expect(controller.enabled('gate_adaptive'), isFalse);
    expect(controller.enabled('gate_sidechain'), isFalse);
    expect(controller.rigSlots.first, 'input');
    controller.dispose();
  });

  test('native parameter controls retain their local values', () async {
    final controller = ToneController();
    await controller.setParameter(8, 73);
    expect(controller.parameter(8), 73);
    await controller.setEnabled('drive', true);
    expect(controller.enabled('drive'), isTrue);
    await controller.setEnabled('drive', false);
    expect(controller.enabled('drive'), isFalse);
    controller.dispose();
  });
}

Future<void> _addEffect(
  WidgetTester tester,
  String family,
  String effectName,
) async {
  await tester.tap(find.text('Add FX'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(family).first);
  await tester.pumpAndSettle();
  final effect = find.text(effectName).last;
  final effectList = find.byType(ListView).last;
  final effectListScrollable = find.ancestor(
    of: effectList,
    matching: find.byType(Scrollable),
  ).first;
  await tester.scrollUntilVisible(
    effect,
    140,
    scrollable: effectListScrollable,
  );
  await tester.ensureVisible(effect);
  await tester.pumpAndSettle();
  await tester.tap(effect);
  await tester.pumpAndSettle();
}

class _TestApp extends StatefulWidget {
  const _TestApp();

  @override
  State<_TestApp> createState() => _TestAppState();
}

class _TestAppState extends State<_TestApp> {
  late final ToneController controller = ToneController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(home: StartupScreen(controller: controller));
  }
}
