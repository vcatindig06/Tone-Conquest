import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tone_conquest/main.dart';
import 'package:tone_conquest/presets.dart';

const MethodChannel _engineChannel = MethodChannel('app.toneconquest/engine');

void _mockEngine({
  List<Map<String, Object?>> presets = const [],
  String? presetJson,
}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_engineChannel, (call) async {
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
      case 'inputChannels':
        return 0;
      case 'inputChannel':
        return -1;
      case 'listPresets':
        return presets;
      case 'loadPreset':
        return presetJson;
      case 'setParameter':
      case 'setBypass':
      case 'setChainOrder':
      case 'start':
      case 'stop':
      case 'renamePreset':
      case 'deletePreset':
      case 'savePreset':
        return true;
      case 'takePeakLevel':
      case 'takeStudioGainReductionDb':
      case 'gateGainReductionDb':
        return 0.0;
      default:
        return null;
    }
  });
}

void _setLandscape(WidgetTester tester, [Size size = const Size(1500, 1100)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
}

Future<void> _pumpRig(WidgetTester tester, ToneController controller) async {
  await tester.pumpWidget(
    MaterialApp(home: ToneConquestShell(controller: controller)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _addEffect(
  WidgetTester tester, {
  required String family,
  required String effectId,
  required int slot,
}) async {
  final rowOffset = (slot ~/ 8) * 8;
  final column = slot % 8;
  await tester.tap(
    find.byKey(ValueKey('rig-block-empty-$rowOffset-$column')),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('fx-chooser-family-$family')));
  await tester.pumpAndSettle();
  final effectFinder = find.byKey(ValueKey('fx-chooser-item-$effectId'));
  await tester.scrollUntilVisible(
    effectFinder,
    120,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(effectFinder);
  await tester.pumpAndSettle();
  await tester.tap(effectFinder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => _mockEngine());

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, null);
  });

  testWidgets('startup offers an unauthenticated route into the rig',
      (WidgetTester tester) async {
    _setLandscape(tester, const Size(900, 900));
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.pump();

    expect(find.text('Connect your guitar'), findsOneWidget);
    expect(find.text('Connect guitar'), findsOneWidget);
    expect(find.text('Open Rig without connecting'), findsOneWidget);
    expect(find.text('Log in'), findsNothing);
    expect(find.text('Sign up'), findsNothing);
  });

  testWidgets('default rig is an empty 4x8 chain without a permanent FX library',
      (WidgetTester tester) async {
    _setLandscape(tester);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await _pumpRig(tester, controller);

    expect(controller.chainLayout, hasLength(32));
    expect(controller.chainLayout.every((slot) => slot == null), isTrue);
    expect(find.byKey(const ValueKey('rig-chain-grid')), findsOneWidget);
    expect(find.text('1A'), findsOneWidget);
    expect(find.text('Empty Preset'), findsOneWidget);
    expect(find.text('FX LIBRARY'), findsNothing);

    for (var row = 0; row < 4; row++) {
      for (var column = 0; column < 8; column++) {
        final key = 'rig-block-empty-${row * 8}-$column';
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
      }
    }
    expect(find.byKey(const ValueKey('rig-block-drive-0-0')), findsNothing);
    expect(find.byTooltip('Choose preset'), findsOneWidget);
    expect(find.byKey(const ValueKey('preset-save-button')), findsOneWidget);
  });

  testWidgets('preset dropdown exposes the numbered 1A through 10A slots',
      (WidgetTester tester) async {
    _setLandscape(tester);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final savedPresets = [
      for (var i = 1; i <= 10; i++)
        <String, Object?>{
          'id': 'preset-$i',
          'name': 'Saved Preset $i',
          'updatedAt': i,
        },
    ];
    _mockEngine(presets: savedPresets);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.loadPresets();
    await _pumpRig(tester, controller);

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();

    for (var i = 1; i <= 10; i++) {
      expect(
        find.text('${i}A'),
        findsNWidgets(i == 1 ? 2 : 1),
        reason: 'Preset slot ${i}A',
      );
      expect(
        find.text('Saved Preset $i'),
        findsNWidgets(i == 1 ? 2 : 1),
      );
    }
  });

  testWidgets('loading preset 10A restores its 32-position signal chain',
      (WidgetTester tester) async {
    _setLandscape(tester);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final chain = List<String?>.filled(32, null);
    chain[31] = 'drive';
    final savedPresets = [
      for (var i = 1; i <= 10; i++)
        <String, Object?>{
          'id': 'preset-$i',
          'name': 'Saved Preset $i',
          'updatedAt': i,
        },
    ];
    final presetJson = jsonEncode({
      'schemaVersion': 9,
      'name': 'Saved Preset 10',
      'parameters': <String, double>{'8': 76},
      'bypass': <String, bool>{},
      'chain': chain,
    });
    _mockEngine(presets: savedPresets, presetJson: presetJson);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.loadPresets();
    await _pumpRig(tester, controller);

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saved Preset 10'));
    await tester.pumpAndSettle();

    expect(controller.currentPresetId, 'preset-10');
    expect(controller.currentPresetName, 'Saved Preset 10');
    expect(controller.chainLayout, hasLength(32));
    expect(controller.chainLayout[31], 'drive');
    expect(find.text('10A'), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-block-drive-24-7')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-block-empty-0-0')), findsOneWidget);
  });

  testWidgets('FX chooser adds an effect to any selected empty grid position',
      (WidgetTester tester) async {
    _setLandscape(tester);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await _pumpRig(tester, controller);

    await _addEffect(
      tester,
      family: 'Drive',
      effectId: 'drive',
      slot: 31,
    );

    expect(find.byKey(const ValueKey('rig-block-drive-24-7')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-block-empty-24-7')), findsNothing);
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('GAIN'), findsOneWidget);
    expect(controller.chainLayout[31], 'drive');
    expect(controller.enabled('drive'), isTrue);
  });

  testWidgets('effects can be removed from slot 1 and then re-added',
      (WidgetTester tester) async {
    _setLandscape(tester);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await _pumpRig(tester, controller);

    await _addEffect(
      tester,
      family: 'Drive',
      effectId: 'drive',
      slot: 0,
    );
    expect(find.byKey(const ValueKey('rig-block-drive-0-0')), findsOneWidget);
    expect(controller.enabled('drive'), isTrue);

    await tester.tap(find.byKey(const ValueKey('rig-remove-selected')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-empty-0-0')), findsOneWidget);
    expect(controller.enabled('drive'), isFalse);
    expect(controller.chainLayout[0], isNull);

    await _addEffect(
      tester,
      family: 'Drive',
      effectId: 'drive',
      slot: 0,
    );
    expect(find.byKey(const ValueKey('rig-block-drive-0-0')), findsOneWidget);
    expect(controller.enabled('drive'), isTrue);
  });

  testWidgets('gate variants are selectable when the default chain is empty',
      (WidgetTester tester) async {
    _setLandscape(tester);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await _pumpRig(tester, controller);

    await _addEffect(
      tester,
      family: 'Dynamics',
      effectId: 'gate_utility',
      slot: 0,
    );
    expect(find.byKey(const ValueKey('rig-block-gate_utility-0-0')), findsOneWidget);
    expect(controller.enabled('gate_utility'), isTrue);
    expect(controller.enabled('gate'), isFalse);

    await _addEffect(
      tester,
      family: 'Dynamics',
      effectId: 'gate_sidechain',
      slot: 1,
    );
    expect(find.byKey(const ValueKey('rig-block-gate_sidechain-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-block-empty-0-1')), findsOneWidget);
    expect(controller.enabled('gate_sidechain'), isTrue);
    expect(controller.enabled('gate_utility'), isFalse);
    expect(controller.enabled('gate'), isFalse);
    expect(find.text('SC HPF'), findsOneWidget);
  });

  testWidgets('grid drag and drop reorders blocks across the four rows',
      (WidgetTester tester) async {
    _setLandscape(tester);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await _pumpRig(tester, controller);

    await _addEffect(
      tester,
      family: 'Drive',
      effectId: 'drive',
      slot: 0,
    );

    final start = tester.getCenter(
      find.byKey(const ValueKey('rig-block-drive-0-0')),
    );
    final end = tester.getCenter(
      find.byKey(const ValueKey('rig-block-empty-24-7')),
    );
    await tester.dragFrom(start, end - start);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('rig-block-empty-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-block-drive-24-7')), findsOneWidget);
    expect(controller.chainLayout[0], isNull);
    expect(controller.chainLayout[31], 'drive');
  });

  testWidgets('scene and stomp modes keep their A-H footswitches',
      (WidgetTester tester) async {
    _setLandscape(tester);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await _pumpRig(tester, controller);

    await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('preset-bank-A')), findsOneWidget);
    expect(find.byKey(const ValueKey('preset-bank-H')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('preset-bank-A')), findsOneWidget);
    expect(find.byKey(const ValueKey('preset-bank-H')), findsOneWidget);
  });

  test('preset parser pads legacy chains to 32 slots without changing positions', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":9,"name":"Legacy layout","parameters":{},'
      '"bypass":{},"chain":["drive",null,"amp"]}',
    );

    expect(preset.chainLayout, hasLength(32));
    expect(preset.chainLayout![0], 'drive');
    expect(preset.chainLayout![1], isNull);
    expect(preset.chainLayout![2], 'amp');
    expect(preset.chainLayout!.skip(3).every((slot) => slot == null), isTrue);

    final fullChain = List<String?>.filled(32, null)..[31] = 'drive';
    final fullPreset = TonePreset.fromJson(
      jsonEncode({
        'schemaVersion': 9,
        'name': 'Full layout',
        'parameters': <String, double>{},
        'bypass': <String, bool>{},
        'chain': fullChain,
      }),
    );
    expect(fullPreset.chainLayout, hasLength(32));
    expect(fullPreset.chainLayout![31], 'drive');
  });

  test('version-1 presets migrate parameter ids without changing tone values', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":1,"name":"Legacy tone",'
      '"createdAt":"2025-01-01T00:00:00.000Z",'
      '"updatedAt":"2025-01-02T00:00:00.000Z",'
      '"parameters":{"2":81,"5":62,"11":73,"21":44,"27":91},'
      '"bypass":{"drive":false}}',
    );

    expect(preset.parameters[8], 81);
    expect(preset.parameters[11], 62);
    expect(preset.parameters[17], 73);
    expect(preset.parameters[27], 44);
    expect(preset.parameters[33], 91);
    expect(preset.enabled['drive'], isTrue);
    expect(preset.toJson(), contains('"schemaVersion":9'));
  });

  test('native engine ordering accepts all 32 slots and preserves each native block', () {
    final controller = ToneController();
    addTearDown(controller.dispose);
    final layout = List<String?>.filled(32, null);
    layout[0] = 'input';
    layout[31] = 'drive';

    final order = controller.engineChainOrder(layout);

    expect(order, hasLength(17));
    expect(order.toSet(), hasLength(17));
    expect(order.take(2), [0, 4]);
  });

  testWidgets('4x8 grid remains usable at short landscape sizes',
      (WidgetTester tester) async {
    _setLandscape(tester, const Size(640, 360));
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await _pumpRig(tester, controller);

    for (final size in const [
      Size(640, 360),
      Size(800, 360),
      Size(915, 412),
      Size(1024, 600),
      Size(1280, 800),
    ]) {
      _setLandscape(tester, size);
      await tester.pump();
      expect(find.byKey(const ValueKey('rig-chain-grid')), findsOneWidget);
      expect(find.byKey(const ValueKey('rig-block-empty-24-7')), findsOneWidget);
    }
  });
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
