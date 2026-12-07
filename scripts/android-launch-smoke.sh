#!/usr/bin/env bash
set -euo pipefail

evidence=build/android-launch-smoke
mkdir -p "$evidence"
apk=build/app/outputs/flutter-apk/app-profile.apk
package=com.example.money_manager.profile
adb install -r "$apk"
adb logcat -c
adb shell am start -W -n "$package/com.example.money_manager.MainActivity" | tee "$evidence/start.txt"
if grep -Eq '^Status: timeout|^LaunchState: UNKNOWN' "$evidence/start.txt"; then
  echo 'Android did not complete the app launch' >&2
  exit 1
fi
sleep 20
adb logcat -d -v time > "$evidence/logcat.txt"
adb shell screencap -p /sdcard/money-manager-launch.png
adb pull /sdcard/money-manager-launch.png "$evidence/screen.png"
adb shell uiautomator dump /sdcard/money-manager-ui.xml >/dev/null
adb pull /sdcard/money-manager-ui.xml "$evidence/ui.xml"
if grep -Eiq 'isn.t responding|close app' "$evidence/ui.xml"; then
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
