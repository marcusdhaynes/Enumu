#!/usr/bin/env bash
# Test harness only: ADB direct installs are not evidence of system consent or silent updates.
set -euo pipefail
pkg=$1; activity=$2
adb shell svc wifi disable
adb shell svc data disable
adb install fixtures/100.apk
adb shell am start -W -n "$pkg/$activity"
adb shell pidof "$pkg"
test "$(adb shell dumpsys package "$pkg" | sed -n 's/.*versionCode=\([0-9]*\).*/\1/p' | head -1)" = 100
first=$(adb shell dumpsys package "$pkg" | grep firstInstallTime | head -1)
test -n "$first"
adb shell "run-as $pkg sh -c 'mkdir -p files && printf somniel-local-fixture > files/retention-marker'"
adb install -r fixtures/101.apk
adb shell am start -W -n "$pkg/$activity"
adb shell pidof "$pkg"
test "$(adb shell dumpsys package "$pkg" | sed -n 's/.*versionCode=\([0-9]*\).*/\1/p' | head -1)" = 101
test "$(adb shell run-as "$pkg" cat files/retention-marker)" = somniel-local-fixture
test "$(adb shell dumpsys package "$pkg" | grep firstInstallTime | head -1)" = "$first"
echo "PASS: ADB fixture install + foreground launch + app-private marker and install timestamp across versions 100→101. No silent delivery was tested."
