#!/usr/bin/env bash
# Runs an on-device journey and saves a real device screenshot each time the test prints
# ADHYAY_SHOT:<name>. Works with a booted iOS simulator (UDID) or an Android device
# (`emulator-5554`, via adb).
#
# Backend journeys may also print ADHYAY_BACKEND:stop / ADHYAY_BACKEND:start; the script
# then runs $ADHYAY_BACKEND_STOP / $ADHYAY_BACKEND_START (local development only).
#
# Usage: tool/capture_screenshots.sh <device> [output-dir] [integration-test-file] [flutter test args…]
set -euo pipefail
device="${1:?device id required (xcrun simctl list devices booted / adb devices)}"
out="${2:-build/screenshots}"
test_file="${3:-integration_test/shell_journey_test.dart}"
shift $(( $# < 3 ? $# : 3 ))
mkdir -p "$out"
cd "$(dirname "$0")/.."

android=false
[[ "$device" == emulator-* || "$device" != *-*-*-*-* ]] && android=true
if ! $android; then
  xcrun simctl status_bar "$device" override --time 9:41 --batteryLevel 100 \
    --batteryState charged --cellularBars 4 --wifiBars 3 || true
fi

flutter test "$test_file" -d "$device" "$@" 2>&1 | while IFS= read -r line; do
  echo "$line"
  if [[ "$line" == *ADHYAY_SHOT:* ]]; then
    name="${line##*ADHYAY_SHOT:}"
    sleep 0.8
    if $android; then
      adb -s "$device" exec-out screencap -p > "$out/${name//[^a-z0-9-]/}.png"
    else
      xcrun simctl io "$device" screenshot "$out/${name//[^a-z0-9-]/}.png" >/dev/null
    fi
  elif [[ "$line" == *ADHYAY_BACKEND:stop* ]]; then
    eval "${ADHYAY_BACKEND_STOP:?}"
  elif [[ "$line" == *ADHYAY_BACKEND:start* ]]; then
    eval "${ADHYAY_BACKEND_START:?}"
  fi
done
test "${PIPESTATUS[0]}" -eq 0
