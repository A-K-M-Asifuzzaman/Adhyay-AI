# Android release build and artifacts (Phase B4)

This supersedes the Android part of [`docs/phase-b2/RELEASE-BUILD.md`](../phase-b2/RELEASE-BUILD.md).

## What exists now (rebuilt 2026-11-28 in B4-R1 with the corrected Home wording, verified on the Android 16 emulator)

| Artifact | Mode | Signed by | Talks to | Verified |
|---|---|---|---|---|
| `adhyay-1.0.0+2-release-TEST-debug-signed.apk` (60.4 MB) | **release** (AOT, R8, tree-shaken) | **Android Debug key**, so it is a TEST build | Nothing: uses the bundled self-authored demo book (default `ADHYAY_DATA_SOURCE=demo`); no sign-in | Installs and launches; Home, Learn and the demo teacher render; no crash in logcat |
| `adhyay-1.0.0+2-profile-DEMO-local-backend-debug-signed.apk` (107.1 MB) | **profile** (AOT; release-like performance; plain HTTP allowed) | **Android Debug key**, so it is a DEMO build | Local FastAPI at `127.0.0.1:8000` and the Auth Emulator at `:9099`, through `adb reverse` | Installs, launches, shows the development sign-in notice; the full journeys pass on the same configuration (see the completion report) |

**Location:** `/Volumes/ssd(mac)2/Adhyay-Workspace/apk-artifacts/`, outside the repository, with `SHA256SUMS.txt`. The B4 builds with the old Home wording are kept in `superseded-22fdf2e/`. APKs are not committed. Owner signing procedure: [`APK-SIGNING.md`](APK-SIGNING.md).

**SHA-256:**

```
fe3230683db1a741ff0a8bb301fcf81ead08438225c3c724fbf365b38918becd  adhyay-1.0.0+2-release-TEST-debug-signed.apk
2394d0b9de2bd6cb33b43af7824ec68ac1024087fd30016f9285237e36378d75  adhyay-1.0.0+2-profile-DEMO-local-backend-debug-signed.apk
```

**`apksigner verify --print-certs` reports for both:** `CN=Android Debug, O=Android, C=US`.

**Neither is production-signed or Play-Store-ready. Do not describe either as a signed release APK.**

| Package property | Value |
|---|---|
| Package | `bd.adhyay.adhyay` |
| Version | `versionCode 2`, `versionName 1.0.0` |
| SDK | target 36, min from Flutter defaults |
| Label | Adhyay |
| Icon | Jamdani `অ` (`apps/mobile/tool/brand/make_icons.py`) |
| Permissions | `INTERNET`, `ACCESS_NETWORK_STATE` (added by a plugin), plus Firebase's GSF read. No `CAMERA`: `image_picker` uses the system camera intent |

## Signing guard (new in B4)

`apps/mobile/android/app/build.gradle.kts`:

- **With `android/key.properties`**: release builds are signed with the owner's key.
- **Without it**: `flutter build apk --release` **fails**, with:

  > No release key: create android/key.properties … or pass -PadhyayTestSigning=true for a debug-signed TEST build.

  Before B4, Flutter silently produced an *unsigned* `app-release.apk` that does not verify or install.
- **`-PadhyayTestSigning=true`**: an explicit, debug-signed TEST build.

`key.properties`, `*.jks` and `*.keystore` are git-ignored (`apps/mobile/android/.gitignore`).

## Owner actions for a real signed release (course §2.8)

1. **Create the upload key** yourself, outside the repository. Never commit it; back it up in a password manager.

   ```sh
   keytool -genkeypair -v -keystore ~/keys/adhyay-upload.jks -alias adhyay \
     -keyalg RSA -keysize 4096 -validity 10000
   ```

2. **Create `apps/mobile/android/key.properties`:**

   ```
   storePassword=<…>
   keyPassword=<…>
   keyAlias=adhyay
   storeFile=/Users/<you>/keys/adhyay-upload.jks
   ```

3. **Choose what the signed APK should do:**

   **(a) Standalone demonstration (no server):**

   ```sh
   cd apps/mobile && flutter build apk --release
   ```

   This is the same as the TEST build above, but signed with your key. It shows the bundled self-authored book and demo teacher. There is no sign-in, because release builds ignore the Auth Emulator.

   **(b) Full app:** first needs a production Firebase project (Android app `bd.adhyay.adhyay`, email/password enabled) and an HTTPS deployment of the API. Neither is authorised in this phase. Then:

   ```sh
   flutter build apk --release --dart-define=ADHYAY_DATA_SOURCE=api \
     --dart-define=ADHYAY_API_BASE_URL=https://<api> --dart-define=ADHYAY_EDITION_ID=demo-original-2026 \
     --dart-define=ADHYAY_FIREBASE_PROJECT_ID=<project>
   ```

   **Code work is also required.** Today `FirebaseAuthGateway.start()` supports only the emulator, so production Firebase options must be wired first. This is a Phase C item.

4. **Verify:**
   - `apksigner verify --print-certs app-release.apk` must show **your** certificate, not Android Debug;
   - install on a clean device and run the demo script.

5. **Play Store listing assets** (§2.8) are in `docs/design/store/`:
   - `icon-1024.png` and `icon-512.png`;
   - `feature-graphic-1024x500.png`;
   - screenshots in `docs/screenshots/android/` (at least 3).

   The listing text and a privacy-policy URL are still owner tasks.

## Demo on an emulator (what was tested)

```sh
A=<android-sdk>; $A/platform-tools/adb install -r adhyay-1.0.0+2-profile-DEMO-local-backend-debug-signed.apk
$A/platform-tools/adb reverse tcp:8000 tcp:8000   # API (use tcp:8000 tcp:8001 if your API runs on 8001)
$A/platform-tools/adb reverse tcp:9099 tcp:9099   # Firebase Auth Emulator
$A/platform-tools/adb shell am start -n bd.adhyay.adhyay/.MainActivity
```

A physical Android phone works the same way over USB with `adb reverse`. **This was not tested on a physical phone.**
