# Android emulator setup for the demonstration (D-02)

Do this on the presentation Mac (Apple silicon). Close the iOS Simulator first: running both exhausts memory.

## One-time setup

```sh
export ANDROID_SDK_ROOT=/opt/homebrew/share/android-commandlinetools ANDROID_HOME=$ANDROID_SDK_ROOT
export JAVA_HOME=/opt/homebrew/opt/openjdk@17   # sdkmanager and avdmanager refuse the default JDK 11
$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager "system-images;android-36;google_apis;arm64-v8a"   # 4.3 GB on disk
$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager create avd -n adhyay_demo_api36 \
  -k "system-images;android-36;google_apis;arm64-v8a" -d pixel_7
```

The AVD `adhyay_demo_api36` is already installed on this Mac: API 36 (Android 16), arm64, 2.5 GB RAM.

## Before the demo

```sh
nohup $ANDROID_HOME/emulator/emulator -avd adhyay_demo_api36 -no-audio -no-boot-anim \
  -gpu swiftshader_indirect -no-snapshot-save > /tmp/adhyay-emulator.log 2>&1 < /dev/null & disown
until [ "$($ANDROID_HOME/platform-tools/adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 3; done
$ANDROID_HOME/platform-tools/adb reverse tcp:8303 tcp:8303   # the demo API (DEMO-RUNBOOK.md)
$ANDROID_HOME/platform-tools/adb reverse tcp:9099 tcp:9099   # Firebase Auth Emulator
cd apps/mobile && flutter run -d emulator-5554 --dart-define=ADHYAY_DATA_SOURCE=api \
  --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8303 --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 \
  --dart-define=ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local --dart-define=ADHYAY_EDITION_ID=demo-original-2026
```

- **Boot:** a cold boot takes about 45 s.
- **Screen:** add `-no-window` to run headless; leave it out to show the phone screen.
- **Addresses:** `adb reverse` lets the app use `127.0.0.1` on the phone for the Mac's services.
- **Shut down:** `adb emu kill`.

## Checked on this emulator (D-02)

| Check | Result |
|---|---|
| Debug build and install | 213.6 MB debug APK, installed and launched |
| Existing on-device journey (`integration_test/backend_journey_test.dart`) | 12/12 steps pass. It covers sign-up, the reader, the AI Teacher and citation, offline mode, the backend restart with Try again, the second learner and password reset |
| NCTB journey (`integration_test/d02_nctb_journey_test.dart`) | Pass. It covers the NCTB catalogue, adding the book (real download and SHA-256 match), the Chapter Fourteen reader and PDF page, the AI Teacher, a citation and back, Guide Me hint and reveal, History and reopen, Bangla screens, NCTB pilot practice with results and evidence, progress, and learner isolation |
| System Back on a tab root | **Fixed.** With API 36's predictive back, Back closed the app on a tab root. The manifest now sets `android:enableOnBackInvokedCallback="false"`, so Back reaches Flutter and returns to Home |
| Sign-in after an app restart | Kept |
| Keyboard over the composer and the sign-in form | No overlap seen |
| Layout overflow (`RenderFlex overflowed`) in the logs | None in any run |
| Bangla text | Renders on Home and the AI Teacher |

The emulator uses a software GPU, so its frame timings are not representative.
