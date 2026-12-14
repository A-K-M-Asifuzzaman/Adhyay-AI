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

## The release APK (D-03)

`Adhyay-Workspace/demo-evidence-2026-12-15/apk/` holds the build, its `BUILD-MANIFEST.md` and `SHA256SUMS`:
- a release-mode arm64-v8a build signed with the **debug key** (a TEST build, not team-signed), 25.5 MB, package `bd.adhyay.adhyay.academicdemo`, minSdk 24, targetSdk 36;
- the D-02 debug build, kept as the fallback.

```sh
adb install -r adhyay-academic-demo-arm64-release-TESTSIGNED-<commit>.apk   # see BUILD-MANIFEST.md for the current one
adb reverse tcp:8303 tcp:8303 && adb reverse tcp:9099 tcp:9099
```

**Network security** (`network_academic_demo`): HTTPS everywhere, with system certificate authorities only. Cleartext is allowed **only** to `127.0.0.1` and `localhost` on the phone, where `adb reverse` tunnels to the Mac. Nothing on any network is reachable in cleartext.

**Team-signed build** (owner only; it reads the signing password from the Keychain itself):
`ADHYAY_APK_API_PORT=8303 ADHYAY_APK_AUTH_PORT=9099 ADHYAY_APK_AUTH_PROJECT=demo-adhyay-local ADHYAY_APK_TURN_TIMEOUT=40 scripts/release/build-academic-demo.sh`, run in a worktree that holds `android/key.properties`. Run it on a checkout of this branch: the script's turn-timeout setting arrived in D-03.

## Nothing Phone (3a) Pro over USB

### Static compatibility (checked from the APK, not on the phone)
- The phone's SoC is arm64, and the APK is arm64-v8a.
- The phone ships with Android 15 (API 35) and Nothing OS, according to its specification; check Settings → About phone. The APK needs Android 7.0 (API 24) or later.
- **Not yet verified on the physical phone.** Record actual results in the checklist (`Adhyay-AI-Final-Delivery/apk/PHYSICAL-TEST-NOTHING-PHONE-3A-PRO.md`).

### Procedure
1. On the phone, open Settings → About phone and tap **Build number** seven times to enable developer options.
2. Settings → System → Developer options → **USB debugging** on.
3. Connect a USB-C **data** cable directly to the Mac (not a hub). Accept "Allow USB debugging?" for this computer.
4. On the Mac:
   ```sh
   export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools; A=$ANDROID_HOME/platform-tools/adb
   $A devices -l                                   # the phone is listed as "device"
   $A -s <serial> install -r <release APK>
   $A -s <serial> reverse tcp:8303 tcp:8303         # demo API
   $A -s <serial> reverse tcp:9099 tcp:9099         # Firebase Auth Emulator
   $A -s <serial> reverse --list                    # both must be listed
   ```
5. Open "Adhyay Academic Demo", create a throwaway account and follow the runbook journey.

**Ports:** 8303 (API) and 9099 (Auth Emulator) are the only two. Qdrant, PostgreSQL and every other service stay on the Mac and are never reached by the phone.

**Why USB:** the phone talks only to its own `127.0.0.1`, and `adb reverse` carries that traffic over the authorized USB connection. The Mac's services keep listening on `127.0.0.1` only. Do **not** bind them to `0.0.0.0` or a Wi-Fi address, put them on a public network, or open a tunnel for the phone.

**Without a cable:** Android 11+ Wireless debugging (`adb pair`, then `adb connect`) also carries `adb reverse`. It works only on a private network the presenter controls, and it pairs with a code shown on the phone. The services still stay on the Mac's loopback. Turn Wireless debugging off after the demo.
