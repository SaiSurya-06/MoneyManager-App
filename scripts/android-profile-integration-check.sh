#!/usr/bin/env bash
set -uo pipefail

evidence=build/android-profile-integration
mkdir -p "$evidence"
adb logcat -c
flutter test integration_test/profile_auth_android_test.dart -d emulator-5554 \
  --dart-define=INTERNAL_INDEPENDENT_PROFILES=true --reporter expanded \
  > "$evidence/test-result.txt" 2>&1
test_status=$?
cat "$evidence/test-result.txt"
adb logcat -d -v time > "$evidence/logcat.txt" || true
adb shell screencap -p /sdcard/profile-integration.png >/dev/null 2>&1 || true
adb pull /sdcard/profile-integration.png "$evidence/screen.png" >/dev/null 2>&1 || true
if grep -Eq 'FATAL EXCEPTION|ANR in com.example.money_manager.debug|Fatal signal.*money_manager|E/flutter.*(Unhandled Exception|Error)' "$evidence/logcat.txt"; then
  echo 'Application crash or ANR detected' | tee "$evidence/classification.txt" >&2
  exit 1
fi
if grep -Eq 'ANR in com.android\.|ANR in system_server' "$evidence/logcat.txt"; then
  echo 'Emulator Android system ANR: infrastructure result inconclusive' | tee "$evidence/classification.txt" >&2
  exit 1
fi
if (( test_status != 0 )); then
  echo 'Android integration test failed' | tee "$evidence/classification.txt" >&2
  exit "$test_status"
fi
echo 'Android integration test passed' | tee "$evidence/classification.txt"
