#!/usr/bin/env bash
# Repeatable round-trip latency check on an Android phone.
#
# 1. Connect a USB audio interface to the phone.
# 2. Wire one interface output back to one interface input (loopback cable).
# 3. Run this script with the phone connected over ADB.
#
# The script runs LatencyLoopbackDeviceTest at 128 and 256 frame buffer
# requests and copies the CSV results into docs/loopback_results/.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGE="app.toneconquest"
RESULTS_DIR="$ROOT/docs/loopback_results"

adb wait-for-device >/dev/null
adb shell pm grant "$PACKAGE" android.permission.RECORD_AUDIO || true
adb shell am force-stop "$PACKAGE" || true

(
  cd "$ROOT/app/android"
  gradle --no-daemon connectedDebugAndroidTest \
    -Pandroid.testInstrumentationRunnerArguments.class=app.toneconquest.LatencyLoopbackDeviceTest
)

mkdir -p "$RESULTS_DIR"
serial="$(adb get-serialno | tr -d '\r')"
stamp="$(date +%Y%m%d-%H%M%S)"
out="$RESULTS_DIR/${serial}-${stamp}-loopback_latency.csv"

adb exec-out run-as "$PACKAGE" cat "files/loopback_latency.csv" > "$out"
echo "Loopback latency results saved to $out"
