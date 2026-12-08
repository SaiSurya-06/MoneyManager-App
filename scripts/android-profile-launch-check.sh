#!/usr/bin/env bash
set -euo pipefail

evidence=build/android-launch-smoke
mkdir -p "$evidence"
apk=build/app/outputs/flutter-apk/app-profile.apk
package=com.example.money_manager.profile
adb install -r "$apk"
adb logcat -c
adb shell am force-stop "$package" || true
adb shell am start -W -n "$package/com.example.money_manager.MainActivity" \
  > "$evidence/start.txt" 2>&1 || true
cat "$evidence/start.txt"

# Observe the actual startup milestones. Polling stops at the first rasterized
# frame; it does not add an arbitrary delay before checking the screen.
seen=false
for _ in $(seq 1 45); do
  adb logcat -d -v time > "$evidence/logcat.txt"
  if grep -Fq '[MoneyManagerStartup] first_frame_rasterized' "$evidence/logcat.txt"; then
    seen=true
    break
  fi
  if grep -Eq 'FATAL EXCEPTION|E/flutter.*(Unhandled Exception|Error)|Fatal signal' "$evidence/logcat.txt"; then
    break
  fi
  sleep 1
done
adb shell screencap -p /sdcard/money-manager-launch.png
adb pull /sdcard/money-manager-launch.png "$evidence/screen.png"
if adb shell uiautomator dump /sdcard/money-manager-ui.xml > "$evidence/ui-dump.txt" 2>&1; then
  adb pull /sdcard/money-manager-ui.xml "$evidence/ui.xml" || true
fi
if [[ "$seen" != true ]]; then
  echo 'Flutter did not rasterize its first frame by the launch deadline' >&2
  exit 1
fi
if [[ ! -f "$evidence/ui.xml" ]]; then
  echo 'UI hierarchy unavailable; launch result is inconclusive' >&2
  exit 1
fi
for marker in activity_on_create engine_plugins_registered flutter_binding_ready run_app_returned first_framework_frame first_frame_rasterized; do
  if ! grep -Fq "$marker" "$evidence/logcat.txt"; then
    echo "Missing startup marker: $marker" >&2
    exit 1
  fi
done
if [[ -f "$evidence/ui.xml" ]] && grep -Eiq 'isn.t responding|close app' "$evidence/ui.xml"; then
  echo 'Android system dialog obscured the app' >&2
  exit 1
fi
if grep -En 'FATAL EXCEPTION|E/flutter.*(Unhandled Exception|Error)|Fatal signal' "$evidence/logcat.txt"; then
  echo 'Android or Flutter reported a fatal startup error' >&2
  exit 1
fi
python3 -m pip install --quiet Pillow
python3 - "$evidence/screen.png" <<'PY'
import sys
from PIL import Image
image = Image.open(sys.argv[1]).convert('RGB')
width, height = image.size
image = image.crop((width // 10, height // 10, width * 9 // 10, height * 9 // 10))
colors = image.resize((160, 320)).getdata()
visible = sum(max(rgb) > 35 for rgb in colors)
ratio = visible / (160 * 320)
print(f'Visible central screen pixels: {ratio:.1%}')
if ratio < 0.01:
    raise SystemExit('Launch screenshot appears black')
PY
