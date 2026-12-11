#!/bin/zsh
# QA-01-R3 host driver for the authenticated native journey (aurora_motion_journey_test.dart).
# usage: run_native_journey.sh ios|android <device-id> <log> [api-port auth-port project]
# Runs on an ISOLATED simulator/emulator against a DISPOSABLE stack; refuses instructor ports.
# On "ADHYAY_UI06_REQUEST_BACKGROUND" it backgrounds the app for ~3 s and brings it back, as
# the UI-06/UI-07 capture runs did.
set -u
platform=$1 device=$2 log=$3 api=${4:-8036} auth=${5:-9219} project=${6:-demo-adhyay-r1test}
case " 8016 9199 " in *" $api "*|*" $auth "*) echo "refusing instructor ports"; exit 2;; esac
adb=/opt/homebrew/share/android-commandlinetools/platform-tools/adb
cd "${0:A:h}/../../../apps/mobile"
if [[ $platform == android ]]; then
  $adb -s "$device" reverse tcp:$api tcp:$api; $adb -s "$device" reverse tcp:$auth tcp:$auth
fi
flutter test integration_test/aurora_motion_journey_test.dart -d "$device" \
  --dart-define=ADHYAY_DATA_SOURCE=api --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:$api \
  --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:$auth --dart-define=ADHYAY_FIREBASE_PROJECT_ID=$project \
  --dart-define=ADHYAY_EDITION_ID=demo-original-2026 --dart-define=ADHYAY_UI06_NATIVE_LIFECYCLE=true \
  > "$log" 2>&1 &
run=$!
done_bg=0
while kill -0 $run 2>/dev/null; do
  if (( ! done_bg )) && grep -q "ADHYAY_UI06_REQUEST_BACKGROUND" "$log"; then
    done_bg=1; sleep 1
    if [[ $platform == ios ]]; then
      xcrun simctl launch "$device" com.apple.Preferences >/dev/null 2>&1; sleep 3
      xcrun simctl launch "$device" bd.adhyay.adhyay >/dev/null 2>&1
    else
      $adb -s "$device" shell input keyevent 3; sleep 3
      $adb -s "$device" shell am start -n bd.adhyay.adhyay/.MainActivity >/dev/null 2>&1
    fi
    echo "HOST: backgrounded and resumed $(date +%T)" >> "$log.host"  # separate file: the test owns $log
  fi
  sleep 0.5
done
wait $run; code=$?
echo "exit=$code" >> "$log"
exit $code
