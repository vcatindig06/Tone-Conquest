# Tone Conquest

Tone Conquest is a landscape-oriented guitar rig builder with a Flutter UI and a
native C++ audio engine. Build a rig on a 2-row by 8-slot grid, route parallel
paths to stereo outputs, and shape the sound with native effects, cab impulse
responses, or a Neural Amp Modeler (`.nam`) capture.

![Tone Conquest hero flyer](docs/marketing/flyers/01-hero-landscape.png)

## What it does

- **2×8 rig grid**: arrange up to 16 effect blocks across a main lane and a
  parallel branch. Drag, swap, undo, and redo blocks.
- **Parallel routing and stereo mixer**: split the signal, merge the branch,
  set per-row level and pan, use Phase B and Mute, and choose Out 1 or Out 2 for
  each row.
- **Deep effect set**: dynamics, drive, amp, cab, EQ, delay, reverb, modulation,
  wah, envelope filter, and pitch effects with native DSP parameters.
- **Amp and cab captures**: use built-in amp and cab models, load cabinet
  impulse responses, and manage `.nam` and AIDA-X captures in Library.
- **Preset, Scene, Stomp, and Gig View modes**: save and load presets, store up
  to eight scene snapshots, assign effects to eight stomp switches, and perform
  from full-screen Gig View.
- **Practice tools**: dry-input tuner with adjustable A4 reference, metronome
  with tap tempo, looping backing track, and output recording.
- **MIDI control**: recall presets, scenes, stomp switches, and tap tempo
  over MIDI.
- **Local and private**: no account is required, and the rig works offline.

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
build/host/tc_modulation_test
build/host/tc_tools_test
build/host/tc_audio_device_test
build/host/tc_nam_test
```

CI runs the full set of host tests listed in
[`.github/workflows/ci.yml`](.github/workflows/ci.yml).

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

### Android instrumentation test

The on-device stereo pan test needs an Android emulator or a stereo-capable
Android device. It sends a stereo chorus through the real Android audio path
and checks left and right output levels.

```sh
cd app/android
gradle --no-daemon connectedDebugAndroidTest
```

CI runs the same test on an Android emulator. See
[`docs/MANUAL_TEST_CHECKLIST.md`](docs/MANUAL_TEST_CHECKLIST.md) for the matching
manual checklist.

## Marketing assets

Promotional flyers and app screenshots are in [`docs/marketing/`](docs/marketing/README.md).
The gallery includes the rig workspace, scene and stomp modes, Gig View, NAM
library, practice tools, tuner, and audio settings.

### Flyers

| Rig workspace flyer | Stage performance flyer |
| --- | --- |
| ![Rig workspace flyer](docs/marketing/flyers/02-rig-workspace-portrait.png) | ![Stage performance flyer](docs/marketing/flyers/03-stage-performance-portrait.png) |

### App screenshots

| Startup and audio connection | Rig workspace | Selected effect parameters | Amp block parameters |
| --- | --- | --- | --- |
| ![Startup and audio connection](docs/marketing/screenshots/01-startup.png) | ![Rig workspace](docs/marketing/screenshots/03-rig-workspace.png) | ![Selected effect and parameter dock](docs/marketing/screenshots/04-rig-parameters.png) | ![Amp block parameters](docs/marketing/screenshots/07-amp-parameters.png) |

| Scene mode | Stomp mode | Full-screen Gig View |
| --- | --- | --- |
| ![Scene mode](docs/marketing/screenshots/05-scene-mode.png) | ![Stomp mode](docs/marketing/screenshots/06-stomp-mode.png) | ![Full-screen Gig View](docs/marketing/screenshots/12-gig-view.png) |

| Library with NAM captures | Audio connection settings | Tuner with A4 reference |
| --- | --- | --- |
| ![Library with installed NAM captures](docs/marketing/screenshots/08-library-nam.png) | ![Audio connection settings](docs/marketing/screenshots/09-settings-audio.png) | ![Tuner with A4 reference](docs/marketing/screenshots/13-tuner.png) |

| Practice mode | Backing track controls |
| --- | --- |
| ![Practice mode](docs/marketing/screenshots/10-practice-mode.png) | ![Backing track controls](docs/marketing/screenshots/11-backing-track.png) |

## Repository layout

| Path | Contents |
| --- | --- |
| `app/` | Flutter app, Android integration, and widget tests |
| `engine/` | C++20 audio engine, C API, DSP implementation, and host tests |
| `tools/` | Android toolchain installer and standalone Android engine build |
| `docs/` | Developer wiki, UI guides, manual device checklist, and marketing assets |
| `.github/workflows/ci.yml` | Host engine tests, Android APK, and emulator tests |

## Licensing

Tone Conquest's original source and assets are **all rights reserved**; see
[LICENSE](LICENSE). Dependencies and user-provided NAM captures have separate
terms. In particular, review the JUCE licensing terms and third-party notices
before building or distributing the app; the repository license does not
replace those terms.
