#!/usr/bin/env bash
# Runs the on-device shell journey on a booted iOS simulator and saves a real simulator
# screenshot each time the test prints ADHYAY_SHOT:<name>.
# Usage: tool/capture_screenshots.sh <simulator-udid> [output-dir] [integration-test-file]
set -euo pipefail
sim="${1:?simulator UDID required (xcrun simctl list devices booted)}"
out="${2:-build/screenshots}"
test_file="${3:-integration_test/shell_journey_test.dart}"
mkdir -p "$out"
cd "$(dirname "$0")/.."

xcrun simctl status_bar "$sim" override --time 9:41 --batteryLevel 100 \
  --batteryState charged --cellularBars 4 --wifiBars 3 || true

flutter test "$test_file" -d "$sim" 2>&1 | while IFS= read -r line; do
  echo "$line"
  if [[ "$line" == *ADHYAY_SHOT:* ]]; then
    name="${line##*ADHYAY_SHOT:}"
    sleep 0.8
    xcrun simctl io "$sim" screenshot "$out/${name//[^a-z-]/}.png" >/dev/null
  fi
done
test "${PIPESTATUS[0]}" -eq 0
