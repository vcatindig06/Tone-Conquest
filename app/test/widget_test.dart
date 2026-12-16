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
          return 4;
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
          return true;
        case 'takePeakLevel':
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

    expect(find.text('PEDALBOARD'), findsOneWidget);
    expect(find.text('Signal chain'), findsOneWidget);
    expect(find.text('Community'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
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

    expect(find.text('Effect slots'), findsOneWidget);
    expect(find.text('Input'), findsOneWidget);
    expect(find.text('Gate'), findsOneWidget);
    expect(find.text('Drive'), findsNWidgets(2));
    expect(find.text('Amp'), findsOneWidget);
    expect(find.text('Cab'), findsOneWidget);
    expect(find.text('EQ'), findsOneWidget);
    expect(find.text('Delay'), findsOneWidget);
    expect(find.text('Reverb'), findsOneWidget);
    expect(find.text('Empty slot'), findsNWidgets(8));

    controller.dispose();
  });

  testWidgets('native parameter controls retain editable state locally',
      (WidgetTester tester) async {
    final controller = ToneController();
    await controller.setParameter(2, 73);
    expect(controller.parameter(2), 73);
    await controller.setEnabled('drive', false);
    expect(controller.enabled('drive'), isFalse);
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
