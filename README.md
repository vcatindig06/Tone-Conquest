# Tone Conquest

Tone Conquest is a landscape-oriented guitar rig builder with a Flutter UI and a
native C++ audio engine. Build a rig on a 4-row by 8-slot grid, route rows to
stereo outputs, and shape the sound with native effects or a Neural Amp Modeler
(`.nam`) capture.

## What it does

- Arrange and reorder effects across four parallel rows, with optional splits
  and per-row Out 1 / Out 2 routing.
- Use dynamics, drive, amp, cab, EQ, delay, reverb, modulation, pitch, and
  routing effects.
- Save and load presets; use scenes for snapshots and assign effects to stomp
  switches.
- Tune from the selected dry input and run a metronome mixed after the rig.
- Load and manage locally installed `.nam` captures from Library; the separate NAM Amp + Cab block applies the selected model.

## Repository layout

| Path | Contents |
| --- | --- |
| `app/` | Flutter app, Android integration, and widget tests |
| `engine/` | C++20 audio engine, C API, DSP implementation, and host tests |
| `tools/` | Android toolchain installer and standalone Android engine build |
| `docs/` | Developer wiki, UI guides, and manual device checklist |
| `.github/workflows/ci.yml` | Host engine tests and Android APK CI |

## Build and test

### Host engine

Requires CMake, a C++20 compiler, and network access on the first configure;
CMake fetches the pinned JUCE and NeuralAmpModelerCore sources.

```sh
cmake -S engine -B build/host -DCMAKE_BUILD_TYPE=Debug -DTC_USE_NAM=ON
cmake --build build/host --parallel
build/host/tc_smoke
build/host/tc_chain_test
build/host/tc_routing_test
build/host/tc_grid_routing_test
build/host/tc_tools_test
build/host/tc_audio_device_test
build/host/tc_nam_test
```

### Flutter app and Android APK

CI uses Flutter 3.50.3, JDK 17, Android SDK platform 36, build-tools 35.0.0,
NDK 27.2.12479018, and CMake 3.22.1. On a reset Linux x64 machine,
`tools/install_toolchain.sh` installs a local toolchain under
`$HOME/tc-toolchain`; then load its environment:

```sh
bash tools/install_toolchain.sh
source "$HOME/tc-toolchain/env.sh"
```

Run the app checks and build from `app/`:

```sh
cd app
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --debug
```

The Android Gradle build compiles the engine through
`engine/CMakeLists.txt` with `TC_USE_NAM=ON`. See [app/README.md](app/README.md)
for Android prerequisites and [docs/DEVELOPER_WIKI.md](docs/DEVELOPER_WIKI.md)
for code map and development workflows.

## Licensing

Tone Conquest's original source and assets are **all rights reserved**; see
[LICENSE](LICENSE). Dependencies and user-provided NAM captures have separate
terms. In particular, review the JUCE licensing terms and third-party notices
before building or distributing the app; the repository license does not
replace those terms.
