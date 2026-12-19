# Tone Conquest app

This directory contains the Flutter UI and Android integration for Tone Conquest.
The native C++ engine is configured as an external CMake build from
`engine/CMakeLists.txt`.

## Prerequisites

- Flutter 3.50.3 or a compatible stable SDK
- Android SDK platform 36
- Android build tools 35.0.0
- Android NDK 27.2.12479018
- JDK 17

The repository helper `tools/install_toolchain.sh` installs JDK 17, Flutter,
and the Android SDK on a reset Linux machine. Load it with:

```sh
source "$HOME/tc-toolchain/env.sh"
```

## Run checks

From this directory:

```sh
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```

## Build and run

```sh
flutter run
flutter build apk --debug
```

The Android build enables `TC_USE_NAM=ON` in
`app/android/app/build.gradle.kts`, matching the engine used by CI.
