#!/usr/bin/env bash
# Build the Tone Conquest C++ engine for Android.
#
# Needs an Android NDK. There is no root in this machine, so the NDK is not
# installed system-wide; point ANDROID_NDK_ROOT at it.
#
#   ANDROID_NDK_ROOT=/path/to/ndk ./tools/build_android.sh
#
# Variables: ABIS (default "arm64-v8a armeabi-v7a"), API (default 26),
#            CMAKE (default "cmake"), BUILD_TYPE (default Release).

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ABIS="${ABIS:-arm64-v8a armeabi-v7a}"
API="${API:-26}"
CMAKE="${CMAKE:-cmake}"
BUILD_TYPE="${BUILD_TYPE:-Release}"
BUILD_ROOT="$ROOT/.build/android"

: "${ANDROID_NDK_ROOT:?set ANDROID_NDK_ROOT to your NDK path (for example \$ANDROID_HOME/ndk/27.2.12479018)}"

TOOLCHAIN="$ANDROID_NDK_ROOT/build/cmake/android.toolchain.cmake"
[ -f "$TOOLCHAIN" ] || { echo "no toolchain file at $TOOLCHAIN" >&2; exit 1; }

for abi in $ABIS; do
  echo "== $abi, API $API, $BUILD_TYPE"
  "$CMAKE" -S "$ROOT/engine" -B "$BUILD_ROOT/$abi" \
    -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" \
    -DANDROID_ABI="$abi" \
    -DANDROID_PLATFORM="android-$API" \
    -DANDROID_STL=c++_shared \
    -DCMAKE_BUILD_TYPE="$BUILD_TYPE" \
    -G "Unix Makefiles"
  "$CMAKE" --build "$BUILD_ROOT/$abi" -j"$(nproc)"

  lib="$(find "$BUILD_ROOT/$abi" -name 'libtc_engine*.a' -print -quit)"
  [ -n "$lib" ] || { echo "no engine library for $abi" >&2; exit 1; }
  echo "ok: $(basename "$lib") for $abi"
done

echo "android engine build done"
