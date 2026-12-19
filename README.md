# Tone Conquest

Tone Conquest is a Flutter app with a native C++ audio engine. The app builds guitar rigs on a 4x8 grid. The engine renders the signal chain with native DSP blocks.

## Features

- 4x8 rig grid with two inputs and two outputs. Each main lane supports a split after column 4; its branch receives the post-split signal and rejoins at the output mixer.
- Independent main/branch processing with per-lane Out 1 / Out 2 routing.
- Native DSP blocks for dynamics, drive, amp, cab, EQ, delay, reverb, modulation, and pitch.
- Preset save, load, add, and delete.
- Parameter editor with on/off and multi-choice controls.

## Project layout

- `app/` - Flutter UI and state.
- `engine/` - C++ DSP engine and tests.
- `.github/workflows/ci.yml` - CI build and test steps.

## Build

### Engine

```sh
cmake -S engine -B build/host -DCMAKE_BUILD_TYPE=Debug
cmake --build build/host
build/host/tc_smoke
build/host/tc_chain_test
build/host/tc_routing_test
```

### App

```sh
cd app
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --debug
```

## Developer wiki

See `docs/DEVELOPER_WIKI.md`.