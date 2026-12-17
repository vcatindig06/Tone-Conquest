import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tone_conquest/main.dart';
import 'package:tone_conquest/presets.dart';

const MethodChannel _engineChannel = MethodChannel('app.toneconquest/engine');

void main() {
  setUp(() {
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
          return 0;
        case 'inputChannels':
          return 0;
        case 'inputChannel':
          return -1;
        case 'listPresets':
          return <Map<String, Object?>>[];
        case 'setParameter':
        case 'setBypass':
        case 'setChainOrder':
        case 'stop':
          return true;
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

  testWidgets('startup contains only guitar connection and rig entry',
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
    expect(find.text('Sign up'), findsNothing);
    expect(find.text('Email address'), findsNothing);
  });

  testWidgets('user can open the rig without authentication or an interface',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.tap(find.text('Open Rig without connecting'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('2A'), findsOneWidget);
    expect(find.text('Basic Routing'), findsOneWidget);
    expect(find.byKey(const ValueKey('routing-wires')), findsOneWidget);
    expect(find.byKey(const ValueKey('preset-save-button')), findsOneWidget);
    expect(find.text('FX LIBRARY'), findsOneWidget);
    expect(find.text('Select an effect block to show its parameters here.'), findsOneWidget);
    expect(find.byTooltip('Community'), findsOneWidget);
    expect(find.byTooltip('Library'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
  });

  testWidgets('wide rig exposes supported DSP blocks and empty 2x8 slots',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    expect(find.text('2A'), findsOneWidget);
    expect(find.text('Basic Routing'), findsOneWidget);
    expect(find.byKey(const ValueKey('routing-wires')), findsOneWidget);
    expect(find.byTooltip('Input'), findsOneWidget);
    const blockKeys = [
      'rig-block-input-0-0',
      'rig-block-gate-0-1',
      'rig-block-compressor-0-2',
      'rig-block-compressor_vintage-0-3',
      'rig-block-compressor_vca-0-4',
      'rig-block-compressor_tube-0-5',
      'rig-block-compressor_digital-0-6',
      'rig-block-drive-0-7',
      'rig-block-amp-8-0',
      'rig-block-cab-8-1',
      'rig-block-compressor_studio-8-2',
      'rig-block-eq-8-3',
      'rig-block-delay-8-4',
      'rig-block-reverb-8-5',
      'rig-block-empty-8-6',
      'rig-block-empty-8-7',
    ];
    for (final key in blockKeys) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('rig-block-drive-0-7')),
        matching: find.byType(Text),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('rig-block-drive-0-7')),
        matching: find.byIcon(Icons.bolt_rounded),
      ),
      findsOneWidget,
    );

    controller.dispose();
  });

  testWidgets('selecting a native signal block reveals its bottom parameters',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    expect(find.text('Select an effect block to show its parameters here.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-block-drive-0-7')));
    await tester.pump();

    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('GAIN'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('catalog includes generic effect families and opens native Digital Compressor',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    expect(find.text('DYNAMICS'), findsNWidgets(2));
    expect(find.text('AMP'), findsOneWidget);
    expect(find.text('CAB'), findsOneWidget);
    expect(find.text('EQ'), findsOneWidget);
    expect(find.text('DRIVE'), findsOneWidget);
    expect(find.text('REVERB'), findsOneWidget);
    expect(find.text('DELAY'), findsOneWidget);
    expect(find.text('MODULATION'), findsOneWidget);
    expect(find.text('PITCH'), findsOneWidget);
    expect(find.text('ROUTING'), findsOneWidget);
    expect(find.text('Optical Compressor'), findsOneWidget);
    expect(find.text('Vintage Compressor'), findsOneWidget);
    expect(find.text('Studio Compressor'), findsOneWidget);
    expect(find.text('VCA Compressor'), findsOneWidget);
    expect(find.text('Tube Compressor'), findsOneWidget);
    expect(find.text('Digital Compressor'), findsOneWidget);
    expect(find.text('Simple Gate'), findsOneWidget);
    expect(find.text('Sidechain Gate'), findsOneWidget);
    expect(find.text('Utility Gate'), findsOneWidget);
    expect(find.text('Adaptive Gate'), findsOneWidget);

    await tester.tap(find.text('Digital Compressor'));
    await tester.pump();

    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('THRESHOLD'), findsOneWidget);
    expect(find.text('DETECTOR'), findsOneWidget);
    expect(find.text('KNEE'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('Utility Gate replaces the Simple Gate slot with six native controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    expect(controller.enabled('gate_utility'), isFalse);
    await tester.tap(find.text('Utility Gate'));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-block-gate_utility-0-1')), findsOneWidget);
    expect(controller.enabled('gate'), isFalse);
    expect(controller.enabled('gate_utility'), isTrue);
    expect(find.text('GATE REDUCTION'), findsOneWidget);
    expect(find.text('IDLE'), findsOneWidget);
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    for (final label in ['THRESHOLD', 'ATTACK', 'HOLD', 'RELEASE', 'RANGE', 'HYSTERESIS']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(controller.enabled('gate_utility'), isTrue);
    controller.dispose();
  });

  testWidgets('Adaptive Gate exposes its noise-floor controls in the same slot',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.text('Adaptive Gate'));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-block-gate_adaptive-0-1')), findsOneWidget);
    expect(controller.enabled('gate'), isFalse);
    expect(controller.enabled('gate_adaptive'), isTrue);
    expect(find.text('ADAPTIVE NOISE-FLOOR TRACKING'), findsOneWidget);
    for (final label in ['BASE THRESHOLD', 'SENSITIVITY', 'ATTACK', 'HOLD', 'RELEASE', 'RANGE']) {
      expect(find.text(label), findsOneWidget);
    }
    controller.dispose();
  });

  testWidgets('Sidechain Gate identifies its internal detector and exposes HPF control',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.text('Sidechain Gate'));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-block-gate_sidechain-0-1')), findsOneWidget);
    expect(controller.enabled('gate'), isFalse);
    expect(controller.enabled('gate_sidechain'), isTrue);
    expect(find.text('INTERNAL SIDECHAIN DETECTOR · HPF APPLIES TO DETECTION ONLY'), findsOneWidget);
    expect(find.text('SC HPF'), findsOneWidget);
    controller.dispose();
  });


  testWidgets('Gate variant selection is exclusive and enables the selected DSP stage',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.text('Utility Gate'));
    await tester.pump();
    expect(controller.enabled('gate_utility'), isTrue);
    expect(controller.enabled('gate'), isFalse);

    await tester.tap(find.text('Adaptive Gate'));
    await tester.pump();
    expect(controller.enabled('gate_adaptive'), isTrue);
    expect(controller.enabled('gate_utility'), isFalse);
    expect(controller.enabled('gate'), isFalse);

    await tester.tap(find.text('Sidechain Gate'));
    await tester.pump();
    expect(controller.enabled('gate_sidechain'), isTrue);
    expect(controller.enabled('gate_adaptive'), isFalse);
    expect(controller.enabled('gate_utility'), isFalse);
    expect(controller.enabled('gate'), isFalse);

    await tester.tap(find.text('Simple Gate'));
    await tester.pump();
    expect(controller.enabled('gate'), isTrue);
    expect(controller.enabled('gate_sidechain'), isFalse);
    controller.dispose();
  });

  testWidgets('optical compressor exposes six native controls in the bottom dock',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-compressor-0-2')));
    await tester.pump();

    expect(find.text('Optical Compressor'), findsNWidgets(2));
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('THRESHOLD'), findsOneWidget);
    expect(find.text('RATIO'), findsOneWidget);
    expect(find.text('ATTACK'), findsOneWidget);
    expect(find.text('RELEASE'), findsOneWidget);
    expect(find.text('MAKEUP'), findsOneWidget);
    expect(find.text('MIX'), findsOneWidget);
    controller.dispose();
  });


  test('loading an older preset keeps newly added Gate variants bypassed', () async {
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
    controller.dispose();
  });

  test('importing an older preset keeps newly added Gate variants bypassed', () async {
    const legacyPreset =
        '{"schemaVersion":8,"name":"Imported Gate Preset","parameters":{},'
        '"bypass":{"gate":false}}';
    String? savedPresetJson;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'importPreset':
          return legacyPreset;
        case 'savePreset':
          final arguments = call.arguments as Map<Object?, Object?>;
          savedPresetJson = arguments['json'] as String?;
          return true;
        case 'listPresets':
          return <Map<String, Object?>>[];
        default:
          return null;
      }
    });

    final controller = ToneController();
    await controller.importPreset();
    expect(savedPresetJson, isNotNull);
    final imported = TonePreset.fromJson(savedPresetJson!);
    expect(imported.enabled['gate'], isTrue);
    expect(imported.enabled['gate_utility'], isFalse);
    expect(imported.enabled['gate_adaptive'], isFalse);
    expect(imported.enabled['gate_sidechain'], isFalse);
    controller.dispose();
  });

  test('version-1 presets migrate their old parameter ids without changing tone values', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":1,"name":"Legacy tone","createdAt":"2025-01-01T00:00:00.000Z",'
      '"updatedAt":"2025-01-02T00:00:00.000Z","parameters":{"2":81,"5":62,"11":73,"21":44,"27":91},'
      '"bypass":{"drive":false}}',
    );

    expect(preset.parameters[8], 81); // Old Drive gain.
    expect(preset.parameters[11], 62); // Old Amp gain.
    expect(preset.parameters[17], 73); // Old Cab level.
    expect(preset.parameters[27], 44); // Old Delay time.
    expect(preset.parameters[33], 91); // Old Master level.
    expect(preset.parameters.containsKey(2), isFalse);
    expect(preset.enabled['drive'], isTrue);
    expect(preset.toJson(), contains('"schemaVersion":9'));
  });

  testWidgets('vintage compressor exposes its own six native controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    expect(controller.enabled('compressor_vintage'), isFalse);
    await tester.tap(find.byKey(const ValueKey('rig-block-compressor_vintage-0-3')));
    await tester.pump();

    expect(find.text('Vintage Compressor'), findsNWidgets(2));
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('THRESHOLD'), findsOneWidget);
    expect(find.text('RATIO'), findsOneWidget);
    expect(find.text('ATTACK'), findsOneWidget);
    expect(find.text('RELEASE'), findsOneWidget);
    expect(find.text('MAKEUP'), findsOneWidget);
    expect(find.text('MIX'), findsOneWidget);
    controller.dispose();
  });

  test('version-2 presets retain their parameter ids and receive the vintage defaults', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":2,"name":"Optical tone","createdAt":"2025-01-01T00:00:00.000Z",'
      '"updatedAt":"2025-01-02T00:00:00.000Z","parameters":{"8":75,"33":92},'
      '"bypass":{"compressor":false}}',
    );

    expect(preset.parameters[8], 75);
    expect(preset.parameters[33], 92);
    expect(preset.parameters[34], isNull);
    expect(preset.enabled['compressor'], isTrue);
    expect(preset.enabled['compressor_vintage'], isNull);
    expect(preset.toJson(), contains('"schemaVersion":9'));
  });

  testWidgets('studio compressor exposes linked gain reduction and six controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    expect(controller.enabled('compressor_studio'), isFalse);
    await tester.tap(find.byKey(const ValueKey('rig-block-compressor_studio-8-2')));
    await tester.pump();

    expect(find.text('Studio Compressor'), findsNWidgets(2));
    expect(find.text('GAIN REDUCTION'), findsOneWidget);
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('THRESHOLD'), findsOneWidget);
    expect(find.text('RATIO'), findsOneWidget);
    expect(find.text('ATTACK'), findsOneWidget);
    expect(find.text('RELEASE'), findsOneWidget);
    expect(find.text('MAKEUP'), findsOneWidget);
    expect(find.text('MIX'), findsOneWidget);
    controller.dispose();
  });

  test('version-3 presets retain existing controls and default the Studio stage bypassed', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":3,"name":"Vintage tone","createdAt":"2025-01-01T00:00:00.000Z",'
      '"updatedAt":"2025-01-02T00:00:00.000Z","parameters":{"8":77,"33":89,"34":41},'
      '"bypass":{"compressor_vintage":false}}',
    );

    expect(preset.parameters[8], 77);
    expect(preset.parameters[33], 89);
    expect(preset.parameters[34], 41);
    expect(preset.parameters[40], isNull);
    expect(preset.enabled['compressor_vintage'], isTrue);
    expect(preset.enabled['compressor_studio'], isNull);
    expect(preset.toJson(), contains('"schemaVersion":9'));
  });

  testWidgets('VCA compressor exposes six native controls and starts bypassed',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    expect(controller.enabled('compressor_vca'), isFalse);
    await tester.tap(find.byKey(const ValueKey('rig-block-compressor_vca-0-4')));
    await tester.pump();

    expect(find.text('VCA Compressor'), findsNWidgets(2));
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('THRESHOLD'), findsOneWidget);
    expect(find.text('RATIO'), findsOneWidget);
    expect(find.text('ATTACK'), findsOneWidget);
    expect(find.text('RELEASE'), findsOneWidget);
    expect(find.text('MAKEUP'), findsOneWidget);
    expect(find.text('MIX'), findsOneWidget);
    controller.dispose();
  });

  test('version-4 presets retain controls and default VCA bypassed', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":4,"name":"Studio tone","createdAt":"2025-01-01T00:00:00.000Z",'
      '"updatedAt":"2025-01-02T00:00:00.000Z","parameters":{"8":77,"33":89,"40":41},'
      '"bypass":{"compressor_studio":false}}',
    );

    expect(preset.parameters[8], 77);
    expect(preset.parameters[33], 89);
    expect(preset.parameters[40], 41);
    expect(preset.parameters[46], isNull);
    expect(preset.enabled['compressor_studio'], isTrue);
    expect(preset.enabled['compressor_vca'], isNull);
    expect(preset.toJson(), contains('"schemaVersion":9'));
  });

  testWidgets('tube compressor exposes six native controls and starts bypassed',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    expect(controller.enabled('compressor_tube'), isFalse);
    await tester.tap(find.byKey(const ValueKey('rig-block-compressor_tube-0-5')));
    await tester.pump();

    expect(find.text('Tube Compressor'), findsNWidgets(2));
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('THRESHOLD'), findsOneWidget);
    expect(find.text('RATIO'), findsOneWidget);
    expect(find.text('ATTACK'), findsOneWidget);
    expect(find.text('RELEASE'), findsOneWidget);
    expect(find.text('MAKEUP'), findsOneWidget);
    expect(find.text('MIX'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('Digital compressor exposes continuous controls and Peak/RMS plus Hard/Soft modes',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    expect(controller.enabled('compressor_digital'), isFalse);
    await tester.tap(find.byKey(const ValueKey('rig-block-compressor_digital-0-6')));
    await tester.pump();

    expect(find.text('Digital Compressor'), findsNWidgets(2));
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('THRESHOLD'), findsOneWidget);
    expect(find.text('RATIO'), findsOneWidget);
    expect(find.text('ATTACK'), findsOneWidget);
    expect(find.text('RELEASE'), findsOneWidget);
    expect(find.text('MAKEUP'), findsOneWidget);
    expect(find.text('MIX'), findsOneWidget);
    expect(find.text('DETECTOR'), findsOneWidget);
    expect(find.text('KNEE'), findsOneWidget);
    expect(find.text('PEAK'), findsOneWidget);
    expect(find.text('RMS'), findsOneWidget);
    expect(find.text('HARD'), findsOneWidget);
    expect(find.text('SOFT'), findsOneWidget);

    await tester.tap(find.text('RMS'));
    await tester.pump();
    expect(controller.parameter(64), 100);

    await tester.tap(find.text('HARD'));
    await tester.pump();
    expect(controller.parameter(65), 0);

    await controller.setEnabled('compressor_digital', true);
    expect(controller.enabled('compressor_digital'), isTrue);
    controller.dispose();
  });

  test('version-5 presets retain VCA controls and default Tube bypassed', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":5,"name":"VCA tone","createdAt":"2025-01-01T00:00:00.000Z",'
      '"updatedAt":"2025-01-02T00:00:00.000Z","parameters":{"8":77,"33":89,"46":41},'
      '"bypass":{"compressor_vca":false}}',
    );

    expect(preset.parameters[8], 77);
    expect(preset.parameters[33], 89);
    expect(preset.parameters[46], 41);
    expect(preset.parameters[52], isNull);
    expect(preset.enabled['compressor_vca'], isTrue);
    expect(preset.enabled['compressor_tube'], isNull);
    expect(preset.toJson(), contains('"schemaVersion":9'));
  });

  test('version-6 presets retain Tube parameters and accept the Digital parameter range', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":6,"name":"Tube tone","createdAt":"2025-01-01T00:00:00.000Z",'
      '"updatedAt":"2025-01-02T00:00:00.000Z","parameters":{"52":48,"57":100},'
      '"bypass":{"compressor_tube":false}}',
    );

    expect(preset.parameters[52], 48);
    expect(preset.parameters[57], 100);
    expect(preset.parameters[58], isNull);
    expect(preset.enabled['compressor_tube'], isTrue);
    expect(preset.enabled['compressor_digital'], isNull);
    expect(preset.toJson(), contains('"schemaVersion":9'));
  });

  test('version-7 presets retain Digital settings and accept the new gate schema', () {
    final preset = TonePreset.fromJson(
      '{"schemaVersion":7,"name":"Digital tone","createdAt":"2025-01-01T00:00:00.000Z",'
      '"updatedAt":"2025-01-02T00:00:00.000Z","parameters":{"58":48,"65":100},'
      '"bypass":{"compressor_digital":false}}',
    );
    expect(preset.parameters[58], 48);
    expect(preset.parameters[65], 100);
    expect(preset.parameters[66], isNull);
    expect(preset.enabled['compressor_digital'], isTrue);
    expect(preset.enabled['gate_utility'], isNull);
    expect(preset.enabled['gate_adaptive'], isNull);
    expect(preset.enabled['gate_sidechain'], isNull);
    expect(preset.toJson(), contains('"schemaVersion":9'));
  });

  testWidgets('preset bar renames the default routing preset and saves it beside the dropdown',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    String? savedId;
    String? savedName;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'listPresets':
          return savedId == null
              ? <Map<String, Object?>>[]
              : <Map<String, Object?>>[
                  {'id': savedId, 'name': savedName, 'updatedAt': 0},
                ];
        case 'savePreset':
          final arguments = call.arguments as Map<Object?, Object?>;
          savedId = arguments['id'] as String?;
          savedName = arguments['name'] as String?;
          return true;
        default:
          return null;
      }
    });

    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    expect(find.text('2A'), findsOneWidget);
    expect(find.text('Basic Routing'), findsOneWidget);

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Rename preset'), findsOneWidget);
    await tester.tap(find.byTooltip('Rename preset'));
    await tester.pumpAndSettle();

    expect(find.text('Rename preset'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Lead Tone');
    await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
    await tester.pumpAndSettle();

    expect(find.text('Lead Tone'), findsOneWidget);
    expect(find.text('Basic Routing'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('preset-save-button')));
    await tester.pumpAndSettle();

    expect(savedName, 'Lead Tone');
    expect(controller.presets.single.name, 'Lead Tone');

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    expect(find.text('Lead Tone'), findsNWidgets(2));
    controller.dispose();
  });

  testWidgets('saved presets can be renamed and loaded from the preset dropdown',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var presets = <Map<String, Object?>>[
      {'id': 'preset_a', 'name': 'Clean Room', 'updatedAt': 0},
    ];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'listPresets':
          return presets;
        case 'renamePreset':
          final arguments = call.arguments as Map<Object?, Object?>;
          presets = [
            {
              'id': arguments['id'],
              'name': arguments['name'],
              'updatedAt': 0,
            },
          ];
          return true;
        case 'loadPreset':
          return '{"schemaVersion":8,"name":"Crunch Room","parameters":{},"bypass":{}}';
        case 'setParameter':
        case 'setBypass':
          return true;
        default:
          return null;
      }
    });

    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    expect(find.text('Clean Room'), findsOneWidget);
    await tester.tap(find.byTooltip('Rename preset').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Crunch Room');
    await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
    await tester.pumpAndSettle();
    expect(controller.presets.single.name, 'Crunch Room');

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crunch Room'));
    await tester.pumpAndSettle();
    expect(controller.currentPresetName, 'Crunch Room');
    expect(find.text('Crunch Room'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('routing add tiles open the FX chooser and place the selected effect',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    expect(find.text('Add effect'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rig-add-branch-0')));
    await tester.pumpAndSettle();
    expect(find.text('Add effect'), findsOneWidget);
    expect(find.text('Choose an effect to place on the routing stage.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-Modulation')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-item-mod_chorus')));
    await tester.pumpAndSettle();

    expect(find.text('Add effect'), findsNothing);
    expect(find.byKey(const ValueKey('rig-block-mod_chorus-8-6')), findsOneWidget);
    expect(find.byTooltip('Wide Chorus'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-7')));
    await tester.pumpAndSettle();
    expect(find.text('Add effect'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-EQ')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-item-eq_parametric')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('rig-block-eq_parametric-8-7')), findsOneWidget);
    controller.dispose();
  });

  testWidgets('branch close buttons bypass the current branch and remove preview blocks',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    expect(find.byTooltip('Close branch'), findsNWidgets(2));
    expect(controller.enabled('drive'), isTrue);

    await tester.tap(find.byKey(const ValueKey('rig-remove-branch-0')));
    await tester.pump();
    expect(controller.enabled('drive'), isFalse);
    expect(controller.enabled('compressor_digital'), isFalse);
    expect(find.byTooltip('Reopen branch'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-remove-branch-0')));
    await tester.pump();
    expect(controller.enabled('drive'), isTrue);
    expect(controller.enabled('compressor_digital'), isTrue);
    expect(find.byTooltip('Reopen branch'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('rig-add-branch-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-Modulation')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-item-mod_chorus')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-mod_chorus-8-6')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-remove-branch-1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-block-mod_chorus-8-6')), findsNothing);
    expect(find.byKey(const ValueKey('rig-block-empty-8-6')), findsOneWidget);
    expect(controller.enabled('delay'), isFalse);
    expect(controller.enabled('reverb'), isFalse);

    await tester.tap(find.byKey(const ValueKey('rig-remove-branch-1')));
    await tester.pump();
    expect(controller.enabled('delay'), isTrue);
    expect(controller.enabled('reverb'), isTrue);
    controller.dispose();
  });

  testWidgets('routing stage keeps usable tap targets at Android landscape sizes',
      (WidgetTester tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    for (final size in const [
      Size(640, 360),
      Size(800, 360),
      Size(800, 600),
      Size(915, 412),
      Size(1024, 600),
      Size(1280, 800),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
      await tester.pump();

      final label = '${size.width.toInt()}x${size.height.toInt()}';
      expect(find.byKey(const ValueKey('routing-wires')), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const ValueKey('rig-block-drive-0-7'))).width,
        greaterThanOrEqualTo(44),
        reason: 'FX block target at $label',
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('rig-remove-branch-0'))).width,
        greaterThanOrEqualTo(44),
        reason: 'Branch close target at $label',
      );
      expect(
        tester.getRect(find.byTooltip('Choose preset')).height,
        greaterThanOrEqualTo(40),
        reason: 'Preset trigger target at $label',
      );
    }
  });

  testWidgets('compact landscape shows parameters in a closable overlay',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    expect(find.byTooltip('Close parameters'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rig-block-gate-0-1')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close parameters'), findsOneWidget);
    expect(find.text('GATE REDUCTION'), findsOneWidget);
    expect(
      tester.getRect(find.byTooltip('Close parameters')).width,
      greaterThanOrEqualTo(44),
    );

    await tester.tap(find.byTooltip('Close parameters'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close parameters'), findsNothing);
    expect(find.text('GATE REDUCTION'), findsNothing);
  });

  testWidgets('FX chooser fits and stays tappable on a short landscape screen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-add-branch-0')));
    await tester.pumpAndSettle();
    expect(find.text('Add effect'), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('fx-chooser-family-EQ'))).height,
      greaterThanOrEqualTo(48),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('fx-chooser-item-compressor'))).height,
      greaterThanOrEqualTo(48),
    );
    expect(
      tester.getRect(find.byTooltip('Close FX chooser')).width,
      greaterThanOrEqualTo(44),
    );

    await tester.tap(find.byTooltip('Close FX chooser'));
    await tester.pumpAndSettle();
    expect(find.text('Add effect'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('rig-add-branch-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-EQ')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-item-eq_parametric')));
    await tester.pumpAndSettle();
    expect(find.text('Add effect'), findsNothing);
    expect(find.byKey(const ValueKey('rig-block-eq_parametric-8-6')), findsOneWidget);
  });

  testWidgets('preset three-dot menu adds and deletes presets',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var presets = <Map<String, Object?>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'listPresets':
          return presets;
        case 'savePreset':
          final arguments = call.arguments as Map<Object?, Object?>;
          final id = arguments['id'] as String;
          final name = arguments['name'] as String;
          presets = [
            ...presets.where((preset) => preset['id'] != id),
            {'id': id, 'name': name, 'updatedAt': 0},
          ];
          return true;
        case 'deletePreset':
          final arguments = call.arguments as Map<Object?, Object?>;
          presets = [
            ...presets.where((preset) => preset['id'] != arguments['id']),
          ];
          return true;
        case 'setParameter':
        case 'setBypass':
          return true;
        default:
          return null;
      }
    });

    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byTooltip('Preset options'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preset-menu-add')));
    await tester.pumpAndSettle();
    expect(find.text('Add preset'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Lead Preset');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(controller.presets.single.name, 'Lead Preset');
    expect(find.text('Lead Preset'), findsOneWidget);

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete preset'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Preset options'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preset-menu-delete')));
    await tester.pumpAndSettle();
    expect(find.text('Delete preset?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(controller.presets, isEmpty);
    expect(find.text('Basic Routing'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('effect blocks can be removed, re-added, and dragged to another slot',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-drive-0-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-remove-selected')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-empty-0-7')), findsOneWidget);
    expect(controller.enabled('drive'), isFalse);

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-0-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-Drive')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-item-drive')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-drive-0-7')), findsOneWidget);

    final start = tester.getCenter(find.byKey(const ValueKey('rig-block-drive-0-7')));
    final end = tester.getCenter(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.dragFrom(start, end - start);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-drive-8-6')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-block-empty-0-7')), findsOneWidget);
  });

  testWidgets('effect parameters use rotary knobs that change on drag',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-drive-0-7')));
    await tester.pumpAndSettle();
    final knob = find.byKey(const ValueKey('rig-knob-8'));
    expect(knob, findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    final before = controller.parameter(8);
    await tester.drag(knob, const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(controller.parameter(8), greaterThan(before));
  });

  testWidgets('preset, scene, and stomp modes follow their footswitch rules',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-mode-preset')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mode-scene')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mode-stomp')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('preset-bank-B')));
    await tester.pumpAndSettle();
    await controller.setParameter(8, 80);
    await controller.setEnabled('drive', false);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('preset-bank-A')));
    await tester.pumpAndSettle();
    expect(controller.parameter(8), 10);
    expect(controller.enabled('drive'), isTrue);

    await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isTrue);
    await tester.tap(find.byKey(const ValueKey('preset-bank-A')));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isFalse);
    await tester.tap(find.byKey(const ValueKey('preset-bank-A')));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isTrue);
  });

  test('preset schema 9 stores layout, scenes, and stomp assignments and keeps old presets valid', () {
    final saved = TonePreset(
      name: 'Full preset',
      parameters: {8: 73},
      enabled: {'drive': true},
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 2),
      chainLayout: [
        'input',
        'gate',
        'drive',
        null,
        null,
        null,
        null,
        null,
        'amp',
        null,
        null,
        null,
        null,
        null,
        null,
        null,
      ],
      scenes: [
        PresetScene(parameters: {8: 40}, enabled: {'drive': false}),
        null,
        null,
        null,
        null,
        null,
        null,
        null,
      ],
      stompAssignments: [
        ['gate', 'drive'],
        ['compressor'],
        ['amp'],
        ['cab'],
        ['eq'],
        ['delay'],
        ['reverb'],
        ['drive'],
      ],
      activeScene: 2,
    );
    final json = saved.toJson();
    expect(json, contains('"schemaVersion":9'));
    final restored = TonePreset.fromJson(json);
    expect(restored.chainLayout![2], 'drive');
    expect(restored.chainLayout![3], isNull);
    expect(restored.scenes![0]!.parameters[8], 40);
    expect(restored.scenes![0]!.enabled['drive'], isFalse);
    expect(restored.scenes![1], isNull);
    expect(restored.stompAssignments![0], ['gate', 'drive']);
    expect(restored.stompAssignments![7], ['drive']);
    expect(restored.activeScene, 2);

    final legacy = TonePreset.fromJson(
      '{"schemaVersion":8,"name":"Old tone","parameters":{"8":55},"bypass":{}}',
    );
    expect(legacy.parameters[8], 55);
    expect(legacy.chainLayout, isNull);
    expect(legacy.scenes, isNull);
    expect(legacy.stompAssignments, isNull);
    expect(legacy.activeScene, isNull);
  });

  testWidgets('preset save and load restore layout, scenes, and stomp assignments',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const legacyPreset =
        '{"schemaVersion":8,"name":"Legacy","parameters":{},"bypass":{}}';
    var presets = <Map<String, Object?>>[];
    var savedId = '';
    var savedJson = '';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'listPresets':
          return presets;
        case 'savePreset':
          final arguments = call.arguments as Map<Object?, Object?>;
          savedId = arguments['id'] as String;
          final name = arguments['name'] as String;
          savedJson = arguments['json'] as String;
          presets = [
            ...presets.where((preset) => preset['id'] != savedId),
            {'id': savedId, 'name': name, 'updatedAt': 0},
          ];
          return true;
        case 'loadPreset':
          final arguments = call.arguments as Map<Object?, Object?>;
          if (arguments['id'] == 'legacy') return legacyPreset;
          return savedJson;
        case 'setParameter':
        case 'setBypass':
          return true;
        default:
          return null;
      }
    });

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    await controller.setParameter(8, 80);
    await tester.tap(find.byKey(const ValueKey('rig-block-drive-0-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-remove-selected')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-empty-0-7')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
    await tester.pumpAndSettle();
    await controller.setParameter(8, 35);
    await tester.tap(find.byKey(const ValueKey('preset-bank-B')));
    await tester.pumpAndSettle();
    await controller.setParameter(8, 99);

    await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-block-reverb-8-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preset-bank-All')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stomp-assign-A')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('rig-mode-preset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preset-save-button')));
    await tester.pumpAndSettle();
    expect(savedJson, contains('"schemaVersion":9'));
    final saved = TonePreset.fromJson(savedJson);
    expect(saved.chainLayout![7], isNull);
    expect(saved.scenes![1]!.parameters[8], 35);
    expect(saved.stompAssignments![0], contains('reverb'));
    expect(saved.activeScene, 1);

    await controller.loadPreset('legacy');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-drive-0-7')), findsOneWidget);
    expect(controller.parameter(8), 10);

    await controller.loadPreset(savedId);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-empty-0-7')), findsOneWidget);
    expect(controller.parameter(8), 99);
    expect(controller.activeScene, 1);

    await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preset-bank-B')));
    await tester.pumpAndSettle();
    expect(controller.parameter(8), 35);

    await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isTrue);
    expect(controller.enabled('reverb'), isTrue);
    await tester.tap(find.byKey(const ValueKey('preset-bank-A')));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isFalse);
    expect(controller.enabled('reverb'), isFalse);
    await tester.tap(find.byKey(const ValueKey('preset-bank-A')));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isTrue);
    expect(controller.enabled('reverb'), isTrue);
  });

  test('engine chain order follows the layout and includes every native block', () {
    final controller = ToneController();
    addTearDown(controller.dispose);

    final order = controller.engineChainOrder([
      'input',
      'gate_utility',
      'compressor',
      null,
      'amp',
      'drive',
      'cab',
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
    ]);

    expect(order.length, 17);
    expect(order.toSet().length, 17);
    expect(order.sublist(0, 6), [0, 14, 2, 5, 4, 6]);
    expect(order.indexOf(14), lessThan(order.indexOf(1)));
  });

  test('removed blocks stay bypassed in the engine when presets or scenes enable them',
      () async {
    List<String?> layout({required bool drive}) => [
          'input',
          'gate',
          'compressor',
          'compressor_vintage',
          'compressor_vca',
          'compressor_tube',
          'compressor_digital',
          if (drive) 'drive' else null,
          'amp',
          'cab',
          'compressor_studio',
          'eq',
          'delay',
          'reverb',
          null,
          null,
        ];
    final presetJson = jsonEncode({
      'schemaVersion': 9,
      'name': 'Removed Drive',
      'parameters': <String, Object>{},
      'bypass': <String, Object>{},
      'chain': layout(drive: false),
    });
    final bypasses = <int, bool>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'loadPreset':
          return presetJson;
        case 'setBypass':
          final arguments = call.arguments as Map<Object?, Object?>;
          bypasses[arguments['block'] as int] =
              arguments['bypassed'] as bool;
          return true;
        case 'setParameter':
        case 'setChainOrder':
          return true;
        default:
          return null;
      }
    });

    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.loadPreset('removed-drive');
    expect(controller.enabled('drive'), isTrue);
    expect(bypasses[4], isTrue);

    await controller.setEnabled('drive', true);
    expect(bypasses[4], isTrue);

    await controller.applyState(
      parameters: const {8: 60},
      enabledStates: const {'drive': true, 'amp': true},
    );
    expect(bypasses[4], isTrue);
    expect(bypasses[5], isFalse);

    controller.updateRigState(chainLayout: layout(drive: true));
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(bypasses[4], isFalse);
  });

  testWidgets('moving a block sends the new DSP order to the engine',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    List<int>? lastOrder;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'listPresets':
          return <Map<String, Object?>>[];
        case 'setChainOrder':
          final arguments = call.arguments as Map<Object?, Object?>;
          lastOrder = (arguments['blocks'] as List).cast<int>();
          return true;
        case 'setParameter':
        case 'setBypass':
          return true;
        default:
          return null;
      }
    });

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    final start = tester.getCenter(find.byKey(const ValueKey('rig-block-drive-0-7')));
    final end = tester.getCenter(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.dragFrom(start, end - start);
    await tester.pumpAndSettle();

    expect(lastOrder, isNotNull);
    expect(lastOrder!.length, 17);
    expect(lastOrder!.toSet().length, 17);
    expect(lastOrder!.indexOf(4), greaterThan(lastOrder!.indexOf(10)));
  });

  testWidgets('native parameter controls retain editable state locally',
      (WidgetTester tester) async {
    final controller = ToneController();
    await controller.setParameter(8, 73);
    expect(controller.parameter(8), 73);
    await controller.setEnabled('drive', false);
    expect(controller.enabled('drive'), isFalse);
    await controller.setEnabled('compressor', false);
    expect(controller.enabled('compressor'), isFalse);
    expect(controller.enabled('compressor_vintage'), isFalse);
    await controller.setEnabled('compressor_vintage', true);
    expect(controller.enabled('compressor_vintage'), isTrue);
    await controller.setParameter(34, 74);
    expect(controller.parameter(34), 74);
    expect(controller.enabled('compressor_studio'), isFalse);
    await controller.setEnabled('compressor_studio', true);
    expect(controller.enabled('compressor_studio'), isTrue);
    await controller.setParameter(40, 62);
    expect(controller.parameter(40), 62);
    expect(controller.enabled('compressor_vca'), isFalse);
    await controller.setEnabled('compressor_vca', true);
    expect(controller.enabled('compressor_vca'), isTrue);
    await controller.setParameter(46, 75);
    expect(controller.parameter(46), 75);
    expect(controller.enabled('compressor_tube'), isFalse);
    await controller.setEnabled('compressor_tube', true);
    expect(controller.enabled('compressor_tube'), isTrue);
    await controller.setParameter(52, 75);
    expect(controller.parameter(52), 75);
    expect(controller.enabled('compressor_digital'), isFalse);
    await controller.setEnabled('compressor_digital', true);
    expect(controller.enabled('compressor_digital'), isTrue);
    await controller.setParameter(64, 100);
    expect(controller.parameter(64), 100);
    for (final gate in ['gate_utility', 'gate_adaptive', 'gate_sidechain']) {
      expect(controller.enabled(gate), isFalse);
      await controller.setEnabled(gate, true);
      expect(controller.enabled(gate), isTrue);
    }
    await controller.setParameter(79, 65);
    expect(controller.parameter(79), 65);
    controller.dispose();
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
