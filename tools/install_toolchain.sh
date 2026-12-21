#!/usr/bin/env bash
# Install the Android build toolchain for Tone Conquest outside the repo.
# Not part of the project build; this machine starts empty after a reset.
#
#   bash tools/install_toolchain.sh
#
# It puts a JDK 17, the Flutter stable SDK and an Android SDK (platform 36,
# build-tools 35.0.0, NDK 27.2.12479018, and CMake 3.22.1) in
# $HOME/tc-toolchain. Use it like this afterwards:
#
#   source $HOME/tc-toolchain/env.sh
#
set -euo pipefail

BASE="${BASE:-$HOME/tc-toolchain}"
DL=$BASE/dl
mkdir -p "$DL"
cd "$DL"

echo "installing into $BASE"

FLUTTER_URL="$(python3 - <<'PY'
import json, urllib.request
base = "https://storage.googleapis.com/flutter_infra_release/releases/"
data = json.load(urllib.request.urlopen(base + "releases_linux.json"))
stable = data["current_release"]["stable"]
release = next(r for r in data["releases"] if r["hash"] == stable)
print(data["base_url"] + "/" + release["archive"])
PY
)"
echo "flutter archive: $FLUTTER_URL"

curl -fL -o jdk17.tar.gz "https://api.adoptium.net/v3/binary/latest/17/ga/linux/x64/jdk/hotspot/normal/eclipse" &
P1=$!
curl -fL -o cmdline-tools.zip "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip" &
P2=$!
curl -fL -o flutter.tar.xz "$FLUTTER_URL" &
P3=$!
wait $P1 $P2 $P3
echo "downloads done"
ls -lh "$DL"

mkdir -p "$BASE/jdk17" "$BASE/flutter" "$BASE/android-sdk/cmdline-tools"
tar -xzf jdk17.tar.gz -C "$BASE/jdk17" --strip-components=1
tar -xJf flutter.tar.xz -C "$BASE/flutter" --strip-components=1
unzip -q -o cmdline-tools.zip -d "$BASE/android-sdk/cmdline-tools"
rm -rf "$BASE/android-sdk/cmdline-tools/latest"
mv "$BASE/android-sdk/cmdline-tools/cmdline-tools" "$BASE/android-sdk/cmdline-tools/latest"
echo "unpacked"

cat > "$BASE/env.sh" <<EOF
export JAVA_HOME="$BASE/jdk17"
export ANDROID_HOME="$BASE/android-sdk"
export ANDROID_SDK_ROOT="$BASE/android-sdk"
export PATH="\$JAVA_HOME/bin:\$ANDROID_HOME/cmdline-tools/latest/bin:\$ANDROID_HOME/platform-tools:$BASE/flutter/bin:\$PATH"
EOF

export JAVA_HOME="$BASE/jdk17"
export ANDROID_HOME="$BASE/android-sdk"
export ANDROID_SDK_ROOT="$BASE/android-sdk"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$BASE/flutter/bin:$PATH"

yes | sdkmanager --licenses > "$BASE/licenses.log" 2>&1 || true
sdkmanager \
  "platform-tools" \
  "platforms;android-36" \
  "build-tools;35.0.0" \
  "ndk;27.2.12479018" \
  "cmake;3.22.1" > "$BASE/sdk.log" 2>&1
echo "sdk installed"
git config --global --add safe.directory "$BASE/flutter" || true
flutter --version > "$BASE/flutter-version.log" 2>&1 || true
flutter doctor -v > "$BASE/doctor.log" 2>&1 || true
echo "toolchain ready"
