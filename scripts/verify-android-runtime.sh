#!/bin/sh
# Executed as one script file because android-emulator-runner splits inline
# script input into independent shell invocations.
set -eu

ROOT="${GITHUB_WORKSPACE:-$(pwd)}"
cd "$ROOT"

REPORT_DIR="app/build/reports/novarun-runtime"
SCREENSHOT_DIR="$REPORT_DIR/screenshots"
APK="app/build/outputs/apk/debug/app-debug.apk"
TEST_APK="app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk"
mkdir -p "$REPORT_DIR" "$SCREENSHOT_DIR"

test -s "$APK"
test -s "$TEST_APK"

adb wait-for-device
BOOTED="$(adb shell getprop sys.boot_completed | tr -d '\r')"
if [ "$BOOTED" != "1" ]; then
  echo "Emulator is connected but Android has not completed booting (sys.boot_completed=$BOOTED)."
  exit 1
fi
PAGE_SIZE="$(adb shell getconf PAGE_SIZE | tr -d '\r')"
if [ "$PAGE_SIZE" != "16384" ]; then
  echo "::error::Expected a 16 KB Android emulator page size, got '$PAGE_SIZE'."
  exit 1
fi
echo "Verified Android emulator page size: $PAGE_SIZE bytes."
adb shell settings put global package_verifier_enable 0 || true

echo "Installing app APK with non-streaming ADB..."
timeout 20m adb install --no-streaming -r "$APK"
echo "Installing instrumentation APK..."
timeout 10m adb install --no-streaming -r "$TEST_APK"

TEST_PACKAGE="com.mangalocalrunnerplus.test"
echo "Instrumentation package: $TEST_PACKAGE"

# Capture the clean installed-app UI before the ZIP/runtime instrumentation
# suite exercises services and background processes on the emulator.
echo "Launching NovaRun to capture its emulator UI..."
adb shell am force-stop com.mangalocalrunnerplus
LAUNCH_OUTPUT="$(adb shell am start -W -n com.mangalocalrunnerplus/.MainActivity 2>&1)"
printf '%s\n' "$LAUNCH_OUTPUT"
if ! printf '%s\n' "$LAUNCH_OUTPUT" | grep -q 'Status: ok'; then
  echo "::error::NovaRun MainActivity did not launch successfully; screenshot was not captured."
  exit 1
fi
sleep 3
FOREGROUND_ACTIVITY="$(adb shell dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' || true)"
printf '%s\n' "$FOREGROUND_ACTIVITY"
if ! printf '%s\n' "$FOREGROUND_ACTIVITY" | grep -q 'com.mangalocalrunnerplus/.MainActivity'; then
  echo "::error::NovaRun MainActivity is not the resumed emulator Activity; refusing to publish a misleading screenshot."
  exit 1
fi
DEVICE_SCREENSHOT="/sdcard/novarun-home.png"
SCREENSHOT="$SCREENSHOT_DIR/novarun-home.png"
adb shell screencap -p "$DEVICE_SCREENSHOT"
adb pull "$DEVICE_SCREENSHOT" "$SCREENSHOT"
adb shell rm -f "$DEVICE_SCREENSHOT"
test -s "$SCREENSHOT"
PNG_SIGNATURE="$(od -An -tx1 -N8 "$SCREENSHOT" | tr -d ' \n')"
if [ "$PNG_SIGNATURE" != "89504e470d0a1a0a" ]; then
  echo "::error::Captured emulator screenshot is not a valid PNG."
  exit 1
fi
echo "Captured NovaRun emulator screenshot: $SCREENSHOT ($(wc -c < "$SCREENSHOT") bytes)."

set +e
adb shell am instrument -w -r "$TEST_PACKAGE/androidx.test.runner.AndroidJUnitRunner" > "$REPORT_DIR/instrumentation.txt" 2>&1
TEST_EXIT=$?
set -e
cat "$REPORT_DIR/instrumentation.txt"
adb logcat -d -t 5000 > "$REPORT_DIR/logcat.txt" || true

# Preserve Android's structured crash/exit diagnostics before failing the job.
# These reports distinguish Java exceptions, native tombstones and OS kills;
# the ordinary logcat ring buffer may contain only the abbreviated backtrace.
adb shell dumpsys activity exit-info com.mangalocalrunnerplus 2>&1 \
  | tail -c 1048576 > "$REPORT_DIR/process-exit-info.txt" || true
adb shell dumpsys dropbox --print data_app_native_crash 2>&1 \
  | tail -c 2097152 > "$REPORT_DIR/native-crashes.txt" || true
adb shell dumpsys dropbox --print SYSTEM_TOMBSTONE_PROTO_WITH_HEADERS 2>&1 \
  | tail -c 2097152 > "$REPORT_DIR/system-tombstones.txt" || true

if [ "$TEST_EXIT" -ne 0 ] || ! grep -Eq 'OK.*[0-9]+ tests?' "$REPORT_DIR/instrumentation.txt" || grep -Eq 'FAILURES!!!|INSTRUMENTATION_FAILED|shortMsg=' "$REPORT_DIR/instrumentation.txt"; then
  echo "Android instrumentation tests did not pass."
  exit 1
fi

echo "All NovaRun ZIP runtime instrumentation tests passed."
