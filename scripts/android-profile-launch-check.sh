#!/usr/bin/env bash
# Install the flagged profile APK on an Android emulator and verify a cold
# launch, a warm launch and a process restart. Evidence is written to the
# evidence directory for later inspection.
set -uo pipefail

apk="${1:-build/app/outputs/flutter-apk/app-profile.apk}"
package="${2:-com.example.money_manager.profile}"
evidence="${3:-build/android-launch-smoke}"
activity="${4:-com.example.money_manager.MainActivity}"

mkdir -p "$evidence"

fail() {
  echo "$*" >&2
  exit 1
}

[[ -f "$apk" ]] || fail "APK not found: $apk"

adb install -r "$apk" > "$evidence/install.txt" 2>&1 || {
  cat "$evidence/install.txt" >&2
  fail 'APK installation failed'
}

dump_evidence() {
  local suffix="$1"
  adb logcat -d -v time > "$evidence/logcat-$suffix.txt" || true
  adb shell screencap -p "/sdcard/launch-$suffix.png" >/dev/null 2>&1 || true
  adb pull "/sdcard/launch-$suffix.png" "$evidence/screen-$suffix.png" >/dev/null 2>&1 || true
  adb shell uiautomator dump "/sdcard/launch-$suffix.xml" > "$evidence/ui-dump-$suffix.txt" 2>&1 || true
  adb pull "/sdcard/launch-$suffix.xml" "$evidence/ui-$suffix.xml" >/dev/null 2>&1 || true
}

wait_for_first_frame() {
  local suffix="$1"
  local seen=false
  for _ in $(seq 1 60); do
    adb logcat -d -v time > "$evidence/logcat-$suffix.txt"
    if grep -Fq '[MoneyManagerStartup] first_frame_rasterized' "$evidence/logcat-$suffix.txt"; then
      seen=true
      break
    fi
    if grep -Eq 'FATAL EXCEPTION|E/flutter.*(Unhandled Exception|Error)|Fatal signal' "$evidence/logcat-$suffix.txt"; then
      break
    fi
    sleep 1
  done
  [[ "$seen" == true ]]
}

check_log() {
  local suffix="$1"
  local log="$evidence/logcat-$suffix.txt"
  [[ -f "$log" ]] || fail "Missing logcat for $suffix launch"
  if grep -Fq 'FATAL EXCEPTION' "$log" ||
    grep -Fq "ANR in $package" "$log" ||
    grep -Eq 'Fatal signal.*money_manager' "$log" ||
    grep -Eq 'E/flutter.*(Unhandled Exception|Error)' "$log"; then
    fail "Application crash or ANR during $suffix launch"
  fi
  if grep -Eq 'ANR in com\.android\.|ANR in system_server' "$log"; then
    fail "Emulator Android system ANR during $suffix launch: infrastructure result inconclusive"
  fi
}

check_startup_markers() {
  local suffix="$1"
  local log="$evidence/logcat-$suffix.txt"
  for marker in activity_on_create engine_plugins_registered flutter_binding_ready run_app_returned first_framework_frame first_frame_rasterized; do
    grep -Fq "$marker" "$log" || fail "Missing startup marker during $suffix launch: $marker"
  done
}

check_ui() {
  local suffix="$1"
  [[ -f "$evidence/ui-$suffix.xml" ]] ||
    fail "UI hierarchy unavailable for $suffix launch; result is inconclusive"
  if grep -Eiq 'isn.t responding|close app' "$evidence/ui-$suffix.xml"; then
    fail "Android system dialog obscured the app during $suffix launch"
  fi
}

start_app() {
  adb shell am start -W -n "$package/$activity"
}

# Cold launch: no process, empty log buffer.
adb logcat -c
adb shell am force-stop "$package" >/dev/null 2>&1 || true
start_app > "$evidence/start-cold.txt" 2>&1 || true
cat "$evidence/start-cold.txt"
wait_for_first_frame cold || {
  dump_evidence cold
  fail 'Cold launch did not rasterize its first frame'
}
dump_evidence cold
check_startup_markers cold
check_ui cold
check_log cold
echo 'Cold launch passed'

# Warm launch: process alive and backgrounded.
adb shell input keyevent KEYCODE_HOME >/dev/null 2>&1 || true
sleep 2
start_app > "$evidence/start-warm.txt" 2>&1 || true
cat "$evidence/start-warm.txt"
sleep 2
dump_evidence warm
check_ui warm
check_log warm
echo 'Warm launch passed'

# Restart: force-stop the process, then launch again with a fresh log buffer.
adb logcat -c
adb shell am force-stop "$package" >/dev/null 2>&1 || true
start_app > "$evidence/start-restart.txt" 2>&1 || true
cat "$evidence/start-restart.txt"
wait_for_first_frame restart || {
  dump_evidence restart
  fail 'Restart launch did not rasterize its first frame'
}
dump_evidence restart
check_startup_markers restart
check_ui restart
check_log restart
echo 'Restart launch passed'

cp "$evidence/logcat-cold.txt" "$evidence/logcat.txt" || true
cp "$evidence/screen-cold.png" "$evidence/screen.png" || true
cp "$evidence/ui-cold.xml" "$evidence/ui.xml" || true
cp "$evidence/start-cold.txt" "$evidence/start.txt" || true

python3 -m pip install --quiet Pillow
for suffix in cold warm restart; do
  screen="$evidence/screen-$suffix.png"
  [[ -f "$screen" ]] || fail "Missing screenshot for $suffix launch"
  python3 - "$screen" "$suffix" <<'PY' || exit 1
import sys
from PIL import Image

path, suffix = sys.argv[1], sys.argv[2]
image = Image.open(path).convert('RGB')
width, height = image.size
image = image.crop((width // 10, height // 10, width * 9 // 10, height * 9 // 10))
colors = image.resize((160, 320)).getdata()
visible = sum(max(rgb) > 35 for rgb in colors)
ratio = visible / (160 * 320)
print(f'{suffix}: visible central screen pixels {ratio:.1%}')
if ratio < 0.01:
    raise SystemExit(f'{suffix} launch screenshot appears black')
PY
done

echo 'Profile APK install, cold launch, warm launch and restart passed'
