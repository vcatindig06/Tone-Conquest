import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tone_conquest/brand.dart';
import 'package:tone_conquest/main.dart';
import 'package:tone_conquest/midi.dart';
import 'package:tone_conquest/name_prompt_dialog.dart';
import 'package:tone_conquest/onboarding.dart';
import 'package:tone_conquest/presets.dart';
import 'package:tone_conquest/block_art.dart';
import 'package:tone_conquest/rig_workspace.dart' as rig;
import 'package:tone_conquest/ai_pedal_maker.dart';

const MethodChannel _engineChannel = MethodChannel('app.toneconquest/engine');
bool _testEngineRunning = false;
final List<Map<Object?, Object?>> _mockNamModels = [];
String? _mockActiveNamModelId;
bool _mockNamModelLoaded = false;
String? _mockIrName;
bool _mockIrLoaded = false;
String? _mockImportedFile;
String? _mockExportFilename;
String? _mockExportJson;
String? _mockSharedName;
String? _mockSharedJson;
final List<String> _mockNamExports = [];
final List<String> _mockNamShares = [];
int _mockIrExports = 0;
int _mockIrShares = 0;
String? _mockRecordingPath;
bool _mockRecording = false;
int _mockRecordingFrames = 0;
int _mockEngineSampleRate = 0;
int _mockAudioBufferMode = 1;
int _mockAudioBufferSize = 0;
int _mockAudioInputDeviceId = -1;
int _mockAudioOutputDeviceId = -1;
String? _mockBackingTrackName;
bool _mockBackingTrackLoaded = false;
bool _mockBackingTrackPlaying = false;
bool _mockBackingTrackLoop = true;
double _mockBackingTrackVolume = 0.8;
double _mockInputPeak = 0;
double _mockOutputPeak = 0;
double _mockFeedbackLevel = 0;
double _mockCpuLoad = 0;
double _mockMemoryUsage = 0;
final List<bool> _mockSafetyLimiterWrites = [];
int _mockBackingTrackFrames = 0;
int _mockBackingTrackPosition = 0;
bool _mockBackingTrackSelectFails = false;
String _mockNamModelImportName = 'Test Capture.nam';
final List<Map<String, Object?>> _mockAudioInputs = [];
final List<Map<String, Object?>> _mockAudioOutputs = [];
final List<Map<Object?, Object?>> _mockAudioDeviceWrites = [];
final List<Map<Object?, Object?>> _metronomeWrites = [];
final List<Map<Object?, Object?>> _parameterWrites = [];
final List<bool> _tunerEnabledWrites = [];
final List<bool> _tunerMuteWrites = [];


class _SeededRigShell extends StatefulWidget {
  const _SeededRigShell({
    required this.controller,
    this.initialChain = const [
      'input',
      'gate',
      'compressor',
      'compressor_vintage',
      'compressor_vca',
      'compressor_tube',
      'compressor_digital',
      'drive',
      'amp',
      'cab_chime',
      'compressor_studio',
      'eq_parametric',
      'delay',
      'reverb_hall',
    ],
  });

  final ToneController controller;
  final List<String?> initialChain;

  @override
  State<_SeededRigShell> createState() => _SeededRigShellState();
}

class _SeededRigShellState extends State<_SeededRigShell> {
  @override
  void initState() {
    super.initState();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  }

  @override
  Widget build(BuildContext context) {
    return ToneConquestShell(
      controller: widget.controller,
      initialChain: widget.initialChain,
    );
  }
}

void main() {
  test('shared design tokens keep app scales and touch targets consistent', () {
    expect(ToneTypeScale.micro, lessThan(ToneTypeScale.caption));
    expect(ToneTypeScale.caption, lessThan(ToneTypeScale.body));
    expect(ToneTypeScale.body, lessThan(ToneTypeScale.title));
    expect(ToneSpacing.hairline, lessThan(ToneSpacing.hairlinePlus));
    expect(ToneSpacing.hairlinePlus, lessThan(ToneSpacing.nano));
    expect(ToneSpacing.xxs, lessThan(ToneSpacing.xs));
    expect(ToneSpacing.xs, lessThan(ToneSpacing.sm));
    expect(ToneSpacing.sm, lessThan(ToneSpacing.md));
    expect(ToneSpacing.md, lessThan(ToneSpacing.lg));
    expect(ToneControlMetrics.minTapTarget, greaterThanOrEqualTo(44));
    expect(ToneControlMetrics.iconButton, greaterThanOrEqualTo(44));
    expect(ToneControlMetrics.modeSegmentHeight, greaterThanOrEqualTo(44));
    expect(ToneControlMetrics.navigationItemHeight, greaterThanOrEqualTo(44));
  });

  setUp(() {
    _testEngineRunning = false;
    _mockNamModels.clear();
    _mockActiveNamModelId = null;
    _mockNamModelLoaded = false;
    _mockIrName = null;
    _mockIrLoaded = false;
    _mockImportedFile = null;
    _mockExportFilename = null;
    _mockExportJson = null;
    _mockSharedName = null;
    _mockSharedJson = null;
    _mockNamExports.clear();
    _mockNamShares.clear();
    _mockIrExports = 0;
    _mockIrShares = 0;
    _mockRecordingPath = null;
    _mockRecording = false;
    _mockRecordingFrames = 0;
    _mockEngineSampleRate = 0;
    _mockAudioBufferMode = 1;
    _mockAudioBufferSize = 0;
    _mockAudioInputDeviceId = -1;
    _mockAudioOutputDeviceId = -1;
    _mockBackingTrackName = null;
    _mockBackingTrackLoaded = false;
    _mockBackingTrackPlaying = false;
    _mockBackingTrackLoop = true;
    _mockBackingTrackVolume = 0.8;
    _mockInputPeak = 0;
    _mockOutputPeak = 0;
    _mockFeedbackLevel = 0;
    _mockCpuLoad = 0;
    _mockMemoryUsage = 0;
    _mockSafetyLimiterWrites.clear();
    _mockBackingTrackFrames = 0;
    _mockBackingTrackPosition = 0;
    _mockBackingTrackSelectFails = false;
    _mockNamModelImportName = 'Test Capture.nam';
    _mockAudioInputs.clear();
    _mockAudioOutputs.clear();
    _mockAudioDeviceWrites.clear();
    _metronomeWrites.clear();
    _parameterWrites.clear();
    _tunerEnabledWrites.clear();
    _tunerMuteWrites.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'version':
          return '0.1.0';
        case 'apiVersion':
          return 19;
        case 'juceVersion':
          return 'JUCE test';
        case 'isRunning':
          return _testEngineRunning;
        case 'audioDeviceName':
          return '';
        case 'audioSampleRate':
          return _mockEngineSampleRate;
        case 'audioBufferMode':
          return _mockAudioBufferMode;
        case 'audioBufferSize':
          return _mockAudioBufferSize;
        case 'setAudioBufferMode':
          _mockAudioBufferMode = (call.arguments as Map)['mode'] as int? ?? 1;
          _mockAudioBufferSize = const [96, 192, 384, 1536][_mockAudioBufferMode];
          return true;
        case 'fixAudioGlitches':
          _mockAudioBufferMode = 3;
          _mockAudioBufferSize = 1536;
          return true;
        case 'inputChannels':
          return 0;
        case 'inputChannel':
          return -1;
        case 'audioInputDeviceId':
          return _mockAudioInputDeviceId;
        case 'audioOutputDeviceId':
          return _mockAudioOutputDeviceId;
        case 'listAudioDevices':
          return <String, Object?>{
            'inputs': _mockAudioInputs,
            'outputs': _mockAudioOutputs,
          };
        case 'setAudioDevices':
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          _mockAudioInputDeviceId = args['inputId'] as int? ?? -1;
          _mockAudioOutputDeviceId = args['outputId'] as int? ?? -1;
          _mockAudioDeviceWrites.add(args);
          return true;
        case 'refreshAudioDevices':
          return false;
        case 'listPresets':
          return <Map<String, Object?>>[];
        case 'savePreset':
          return true;
        case 'importPreset':
          return _mockImportedFile;
        case 'exportPreset':
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          _mockExportFilename = args['filename'] as String?;
          _mockExportJson = args['json'] as String?;
          return true;
        case 'sharePreset':
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          _mockSharedName = args['name'] as String?;
          _mockSharedJson = args['json'] as String?;
          return true;
        case 'exportNamModel':
          _mockNamExports.add(
            (call.arguments as Map<Object?, Object?>)['id'] as String,
          );
          return true;
        case 'shareNamModel':
          _mockNamShares.add(
            (call.arguments as Map<Object?, Object?>)['id'] as String,
          );
          return true;
        case 'selectNamModel':
          final importName = _mockNamModelImportName;
          final importId = '12345678-1234-1234-1234-123456789012-$importName';
          if (!_mockNamModels.any((model) => model['id'] == importId)) {
            _mockNamModels.add({
              'id': importId,
              'name': importName,
              'sizeBytes': 2048,
              'updatedAt': DateTime(2026, 12, 19).millisecondsSinceEpoch,
            });
          }
          _mockActiveNamModelId = importId;
          _mockNamModelLoaded = true;
          return importName;
        case 'listNamModels':
          return _mockNamModels
              .map((model) => {
                    ...model,
                    'selected': model['id'] == _mockActiveNamModelId,
                    'loaded': model['id'] == _mockActiveNamModelId &&
                        _mockNamModelLoaded,
                  })
              .toList();
        case 'probeNamModel':
          return {
            'expectedSampleRate': 48000,
            'inputChannels': 1,
            'outputChannels': 1,
            'supportsArbitrarySampleRate': false,
            'compatible': true,
          };
        case 'loadNamModel':
          final id = (call.arguments as Map<Object?, Object?>)['id'];
          final matches = _mockNamModels
              .where((model) => model['id'] == id)
              .toList();
          if (matches.isEmpty) {
            throw PlatformException(
              code: 'nam_library_load_failed',
              message: 'NAM capture not found.',
            );
          }
          _mockActiveNamModelId = id as String;
          _mockNamModelLoaded = true;
          return matches.first['name'];
        case 'deleteNamModel':
          final id = (call.arguments as Map<Object?, Object?>)['id'];
          _mockNamModels.removeWhere((model) => model['id'] == id);
          if (_mockActiveNamModelId == id) {
            _mockActiveNamModelId = null;
            _mockNamModelLoaded = false;
          }
          return true;
        case 'namModelLoaded':
          return _mockNamModelLoaded;
        case 'namModelName':
          final matches = _mockNamModels
              .where((model) => model['id'] == _mockActiveNamModelId)
              .toList();
          return matches.isEmpty ? null : matches.first['name'];
        case 'unloadNamModel':
          _mockActiveNamModelId = null;
          _mockNamModelLoaded = false;
          return true;
        case 'selectIr':
          _mockIrName = 'Test Impulse.wav';
          _mockIrLoaded = true;
          return _mockIrName;
        case 'unloadIr':
          _mockIrName = null;
          _mockIrLoaded = false;
          return true;
        case 'irLoaded':
          return _mockIrLoaded;
        case 'irName':
          return _mockIrName;
        case 'exportIr':
          _mockIrExports++;
          return true;
        case 'shareIr':
          _mockIrShares++;
          return true;
        case 'startRecording':
          _mockRecording = true;
          _mockRecordingFrames = 0;
          _mockRecordingPath = '/tmp/tone-conquest-test.wav';
          return _mockRecordingPath;
        case 'stopRecording':
          _mockRecording = false;
          _mockRecordingFrames = 256;
          _mockRecordingPath = '/tmp/tone-conquest-test.wav';
          return _mockRecordingPath;
        case 'isRecording':
          return _mockRecording;
        case 'recordingFrames':
          return _mockRecordingFrames;
        case 'recordingPath':
          return _mockRecordingPath;
        case 'selectBackingTrack':
          if (_mockBackingTrackSelectFails) {
            throw PlatformException(
              code: 'backing_track_load_failed',
              message: 'Backing track format is not supported.',
            );
          }
          _mockBackingTrackName = 'Test Backing.wav';
          _mockBackingTrackLoaded = true;
          _mockBackingTrackPlaying = false;
          _mockBackingTrackFrames = 480000;
          _mockBackingTrackPosition = 0;
          return _mockBackingTrackName;
        case 'unloadBackingTrack':
          _mockBackingTrackName = null;
          _mockBackingTrackLoaded = false;
          _mockBackingTrackPlaying = false;
          _mockBackingTrackFrames = 0;
          _mockBackingTrackPosition = 0;
          return true;
        case 'backingTrackLoaded':
          return _mockBackingTrackLoaded;
        case 'backingTrackName':
          return _mockBackingTrackName;
        case 'setBackingTrackPlaying':
          _mockBackingTrackPlaying =
              (call.arguments as Map)['playing'] as bool? ?? false;
          return true;
        case 'backingTrackPlaying':
          return _mockBackingTrackPlaying;
        case 'setBackingTrackLoop':
          _mockBackingTrackLoop =
              (call.arguments as Map)['loop'] as bool? ?? true;
          return true;
        case 'backingTrackLoop':
          return _mockBackingTrackLoop;
        case 'setBackingTrackVolume':
          _mockBackingTrackVolume =
              ((call.arguments as Map)['volume'] as num?)?.toDouble() ?? 0.0;
          return true;
        case 'backingTrackVolume':
          return _mockBackingTrackVolume;
        case 'backingTrackFrames':
          return _mockBackingTrackFrames;
        case 'backingTrackPositionFrames':
          return _mockBackingTrackPosition;
        case 'start':
          _testEngineRunning = true;
          return true;
        case 'stop':
          _testEngineRunning = false;
          return true;
        case 'setTunerEnabled':
          _tunerEnabledWrites.add((call.arguments as Map)['enabled'] as bool? ?? false);
          return true;
        case 'setTunerOutputMuted':
          _tunerMuteWrites.add((call.arguments as Map)['muted'] as bool? ?? false);
          return true;
        case 'tunerFrequencyHz':
          return 440.0;
        case 'setMetronome':
          _metronomeWrites.add(
            Map<Object?, Object?>.from(call.arguments as Map),
          );
          return true;
        case 'metronomeBeatCount':
          return 1;
        case 'setParameter':
          _parameterWrites.add(
            Map<Object?, Object?>.from(call.arguments as Map),
          );
          return true;
        case 'setBypass':
        case 'setChainOrder':
          return true;
        case 'takePeakLevel':
          return _mockOutputPeak;
        case 'takeInputPeakLevel':
          return _mockInputPeak;
        case 'cpuLoadPercent':
          return _mockCpuLoad;
        case 'memoryUsagePercent':
          return _mockMemoryUsage;
        case 'takeFeedbackLevel':
          return _mockFeedbackLevel;
        case 'setSafetyLimiter':
          _mockSafetyLimiterWrites.add(
            (call.arguments as Map)['enabled'] as bool? ?? false,
          );
          return true;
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

    expect(find.byType(ToneConquestMark), findsOneWidget);
    expect(find.text('Connect your guitar'), findsOneWidget);
    expect(find.text('Connect guitar'), findsOneWidget);
    expect(find.text('Open Rig without connecting'), findsOneWidget);
    expect(find.text('Log in'), findsNothing);
    expect(find.text('Sign up'), findsNothing);
    expect(find.text('Email address'), findsNothing);
  });

  testWidgets('startup has no overflow on short landscape screens',
      (WidgetTester tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in const [
      Size(360, 640),
      Size(640, 360),
      Size(800, 360),
      Size(915, 412),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(const _TestApp());
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'Startup at $size');
      expect(find.text('Connect guitar'), findsOneWidget);
      expect(find.text('Open Rig without connecting'), findsOneWidget);
    }
  });

  testWidgets('startup has accessible status, targets, features and refresh action',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.pump();

    expect(find.byKey(const ValueKey('startup-connection-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('startup-audio-status')), findsOneWidget);
    expect(find.byKey(const ValueKey('startup-audio-status-detail')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Audio status:')), findsOneWidget);
    expect(find.text('No account needed'), findsOneWidget);
    expect(find.text('Works offline'), findsOneWidget);
    expect(find.textContaining('Backing track'), findsOneWidget);

    for (final key in const [
      'startup-connect-button',
      'startup-open-rig-button',
      'startup-refresh-button',
    ]) {
      final finder = find.byKey(ValueKey(key));
      expect(finder, findsOneWidget, reason: key);
      final size = tester.getSize(finder);
      expect(size.width, greaterThanOrEqualTo(44), reason: '$key width');
      expect(size.height, greaterThanOrEqualTo(44), reason: '$key height');
    }

    await tester.tap(find.byKey(const ValueKey('startup-refresh-button')));
    await tester.pumpAndSettle();
    expect(find.text('Audio status refreshed.'), findsOneWidget);
    expect(tester.takeException(), isNull);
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

    expect(find.text('1A'), findsNWidgets(1));
    expect(find.byKey(const ValueKey('routing-wires')), findsOneWidget);
    expect(find.byKey(const ValueKey('preset-save-button')), findsOneWidget);
    expect(find.text('FX LIBRARY'), findsNothing);
    expect(find.byKey(const ValueKey('rig-block-empty-8-6')), findsOneWidget);
    expect(find.text('Select a block to edit its parameters.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();
    expect(find.text('Add effect'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('fx-chooser-search')), 'Hall');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fx-chooser-item-reverb_hall')), findsOneWidget);
    expect(find.byKey(const ValueKey('fx-chooser-item-drive')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('fx-chooser-item-reverb_hall')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Community'), findsOneWidget);
    expect(find.byTooltip('TONE3000'), findsOneWidget);
    expect(find.byTooltip('Library'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
  });

  testWidgets('startup shows a collapsible first-time setup guide without blocking Open Rig',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('startup-setup-guide')), findsOneWidget);
    expect(find.text('First-time setup'), findsOneWidget);
    for (var i = 1; i <= 3; i++) {
      expect(find.byKey(ValueKey('startup-guide-step-$i')), findsOneWidget);
    }
    expect(find.textContaining('USB audio interface'), findsWidgets);
    expect(find.textContaining('Settings → Audio connection'), findsOneWidget);
    expect(find.textContaining('Open Rig without connecting'), findsWidgets);
    expect(find.byKey(const ValueKey('startup-connect-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('startup-open-rig-button')), findsOneWidget);

    final toggle = find.byKey(const ValueKey('startup-guide-toggle'));
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(44));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('startup-guide-step-1')), findsNothing);
    expect(find.text('Show'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('tone_conquest_startup_guide_hidden'), isTrue);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('startup-guide-step-1')), findsOneWidget);
    expect(prefs.getBool('tone_conquest_startup_guide_hidden'), isFalse);

    // The direct Open Rig action still works while the guide is visible.
    await tester.tap(find.byKey(const ValueKey('startup-open-rig-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('routing-wires')), findsOneWidget);
  });

  testWidgets('startup setup guide shortcut opens Settings audio connection',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.pumpAndSettle();

    final shortcut = find.byKey(const ValueKey('startup-open-audio-settings'));
    expect(shortcut, findsOneWidget);
    expect(find.text('Open Settings audio connection'), findsOneWidget);
    expect(tester.getSize(shortcut).height, greaterThanOrEqualTo(44));

    await tester.tap(shortcut);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const ValueKey('routing-wires')), findsNothing);
    expect(find.byKey(const ValueKey('audio-input-device')), findsOneWidget);
    expect(find.byKey(const ValueKey('audio-output-device')), findsOneWidget);
    expect(find.text('Audio connection'), findsOneWidget);
    expect(find.text('Guitar input'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings lists audio devices and sends chosen ids to the engine',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    _mockAudioInputs.addAll([
      {'id': 101, 'name': 'Built-in Microphone', 'isUsb': false},
      {'id': 202, 'name': 'Scarlett Input USB', 'isUsb': true},
    ]);
    _mockAudioOutputs.addAll([
      {'id': 303, 'name': 'Built-in Speaker', 'isUsb': false},
      {'id': 404, 'name': 'Scarlett Output USB', 'isUsb': true},
    ]);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Automatic (prefer USB)'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('audio-input-device')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scarlett Input USB (USB)').last);
    await tester.pumpAndSettle();
    expect(_mockAudioDeviceWrites.last['inputId'], 202);
    expect(_mockAudioDeviceWrites.last['outputId'], -1);

    await tester.tap(find.byKey(const ValueKey('audio-output-device')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scarlett Output USB (USB)').last);
    await tester.pumpAndSettle();
    expect(_mockAudioDeviceWrites.last['inputId'], 202);
    expect(_mockAudioDeviceWrites.last['outputId'], 404);
  });

  testWidgets('settings changes latency buffer and applies the glitch fix',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    _mockEngineSampleRate = 48000;
    _mockAudioBufferSize = 192;

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Latency / buffer'), findsOneWidget);
    expect(find.text('192 frames · 4.0 ms'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('audio-buffer-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Safe (larger buffer)').last);
    await tester.pumpAndSettle();
    expect(_mockAudioBufferMode, 2);
    expect(find.text('384 frames · 8.0 ms'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('audio-fix-glitches-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('audio-fix-glitches-button')));
    await tester.pumpAndSettle();
    expect(_mockAudioBufferMode, 3);
    expect(find.text('1536 frames · 32.0 ms'), findsOneWidget);
  });

  testWidgets('library can load and unload a wav cab impulse',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Library'));
    await tester.pumpAndSettle();
    expect(find.text('AMP / CAB / NAM'), findsOneWidget);
    expect(find.text('Amp captures'), findsOneWidget);
    expect(find.text('Cab impulse response'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('library-tab-cab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-tab-cab')));
    await tester.pumpAndSettle();
    expect(find.text('Cab impulse response'), findsOneWidget);
    expect(find.text('Amp captures'), findsNothing);
    expect(find.text('Built-in cabinet impulse'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('ir-load-button')),
        matching: find.text('Load'),
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const ValueKey('ir-load-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ir-load-button')));
    await tester.pumpAndSettle();
    expect(controller.irName, 'Test Impulse.wav');
    expect(controller.irLoaded, isTrue);
    expect(find.text('Test Impulse.wav'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('ir-unload-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ir-unload-button')));
    await tester.pumpAndSettle();
    expect(controller.irName, isNull);
    expect(controller.irLoaded, isFalse);
    expect(find.text('Built-in cabinet impulse'), findsOneWidget);
  });

  testWidgets('library tabs show only AMP, CAB, or NAM content and load amps',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LibraryScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('library-tab-amp')), findsOneWidget);
    expect(find.byKey(const ValueKey('library-tab-cab')), findsOneWidget);
    expect(find.byKey(const ValueKey('library-tab-nam')), findsOneWidget);
    expect(find.text('Amp captures'), findsOneWidget);
    expect(find.text('Cab impulse response'), findsNothing);
    expect(find.text('NAM captures'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('library-tab-cab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-tab-cab')));
    await tester.pumpAndSettle();
    expect(find.text('Cab impulse response'), findsOneWidget);
    expect(find.text('Amp captures'), findsNothing);
    expect(find.text('NAM captures'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('library-tab-nam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-tab-nam')));
    await tester.pumpAndSettle();
    expect(find.text('NAM captures'), findsOneWidget);
    expect(find.text('Amp captures'), findsNothing);
    expect(find.text('Cab impulse response'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('nam-model-import')),
        matching: find.text('Load'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('library-tab-amp')));
    await tester.pumpAndSettle();
    final loadAmp = find.byKey(const ValueKey('library-amp-load-amp_edge'));
    await tester.ensureVisible(loadAmp);
    await tester.pumpAndSettle();
    await tester.tap(loadAmp);
    await tester.pumpAndSettle();
    expect(controller.chainLayout.contains('amp_edge'), isTrue);
  });

  testWidgets('settings can start and stop output recording',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Output recording'), findsOneWidget);
    expect(find.text('Idle'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('recording-toggle-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recording-toggle-button')));
    await tester.pumpAndSettle();
    expect(controller.recording, isTrue);
    expect(find.text('Stop recording'), findsOneWidget);
    expect(find.byKey(const ValueKey('recording-monitor')), findsOneWidget);
    expect(find.byKey(const ValueKey('recording-waveform')), findsOneWidget);
    expect(find.text('-96.0 dBFS'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('recording-toggle-button')));
    await tester.pumpAndSettle();
    expect(controller.recording, isFalse);
    expect(controller.recordingPath, '/tmp/tone-conquest-test.wav');
    expect(find.text('Start recording'), findsOneWidget);
    expect(find.text('Saved · tone-conquest-test.wav'), findsOneWidget);
    expect(find.byKey(const ValueKey('recording-monitor')), findsNothing);
  });

  testWidgets('practice mode can load, play, loop, set volume and remove a backing track',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-practice-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('practice-mode-screen')), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('practice-backing-track-button')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('practice-backing-track-panel')),
      findsOneWidget,
    );
    expect(find.text('No backing track'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('backing-track-load-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('backing-track-load-button')));
    await tester.pumpAndSettle();
    expect(controller.backingTrackName, 'Test Backing.wav');
    expect(controller.backingTrackLoaded, isTrue);
    expect(controller.backingTrackPlaying, isFalse);
    expect(find.text('Test Backing.wav'), findsOneWidget);
    expect(find.text('Play'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('backing-track-play-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('backing-track-play-button')));
    await tester.pumpAndSettle();
    expect(controller.backingTrackPlaying, isTrue);
    expect(_mockBackingTrackPlaying, isTrue);
    expect(find.text('Stop'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('backing-track-play-button')));
    await tester.pumpAndSettle();
    expect(controller.backingTrackPlaying, isFalse);
    expect(_mockBackingTrackPlaying, isFalse);
    expect(find.text('Play'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('backing-track-loop-switch')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('backing-track-loop-switch')));
    await tester.pumpAndSettle();
    expect(controller.backingTrackLoop, isFalse);
    expect(_mockBackingTrackLoop, isFalse);

    await tester.ensureVisible(
      find.byKey(const ValueKey('backing-track-volume-slider')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
    await tester.drag(
      find.byKey(const ValueKey('backing-track-volume-slider')),
      const Offset(0, 80),
    );
    await tester.pumpAndSettle();
    expect(controller.backingTrackVolume, lessThan(0.8));
    expect(_mockBackingTrackVolume, closeTo(controller.backingTrackVolume, 0.001));

    await tester.ensureVisible(
      find.byKey(const ValueKey('backing-track-unload-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('backing-track-unload-button')));
    await tester.pumpAndSettle();
    expect(controller.backingTrackName, isNull);
    expect(controller.backingTrackLoaded, isFalse);
    expect(_mockBackingTrackLoaded, isFalse);
    expect(find.text('No backing track'), findsOneWidget);
  });

  testWidgets('practice mode shows backing track import errors',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    _mockBackingTrackSelectFails = true;

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-practice-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('practice-backing-track-button')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('backing-track-load-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('backing-track-load-button')));
    await tester.pumpAndSettle();
    expect(controller.backingTrackLoaded, isFalse);
    expect(controller.backingTrackError, 'Backing track format is not supported.');
    expect(find.byKey(const ValueKey('backing-track-error')), findsOneWidget);
    expect(find.text('Backing track format is not supported.'), findsWidgets);
  });

  testWidgets('tuner mute silences output only while Tools is active',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rig-tuner-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));

    final muteSwitch = find.byKey(const ValueKey('tuner-mute-toggle'));
    expect(tester.widget<Switch>(muteSwitch).value, isTrue);
    expect(_tunerEnabledWrites.last, isTrue);
    expect(_tunerMuteWrites.last, isTrue);

    await tester.ensureVisible(muteSwitch);
    await tester.pumpAndSettle();
    await tester.tap(muteSwitch);
    await tester.pump();
    expect(tester.widget<Switch>(muteSwitch).value, isFalse);
    expect(_tunerMuteWrites.last, isFalse);
    expect(find.text('Output stays on while tuning.'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('tone_conquest_tuner_mute'), isFalse);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_tunerEnabledWrites.last, isFalse);
    expect(_tunerMuteWrites.last, isFalse);
  });

  testWidgets('tuner mute restores a saved off setting and defaults on',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'tone_conquest_tuner_mute': false,
    });

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rig-tuner-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));

    expect(tester.widget<Switch>(find.byKey(const ValueKey('tuner-mute-toggle'))).value, isFalse);
    expect(_tunerMuteWrites.last, isFalse);
  });

  testWidgets('tuner supports A4 reference calibration',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rig-tuner-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('440.0 Hz  ·  +0.0 cents'), findsOneWidget);
    expect(find.text('A4 · 440 Hz'), findsOneWidget);

    final knob = find.byKey(const ValueKey('tuner-a4-reference'));
    await tester.ensureVisible(knob);
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
    await tester.drag(knob, const Offset(0, 300));
    await tester.pump();
    expect(find.text('430 Hz'), findsWidgets);
    expect(find.textContaining('+39.8 cents'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tuner-a4-reset')));
    await tester.pump();
    expect(find.text('A4 · 440 Hz'), findsOneWidget);
    expect(find.textContaining('+0.0 cents'), findsOneWidget);
  });

  testWidgets('wide rig opens the Clean preset with the 4x8 routing grid',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(controller.currentPresetName, 'Clean');
    expect(find.byKey(const ValueKey('routing-wires')), findsOneWidget);
    expect(find.byKey(const ValueKey('routing-wires-branch')), findsOneWidget);
    expect(controller.chainLayout.length, 16);
    expect(
      controller.chainLayout.take(5).toList(),
      [
        'gate_adaptive',
        'compressor',
        'amp',
        'cab_american',
        'eq_parametric',
      ],
    );
    for (var i = 5; i < 13; i++) {
      expect(controller.chainLayout[i], isNull, reason: 'slot $i');
    }
    expect(
      controller.chainLayout.sublist(13),
      ['mod_chorus', 'delay', 'reverb_hall'],
    );
    for (var i = 0; i < 5; i++) {
      expect(
        find.byKey(ValueKey('rig-block-empty-8-$i')),
        findsOneWidget,
        reason: 'row 8 slot $i',
      );
    }
    expect(find.byKey(const ValueKey('rig-block-empty-0-7')), findsOneWidget);

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    for (var i = 1; i <= 10; i++) {
      expect(find.text('${i}A'), findsWidgets, reason: 'Preset ${i}A');
    }
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    controller.dispose();
  });

  testWidgets('selecting a native signal block reveals its bottom parameters',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: _SeededRigShell(controller: controller)),
    );
    await tester.pump();

    expect(find.text('Select a block to edit its parameters.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-block-amp-8-0')));
    await tester.pump();

    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('GAIN'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('rig exposes a live tuner and independent metronome buttons',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();
    expect(find.byTooltip('Tools'), findsNothing);
    expect(find.byKey(const ValueKey('rig-record-button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-tuner-button')));
    await tester.pump();
    expect(find.text('TUNER'), findsOneWidget);
    expect(find.text('METRONOME'), findsNothing);

    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('A4'), findsOneWidget);
    expect(find.text('440.0 Hz  ·  +0.0 cents'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('rig-metronome-button')));
    await tester.pumpAndSettle();
    expect(find.text('METRONOME'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('metronome-toggle')));
    await tester.pump();
    expect(_testEngineRunning, isTrue);
    expect(_metronomeWrites, isNotEmpty);
    expect(_metronomeWrites.last['enabled'], isTrue);
    expect(_metronomeWrites.last['bpm'], 120.0);
    expect(_metronomeWrites.last['level'], 0.25);

    await tester.tap(find.byKey(const ValueKey('metronome-toggle')));
    await tester.pump();
    expect(_metronomeWrites.last['enabled'], isFalse);
  });


  test('NAM controller distinguishes a selected capture from the loaded runtime model', () async {
    const id = '12345678-1234-1234-1234-123456789012-Clean Capture.nam';
    _mockNamModels.add({
      'id': id,
      'name': 'Clean Capture.nam',
      'sizeBytes': 2048,
      'updatedAt': DateTime(2026, 12, 18).millisecondsSinceEpoch,
    });
    _mockActiveNamModelId = id;
    _mockNamModelLoaded = false;
    _mockEngineSampleRate = 44100;
    _testEngineRunning = true;

    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.refreshStatus();

    expect(controller.namModelName, 'Clean Capture.nam');
    expect(controller.namModelLoaded, isFalse);
    expect(controller.namModelNeedsAttention, isTrue);
    expect(controller.namModelStatusLabel, 'Selected · not active at 44.1 kHz');
    expect(controller.namModels.single.selected, isTrue);
    expect(controller.namModels.single.loaded, isFalse);

    expect(await controller.reloadSelectedNamModel(), isTrue);
    expect(controller.namModelLoaded, isTrue);
    expect(controller.namModels.single.loaded, isTrue);
    expect(controller.namModelNeedsAttention, isFalse);
  });

  testWidgets('NAM capture library can load and delete installed models',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    _mockNamModels.addAll([
      {
        'id': '12345678-1234-1234-1234-123456789012-Clean Capture.nam',
        'name': 'Clean Capture.nam',
        'sizeBytes': 2 * 1024 * 1024,
        'updatedAt': DateTime(2026, 12, 18).millisecondsSinceEpoch,
      },
      {
        'id': '87654321-4321-4321-4321-210987654321-Edge Capture.nam',
        'name': 'Edge Capture.nam',
        'sizeBytes': 512 * 1024,
        'updatedAt': DateTime(2026, 12, 17).millisecondsSinceEpoch,
      },
    ]);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('library-tab-nam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-tab-nam')));
    await tester.pumpAndSettle();

    expect(find.text('NAM captures'), findsOneWidget);
    expect(find.text('Clean Capture.nam'), findsOneWidget);
    expect(find.text('Edge Capture.nam'), findsOneWidget);
    expect(find.textContaining('2.0 MB'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey(
        'nam-model-info-12345678-1234-1234-1234-123456789012-Clean Capture.nam',
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('NAM model details'), findsOneWidget);
    expect(find.text('48 kHz'), findsOneWidget);
    expect(find.text('1 in → 1 out'), findsOneWidget);
    expect(find.text('Compatible with the current engine rate'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('nam-model-load-12345678-1234-1234-1234-123456789012-Clean Capture.nam')),
    );
    await tester.pumpAndSettle();
    expect(controller.namModelName, 'Clean Capture.nam');
    expect(find.text('LOADED'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('nam-model-delete-87654321-4321-4321-4321-210987654321-Edge Capture.nam')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Delete NAM capture?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('delete-nam-model-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Edge Capture.nam'), findsNothing);
    expect(
      controller.namModels.map((model) => model.id).toList(),
      ['12345678-1234-1234-1234-123456789012-Clean Capture.nam'],
    );
  });

  testWidgets('AIDA-X model library imports and selects an .aidax file',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    _mockNamModelImportName = 'AIDA Clean.aidax';

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('library-tab-nam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-tab-nam')));
    await tester.pumpAndSettle();
    expect(find.text('No NAM captures yet'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('nam-model-import')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nam-model-import')));
    await tester.pumpAndSettle();
    expect(controller.namModels.length, 1);
    expect(
      controller.namModels.single.id,
      '12345678-1234-1234-1234-123456789012-AIDA Clean.aidax',
    );
    expect(controller.namModels.single.name, 'AIDA Clean.aidax');
    expect(controller.namModelName, 'AIDA Clean.aidax');
    expect(controller.namModelLoaded, isTrue);
    expect(find.text('AIDA Clean.aidax'), findsOneWidget);
    expect(find.text('LOADED'), findsOneWidget);
  });

  testWidgets('AIDA-X models list and can be selected from the Library',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    _mockNamModels.addAll([
      {
        'id': '12345678-1234-1234-1234-123456789012-Clean AIDA.aidax',
        'name': 'Clean AIDA.aidax',
        'sizeBytes': 128 * 1024,
        'updatedAt': DateTime(2026, 12, 18).millisecondsSinceEpoch,
      },
      {
        'id': '87654321-4321-4321-4321-210987654321-Edge AIDA.json',
        'name': 'Edge AIDA.json',
        'sizeBytes': 96 * 1024,
        'updatedAt': DateTime(2026, 12, 17).millisecondsSinceEpoch,
      },
    ]);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('library-tab-nam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-tab-nam')));
    await tester.pumpAndSettle();
    expect(
      find.text('2 installed · .nam, .aidax and .json models'),
      findsOneWidget,
    );
    expect(find.text('Clean AIDA.aidax'), findsOneWidget);
    expect(find.text('Edge AIDA.json'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey(
        'nam-model-load-12345678-1234-1234-1234-123456789012-Clean AIDA.aidax',
      )),
    );
    await tester.pumpAndSettle();
    expect(controller.namModelName, 'Clean AIDA.aidax');
    expect(controller.namModelLoaded, isTrue);
    expect(
      controller.namModels
          .firstWhere((model) => model.name == 'Clean AIDA.aidax')
          .selected,
      isTrue,
    );
    expect(find.text('LOADED'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey(
        'nam-model-load-87654321-4321-4321-4321-210987654321-Edge AIDA.json',
      )),
    );
    await tester.pumpAndSettle();
    expect(controller.namModelName, 'Edge AIDA.json');
    expect(controller.namModelLoaded, isTrue);
    expect(
      controller.namModels
          .firstWhere((model) => model.name == 'Edge AIDA.json')
          .selected,
      isTrue,
    );
    expect(find.text('LOADED'), findsOneWidget);
  });

  test('NAM import failures are retained for user feedback', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      if (call.method == 'selectNamModel') {
        throw PlatformException(
          code: 'nam_load_failed',
          message: 'Model sample rate is not supported.',
        );
      }
      if (call.method == 'listNamModels') return <Map<String, Object?>>[];
      return null;
    });

    final controller = ToneController();
    addTearDown(controller.dispose);
    expect(await controller.selectNamModel(), isFalse);
    expect(
      controller.namModelError,
      'Model sample rate is not supported.',
    );
  });

  testWidgets('NAM Amp is a separate block with five parameters per page',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: _SeededRigShell(controller: controller)),
    );
    await tester.pump();

    expect(await controller.selectNamModel(), isTrue);
    await controller.refreshNamModels();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('fx-chooser-family-NAM')),
      80,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('fx-chooser-families')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-NAM')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(
      'fx-chooser-item-nam_amp-12345678-1234-1234-1234-123456789012-Test Capture.nam',
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('rig-block-nam_amp-8-6')));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-block-amp-8-0')), findsOneWidget);
    expect(controller.engineGridSlots()[14], 66);
    expect(controller.namModelLoaded, isTrue);

    expect(find.text('Test Capture.nam'), findsWidgets);
    expect(find.text('NEURAL AMP MODELER'), findsOneWidget);
    for (final label in ['GAIN', 'BASS', 'MID', 'TREBLE', 'HPF']) {
      expect(find.text(label), findsOneWidget, reason: '$label on page one');
    }
    expect(find.text('HIGH CUT'), findsNothing);
    expect(find.text('VOLUME'), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('LPF'), findsOneWidget);
    expect(find.text('VOLUME'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    for (final id in [399, 400]) {
      expect(find.byKey(ValueKey('rig-knob-$id')), findsOneWidget);
    }
    for (final id in [394, 395, 396, 397, 398]) {
      expect(find.byKey(ValueKey('rig-knob-$id')), findsNothing);
    }

    await tester.tap(find.byKey(const ValueKey('rig-parameters-fullscreen')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Restore normal layout'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-parameters-fullscreen')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('rig-parameter-previous')));
    await tester.pump();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-knob-394')), findsOneWidget);
    await controller.setParameter(394, 100);
    await tester.pump();
    expect(controller.parameter(394), 100);
    expect(find.text('100%'), findsOneWidget);
    expect(
      _parameterWrites.any(
        (write) => write['parameter'] == 394 && write['value'] == 100.0,
      ),
      isTrue,
      reason: 'NAM Gain must reach native parameter 394',
    );
  });

  testWidgets('catalog includes generic effect families and opens native Digital Compressor',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    await tester.pumpWidget(
      MaterialApp(home: _SeededRigShell(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();

    expect(find.text('DYNAMICS'), findsOneWidget);
    for (final family in [
      'Dynamics', 'Amp', 'Cab', 'EQ', 'Drive', 'Reverb', 'Delay',
      'Modulation', 'Pitch', 'NAM', 'Utility',
    ]) {
      expect(find.byKey(ValueKey('fx-chooser-family-$family')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('fx-chooser-family-Routing')), findsNothing);
    expect(find.byTooltip('Add routing FX'), findsNothing);
    expect(find.text('Diamond Comp'), findsOneWidget);
    expect(find.text('Dyna Comp'), findsOneWidget);
    expect(find.text('Empress Comp'), findsOneWidget);
    expect(find.text('M76 Comp'), findsOneWidget);
    expect(find.text('PC-2A Comp'), findsOneWidget);
    expect(find.text('Atlas Comp'), findsOneWidget);
    expect(find.text('Decimator Gate'), findsOneWidget);
    expect(find.text('Zuul Gate'), findsOneWidget);
    expect(find.text('NS-2 Gate'), findsOneWidget);
    expect(find.text('Sentry Gate'), findsOneWidget);

    await tester.tap(find.text('Atlas Comp'));
    await tester.pump();

    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('REDUCTION'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('DETECTOR'), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-choice-dropdown-63')), findsOneWidget);
    controller.dispose();
  });

  testWidgets('Utility Gate replaces the Simple Gate slot with six native controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();

    expect(controller.enabled('gate_utility'), isFalse);
    await tester.tap(find.text('NS-2 Gate'));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-block-gate_utility-0-1')), findsOneWidget);
    expect(controller.enabled('gate'), isFalse);
    expect(controller.enabled('gate_utility'), isTrue);
    expect(find.text('GATE REDUCTION'), findsOneWidget);
    expect(find.text('IDLE'), findsOneWidget);
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    for (final label in ['THRESHOLD', 'ATTACK', 'DECAY', 'RELEASE', 'FLOOR']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('SOFTNESS'), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('SOFTNESS'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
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
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sentry Gate'));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-block-gate_adaptive-0-1')), findsOneWidget);
    expect(controller.enabled('gate'), isFalse);
    expect(controller.enabled('gate_adaptive'), isTrue);
    expect(find.text('ADAPTIVE NOISE-FLOOR TRACKING'), findsOneWidget);
    for (final label in ['SENSITIVITY', 'NOISE LEARN', 'ADAPT SPEED', 'THRESHOLD', 'HOLD']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('RELEASE'), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('RELEASE'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('Sidechain Gate identifies its internal detector and exposes HPF control',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Zuul Gate'));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-block-gate_sidechain-0-1')), findsOneWidget);
    expect(controller.enabled('gate'), isFalse);
    expect(controller.enabled('gate_sidechain'), isTrue);
    expect(find.text('INTERNAL SIDECHAIN DETECTOR · HPF APPLIES TO DETECTION ONLY'), findsOneWidget);
    for (final label in ['THRESHOLD', 'SIDECHAIN SOURCE', 'DETECTOR', 'SIDECHAIN FILTER', 'ATTACK']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('RELEASE'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('RELEASE'), findsOneWidget);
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
      MaterialApp(home: _SeededRigShell(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('NS-2 Gate'));
    await tester.pump();
    expect(controller.enabled('gate_utility'), isTrue);
    expect(controller.enabled('gate'), isFalse);

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sentry Gate'));
    await tester.pump();
    expect(controller.enabled('gate_adaptive'), isTrue);
    expect(controller.enabled('gate_utility'), isFalse);
    expect(controller.enabled('gate'), isFalse);

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zuul Gate'));
    await tester.pump();
    expect(controller.enabled('gate_sidechain'), isTrue);
    expect(controller.enabled('gate_adaptive'), isFalse);
    expect(controller.enabled('gate_utility'), isFalse);
    expect(controller.enabled('gate'), isFalse);

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Decimator Gate'));
    await tester.pump();
    expect(controller.enabled('gate'), isTrue);
    expect(controller.enabled('gate_sidechain'), isFalse);
    controller.dispose();
  });

  testWidgets('optical compressor parameters are limited to five controls per page',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-compressor-0-2')));
    await tester.pump();

    expect(find.text('Diamond Compressor CPR-1'), findsOneWidget);
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    expect(find.text('GAIN REDUCTION'), findsOneWidget);
    for (final label in ['SENSITIVITY', 'RECOVERY', 'MEMORY', 'HPF', 'OUTPUT TRIM']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('PARALLEL'), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('PARALLEL'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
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

  testWidgets('vintage compressor parameters use five controls per page',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-compressor_vintage-0-3')));
    await tester.pump();

    expect(find.text('MXR Dyna Comp'), findsOneWidget);
    expect(find.text('NATIVE DSP PARAMETERS'), findsOneWidget);
    for (final label in ['SUSTAIN', 'PICK ATTACK', 'TONE', 'COLOR', 'LEVEL']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('BLEND'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('BLEND'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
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

  testWidgets('studio compressor reduction meter and parameter pages stay readable',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-compressor_studio-8-2')));
    await tester.pump();

    expect(find.text('Empress Effects Compressor MkII'), findsOneWidget);
    expect(find.text('GAIN REDUCTION'), findsOneWidget);
    for (final label in ['THRESHOLD', 'RATIO', 'ATTACK', 'RELEASE', 'KNEE']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('MAKEUP GAIN'), findsNothing);
    expect(find.text('SIDECHAIN HPF'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('MAKEUP GAIN'), findsOneWidget);
    expect(find.text('SIDECHAIN HPF'), findsOneWidget);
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

  testWidgets('VCA compressor pages expose no more than five controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-compressor_vca-0-4')));
    await tester.pump();

    expect(find.text('MXR M76 Studio Compressor'), findsOneWidget);
    for (final label in ['CLAMP', 'PUNCH', 'SNAP', 'MAX REDUCTION', 'DETECTOR HPF']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('OUTPUT'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('OUTPUT'), findsOneWidget);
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

  testWidgets('tube compressor pages expose no more than five controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-compressor_tube-0-5')));
    await tester.pump();

    expect(find.text('Effectrode PC-2A Tube Compressor'), findsOneWidget);
    for (final label in ['INPUT DRIVE', 'BIAS', 'DENSITY', 'BLOOM', 'HARMONICS']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('OUTPUT'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('OUTPUT'), findsOneWidget);
    controller.dispose();
  });

testWidgets('digital compressor dropdown choices work across parameter pages',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-compressor_digital-0-6')));
    await tester.pump();

    expect(find.text('Source Audio Atlas Compressor'), findsOneWidget);
    for (final label in ['REDUCTION', 'RESPONSE', 'RETURN', 'AHEAD', 'HOLD']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('DETECTOR'), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pump();
    expect(find.text('DETECTOR'), findsOneWidget);
    expect(find.text('TRANSIENT KEEP'), findsOneWidget);
    expect(find.text('OUTPUT GUARD'), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-choice-dropdown-63')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-choice-dropdown-65')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-choice-dropdown-63')));
    await tester.pumpAndSettle();
    expect(find.text('Peak'), findsOneWidget);
    // The selected value remains visible behind the open dropdown, so RMS
    // appears once in the field and once in the menu.
    expect(find.text('RMS'), findsNWidgets(2));
    await tester.tap(find.text('Peak').last);
    await tester.pump();
    expect(controller.parameter(63), 0);
    await tester.tap(find.byKey(const ValueKey('rig-choice-dropdown-63')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RMS').last);
    await tester.pump();
    expect(controller.parameter(63), 50);

    await tester.tap(find.byKey(const ValueKey('rig-choice-dropdown-65')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('-1').last);
    await tester.pump();
    expect(controller.parameter(65), 50);

    await controller.setEnabled('compressor_digital', true);
    expect(controller.enabled('compressor_digital'), isTrue);
    controller.dispose();
  });

testWidgets('Parametric EQ hides its graph and exposes band choices as dropdowns',
    (WidgetTester tester) async {
  tester.view.physicalSize = const Size(1500, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final controller = ToneController();
  addTearDown(controller.dispose);

  await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
  await tester.pump();

  await tester.tap(find.byKey(const ValueKey('rig-block-eq_parametric-8-3')));
  await tester.pumpAndSettle();

  expect(find.byKey(const ValueKey('eq-graph')), findsNothing);
  expect(find.text('1 / 9'), findsOneWidget);
  for (final id in [164, 165, 166, 167, 168]) {
    expect(find.byKey(ValueKey('rig-parameter-$id')), findsOneWidget);
  }
  expect(find.byKey(const ValueKey('rig-parameter-169')), findsNothing);
  expect(find.byKey(const ValueKey('rig-eq-band-type-dropdown')), findsOneWidget);

  await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
  await tester.pump();
  expect(find.text('2 / 9'), findsOneWidget);
  for (final id in [169, 170, 171, 172, 173]) {
    expect(find.byKey(ValueKey('rig-parameter-$id')), findsOneWidget);
  }
  expect(find.byKey(const ValueKey('rig-parameter-174')), findsNothing);
  await tester.tap(find.byKey(const ValueKey('rig-parameter-previous')));
  await tester.pump();

  await tester.tap(find.byKey(const ValueKey('rig-eq-band-type-dropdown')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Low Shelf').last);
  await tester.pumpAndSettle();
  expect(controller.parameter(164), 37.5);
});


testWidgets('I/O endpoints are fixed hardware ports with no routing FX picker',
    (WidgetTester tester) async {
  tester.view.physicalSize = const Size(1500, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final controller = ToneController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(home: ToneConquestShell(controller: controller)),
  );
  await tester.pump();

  expect(controller.chainLayout.every((id) => id == null), isFalse);
  await tester.tap(find.byKey(const ValueKey('rig-input-0')));
  await tester.pump();
  expect(find.text('Input 1'), findsOneWidget);
  expect(find.byKey(const ValueKey('rig-add-routing-fx')), findsNothing);

  await tester.tap(find.byKey(const ValueKey('rig-output-0')));
  await tester.pump();
  expect(find.text('Output 1'), findsOneWidget);
  expect(find.byKey(const ValueKey('rig-add-routing-fx')), findsNothing);
  expect(find.byKey(const ValueKey('rig-block-route_split-0-0')), findsNothing);
  expect(find.byKey(const ValueKey('rig-block-route_stereo-0-7')), findsNothing);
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
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    expect(find.text('1A'), findsNWidgets(1));

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Rename preset'), findsWidgets);
    await tester.tap(find.byTooltip('Rename preset').first);
    await tester.pumpAndSettle();

    expect(find.text('Rename preset'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Lead Tone');
    await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
    await tester.pumpAndSettle();

    expect(find.text('1A'), findsNWidgets(1));

    await tester.tap(find.byKey(const ValueKey('preset-save-button')));
    await tester.pumpAndSettle();

    expect(savedName, 'Lead Tone');
    expect(controller.presets.any((preset) => preset.name == 'Lead Tone'), isTrue);

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    expect(find.text('Lead Tone'), findsOneWidget);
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
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    expect(find.text('Clean Room'), findsOneWidget);
    await tester.tap(find.byTooltip('Rename preset').first);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Crunch Room');
    await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
    await tester.pumpAndSettle();
    expect(controller.presets.any((preset) => preset.name == 'Crunch Room'), isTrue);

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
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    expect(find.text('Add effect'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();
    expect(find.text('Add effect'), findsOneWidget);
    expect(find.text('Choose an effect to place on the routing stage.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-Modulation')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-item-mod_chorus')));
    await tester.pumpAndSettle();

    expect(find.text('Add effect'), findsNothing);
    expect(find.byKey(const ValueKey('rig-block-mod_chorus-8-6')), findsOneWidget);
    expect(find.byTooltip('CE-2 Chorus'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-7')));
    await tester.pumpAndSettle();
    expect(find.text('Add effect'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-EQ')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-item-eq_dynamic')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('rig-block-eq_dynamic-8-7')), findsOneWidget);
    controller.dispose();
  });

  testWidgets('both 8-slot rows share identical aligned and centered columns',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    final stageCenter = tester.getCenter(find.byKey(const ValueKey('routing-wires'))).dx;
    for (var column = 0; column < 8; column++) {
      final top = tester.getRect(find.byKey(ValueKey('rig-slot-$column')));
      final bottom = tester.getRect(find.byKey(ValueKey('rig-slot-${8 + column}')));
      expect(top.center.dx, closeTo(bottom.center.dx, 0.5),
          reason: 'Column $column must line up across both rows');
      expect(top.width, closeTo(bottom.width, 0.5));
      expect(top.height, closeTo(bottom.height, 0.5));
    }
    final first = tester.getRect(find.byKey(const ValueKey('rig-slot-0')));
    final last = tester.getRect(find.byKey(const ValueKey('rig-slot-7')));
    expect((first.left + last.right) / 2, closeTo(stageCenter, 1.0));
  });

  testWidgets('movable splitter and mixer nodes drag, tap and expose Quad Cortex controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    expect(find.byKey(const ValueKey('rig-splitter-node')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mixer-node')), findsOneWidget);
    expect(controller.splitterColumn, 0);
    expect(controller.mixerColumn, 8);

    final splitBefore = tester.getCenter(find.byKey(const ValueKey('rig-splitter-node')));
    await tester.drag(find.byKey(const ValueKey('rig-splitter-node')), const Offset(95, 0));
    await tester.pumpAndSettle();
    expect(controller.splitterColumn, 1);
    expect(
      tester.getCenter(find.byKey(const ValueKey('rig-splitter-node'))).dx,
      greaterThan(splitBefore.dx),
    );

    await tester.tap(find.byKey(const ValueKey('rig-splitter-node')));
    await tester.pumpAndSettle();
    expect(find.text('Splitter · Rows 1–2'), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-splitter-type')), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('rig-splitter-balance-0')),
      matching: find.byKey(const ValueKey('rig-step-up')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-splitter-stereo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-splitter-mute')));
    await tester.pumpAndSettle();
    expect(controller.splitterBalance, 51);
    expect(controller.splitterStereo, isTrue);
    expect(controller.splitterMute, isTrue);

    await tester.tap(find.byKey(const ValueKey('rig-splitter-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A/B').last);
    await tester.pumpAndSettle();
    expect(controller.splitterType, 1);
    expect(find.byKey(const ValueKey('rig-splitter-level-a-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-splitter-level-b-0')), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('rig-splitter-level-a-0')),
      matching: find.byKey(const ValueKey('rig-step-up')),
    ));
    await tester.pumpAndSettle();
    expect(controller.splitterLevelA, 51);

    await tester.tap(find.byKey(const ValueKey('rig-splitter-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crossover').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-splitter-frequency-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-splitter-mode-0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-splitter-close')));
    await tester.pumpAndSettle();

    final mixerBefore = tester.getCenter(find.byKey(const ValueKey('rig-mixer-node')));
    await tester.drag(find.byKey(const ValueKey('rig-mixer-node')), const Offset(-95, 0));
    await tester.pumpAndSettle();
    expect(controller.mixerColumn, 7);
    expect(
      tester.getCenter(find.byKey(const ValueKey('rig-mixer-node'))).dx,
      lessThan(mixerBefore.dx),
    );
    await tester.tap(find.byKey(const ValueKey('rig-mixer-node')));
    await tester.pumpAndSettle();
    expect(find.text('Mixer · Rows 1–2'), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mixer-level-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mixer-output-0')), findsOneWidget);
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
      await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
      await tester.pump();

      final label = '${size.width.toInt()}x${size.height.toInt()}';
      expect(find.byKey(const ValueKey('routing-wires')), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const ValueKey('rig-block-drive-0-7'))).width,
        greaterThanOrEqualTo(36),
        reason: 'FX block target at $label',
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('rig-splitter-node'))).width,
        greaterThanOrEqualTo(36),
        reason: 'Splitter target at $label',
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('rig-mixer-node'))).width,
        greaterThanOrEqualTo(36),
        reason: 'Mixer target at $label',
      );
      expect(
        tester.getRect(find.byTooltip('Choose preset')).height,
        greaterThanOrEqualTo(32),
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

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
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

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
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

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-EQ')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fx-chooser-item-eq_dynamic')));
    await tester.pumpAndSettle();
    expect(find.text('Add effect'), findsNothing);
    expect(find.byKey(const ValueKey('rig-block-eq_dynamic-8-6')), findsOneWidget);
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
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byTooltip('Preset options'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preset-menu-add')));
    await tester.pumpAndSettle();
    expect(find.text('Add preset'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Lead Preset');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(controller.presets.any((preset) => preset.name == 'Lead Preset'), isTrue);
    expect(find.text('Lead Preset'), findsOneWidget);

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete preset'), findsWidgets);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Preset options'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preset-menu-delete')));
    await tester.pumpAndSettle();
    expect(find.text('Delete preset?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(controller.presets.length, 6);
    expect(find.text('1A'), findsNWidgets(1));
    controller.dispose();
  });

  testWidgets('factory preset menu resets an edited preset after confirm',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final stored = <String, Object?>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'listPresets':
          return stored.isEmpty
              ? <Map<String, Object?>>[]
              : <Map<String, Object?>>[
                  {
                    'id': 'builtin_clean',
                    'name': stored['name'],
                    'updatedAt': 0,
                  },
                ];
        case 'loadPreset':
          return stored['json'] as String?;
        case 'savePreset':
          final args = call.arguments as Map<Object?, Object?>;
          stored['name'] = args['name'];
          stored['json'] = args['json'];
          return true;
        default:
          return true;
      }
    });
    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.loadPreset('builtin_clean');
    await controller.setParameter(11, 88);

    await tester.pumpWidget(
      MaterialApp(home: _SeededRigShell(controller: controller)),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('preset-reset-builtin_clean')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('preset-reset-builtin_clean')));
    await tester.pumpAndSettle();
    expect(find.text('Reset preset?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('preset-reset-confirm')));
    await tester.pumpAndSettle();
    expect(controller.parameter(11), 24);
  });

  testWidgets('edited marker shows and preset switch asks before discarding edits',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final stored = <String, Map<String, Object?>>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'listPresets':
          return stored.values.toList();
        case 'loadPreset':
          final id = (call.arguments as Map<Object?, Object?>)['id'] as String;
          return stored[id]?['json'] as String?;
        case 'savePreset':
          final args = call.arguments as Map<Object?, Object?>;
          final id = args['id'] as String;
          stored[id] = {
            'id': id,
            'name': args['name'],
            'updatedAt': 0,
            'json': args['json'],
          };
          return true;
        default:
          return true;
      }
    });
    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.loadPreset('builtin_clean');
    await controller.loadPresets();
    await controller.setParameter(11, 77);

    await tester.pumpWidget(
      MaterialApp(home: _SeededRigShell(controller: controller)),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('preset-edited-marker')), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('preset-edited-marker')))
          .data,
      '*',
    );

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overdrive'));
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(controller.currentPresetName, 'Clean');
    expect(controller.hasUnsavedChanges, isTrue);
    expect(find.byKey(const ValueKey('preset-edited-marker')), findsOneWidget);

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overdrive'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('discard-edits-confirm')));
    await tester.pumpAndSettle();
    expect(controller.currentPresetName, 'Overdrive');
    expect(controller.hasUnsavedChanges, isFalse);
    expect(find.byKey(const ValueKey('preset-edited-marker')), findsNothing);
  });

  testWidgets('effect blocks can be removed, re-added, and dragged to another slot',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-drive-0-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-block-menu')));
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
    expect(find.byKey(const ValueKey('routing-wires-branch')), findsOneWidget);
  });

  testWidgets('effect parameters use rotary knobs that change on drag',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-drive-0-7')));
    await tester.pumpAndSettle();
    final knob = find.byKey(const ValueKey('rig-knob-8'));
    expect(knob, findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    final before = controller.parameter(8);
    await tester.drag(knob, const Offset(0, -40));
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

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-mode-preset')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mode-scene')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mode-stomp')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('scene-tile-1')), findsOneWidget);

    await controller.setParameter(8, 80);
    await controller.setEnabled('drive', false);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('scene-tile-1')));
    await tester.pumpAndSettle();
    expect(controller.scenes[1], isNotNull);
    expect(controller.parameter(8), 80);
    expect(controller.enabled('drive'), isFalse);

    await controller.setParameter(8, 10);
    await controller.setEnabled('drive', true);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('scene-tile-1')));
    await tester.pumpAndSettle();
    expect(controller.parameter(8), 80);
    expect(controller.enabled('drive'), isFalse);

    await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stomp-mode-fullscreen')), findsWidgets);
    expect(controller.enabled('gate'), isTrue);
    await tester.tap(find.text('Switch A'));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isFalse);
    await tester.tap(find.text('Switch A'));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isTrue);
  });

  testWidgets('default Cab and EQ stomp switches resolve to the matching FX family', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
    await tester.pumpAndSettle();

    final cabWasEnabled = controller.enabled('cab_chime');
    await tester.tap(find.text('Switch E'));
    await tester.pumpAndSettle();
    expect(controller.enabled('cab_chime'), isNot(cabWasEnabled));

    final eqWasEnabled = controller.enabled('eq_parametric');
    await tester.tap(find.text('Switch F'));
    await tester.pumpAndSettle();
    expect(controller.enabled('eq_parametric'), isNot(eqWasEnabled));

    await tester.tap(find.byKey(const ValueKey('rig-mode-preset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-block-cab_chime-8-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-block-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('block-menu-assign')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stomp-assign-E')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(controller.stompAssignments[4], isNot(contains('cab')));
    final cabStateAfterUnassign = controller.enabled('cab_chime');
    await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch E'));
    await tester.pumpAndSettle();
    expect(controller.enabled('cab_chime'), cabStateAfterUnassign);
  });

  testWidgets('Cab and EQ stomp family switches toggle every matching block',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    // Dynamic EQ is optional in legacy presets and intentionally defaults
    // bypassed; this test needs every family member active before toggling.
    await controller.setEnabled('eq_dynamic', true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: _SeededRigShell(
          controller: controller,
          initialChain: const [
            'input',
            'gate',
            'amp',
            'cab_chime',
            'cab_american',
            'eq_parametric',
            'eq_dynamic',
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
    await tester.pumpAndSettle();

    expect(controller.enabled('cab_chime'), isTrue);
    expect(controller.enabled('cab_american'), isTrue);
    await tester.tap(find.text('Switch E'));
    await tester.pumpAndSettle();
    expect(controller.enabled('cab_chime'), isFalse);
    expect(controller.enabled('cab_american'), isFalse);

    expect(controller.enabled('eq_parametric'), isTrue);
    expect(controller.enabled('eq_dynamic'), isTrue);
    await tester.tap(find.text('Switch F'));
    await tester.pumpAndSettle();
    expect(controller.enabled('eq_parametric'), isFalse);
    expect(controller.enabled('eq_dynamic'), isFalse);

    await tester.tap(find.text('Switch E'));
    await tester.pumpAndSettle();
    expect(controller.enabled('cab_chime'), isTrue);
    expect(controller.enabled('cab_american'), isTrue);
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
        ['reverb_hall'],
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
    expect(restored.stompAssignments![3], ['cab']);
    expect(restored.stompAssignments![4], ['eq']);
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
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await controller.setParameter(8, 80);
    await tester.tap(find.byKey(const ValueKey('rig-block-drive-0-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-block-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-remove-selected')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-empty-0-7')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
    await tester.pumpAndSettle();
    await controller.setParameter(8, 35);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('scene-tile-1')));
    await tester.pumpAndSettle();
    await controller.setParameter(8, 99);
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-mode-preset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-block-reverb_hall-8-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-block-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('block-menu-assign')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stomp-assign-A')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('preset-save-button')));
    await tester.pumpAndSettle();
    expect(savedJson, contains('"schemaVersion":9'));
    final saved = TonePreset.fromJson(savedJson);
    expect(saved.chainLayout![7], isNull);
    expect(saved.scenes![1]!.parameters[8], 35);
    expect(saved.stompAssignments![0], contains('reverb_hall'));
    expect(saved.activeScene, 1);

    await controller.loadPreset('legacy');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-empty-0-7')), findsOneWidget);
    expect(controller.parameter(8), 10);

    await controller.loadPreset(savedId);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-block-empty-0-7')), findsOneWidget);
    expect(controller.parameter(8), 99);
    expect(controller.activeScene, 1);

    await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('scene-tile-1')));
    await tester.pumpAndSettle();
    expect(controller.parameter(8), 35);

    await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isTrue);
    expect(controller.enabled('reverb_hall'), isTrue);
    await tester.tap(find.text('Switch A'));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isFalse);
    expect(controller.enabled('reverb_hall'), isFalse);
    await tester.tap(find.text('Switch A'));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), isTrue);
    expect(controller.enabled('reverb_hall'), isTrue);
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

    expect(order.length, 68);
    expect(order.toSet().length, 68);
    expect(order.sublist(0, 6), [0, 14, 2, 5, 4, 6]);
    expect(order.last, 67);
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
          'reverb_hall',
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
    List<int>? lastGridSlots;
    List<int>? lastGridOutputs;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'listPresets':
          return <Map<String, Object?>>[];
        case 'setChainOrder':
          final arguments = call.arguments as Map<Object?, Object?>;
          lastOrder = (arguments['blocks'] as List).cast<int>();
          return true;
        case 'setGridRouting':
          final arguments = call.arguments as Map<Object?, Object?>;
          lastGridSlots = (arguments['slots'] as List).cast<int>();
          lastGridOutputs = (arguments['outputs'] as List).cast<int>();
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
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    final start = tester.getCenter(find.byKey(const ValueKey('rig-block-drive-0-7')));
    final end = tester.getCenter(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.dragFrom(start, end - start);
    await tester.pumpAndSettle();

    expect(lastOrder, isNotNull);
    expect(lastOrder!.length, 68);
    expect(lastOrder!.toSet().length, 68);
    // Drive was moved from row 0 behind the regular Amp block (native ID 5).
    // Grit Amp (native ID 17) is not part of this seeded chain.
    expect(lastOrder!.indexOf(4), greaterThan(lastOrder!.indexOf(5)));

    // The authoritative 4x8 payload must reflect the same move: slot 7 is
    // cleared, Drive occupies row 1 / column 6 (slot 14), and Amp stays at 8.
    expect(lastGridSlots, isNotNull);
    expect(lastGridSlots, hasLength(16));
    expect(lastGridSlots![7], -1);
    expect(lastGridSlots![8], 5);
    expect(lastGridSlots![14], 4);
    expect(lastGridOutputs, [0, 0]);
  });

  testWidgets('preset dropdown loads empty slots and arrows cycle through all ten presets',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-block-drive-0-7')), findsOneWidget);

    await tester.tap(find.byTooltip('Choose preset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('9A').last);
    await tester.pumpAndSettle();

    expect(controller.currentPresetId, isNull);
    expect(find.byKey(const ValueKey('rig-block-drive-0-7')), findsNothing);
    expect(find.byKey(const ValueKey('rig-block-empty-0-7')), findsOneWidget);
    expect(find.text('9A'), findsNWidgets(2));

    await tester.tap(find.byTooltip('Next preset'));
    await tester.pumpAndSettle();
    expect(find.text('10A'), findsNWidgets(2));

    await tester.tap(find.byTooltip('Previous preset'));
    await tester.pumpAndSettle();
    expect(find.text('9A'), findsNWidgets(2));
  });

  testWidgets('catalog removes routing FX, keeps Utility, and gives each family one icon with unique colors',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fx-chooser-family-Routing')), findsNothing);
    for (final id in [
      'route_split', 'route_stereo', 'route_single', 'route_parallel',
      'route_multi', 'route_send', 'input_1', 'output_1',
    ]) {
      expect(find.byKey(ValueKey('fx-chooser-item-$id')), findsNothing);
    }

    final compArt = tester.widget<PedalArt>(find.descendant(
      of: find.byKey(const ValueKey('fx-chooser-item-compressor')),
      matching: find.byType(PedalArt),
    ).first);
    final vintageArt = tester.widget<PedalArt>(find.descendant(
      of: find.byKey(const ValueKey('fx-chooser-item-compressor_vintage')),
      matching: find.byType(PedalArt),
    ).first);
    final digitalArt = tester.widget<PedalArt>(find.descendant(
      of: find.byKey(const ValueKey('fx-chooser-item-compressor_digital')),
      matching: find.byType(PedalArt),
    ).first);
    expect(compArt.color, isNot(vintageArt.color));
    expect(vintageArt.color, isNot(digitalArt.color));

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('fx-chooser-family-Utility')),
      80,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('fx-chooser-families')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-Utility')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fx-chooser-item-volume')), findsOneWidget);
    expect(find.byKey(const ValueKey('fx-chooser-item-doubler')), findsOneWidget);
  });

  testWidgets('fixed input and output endpoints are interactive without permanent output tiles',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: ToneConquestShell(controller: controller)));
    await tester.pump();

    expect(find.byKey(const ValueKey('rig-input-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-output-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-block-output_1-0-0')), findsNothing);
    expect(find.byKey(const ValueKey('rig-block-output_2-0-0')), findsNothing);
    expect(find.byKey(const ValueKey('rig-splitter-node')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mixer-node')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-input-0')));
    await tester.pump();
    expect(find.text('Input 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-output-0')));
    await tester.pump();
    expect(find.text('Output 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-splitter-node')));
    await tester.pumpAndSettle();
    expect(find.text('Splitter · Rows 1–2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-splitter-close')));
    await tester.pumpAndSettle();
  });

  testWidgets('Cab tone and mic placement are paged and do not overflow on compact landscape',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rig-block-cab_chime-8-1')));
    await tester.pumpAndSettle();

    expect(find.text('1 / 2'), findsOneWidget);
    for (final id in [95, 96, 99, 17]) {
      expect(find.byKey(ValueKey('rig-knob-$id')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('rig-knob-100')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('rig-parameter-next')));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('cab-mic-editor')), findsOneWidget);
    expect(find.byKey(const ValueKey('cab-mic-visual-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('cab-mic-visual-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('cab-mic-selector')), findsNothing);
    expect(find.byKey(const ValueKey('cab-mic-dot-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('cab-mic-dot-1')), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    for (final label in ['position', 'proximity', 'level', 'pan']) {
      expect(
        find.byKey(ValueKey('cab-mic-$label-knob')),
        findsNothing,
      );
    }

    await tester.tap(find.byKey(const ValueKey('cab-mic-type-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Royer R-121').last);
    await tester.pumpAndSettle();
    expect(controller.cabMicType('cab_chime', 1), 1);
    expect(controller.cabMicType('cab_chime', 0), 0);

    tester.view.physicalSize = const Size(915, 412);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

test('controller sends grid layout, splitter and output routes to the engine', () async {
    List<int>? sentSlots;
    List<int>? sentRoutes;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'setChainOrder':
          return true;
        case 'applyRigState':
          final arguments = call.arguments as Map<Object?, Object?>;
          sentSlots = (arguments['gridSlots'] as List).cast<int>();
          sentRoutes = (arguments['gridOutputs'] as List).cast<int>();
          return true;
        default:
          return true;
      }
    });

    final controller = ToneController();
    addTearDown(controller.dispose);
    final layout = List<String?>.filled(16, null);
    layout[1] = 'output_2';
    layout[2] = 'amp';
    layout[9] = 'output_1';
    controller.updateRigState(chainLayout: layout);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(sentRoutes, [1, 0]);
    expect(sentSlots, isNotNull);
    expect(sentSlots!.length, 16);
    expect(sentSlots![1], 50);
    expect(sentSlots![2], 5);
    expect(sentSlots![9], 50);

    Map<Object?, Object?>? sentSplitter;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      if (call.method == 'setGridSplitter') {
        sentSplitter = Map<Object?, Object?>.from(call.arguments as Map);
      }
      return true;
    });
    await controller.setSplitterColumn(2);
    await controller.setMixerColumn(6);
    await controller.setSplitterType(2);
    await controller.setSplitterStereo(true);
    await controller.setSplitterMode(true);
    await controller.setSplitterMute(true);
    await controller.setSplitterBalance(35);
    await controller.setSplitterLevelA(45);
    await controller.setSplitterLevelB(65);
    await controller.setSplitterFrequency(55);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(sentSplitter, isNotNull);
    expect(sentSplitter!['splitColumns'], [2]);
    expect(sentSplitter!['mixColumns'], [6]);
    expect(sentSplitter!['types'], [2]);
    expect(sentSplitter!['stereo'], [true]);
    expect(sentSplitter!['mode'], [true]);
    expect(sentSplitter!['mute'], [true]);
    expect(sentSplitter!['balances'], [35.0]);
    expect(sentSplitter!['levelA'], [45.0]);
    expect(sentSplitter!['levelB'], [65.0]);
    expect(sentSplitter!['frequencies'], [55.0]);
  });

  testWidgets('off/on parameters use a power icon and mixer controls persist in presets',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rig-block-compressor-0-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-block-menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rig-power-toggle')), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('rig-mixer-0')));
    await tester.pumpAndSettle();
    expect(find.text('Mixer · Rows 1–2'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('rig-mixer-level-0')),
      matching: find.byKey(const ValueKey('rig-step-up')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-mixer-separate-0')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('rig-mixer-phase-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('rig-mixer-output-0')),
      matching: find.byKey(const ValueKey('rig-step-up')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-mixer-phase-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-mixer-mute-0')));
    await tester.pumpAndSettle();
    expect(controller.mixerLevels[0], 51);
    expect(controller.mixerSeparateB[0], isTrue);
    expect(controller.mixerOutputLevels[0], 51);
    expect(controller.mixerPhaseB[0], isTrue);
    expect(controller.mixerMute[0], isTrue);
    await tester.tap(find.byKey(const ValueKey('rig-mixer-close')));
    await tester.pumpAndSettle();
  });

  testWidgets('mixer dialog fits a compact landscape screen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-mixer-node')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Mixer · Rows 1–2'), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mixer-level-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mixer-pan-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mixer-output-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mixer-phase-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mixer-mute-0')), findsOneWidget);
  });

  test('recalled scene state is persisted and restored for the next session', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final first = ToneController();
    await first.setParameter(8, 12);

    await first.applyState(
      parameters: {
        8: 84,
        9: 140,
        ToneController.parameterCount: 42,
      },
      enabledStates: {
        'drive': false,
        'gate': false,
        'gate_adaptive': true,
      },
    );
    await first.flushSession();
    first.dispose();

    final restored = ToneController();
    addTearDown(restored.dispose);
    expect(await restored.restoreLastSession(), isTrue);
    expect(restored.parameter(8), 84);
    expect(restored.parameter(9), 100);
    expect(restored.enabled('drive'), isFalse);
    expect(restored.enabled('gate'), isFalse);
    expect(restored.enabled('gate_adaptive'), isTrue);
    expect(restored.enabled('gate_sidechain'), isFalse);
  });

  test('last edited rig is restored across controller instances', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final first = ToneController();
    await first.setParameter(8, 73);
    first.updateRigState(chainLayout: ['input', 'amp', null]);
    first.setCabMicType('cab_american', 0, 1);
    await first.setMixerLevel(1, 64);
    await first.setMixerOutputLevel(0, 63);
    await first.setMixerPhaseB(0, true);
    await first.setMixerMute(1, true);
    await first.flushSession();
    first.dispose();

    final second = ToneController();
    addTearDown(second.dispose);
    expect(await second.restoreLastSession(), isTrue);
    expect(second.parameter(8), 73);
    expect(second.cabMicType('cab_american', 0), 1);
    expect(second.cabMicType('cab_american', 1), 0);
    expect(second.chainLayout[1], 'amp');
    expect(second.mixerLevels[1], 64);
    expect(second.mixerOutputLevels[0], 63);
    expect(second.mixerPhaseB[0], isTrue);
    expect(second.mixerMute[1], isTrue);
  });

  test('cab mic types round-trip through preset JSON and built-in presets', () async {
    final now = DateTime(2026, 12, 29);
    final preset = TonePreset(
      name: 'Mic preset',
      parameters: const {},
      enabled: const {},
      createdAt: now,
      updatedAt: now,
      cabMicTypes: const {
        'cab_american': [1, 0],
        'cab_british': [2, 1],
      },
    );
    final restored = TonePreset.fromJson(preset.toJson());
    expect(restored.cabMicTypes!['cab_american'], [1, 0]);
    expect(restored.cabMicTypes!['cab_british'], [2, 1]);

    final invalid = TonePreset.fromJson(
      '{"schemaVersion":9,"name":"Bad mic","parameters":{},"bypass":{},'
      '"cabMicTypes":{"drive":[1,0],"cab_chime":[9,-1]}}',
    );
    expect(invalid.cabMicTypes!.containsKey('drive'), isFalse);
    expect(invalid.cabMicTypes!['cab_chime'], [2, 0]);

    final legacy = TonePreset.fromJson(
      '{"schemaVersion":8,"name":"Old","parameters":{},"bypass":{}}',
    );
    expect(legacy.cabMicTypes, isNull);

    final controller = ToneController();
    addTearDown(controller.dispose);
    final samples = await controller.loadPresetSamples();
    for (final sample in samples) {
      expect(sample.cabMicTypes, isNotNull);
      expect(sample.cabMicTypes!.values.single, [1, 0]);
    }
  });

  test('factory preset reset restores original settings and clears edits', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final stored = <String, Object?>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'listPresets':
          return stored.isEmpty
              ? <Map<String, Object?>>[]
              : <Map<String, Object?>>[
                  {
                    'id': 'builtin_clean',
                    'name': stored['name'],
                    'updatedAt': 0,
                  },
                ];
        case 'loadPreset':
          return stored['json'] as String?;
        case 'savePreset':
          final args = call.arguments as Map<Object?, Object?>;
          stored['name'] = args['name'];
          stored['json'] = args['json'];
          return true;
        default:
          return true;
      }
    });
    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.loadPreset('builtin_clean');
    expect(controller.parameter(11), 24);
    expect(controller.cabMicType('cab_american', 0), 1);

    await controller.setParameter(11, 88);
    controller.updateRigState(chainLayout: List<String?>.filled(16, null));
    controller.setCabMicType('cab_american', 0, 2);
    expect(controller.parameter(11), 88);
    expect(controller.cabMicType('cab_american', 0), 2);

    expect(
      () => controller.resetBuiltinPreset('preset_custom'),
      throwsArgumentError,
    );
    await controller.resetBuiltinPreset('builtin_clean');
    expect(controller.parameter(11), 24);
    expect(controller.cabMicType('cab_american', 0), 1);
    expect(controller.chainLayout.take(5).toList(), [
      'gate_adaptive',
      'compressor',
      'amp',
      'cab_american',
      'eq_parametric',
    ]);
    expect(controller.currentPresetName, 'Clean');
    expect(stored['name'], 'Clean');
    final saved = TonePreset.fromJson(stored['json'] as String);
    expect(saved.name, 'Clean');
    expect(saved.parameters[11], 24);
    expect(saved.cabMicTypes!['cab_american'], [1, 0]);
  });

  test('edits mark the preset edited until saved, loaded, or reset', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final stored = <String, Object?>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_engineChannel, (call) async {
      switch (call.method) {
        case 'listPresets':
          return stored.isEmpty
              ? <Map<String, Object?>>[]
              : <Map<String, Object?>>[
                  {
                    'id': 'builtin_clean',
                    'name': stored['name'],
                    'updatedAt': 0,
                  },
                ];
        case 'loadPreset':
          return stored['json'] as String?;
        case 'savePreset':
          final args = call.arguments as Map<Object?, Object?>;
          stored['name'] = args['name'];
          stored['json'] = args['json'];
          return true;
        default:
          return true;
      }
    });
    final controller = ToneController();
    expect(controller.hasUnsavedChanges, isFalse);
    await controller.loadPreset('builtin_clean');
    expect(controller.hasUnsavedChanges, isFalse);

    await controller.setParameter(11, 77);
    expect(controller.hasUnsavedChanges, isTrue);
    await controller.setParameter(11, 24);
    expect(controller.hasUnsavedChanges, isFalse);
    await controller.setParameter(11, 77);
    final baselineChain = controller.chainLayout;
    controller.updateRigState(chainLayout: [...baselineChain]..[0] = null);
    expect(controller.hasUnsavedChanges, isTrue);
    controller.updateRigState(chainLayout: baselineChain);
    expect(controller.hasUnsavedChanges, isTrue);
    await controller.saveCurrentPreset('Clean');
    expect(controller.hasUnsavedChanges, isFalse);
    controller.updateRigState(chainLayout: [...controller.chainLayout]..[0] = null);
    controller.updateRigState(chainLayout: controller.chainLayout);
    expect(controller.hasUnsavedChanges, isTrue);

    controller.setCabMicType('cab_american', 1, 2);
    expect(controller.hasUnsavedChanges, isTrue);
    await controller.resetBuiltinPreset('builtin_clean');
    expect(controller.hasUnsavedChanges, isFalse);

    await controller.setParameter(11, 66);
    await controller.flushSession();
    controller.dispose();
    final restored = ToneController();
    addTearDown(restored.dispose);
    expect(await restored.restoreLastSession(), isTrue);
    expect(restored.hasUnsavedChanges, isTrue);
    await restored.loadPreset('builtin_clean');
    expect(restored.hasUnsavedChanges, isFalse);
  });

  test('mixer output, phase and mute round-trip through preset JSON', () {
    final now = DateTime(2026, 12, 21);
    final preset = TonePreset(
      name: 'Mixer preset',
      parameters: const {},
      enabled: const {},
      createdAt: now,
      updatedAt: now,
      mixerOutputLevels: const [64, 50],
      mixerPhaseB: const [true, false],
      mixerMute: const [false, true],
    );
    final restored = TonePreset.fromJson(preset.toJson());
    expect(restored.mixerOutputLevels, [64, 50]);
    expect(restored.mixerPhaseB, [true, false]);
    expect(restored.mixerMute, [false, true]);
  });

  test('splitter positions and parameters round-trip through preset JSON', () {
    final now = DateTime(2026, 12, 24);
    final preset = TonePreset(
      name: 'Splitter preset',
      parameters: const {},
      enabled: const {},
      createdAt: now,
      updatedAt: now,
      splitterColumn: 2,
      mixerColumn: 6,
      splitterType: 2,
      splitterStereo: true,
      splitterMode: true,
      splitterMute: true,
      splitterBalance: 35,
      splitterLevelA: 45,
      splitterLevelB: 65,
      splitterFrequency: 55,
    );
    final restored = TonePreset.fromJson(preset.toJson());
    expect(restored.splitterColumn, 2);
    expect(restored.mixerColumn, 6);
    expect(restored.splitterType, 2);
    expect(restored.splitterStereo, isTrue);
    expect(restored.splitterMode, isTrue);
    expect(restored.splitterMute, isTrue);
    expect(restored.splitterBalance, 35);
    expect(restored.splitterLevelA, 45);
    expect(restored.splitterLevelB, 65);
    expect(restored.splitterFrequency, 55);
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

  test('continuous controls avoid whole-screen notifications', () async {
    final controller = ToneController();
    addTearDown(controller.dispose);
    var general = 0;
    var controls = 0;
    var meters = 0;
    controller.addListener(() => general++);
    controller.controlRevision.addListener(() => controls++);
    controller.meterRevision.addListener(() => meters++);

    await controller.setParameter(8, 61);
    expect(controller.parameter(8), 61);
    expect(general, 0);
    expect(controls, 1);

    await controller.setMixerLevel(0, 44);
    await controller.setSplitterBalance(37);
    expect(general, 0);
    expect(controls, 3);
    expect(meters, 0);
  });

  testWidgets('meter polling does not notify whole-controller listeners',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    _testEngineRunning = true;
    _mockInputPeak = 0.42;
    _mockOutputPeak = 0.64;
    _mockCpuLoad = 31;
    _mockMemoryUsage = 58;

    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.connect();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    var general = 0;
    var meters = 0;
    controller.addListener(() => general++);
    controller.meterRevision.addListener(() => meters++);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(meters, greaterThan(0));
    expect(general, 0);
    expect(find.byKey(const ValueKey('meter-in')), findsOneWidget);
  });

  testWidgets('safety monitor shows input, output, and feedback telemetry',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    _testEngineRunning = true;
    _mockInputPeak = 0.995;
    _mockFeedbackLevel = 0.8;

    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.connect();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Real-time safety'), findsOneWidget);
    expect(find.text('100% · CLIP'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.byKey(const ValueKey('safety-warning')), findsOneWidget);
  });

  testWidgets('header meters show input, output, CPU, and memory',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    _testEngineRunning = true;
    _mockInputPeak = 0.42;
    _mockOutputPeak = 0.64;
    _mockCpuLoad = 31;
    _mockMemoryUsage = 58;

    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.connect();
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const ValueKey('meter-in')), findsOneWidget);
    expect(find.byKey(const ValueKey('meter-out')), findsOneWidget);
    expect(find.byKey(const ValueKey('meter-cpu')), findsOneWidget);
    expect(find.byKey(const ValueKey('meter-memory')), findsOneWidget);
    expect(
      tester.widget<Tooltip>(find.byKey(const ValueKey('meter-in'))).message,
      'IN 42%',
    );
    expect(
      tester.widget<Tooltip>(find.byKey(const ValueKey('meter-out'))).message,
      'OUT 64%',
    );
    expect(
      tester.widget<Tooltip>(find.byKey(const ValueKey('meter-cpu'))).message,
      'CPU 31%',
    );
    expect(
      tester
          .widget<Tooltip>(find.byKey(const ValueKey('meter-memory')))
          .message,
      'MEMORY 58%',
    );

    await tester.tap(find.byTooltip('Library'));
    await tester.pump();
    expect(find.byKey(const ValueKey('meter-in')), findsNothing);
    await tester.tap(find.byTooltip('Rig'));
    await tester.pump();
    expect(find.byKey(const ValueKey('meter-in')), findsOneWidget);
  });

  testWidgets('safety limiter toggle calls the engine and updates state',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ToneConquestShell(controller: controller)),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    final limiterSwitch = find.byKey(const ValueKey('safety-limiter-switch'));
    expect(tester.widget<Switch>(limiterSwitch).value, isTrue);
    await tester.ensureVisible(limiterSwitch);
    await tester.pumpAndSettle();
    await tester.tap(limiterSwitch);
    await tester.pumpAndSettle();

    expect(_mockSafetyLimiterWrites, contains(false));
    expect(tester.widget<Switch>(limiterSwitch).value, isFalse);
  });

  testWidgets('name dialog stays above the keyboard on short landscape screens',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 190);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await showDialog<String>(
                    context: context,
                    builder: (_) => const ToneTextPromptDialog(
                      title: 'Rename scene',
                      initialValue: 'Scene A',
                      confirmLabel: 'Rename',
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final field = find.byType(TextField);
    expect(field, findsOneWidget);
    expect(tester.getRect(field).bottom, lessThanOrEqualTo(360 - 190));
    await tester.enterText(field, 'Lead');
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(result, 'Lead');
  });

  testWidgets('primary screens and tool dialogs fit supported sizes',
      (WidgetTester tester) async {
    final controller = ToneController();
    addTearDown(controller.dispose);

    for (final size in const <Size>[
      Size(360, 640),
      Size(640, 360),
      Size(800, 480),
      Size(1280, 800),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(home: _SeededRigShell(controller: controller)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Tool dialogs must show all content without scrolling.
      await tester.tap(find.byKey(const ValueKey('rig-tuner-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tuner-mute-toggle')), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      final tunerText = find.textContaining('Pitch is measured');
      expect(tunerText, findsOneWidget);
      expect(tester.getRect(tunerText).bottom, lessThanOrEqualTo(size.height));
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('rig-metronome-button')));
      await tester.pumpAndSettle();
      final metronomeText = find.textContaining('mixed after the rig');
      expect(metronomeText, findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      expect(find.byKey(const ValueKey('metronome-bpm-slider')), findsOneWidget);
      expect(find.byKey(const ValueKey('metronome-level-slider')), findsOneWidget);
      expect(
        tester.getRect(metronomeText).bottom,
        lessThanOrEqualTo(size.height),
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Scene mode and its color palette.
      await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('scene-palette-button')));
      await tester.pumpAndSettle();
      expect(find.text('Scene color palette'), findsOneWidget);
      expect(find.byKey(const ValueKey('scene-color-wheel')), findsOneWidget);
      final wheel = find.byKey(const ValueKey('scene-color-wheel'));
      await tester.tapAt(tester.getCenter(wheel) + const Offset(40, 0));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('scene-color-custom')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('scene-color-custom')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rig-mode-preset')));
      await tester.pumpAndSettle();

      // Navigation tabs at wide and narrow layouts.
      final narrow = size.width < 700;
      for (final label in const <String>['Library', 'Settings', 'Rig']) {
        if (narrow) {
          tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip(label).last);
        await tester.pumpAndSettle();
      }
    }
  });

  test('scene files export and import, and the current rig includes scenes',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ToneController();
    addTearDown(controller.dispose);
    controller.updateRigState(
      scenes: [
        const PresetScene(
          parameters: {8: 35},
          enabled: {'drive': true},
          name: 'Verse',
          color: 0xFF112233,
        ),
        for (var i = 1; i < 8; i++) null,
      ],
      activeScene: 0,
    );

    await controller.exportScene(0);
    expect(_mockExportFilename, 'Verse.json');
    final exportedScene =
        jsonDecode(_mockExportJson!) as Map<String, dynamic>;
    expect(exportedScene['type'], 'toneconquest-scene');
    expect((exportedScene['scene'] as Map)['name'], 'Verse');

    _mockImportedFile = jsonEncode({
      'type': 'toneconquest-scene',
      'schemaVersion': 1,
      'name': 'Chorus',
      'scene': {
        'name': 'Chorus',
        'color': 0xFF445566,
        'parameters': {'8': 67},
        'enabled': {'drive': false},
      },
    });
    final imported = await controller.importScene(slot: 1);
    expect(imported, isTrue);
    expect(controller.scenes[1]!.name, 'Chorus');
    expect(controller.scenes[1]!.color, 0xFF445566);
    expect(controller.parameter(8), closeTo(67, 0.001));
    expect(controller.enabled('drive'), isFalse);

    _mockExportFilename = null;
    _mockExportJson = null;
    await controller.exportCurrentRig();
    expect(_mockExportFilename, 'Tone-Conquest-rig.json');
    final rigJson = jsonDecode(_mockExportJson!) as Map<String, dynamic>;
    expect(rigJson['schemaVersion'], 9);
    expect((rigJson['scenes'] as List)[0]['name'], 'Verse');
    expect((rigJson['scenes'] as List)[1]['name'], 'Chorus');

    await controller.shareCurrentRig();
    expect(_mockSharedName, 'My Rig');
    expect(_mockSharedJson, contains('"name":"Verse"'));

    await controller.shareScene(0);
    expect(_mockSharedName, 'Verse');
    expect(_mockSharedJson, contains('"type":"toneconquest-scene"'));

    await expectLater(
      controller.importPreset(),
      throwsA(isA<FormatException>()),
    );
  });

  testWidgets('library exports and shares custom IR and NAM captures',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    const modelId =
        '12345678-1234-1234-1234-123456789012-Clean Capture.nam';
    _mockNamModels.add({
      'id': modelId,
      'name': 'Clean Capture.nam',
      'sizeBytes': 2048,
      'updatedAt': DateTime(2026, 12, 19).millisecondsSinceEpoch,
    });

    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LibraryScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-tab-cab')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('ir-export-button')))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey('ir-load-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ir-export-button')));
    await tester.pumpAndSettle();
    expect(_mockIrExports, 1);
    await tester.tap(find.byKey(const ValueKey('ir-share-button')));
    await tester.pumpAndSettle();
    expect(_mockIrShares, 1);

    await tester.tap(find.byKey(const ValueKey('library-tab-nam')));
    await tester.pumpAndSettle();
    final exportNam = find.byKey(
      const ValueKey('nam-model-export-$modelId'),
    );
    await tester.ensureVisible(exportNam);
    await tester.pumpAndSettle();
    await tester.tap(exportNam);
    await tester.pumpAndSettle();
    expect(_mockNamExports, [modelId]);
    final shareNam = find.byKey(
      const ValueKey('nam-model-share-$modelId'),
    );
    await tester.ensureVisible(shareNam);
    await tester.pumpAndSettle();
    await tester.tap(shareNam);
    await tester.pumpAndSettle();
    expect(_mockNamShares, [modelId]);
  });

  testWidgets('scene mode menu exports, shares, and imports scenes',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ToneController();
    addTearDown(controller.dispose);
    controller.updateRigState(
      scenes: [
        const PresetScene(
          parameters: {8: 40},
          enabled: {'drive': true},
          name: 'Lead',
          color: 0xFFF07832,
        ),
        for (var i = 1; i < 8; i++) null,
      ],
      activeScene: 0,
    );
    await tester.pumpWidget(
      MaterialApp(home: rig.SceneModeScreen(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('scene-exchange-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export scene'));
    await tester.pumpAndSettle();
    expect(_mockExportFilename, 'Lead.json');
    final sceneJson = jsonDecode(_mockExportJson!) as Map<String, dynamic>;
    expect(sceneJson['type'], 'toneconquest-scene');

    await tester.tap(find.byKey(const ValueKey('scene-exchange-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share scene'));
    await tester.pumpAndSettle();
    expect(_mockSharedName, 'Lead');

    _mockImportedFile = jsonEncode({
      'type': 'toneconquest-scene',
      'schemaVersion': 1,
      'name': 'Imported Lead',
      'scene': {
        'name': 'Imported Lead',
        'parameters': {'8': 80},
        'enabled': {'drive': false},
      },
    });
    await tester.tap(find.byKey(const ValueKey('scene-exchange-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import scene'));
    await tester.pumpAndSettle();
    expect(find.text('Replace scene?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('scene-import-replace')));
    await tester.pumpAndSettle();
    expect(controller.scenes[0]!.name, 'Imported Lead');
    expect(controller.parameter(8), closeTo(80, 0.001));
  });

  testWidgets('community screen exports and shares the current rig',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: CommunityScreen(controller: controller))),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('community-export-current-rig')),
    );
    await tester.pumpAndSettle();
    expect(_mockExportFilename, 'Tone-Conquest-rig.json');
    expect(
      (jsonDecode(_mockExportJson!) as Map<String, dynamic>)['schemaVersion'],
      9,
    );
    await tester.tap(
      find.byKey(const ValueKey('community-share-current-rig')),
    );
    await tester.pumpAndSettle();
    expect(_mockSharedName, 'My Rig');
  });

  testWidgets('parameter cards do not overflow on small screens',
      (WidgetTester tester) async {
    for (final size in const <Size>[
      Size(360, 640),
      Size(640, 360),
      Size(800, 480),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = ToneController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(size),
          home: _SeededRigShell(controller: controller),
        ),
      );
      await tester.pump();
      final gateBlock = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key as ValueKey<String>).value.startsWith('rig-block-gate-'),
      );
      expect(gateBlock, findsOneWidget, reason: 'Gate block at $size');
      await tester.tap(gateBlock);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Parameter panel at $size',
      );

      final cards = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key as ValueKey<String>).value.startsWith('rig-parameter-'),
      );
      expect(cards, findsWidgets, reason: 'Parameter cards at $size');
      for (final element in cards.evaluate()) {
        final rect = tester.getRect(find.byWidget(element.widget));
        expect(rect.top, greaterThanOrEqualTo(0), reason: 'Card at $size');
        expect(
          rect.bottom,
          lessThanOrEqualTo(size.height),
          reason: 'Card at $size',
        );
      }
    }
  });

  testWidgets('scene color dialog fits small screens without overflow',
      (WidgetTester tester) async {
    for (final size in const <Size>[
      Size(360, 640),
      Size(640, 360),
      Size(800, 480),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = ToneController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(size),
          home: _SeededRigShell(controller: controller),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('scene-palette-button')));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Scene color dialog at $size',
      );
      expect(find.text('Scene color palette'), findsOneWidget);

      for (final key in const <String>[
        'scene-color-wheel',
        'scene-color-custom',
        'scene-color-preview',
      ]) {
        final finder = find.byKey(ValueKey(key));
        expect(finder, findsOneWidget, reason: '$key at $size');
        final rect = tester.getRect(finder);
        expect(rect.top, greaterThanOrEqualTo(0), reason: '$key at $size');
        expect(
          rect.bottom,
          lessThanOrEqualTo(size.height),
          reason: '$key at $size',
        );
      }
      final quickPicks = find.text('QUICK PICKS');
      expect(quickPicks, findsOneWidget, reason: 'Quick picks at $size');
      expect(
        tester.getRect(quickPicks).bottom,
        lessThanOrEqualTo(size.height),
        reason: 'Quick picks at $size',
      );

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }
  });

  test('AI Pedal Maker turns prompts into a pedal with art and settings', () {
    final fuzz = AiPedalMaker.generate('warm analog fuzz with long sustain');
    expect(fuzz.family, 'Drive');
    expect(fuzz.blockId, 'drive_sustain_fuzz');
    expect(fuzz.name, isNotEmpty);
    expect(fuzz.name.split(' ').length, greaterThanOrEqualTo(2));
    expect(fuzz.description, contains('pedal'));
    expect(fuzz.controls, isNotEmpty);
    expect(fuzz.controls.length, fuzz.parameters.length);
    for (final value in fuzz.parameters.values) {
      expect(value, inInclusiveRange(0, 100));
    }
    expect(fuzz.knobCount, inInclusiveRange(2, 4));

    final same = AiPedalMaker.generate('warm analog fuzz with long sustain');
    expect(same.name, fuzz.name);
    expect(same.parameters, fuzz.parameters);
    expect(same.bodyColor, fuzz.bodyColor);
    expect(same.artStyle, fuzz.artStyle);

    final shimmer = AiPedalMaker.generate('dreamy cosmic shimmer reverb');
    expect(shimmer.family, 'Reverb');
    expect(shimmer.blockId, 'reverb_shimmer');
    expect(shimmer.artStyle, PedalArtStyle.stars);

    final tape = AiPedalMaker.generate('vintage tape echo delay');
    expect(tape.family, 'Delay');
    expect(tape.blockId, 'delay_tape');

    final metal = AiPedalMaker.generate('heavy metal distortion');
    expect(metal.blockId, 'drive_rat');
    expect(metal.artStyle, PedalArtStyle.bolts);

    final fallback = AiPedalMaker.generate('something nice');
    expect(fallback.family, 'Drive');
    expect(fallback.parameters, isNotEmpty);
  });

  testWidgets('AI Pedal Maker page opens from Community and adds a pedal',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ToneController();
    addTearDown(controller.dispose);
    await controller.loadPresets();

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: CommunityScreen(controller: controller))),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('community-open-ai-pedal-maker')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('community-open-ai-pedal-maker')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Describe your pedal'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('ai-pedal-prompt')),
      'dreamy cosmic shimmer reverb',
    );
    await tester.tap(find.byKey(const ValueKey('ai-pedal-generate')));
    await tester.pumpAndSettle();

    final expected = AiPedalMaker.generate('dreamy cosmic shimmer reverb');
    expect(find.byKey(const ValueKey('ai-pedal-result')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-pedal-art')), findsOneWidget);
    expect(find.text(expected.name), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-pedal-add')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-pedal-save')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('ai-pedal-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-pedal-add')));
    await tester.pumpAndSettle();
    expect(controller.chainLayout, contains(expected.blockId));
    final after = controller.captureParameterState();
    for (final entry in expected.parameters.entries) {
      expect(after[entry.key], entry.value);
    }
    final registered = controller.aiPedalForBlock(expected.blockId);
    expect(registered, isNotNull);
    expect(registered!.name, expected.name);
    expect(registered.parameters, expected.parameters);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: rig.RigWorkspaceScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(expected.name), findsWidgets);
    expect(find.byType(CustomPedalArt), findsWidgets);
  });

  testWidgets('AI pedals appear in the FX catalog Custom category',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ToneController();
    addTearDown(controller.dispose);
    final pedal = AiPedalMaker.generate('warm analog fuzz with long sustain');
    controller.registerAiPedal(pedal);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: rig.RigWorkspaceScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-block-empty-8-6')));
    await tester.pumpAndSettle();
    expect(find.text('Add effect'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('fx-chooser-family-Custom')),
      80,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('fx-chooser-families')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('fx-chooser-family-Custom')));
    await tester.pumpAndSettle();
    final item = find.byKey(
      ValueKey('fx-chooser-item-${pedal.blockId}'),
    );
    expect(item, findsOneWidget);
    expect(find.text(pedal.name), findsOneWidget);
    expect(
      find.descendant(of: item, matching: find.byType(CustomPedalArt)),
      findsOneWidget,
    );

    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(controller.chainLayout, contains(pedal.blockId));
    expect(controller.aiPedalForBlock(pedal.blockId)?.name, pedal.name);
  });

  test('AI pedal name and art survive presets, scenes, and app restart',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = ToneController();
    addTearDown(controller.dispose);
    final pedal = AiPedalMaker.generate('warm analog fuzz with long sustain');
    controller.addBlockToRig(pedal.blockId);
    controller.registerAiPedal(pedal);

    final preset = TonePreset.fromJson(controller.currentRigJson());
    final saved = preset.aiPedals?[pedal.blockId];
    expect(saved, isNotNull);
    expect(saved!.name, pedal.name);
    expect(saved.bodyColor, pedal.bodyColor);
    expect(saved.labelColor, pedal.labelColor);
    expect(saved.accentColor, pedal.accentColor);
    expect(saved.artStyle, pedal.artStyle);
    expect(saved.knobCount, pedal.knobCount);
    expect(saved.controls.length, pedal.controls.length);
    expect(
      TonePreset.fromJson(preset.toJson()).aiPedals?[pedal.blockId]?.name,
      pedal.name,
    );

    // Older presets still load and have no AI pedals.
    final legacy = TonePreset.fromJson(
      '{"schemaVersion":9,"name":"Older preset","parameters":{},"bypass":{}}',
    );
    expect(legacy.aiPedals, isNull);

    // Recalling a scene restores the AI pedal saved with that scene.
    final otherPedal = AiPedalMaker.generate('vintage tape echo delay');
    controller.updateRigState(
      scenes: [
        PresetScene(
          parameters: const {8: 30},
          enabled: const {'drive_sustain_fuzz': true},
          aiPedals: {pedal.blockId: pedal},
        ),
        PresetScene(
          parameters: const {8: 70},
          enabled: const {'delay_tape': true},
          aiPedals: {otherPedal.blockId: otherPedal},
        ),
      ],
    );
    controller.registerAiPedal(otherPedal);
    await controller.selectScene(1);
    expect(controller.aiPedalForBlock(otherPedal.blockId)?.name, otherPedal.name);
    expect(controller.aiPedalForBlock(pedal.blockId), isNull);
    await controller.selectScene(0);
    expect(controller.aiPedalForBlock(pedal.blockId)?.name, pedal.name);
    expect(controller.aiPedalForBlock(pedal.blockId)?.artStyle, pedal.artStyle);
    expect(controller.aiPedalForBlock(otherPedal.blockId), isNull);

    // A new controller restores the last session from storage.
    await controller.flushSession();
    final restored = ToneController();
    addTearDown(restored.dispose);
    expect(await restored.restoreLastSession(), isTrue);
    expect(restored.aiPedalForBlock(pedal.blockId)?.name, pedal.name);
    expect(restored.aiPedalForBlock(pedal.blockId)?.bodyColor, pedal.bodyColor);
  });

  testWidgets('onboarding pages explain the rig modes on a compact screen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(home: OnboardingScreen(onDone: () => done++)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-screen')), findsOneWidget);
    expect(find.text('Welcome to Tone Conquest'), findsOneWidget);
    expect(find.text('1 of 5'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('Preset mode'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('Scene mode'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('Stomp mode'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('You are ready'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding-back')));
    await tester.pumpAndSettle();
    expect(find.text('Stomp mode'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding-done')));
    await tester.pumpAndSettle();
    expect(done, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('onboarding fits narrow and short screens without overflow',
      (WidgetTester tester) async {
    for (final size in const <Size>[
      Size(360, 640),
      Size(640, 360),
      Size(480, 320),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(size),
          home: OnboardingScreen(onDone: () {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Onboarding at $size',
      );
      expect(find.byKey(const ValueKey('onboarding-next')), findsOneWidget);
    }
  });

  testWidgets('full-screen scene mode shows only the minimize button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: rig.SceneModeScreen(controller: controller, fullscreen: true),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('scene-mode-fullscreen')), findsOneWidget);
    expect(find.byKey(const ValueKey('scene-palette-button')), findsNothing);
    expect(find.byKey(const ValueKey('scene-undo')), findsNothing);
    expect(find.byKey(const ValueKey('scene-redo')), findsNothing);
    expect(find.byKey(const ValueKey('scene-exchange-menu')), findsNothing);
  });

  testWidgets('onboarding shows on first launch and not after skip',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: OnboardingGate(child: Text('MAIN APP')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-screen')), findsOneWidget);
    expect(find.text('MAIN APP'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.pumpAndSettle();
    expect(find.text('MAIN APP'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(onboardingSeenKey), isTrue);

    await tester.pumpWidget(
      const MaterialApp(
        home: OnboardingGate(
          key: ValueKey('second-launch'),
          child: Text('MAIN APP'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-screen')), findsNothing);
    expect(find.text('MAIN APP'), findsOneWidget);
  });

  testWidgets('Settings can reopen the onboarding guide',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SettingsScreen(controller: controller))),
    );
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('settings-show-onboarding'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-screen')), findsOneWidget);
    expect(find.text('Welcome to Tone Conquest'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const ValueKey('onboarding-next')));
      await tester.pumpAndSettle();
    }
    expect(find.text('You are ready'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-screen')), findsNothing);
  });

  testWidgets('knobs reset on double-tap and accept a typed value on long-press',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rig-block-drive-0-7')));
    await tester.pumpAndSettle();
    final knob = find.byKey(const ValueKey('rig-knob-8'));
    expect(knob, findsOneWidget);

    await controller.setParameter(8, 80);
    await tester.pump();
    expect(controller.parameter(8), 80);

    await tester.tap(knob);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(knob);
    await tester.pumpAndSettle();
    expect(controller.parameter(8), 10);

    await tester.longPress(knob);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('knob-value-input')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('knob-value-input')), '42');
    await tester.tap(find.byKey(const ValueKey('knob-value-set')));
    await tester.pumpAndSettle();
    expect(controller.parameter(8), 42);
  });

  testWidgets('empty library offers a save action', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: LibraryScreen(controller: controller))),
    );
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('empty-state-action'));
    expect(action, findsOneWidget);
    expect(find.text('Save current tone'), findsOneWidget);
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('Save preset'), findsOneWidget);
  });

  testWidgets('empty scene offers a capture action', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('scene-empty-state')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('scene-empty-action')));
    await tester.pumpAndSettle();
    expect(controller.scenes[controller.activeScene], isNotNull);
    expect(find.byKey(const ValueKey('scene-empty-state')), findsNothing);
  });

  testWidgets('offline audio indicator offers a 44 px connect target',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();
    final target = find.byKey(const ValueKey('audio-connect-button'));
    expect(target, findsOneWidget);
    final size = tester.getSize(target);
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
  });

  testWidgets('swap model keeps the slot and copies matching parameter values',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await controller.setParameter(11, 73);
    await tester.tap(find.byKey(const ValueKey('rig-block-amp-8-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-swap-block')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('swap-fx-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fx-chooser-item-amp_edge')));
    await tester.pumpAndSettle();

    expect(controller.chainLayout[8], 'amp_edge');
    expect(controller.parameter(11), 73);
    expect(controller.enabled('amp'), isFalse);
    expect(controller.enabled('amp_edge'), isTrue);
    expect(find.byKey(const ValueKey('rig-block-amp_edge-8-0')), findsOneWidget);
  });

  testWidgets('block menu holds copy, paste, duplicate, bypass, assign and remove',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-block-drive-0-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-block-menu')));
    await tester.pumpAndSettle();
    for (final key in const [
      'block-menu-swap',
      'block-menu-copy',
      'block-menu-paste',
      'block-menu-duplicate',
      'rig-power-toggle',
      'block-menu-assign',
      'rig-remove-selected',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    await tester.tap(find.byKey(const ValueKey('block-menu-copy')));
    await tester.pumpAndSettle();
    expect(find.text('TS808 Drive copied.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rig-block-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('block-menu-paste')));
    await tester.pumpAndSettle();
    expect(controller.chainLayout.where((id) => id == 'drive').length, 2);

    await tester.tap(find.byKey(const ValueKey('rig-block-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('block-menu-duplicate')));
    await tester.pumpAndSettle();
    expect(controller.chainLayout.where((id) => id == 'drive').length, 3);

    await tester.tap(find.byKey(const ValueKey('rig-block-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rig-power-toggle')));
    await tester.pumpAndSettle();
    expect(controller.enabled('drive'), isFalse);
  });

  testWidgets('tap tempo is shared and shown in the rig bar',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    final start = DateTime(2026, 1, 1, 12);
    expect(controller.tapTempo(now: start), 120);
    expect(
      controller.tapTempo(now: start.add(const Duration(milliseconds: 400))),
      150,
    );
    expect(controller.bpm, 150);
    await tester.pump();
    expect(find.byKey(const ValueKey('rig-tap-tempo-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-bpm-value')), findsOneWidget);
    expect(find.text('150'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rig-tap-tempo-button')));
    await tester.pump();
    expect(controller.bpm, inInclusiveRange(40, 240));
  });

  testWidgets('Gig View runs scenes and stomp switches, and Practice Mode recalls scenes',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: _SeededRigShell(controller: controller)));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('rig-gig-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gig-view-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mode-preset')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('gig-mode-scene')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gig-tile-0')));
    await tester.pumpAndSettle();
    expect(controller.scenes[0], isNotNull);

    await tester.tap(find.byKey(const ValueKey('gig-mode-stomp')));
    await tester.pumpAndSettle();
    final before = controller.enabled('gate');
    await tester.tap(find.byKey(const ValueKey('gig-tile-0')));
    await tester.pumpAndSettle();
    expect(controller.enabled('gate'), !before);

    await tester.tap(find.byKey(const ValueKey('gig-practice-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('practice-mode-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('rig-mode-preset')), findsNothing);
    expect(find.byKey(const ValueKey('rig-metronome-button')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('practice-tap-tempo-button')));
    await tester.pump();
    expect(controller.bpm, inInclusiveRange(40, 240));
    await tester.tap(find.byKey(const ValueKey('practice-scene-1')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(controller.scenes[1], isNotNull);
    await tester.tap(find.byKey(const ValueKey('practice-exit-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('practice-mode-screen')), findsNothing);
  });

  test('MIDI parser decodes program change, control change and NRPN', () async {
    final service = MidiService();
    addTearDown(service.dispose);
    final commands = <MidiCommand>[];
    service.onCommand = commands.add;
    const codec = StandardMethodCodec();
    Future<void> send(List<int> bytes) async {
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        'app.toneconquest/midi',
        codec.encodeMethodCall(MethodCall('midiMessage', bytes)),
        (_) {},
      );
    }

    await send([0xC0, 2]);
    await send([0xB0, 0, 1]);
    await send([0xB0, 99, 0, 0xB0, 98, 8, 0xB0, 6, 64]);
    expect(commands[0].type, MidiCommandType.programChange);
    expect(commands[0].program, 2);
    expect(commands[1].type, MidiCommandType.controlChange);
    expect(commands[1].controller, 0);
    expect(commands[1].value, 1);
    final nrpn = commands.lastWhere((c) => c.type == MidiCommandType.nrpn);
    expect(nrpn.paramId, 8);
    expect(nrpn.normalized, closeTo(8192 / 16383 * 100, 0.01));
  });

  testWidgets('MIDI Learn maps a moved control to a picked parameter and moves it',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ToneController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SettingsScreen(controller: controller))),
    );
    await tester.pumpAndSettle();

    final learnButton = find.byKey(const ValueKey('midi-learn-button'));
    await tester.ensureVisible(learnButton);
    await tester.tap(learnButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('midi-learn-dialog')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('midi-learn-parameter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('midi-learn-parameter-dialog')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('midi-learn-search')), 'TS808');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('midi-learn-param-8')));
    await tester.pumpAndSettle();
    expect(find.textContaining('TS808 Drive'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('midi-learn-start')));
    await tester.pump();
    expect(find.byKey(const ValueKey('midi-learn-status')), findsOneWidget);
    expect(find.textContaining('Move a knob or fader on your MIDI controller now'), findsOneWidget);
    expect(find.byKey(const ValueKey('midi-learn-cancel')), findsOneWidget);

    const codec = StandardMethodCodec();
    Future<void> sendMidi(List<int> bytes) async {
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        'app.toneconquest/midi',
        codec.encodeMethodCall(MethodCall('midiMessage', bytes)),
        (_) {},
      );
    }

    // A reserved control shows its live value and keeps waiting.
    await sendMidi([0xB0, 20, 10]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('midi-learn-incoming')), findsOneWidget);
    expect(find.textContaining('CC 20 · value 10'), findsOneWidget);
    expect(find.byKey(const ValueKey('midi-learn-cancel')), findsOneWidget);
    expect(controller.midiLearnMap, isEmpty);

    // Cancel stops waiting but keeps the dialog open.
    await tester.tap(find.byKey(const ValueKey('midi-learn-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('midi-learn-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('midi-learn-cancel')), findsNothing);
    expect(find.textContaining('Learn cancelled'), findsOneWidget);
    expect(controller.midiLearnMap, isEmpty);

    await tester.tap(find.byKey(const ValueKey('midi-learn-start')));
    await tester.pump();
    await sendMidi([0xB0, 11, 127]);
    await tester.pumpAndSettle();
    expect(controller.midiLearnMap[11], 8);
    expect(find.byKey(const ValueKey('midi-mapping-11')), findsOneWidget);
    expect(find.textContaining('Mapped CC 11'), findsOneWidget);
    expect(find.textContaining('CC 11 · value 127'), findsOneWidget);

    await sendMidi([0xB0, 11, 64]);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(controller.parameter(8), closeTo(64 / 127 * 100, 0.1));

    await tester.tap(find.byKey(const ValueKey('midi-unmap-11')));
    await tester.pumpAndSettle();
    expect(controller.midiLearnMap[11], isNull);
  });

  testWidgets('startup and rig stay usable with large text on supported sizes',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    for (final scale in const [1.25, 1.5]) {
      for (final size in const <Size>[
        Size(360, 640),
        Size(640, 360),
        Size(800, 480),
        Size(1280, 800),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        Widget scaled(Widget home) => MaterialApp(
          key: UniqueKey(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: home,
        );

        final startupController = ToneController();
        addTearDown(startupController.dispose);
        await tester.pumpWidget(scaled(StartupScreen(controller: startupController)));
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Startup at $size with scale $scale',
        );
        expect(find.byKey(const ValueKey('startup-connect-button')), findsOneWidget);
        expect(find.byKey(const ValueKey('startup-open-rig-button')), findsOneWidget);

        final controller = ToneController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(scaled(_SeededRigShell(controller: controller)));
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Rig shell at $size with scale $scale',
        );
        expect(find.byKey(const ValueKey('routing-wires')), findsOneWidget);

        final gateBlock = find.byWidgetPredicate(
          (widget) =>
              widget.key is ValueKey<String> &&
              (widget.key as ValueKey<String>).value.startsWith('rig-block-gate-'),
        );
        expect(gateBlock, findsOneWidget, reason: 'Gate block at $size scale $scale');
        await tester.tap(gateBlock);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Parameter panel at $size with scale $scale',
        );
        final closeParams = find.byTooltip('Close parameters');
        if (closeParams.evaluate().isNotEmpty) {
          await tester.tap(closeParams);
          await tester.pumpAndSettle();
        }

        final emptySlot = find.byKey(const ValueKey('rig-block-empty-8-6'));
        expect(emptySlot, findsOneWidget, reason: 'Empty slot at $size scale $scale');
        await tester.tap(emptySlot);
        await tester.pumpAndSettle();
        expect(find.text('Add effect'), findsOneWidget);
        expect(
          tester.takeException(),
          isNull,
          reason: 'FX chooser at $size with scale $scale',
        );
        await tester.tap(find.byTooltip('Close FX chooser'));
        await tester.pumpAndSettle();

        for (final tool in const ['rig-tuner-button', 'rig-metronome-button']) {
          final button = find.byKey(ValueKey(tool));
          expect(button, findsOneWidget, reason: '$tool at $size scale $scale');
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '$tool dialog at $size with scale $scale',
          );
          final close = find.byTooltip('Close');
          expect(close, findsOneWidget, reason: '$tool close at $size scale $scale');
          await tester.tap(close);
          await tester.pumpAndSettle();
        }

        final narrow = size.width < 700;
        if (narrow) {
          tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip('Settings').last);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Settings at $size with scale $scale',
        );
        if (narrow) {
          tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip('Rig').last);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Rig return at $size with scale $scale',
        );
      }
    }
  });

  testWidgets(
      'library, community, scene, stomp, practice and gig view stay usable with large text on supported sizes',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    for (final size in const <Size>[
      Size(360, 640),
      Size(640, 360),
      Size(800, 480),
      Size(1280, 800),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Widget scaled(Widget home) => MaterialApp(
            key: UniqueKey(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5),
              ),
              child: child ?? const SizedBox.shrink(),
            ),
            home: home,
          );

      final controller = ToneController();
      addTearDown(controller.dispose);
      controller.updateRigState(
        scenes: [
          const PresetScene(
            parameters: {8: 35},
            enabled: {'drive': true},
            name: 'Verse',
            color: 0xFF112233,
          ),
          for (var i = 1; i < 8; i++) null,
        ],
        activeScene: 0,
      );
      await tester.pumpWidget(scaled(_SeededRigShell(controller: controller)));
      await tester.pumpAndSettle();
      final narrow = size.width < 700;

      Future<void> openDestination(String label) async {
        if (narrow) {
          tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip(label).last);
        await tester.pumpAndSettle();
      }

      // Library.
      await openDestination('Library');
      expect(
        tester.takeException(),
        isNull,
        reason: 'Library at $size with scale 1.5',
      );
      for (final tab in const ['cab', 'nam', 'amp']) {
        final tabFinder = find.byKey(ValueKey('library-tab-$tab'));
        await tester.ensureVisible(tabFinder);
        await tester.pumpAndSettle();
        expect(
          tabFinder.hitTestable(),
          findsOneWidget,
          reason: 'Library $tab tab at $size with scale 1.5',
        );
        await tester.tap(tabFinder);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Library $tab at $size with scale 1.5',
        );
      }
      final ampLoad = find.byKey(const ValueKey('library-amp-load-amp_edge'));
      await tester.ensureVisible(ampLoad);
      await tester.pumpAndSettle();
      expect(
        ampLoad.hitTestable(),
        findsOneWidget,
        reason: 'Library amp Load at $size with scale 1.5',
      );

      // Community.
      await openDestination('Community');
      expect(
        tester.takeException(),
        isNull,
        reason: 'Community at $size with scale 1.5',
      );
      for (final key in const [
        'community-open-ai-pedal-maker',
        'community-export-current-rig',
        'community-share-current-rig',
      ]) {
        final action = find.byKey(ValueKey(key));
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        expect(
          action.hitTestable(),
          findsOneWidget,
          reason: 'Community $key at $size with scale 1.5',
        );
      }

      // Scene Mode.
      await openDestination('Rig');
      await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Scene at $size with scale 1.5',
      );
      expect(
        find.byKey(const ValueKey('scene-tile-0')).hitTestable(),
        findsOneWidget,
        reason: 'Scene tile at $size with scale 1.5',
      );
      final paletteButton = find.byKey(const ValueKey('scene-palette-button'));
      expect(paletteButton.hitTestable(), findsOneWidget);
      await tester.tap(paletteButton);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Scene palette at $size with scale 1.5',
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Stomp Mode.
      await tester.tap(find.byKey(const ValueKey('rig-mode-stomp')));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Stomp at $size with scale 1.5',
      );
      expect(
        find.textContaining('Switch A').hitTestable(),
        findsOneWidget,
        reason: 'Stomp switch at $size with scale 1.5',
      );
      await tester.tap(find.byKey(const ValueKey('rig-mode-preset')));
      await tester.pumpAndSettle();

      // Practice Mode.
      final practiceButton = find.byKey(const ValueKey('rig-practice-button'));
      if (practiceButton.evaluate().isNotEmpty) {
        await tester.tap(practiceButton);
      } else {
        await tester.tap(find.byKey(const ValueKey('rig-tools-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('rig-practice-menu')));
      }
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('practice-mode-screen')), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason: 'Practice at $size with scale 1.5',
      );
      for (final key in const [
        'practice-tap-tempo-button',
        'practice-tuner-button',
        'practice-metronome-button',
        'practice-backing-track-button',
        'practice-record-button',
        'practice-preset-next',
        'practice-gig-button',
      ]) {
        final control = find.byKey(ValueKey(key));
        await tester.ensureVisible(control);
        await tester.pumpAndSettle();
        expect(
          control.hitTestable(),
          findsOneWidget,
          reason: 'Practice $key at $size with scale 1.5',
        );
      }
      await tester.ensureVisible(find.byKey(const ValueKey('practice-scene-0')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('practice-scene-0')).hitTestable(),
        findsOneWidget,
        reason: 'Practice scene tile at $size with scale 1.5',
      );

      // Gig View.
      await tester.tap(find.byKey(const ValueKey('practice-gig-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('gig-view-screen')), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason: 'Gig View at $size with scale 1.5',
      );
      for (final key in const [
        'gig-mode-preset',
        'gig-mode-scene',
        'gig-mode-stomp',
        'gig-prev-preset',
        'gig-next-preset',
        'gig-tile-0',
        'gig-practice-button',
        'gig-exit-button',
      ]) {
        expect(
          find.byKey(ValueKey(key)).hitTestable(),
          findsOneWidget,
          reason: 'Gig View $key at $size with scale 1.5',
        );
      }
      await tester.tap(find.byKey(const ValueKey('gig-mode-scene')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('gig-mode-stomp')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final sceneSelector = find.byKey(const ValueKey('gig-scene-selector'));
      expect(
        sceneSelector.hitTestable(),
        findsOneWidget,
        reason: 'Gig View scene selector at $size with scale 1.5',
      );
      await tester.tap(sceneSelector);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Gig View scene menu at $size with scale 1.5',
      );
      await tester.tap(find.byKey(const ValueKey('gig-scene-option-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('gig-exit-button')));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Gig View exit at $size with scale 1.5',
      );
    }
  });

  testWidgets(
      'dialogs and sheets stay usable with large text on supported sizes',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    const namId = '12345678-1234-1234-1234-123456789012-Clean Capture.nam';
    _mockNamModels.add({
      'id': namId,
      'name': 'Clean Capture.nam',
      'sizeBytes': 2 * 1024 * 1024,
      'updatedAt': DateTime(2026, 12, 18).millisecondsSinceEpoch,
    });
    for (final size in const <Size>[
      Size(360, 640),
      Size(640, 360),
      Size(800, 480),
      Size(1280, 800),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      _mockBackingTrackName = null;
      _mockBackingTrackLoaded = false;
      _mockBackingTrackPlaying = false;
      _mockBackingTrackLoop = true;
      _mockBackingTrackVolume = 0.8;
      _mockBackingTrackFrames = 0;
      _mockBackingTrackPosition = 0;
      _mockBackingTrackSelectFails = false;

      Widget scaled(Widget home) => MaterialApp(
            key: UniqueKey(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5),
              ),
              child: child ?? const SizedBox.shrink(),
            ),
            home: home,
          );

      final controller = ToneController();
      addTearDown(controller.dispose);
      controller.updateRigState(
        scenes: [
          const PresetScene(
            parameters: {8: 35},
            enabled: {'drive': true},
            name: 'Verse',
            color: 0xFF112233,
          ),
          for (var i = 1; i < 8; i++) null,
        ],
        activeScene: 0,
      );
      await tester.pumpWidget(scaled(_SeededRigShell(controller: controller)));
      await tester.pumpAndSettle();
      final narrow = size.width < 700;

      Future<void> openDestination(String label) async {
        if (narrow) {
          tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip(label).last);
        await tester.pumpAndSettle();
      }

      Future<void> ensureHit(Finder finder, String reason) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        expect(finder.hitTestable(), findsOneWidget, reason: reason);
      }

      // Preset name dialog from the Rig preset options menu.
      await tester.tap(find.byTooltip('Preset options'));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Preset options menu at $size with scale 1.5',
      );
      final addPreset = find.byKey(const ValueKey('preset-menu-add'));
      await ensureHit(
        addPreset,
        'Add preset menu item at $size with scale 1.5',
      );
      await tester.tap(addPreset);
      await tester.pumpAndSettle();
      expect(
        find.text('Add preset'),
        findsOneWidget,
        reason: 'Preset name dialog at $size with scale 1.5',
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'Preset name dialog at $size with scale 1.5',
      );
      expect(
        find.byType(TextField).hitTestable(),
        findsOneWidget,
        reason: 'Preset name field at $size with scale 1.5',
      );
      final cancelPreset =
          find.widgetWithText(TextButton, 'Cancel').hitTestable();
      expect(
        cancelPreset,
        findsOneWidget,
        reason: 'Preset name Cancel at $size with scale 1.5',
      );
      await tester.tap(cancelPreset);
      await tester.pumpAndSettle();

      // Scene options sheet and scene rename dialog.
      await tester.tap(find.byKey(const ValueKey('rig-mode-scene')));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const ValueKey('scene-tile-0')));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Scene options sheet at $size with scale 1.5',
      );
      final renameScene = find.byKey(const ValueKey('scene-option-rename'));
      await ensureHit(
        renameScene,
        'Scene rename option at $size with scale 1.5',
      );
      await tester.tap(renameScene);
      await tester.pumpAndSettle();
      expect(
        find.text('Rename scene'),
        findsOneWidget,
        reason: 'Scene rename dialog at $size with scale 1.5',
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'Scene rename dialog at $size with scale 1.5',
      );
      final cancelScene =
          find.widgetWithText(TextButton, 'Cancel').hitTestable();
      expect(
        cancelScene,
        findsOneWidget,
        reason: 'Scene rename Cancel at $size with scale 1.5',
      );
      await tester.tap(cancelScene);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rig-mode-preset')));
      await tester.pumpAndSettle();

      // NAM model details dialog.
      await openDestination('Library');
      final namTab = find.byKey(const ValueKey('library-tab-nam'));
      await ensureHit(namTab, 'Library NAM tab at $size with scale 1.5');
      await tester.tap(namTab);
      await tester.pumpAndSettle();
      final namInfo = find.byKey(ValueKey('nam-model-info-$namId'));
      await ensureHit(namInfo, 'NAM details button at $size with scale 1.5');
      await tester.tap(namInfo);
      await tester.pumpAndSettle();
      expect(
        find.text('NAM model details'),
        findsOneWidget,
        reason: 'NAM details dialog at $size with scale 1.5',
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'NAM details dialog at $size with scale 1.5',
      );
      final closeNam = find.text('Close').hitTestable();
      expect(
        closeNam,
        findsOneWidget,
        reason: 'NAM details Close at $size with scale 1.5',
      );
      await tester.tap(closeNam);
      await tester.pumpAndSettle();

      // MIDI Learn dialog and parameter picker.
      await openDestination('Settings');
      final learnButton = find.byKey(const ValueKey('midi-learn-button'));
      await ensureHit(learnButton, 'MIDI Learn button at $size with scale 1.5');
      await tester.tap(learnButton);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('midi-learn-dialog')),
        findsOneWidget,
        reason: 'MIDI Learn dialog at $size with scale 1.5',
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'MIDI Learn dialog at $size with scale 1.5',
      );
      final pickParameter =
          find.byKey(const ValueKey('midi-learn-parameter'));
      await ensureHit(
        pickParameter,
        'MIDI Learn parameter at $size with scale 1.5',
      );
      await tester.tap(pickParameter);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('midi-learn-parameter-dialog')),
        findsOneWidget,
        reason: 'MIDI parameter picker at $size with scale 1.5',
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'MIDI parameter picker at $size with scale 1.5',
      );
      final midiSearch = find.byKey(const ValueKey('midi-learn-search'));
      await ensureHit(
        midiSearch,
        'MIDI parameter search at $size with scale 1.5',
      );
      final closePicker = find.byTooltip('Close parameter list').hitTestable();
      expect(
        closePicker,
        findsOneWidget,
        reason: 'MIDI parameter picker Close at $size with scale 1.5',
      );
      await tester.tap(closePicker);
      await tester.pumpAndSettle();
      final closeLearn = find.byKey(const ValueKey('midi-learn-close'));
      await ensureHit(
        closeLearn,
        'MIDI Learn Close at $size with scale 1.5',
      );
      await tester.tap(closeLearn);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('midi-learn-dialog')), findsNothing);

      // Backing track sheet from Practice Mode.
      await openDestination('Rig');
      final practiceButton = find.byKey(const ValueKey('rig-practice-button'));
      if (practiceButton.evaluate().isNotEmpty) {
        await tester.tap(practiceButton);
      } else {
        await tester.tap(find.byKey(const ValueKey('rig-tools-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('rig-practice-menu')));
      }
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('practice-mode-screen')), findsOneWidget);
      final backingButton =
          find.byKey(const ValueKey('practice-backing-track-button'));
      await ensureHit(
        backingButton,
        'Practice backing track button at $size with scale 1.5',
      );
      await tester.tap(backingButton);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('practice-backing-track-panel')),
        findsOneWidget,
        reason: 'Backing track sheet at $size with scale 1.5',
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'Backing track sheet at $size with scale 1.5',
      );
      final loadBacking =
          find.byKey(const ValueKey('backing-track-load-button'));
      await ensureHit(
        loadBacking,
        'Backing track Load at $size with scale 1.5',
      );
      await tester.tap(loadBacking);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Backing track loaded sheet at $size with scale 1.5',
      );
      for (final key in const [
        'backing-track-play-button',
        'backing-track-loop-switch',
        'backing-track-volume-slider',
        'backing-track-unload-button',
      ]) {
        await ensureHit(
          find.byKey(ValueKey(key)),
          'Backing track $key at $size with scale 1.5',
        );
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('practice-backing-track-panel')), findsNothing);
      expect(
        tester.takeException(),
        isNull,
        reason: 'Backing track sheet close at $size with scale 1.5',
      );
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
