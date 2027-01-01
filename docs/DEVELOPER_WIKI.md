# Developer Wiki

This page maps the main app/engine boundaries and gives the repository-native
commands for building and testing. The Android setup is documented in
[`app/README.md`](../app/README.md); the root [README](../README.md) is the
quickstart.

## Code map

| Area | Key files | Responsibility |
| --- | --- | --- |
| App startup and screens | `app/lib/main.dart` | Startup flow, navigation, Tools/Settings and application theme |
| Shared visual system | `app/lib/brand.dart` | Typography, spacing, radii, and control-size tokens |
| Rig and effect catalog | `app/lib/rig_workspace.dart` | FX catalog, block editing, preset/scene/stomp workflow |
| Grid drawing and interaction | `app/lib/routing_stage.dart` | Signal lanes, split/merge paths, endpoints, drag/drop |
| Preset and parameter state | `app/lib/presets.dart` | `ToneController`, saved preset data, parameter defaults and UI-to-native mapping |
| Flutter/native bridge | `app/lib/engine.dart` | Dart `MethodChannel` client for the engine API |
| Android bridge | `app/android/app/src/main/kotlin/app/toneconquest/MainActivity.kt` | Android method channel and native library calls |
| Stable engine boundary | `engine/include/tc_api.h` | C API used across the platform boundary |
| Audio engine and DSP | `engine/src/engine.cpp`, `engine/src/dsp/chain.*` | Audio lifecycle, block processing, chain and grid routing |
| Tuner and metronome | `engine/src/tools/audio_tools.h` | Input-side pitch analysis and post-rig metronome signal |
| Loopback latency tool | `engine/src/audio/loopback_probe.h`, `tools/loopback_check.cpp`, `app/android/app/src/androidTest/java/app/toneconquest/LatencyLoopbackDeviceTest.kt` | Round-trip latency measurement at 128 and 256 frame buffer requests |

## Data flow and invariants

- The Flutter controller owns the app-facing rig and preset state. Engine calls
  cross the `app.toneconquest/engine` method channel and map to the C API in
  `tc_api.h`.
- `nativeBlockOrder` maps app block identifiers to native stage identifiers.
  Keep it consistent with the effect catalog and engine stage definitions.
- The grid contains 16 app slots. Empty slots are sent as `-1`; native routing
  expects two rows and eight columns, with each row assigned to Out 1 or Out 2.
  Output routes select endpoints; mixer controls per-row level and true
  left/right pan, Path B separation, polarity and mute, and pair output level.
- Main-lane splits feed a parallel branch from the movable splitter column and
  rejoin at the output mixer. Keep the visual split/merge in `routing_stage.dart`
  consistent with the DSP routing in `chain.*`.
- The tuner listens to the selected input before the DSP chain. The metronome
  is mixed after the chain, so it is unaffected by rig bypass and effects.
- Engine parameter IDs are a cross-language contract. Update the Dart parameter
  mapping and native implementation together; do not casually renumber existing
  IDs.
- NAM is a separate native effect. Loading a capture into NAM Amp + Cab is
  distinct from using the built-in amp stage.

## Common changes

### Add or change an effect

1. Define the effect's user-facing metadata and parameter IDs in
   `app/lib/rig_workspace.dart` and its defaults/mapping in
   `app/lib/presets.dart`.
2. Implement or update its native stage in `engine/src/dsp/chain.*`. If it
   introduces a new engine operation or parameter contract, update
   `engine/include/tc_api.h` and the Android bridge consistently.
3. Add focused widget coverage in `app/test/widget_test.dart` and native
   coverage under `engine/tests/`.
4. Run both app and host-engine checks below.

### Change grid topology

The current native and Dart contracts are fixed at two rows by eight columns.
If changing those dimensions, update together:

1. The default 16-slot layout and row/output state in `app/lib/presets.dart`.
2. Layout centers, drawing loops, and interaction geometry in
   `app/lib/routing_stage.dart`.
3. The grid constants and validation in `engine/include/tc_api.h` and
   `engine/src/dsp/chain.*`.
4. Tests for grid rendering and native row/output routing.

### Update saved preset data

`TonePreset` in `app/lib/presets.dart` serializes the preset state, including
parameters, bypass state, chain layout, scenes, stomp assignments, and active
scene. Preserve compatibility when changing the JSON schema: add migration
handling and cover older supported versions in tests.

## Build and test

Run all repository checks from the repository root. The host configure fetches
the pinned JUCE and NeuralAmpModelerCore sources and enables the NAM backend,
matching CI.

```sh
cmake -S engine -B build/host -DCMAKE_BUILD_TYPE=Debug -DTC_USE_NAM=ON
cmake --build build/host --parallel
build/host/tc_smoke
build/host/tc_chain_test
build/host/tc_routing_test
build/host/tc_tools_test
build/host/tc_loopback_test
build/host/tc_nam_test

cd app
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --debug
```

For Android, build the debug APK from `app/` with `flutter build apk --debug`.
CI's SDK versions and the local installer are listed in the root README and
`tools/install_toolchain.sh`. `tools/build_android.sh` is a separate helper for
building the C++ engine for Android ABIs; the Flutter/Gradle build normally
builds and packages the native library itself.

## Related documentation

- [`RIG_WORKSPACE_UI_GUIDE.md`](RIG_WORKSPACE_UI_GUIDE.md): layout, controls,
  routing, and UI sizing rules.
- [`APP_DESIGN_SYSTEM.md`](APP_DESIGN_SYSTEM.md): design-system guidance.
- [`MANUAL_TEST_CHECKLIST.md`](MANUAL_TEST_CHECKLIST.md): on-device audio and
  interaction checks that host tests cannot replace.
