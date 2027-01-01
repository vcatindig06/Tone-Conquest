# Tone Conquest

Tone Conquest is a landscape-oriented guitar rig builder with a Flutter UI and a
native C++ audio engine. Build a rig on a 2-row by 8-slot grid, route parallel
paths to stereo outputs, and shape the sound with native effects, cab impulse
responses, or a Neural Amp Modeler (`.nam`) capture.

## Screenshots

<table>
<tr>
<td><img src="docs/marketing/flyers/01-hero-landscape.png" alt="Tone Conquest hero flyer" width="260"></td>
<td><img src="docs/marketing/flyers/02-rig-workspace-portrait.png" alt="Rig workspace flyer" width="260"></td>
<td><img src="docs/marketing/flyers/03-stage-performance-portrait.png" alt="Stage performance flyer" width="260"></td>
</tr>
<tr>
<td><img src="docs/marketing/screenshots/01-startup.png" alt="Startup and audio connection" width="260"></td>
<td><img src="docs/marketing/screenshots/03-rig-workspace.png" alt="Rig workspace" width="260"></td>
<td><img src="docs/marketing/screenshots/04-rig-parameters.png" alt="Selected effect parameters" width="260"></td>
</tr>
<tr>
<td><img src="docs/marketing/screenshots/05-scene-mode.png" alt="Scene mode" width="260"></td>
<td><img src="docs/marketing/screenshots/06-stomp-mode.png" alt="Stomp mode" width="260"></td>
<td><img src="docs/marketing/screenshots/07-amp-parameters.png" alt="Amp parameters" width="260"></td>
</tr>
<tr>
<td><img src="docs/marketing/screenshots/08-library-nam.png" alt="Library with NAM captures" width="260"></td>
<td><img src="docs/marketing/screenshots/09-settings-audio.png" alt="Audio connection settings" width="260"></td>
<td><img src="docs/marketing/screenshots/10-practice-mode.png" alt="Practice mode" width="260"></td>
</tr>
<tr>
<td><img src="docs/marketing/screenshots/11-backing-track.png" alt="Backing track controls" width="260"></td>
<td><img src="docs/marketing/screenshots/12-gig-view.png" alt="Gig View" width="260"></td>
<td><img src="docs/marketing/screenshots/13-tuner.png" alt="Tuner" width="260"></td>
</tr>
</table>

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
build/host/tc_loopback_test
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

### Latency loopback tool

The loopback tool measures real round-trip latency. Wire one interface output to
one interface input, connect the interface, and run the tool at 128 and 256
frame buffer requests. It compares each result with the release target.

For an Android phone, run:

```sh
./tools/loopback_check.sh
```

The script runs `LatencyLoopbackDeviceTest` and saves the CSV results under
`docs/loopback_results/`. For a desktop host, build the engine and run
`build/host/tc_loopback_check`. See
[`docs/LATENCY_LOOPBACK.md`](docs/LATENCY_LOOPBACK.md) for the setup, targets,
and result table.

## Repository layout

| Path | Contents |
| --- | --- |
| `app/` | Flutter app, Android integration, and widget tests |
| `engine/` | C++20 audio engine, C API, DSP implementation, and host tests |
| `tools/` | Android toolchain installer, standalone Android engine build, and loopback latency script |
| `docs/` | Developer wiki, UI guides, manual device checklist, and marketing assets |
| `.github/workflows/ci.yml` | Host engine tests, Android APK, and emulator tests |

## Licensing

Tone Conquest's original source and assets are **all rights reserved**; see
[LICENSE](LICENSE). Dependencies and user-provided NAM captures have separate
terms. In particular, review the JUCE licensing terms and third-party notices
before building or distributing the app; the repository license does not
replace those terms.
