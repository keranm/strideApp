#!/usr/bin/env bash
# Build, install, launch, and tail the probe in one go.
#   ./run.sh          build + install + launch + follow logcat
#   ./run.sh build    build only
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
# The console's address. Override with STRIDE_DEVICE, or leave it and the
# script asks adb what is attached — which is right far more often than a
# hardcoded IP, and is the difference between this working on one bench and
# working on anyone's.
# adb on Windows ends its lines in \r, which would hide every device.
DEV="${STRIDE_DEVICE:-$(adb devices | tr -d '\r' | awk 'NR>1 && $2=="device" {print $1; exit}')}"
if [ -z "$DEV" ]; then
  if adb devices | grep -q unauthorized; then
    echo "The console is connected but not authorized. Look at its screen for" >&2
    echo "\"Allow USB debugging?\", tick \"Always allow from this computer\" and accept." >&2
  else
    echo "No device. Connect first: adb connect <console-ip>:5555" >&2
    echo "Or name it: export STRIDE_DEVICE=<ip>:<port>" >&2
  fi
  exit 1
fi
PKG="dev.stride.usbprobe"

# Android Studio's default SDK location on macOS, Windows, then Linux.
if [ -z "${ANDROID_HOME:-}" ]; then
  for d in "$HOME/Library/Android/sdk" "${LOCALAPPDATA:-}/Android/Sdk" "$HOME/Android/Sdk"; do
    [ -d "$d" ] && { ANDROID_HOME="$d"; break; }
  done
fi
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
# Gradle 8.9 runs on JDK 17 to 21; anything newer fails with nothing but the
# Java version as its error. java_home is macOS only, and it misses a Homebrew
# JDK that was never symlinked, so try Homebrew's own paths too: /opt/homebrew
# on Apple Silicon, /usr/local on Intel. On Windows or Linux, set JAVA_HOME.
if [ -z "${JAVA_HOME:-}" ]; then
  JAVA_HOME="$(/usr/libexec/java_home -v 17 2>/dev/null || true)"
  for d in /opt/homebrew/opt/openjdk@17 /usr/local/opt/openjdk@17; do
    [ -z "$JAVA_HOME" ] && [ -x "$d/bin/java" ] && JAVA_HOME="$d"
  done
fi
JAVA_MAJOR="$("${JAVA_HOME:-/nonexistent}/bin/java" -version 2>&1 | sed -n 's/.*version "\(1\.\)\{0,1\}\([0-9]*\).*/\2/p' | head -1 || true)"
if [ -z "$JAVA_MAJOR" ] || [ "$JAVA_MAJOR" -lt 17 ] || [ "$JAVA_MAJOR" -gt 21 ]; then
  echo "This needs JDK 17 (17 to 21 work). Found: ${JAVA_MAJOR:-no Java} at ${JAVA_HOME:-nowhere}." >&2
  echo "On a Mac: brew install openjdk@17, then run this again." >&2
  echo "Or point at one yourself: export JAVA_HOME=/path/to/jdk-17" >&2
  exit 1
fi
export JAVA_HOME
export PATH="$JAVA_HOME/bin:$PATH"

cd "$HERE"
echo ">>> building"
./gradlew --quiet --console=plain assembleDebug

APK="$HERE/app/build/outputs/apk/debug/app-debug.apk"
[ -f "$APK" ] || { echo "FAILED: no APK at $APK"; exit 1; }
echo ">>> built $(du -h "$APK" | cut -f1)"

[ "${1:-}" = "build" ] && exit 0

echo ">>> installing"
adb connect "$DEV" >/dev/null 2>&1 || true
adb -s "$DEV" install -r "$APK"

echo ">>> launching"
adb -s "$DEV" shell am start -n "$PKG/.MainActivity" >/dev/null

echo ">>> logcat (ctrl-c to stop)"
adb -s "$DEV" logcat -c
adb -s "$DEV" logcat -s StrideProbe:I
