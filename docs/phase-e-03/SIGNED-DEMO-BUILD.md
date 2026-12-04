# Phase E-03 signed academic-demo build

**Problem.** The normal release APK accepts only an HTTPS API and ignores the Firebase Auth Emulator, so it cannot reach the local instructor demo. The demo therefore used a debug APK, which is not a signed release.

**Solution.** An explicitly separate **academic-demo** release build, chosen by one switch that both Dart and Gradle read:

```
--dart-define=ADHYAY_BUILD=academic-demo
```

Commit `2f793bd`. The normal release is unchanged, apart from now stating its HTTPS-only policy explicitly.

## What differs, and what does not

| | Normal release | Academic-demo release |
|---|---|---|
| Application ID / label / version | `bd.adhyay.adhyay` / "Adhyay" / `1.0.0` | `bd.adhyay.adhyay.academicdemo` / "Adhyay Academic Demo" / `1.0.0-academic-demo`. It installs beside the normal app and can never be mistaken for it |
| Network policy | `res/xml/network_production.xml`: no cleartext anywhere, system CAs only | `network_academic_demo.xml`: no cleartext, system CAs only, **except** cleartext to `127.0.0.1` and `localhost`, the device's own loopback where `adb reverse` tunnels the demo API and the Auth Emulator. Nothing on any network is reachable in cleartext, and certificate validation is never relaxed |
| API origin (Dart) | HTTPS only | HTTPS, or plain HTTP to loopback only (`resolveApiBaseUrl`) |
| Auth Emulator (Dart) | Never in release | Only `demo-` projects on a loopback host (`resolveAuthEmulator`), reached through `adb reverse` (no 10.0.2.2 host mapping) |
| Test-auth notice | — | Sign-in shows "Development sign-in through the local Firebase Auth Emulator… throwaway test accounts" |
| Signing | Team key (`android/key.properties`) | The same team key. The build guard refuses a release without it unless `-PadhyayTestSigning=true` is given, and that produces a TEST build |
| Secrets in the APK | None | None. The OpenAI key is server-only; the emulator placeholder is not a key |
| Debug builds | Unchanged (`network_debug.xml`, the same as the old `usesCleartextTraffic`) | — |

**Why not local HTTPS.** A trusted local HTTPS endpoint would need a certificate authority that the phone trusts:

- either a user-installed CA plus a network policy that trusts user CAs;
- or a CA pinned inside the APK.

Both widen what the app trusts, for every host. Loopback-only cleartext through `adb reverse` keeps all traffic on the USB or emulator bridge, and changes no certificate trust. The demo backend listens on `127.0.0.1` only, so nothing on the LAN can reach it.

## Verified on the actual release artefact (4 Dec 2026)

Both APKs were built in release mode and signed with the **debug key** through the explicit TEST flag, because no team key exists. Their SHA-256s:

- academic-demo: `db35b35b…ce303`;
- normal release: `64100417…bf62`.

| Check | Result |
|---|---|
| `aapt2` identity: package, label, version, network policy resource | As in the table above, for both APKs |
| Academic-demo on the Android 16 emulator, rehearsal stack (API 8036, Auth 9219) via `adb reverse` | Test-auth notice shown; synthetic account signed in; catalogue, reader, original PDF page, AI Teacher answer and refusal, cited page, practice, result, progress, profile, dark mode and the offline error all worked (`docs/screenshots/e03-android-academic-demo/`) |
| The **normal** release, built with the same loopback API and emulator settings | Refused: "Sign-in isn't set up in this build", and no request reached the API (the request count was unchanged) |
| Defect found and fixed during the test | FlutterFire maps `127.0.0.1` to `10.0.2.2` on Android, which the loopback-only policy (correctly) blocked. The academic-demo build now disables that mapping and uses `adb reverse` |
| Unit tests | `test/core/build_profile_test.dart` (5): a normal release rejects plain HTTP, LAN hosts, look-alike hosts and the emulator; the academic-demo build accepts loopback only |
| Secrets | `scripts/release/verify-apk.sh`: no API key strings in either APK |

## Owner action: build and sign it (the team key holder)

1. Create the upload key and `apps/mobile/android/key.properties` as in `docs/release/signing.md` §1–2. Keep the key outside Git and keep a backup. **Claude did not create or touch any signing credential.**
2. Build for the instructor demo:

   ```sh
   cd apps/mobile
   flutter build apk --release \
     --dart-define=ADHYAY_BUILD=academic-demo \
     --dart-define=ADHYAY_DATA_SOURCE=api \
     --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8016 \
     --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9199 \
     --dart-define=ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-instructor \
     --dart-define=ADHYAY_EDITION_ID=demo-original-2026
   cp build/app/outputs/flutter-apk/app-release.apk adhyay-v1.0.0-academic-demo-signed.apk
   ```

3. Verify the APK. It must exit 0 and show **your** certificate:

   ```sh
   scripts/release/verify-apk.sh adhyay-v1.0.0-academic-demo-signed.apk academic-demo
   ```

4. Install it and tunnel the ports:

   ```sh
   adb -s <device> reverse tcp:8016 tcp:8016
   adb -s <device> reverse tcp:9199 tcp:9199
   adb -s <device> install adhyay-v1.0.0-academic-demo-signed.apk
   ```

5. Smoke-test: sign in with a demo account, open the book, ask a question, open a cited page.
6. Publish the APK with its `.sha256` line and certificate fingerprint. Never describe a `CN=Android Debug` build as team-signed.

The pinned instructor APK (`Adhyay-AI-Instructor-Demo/builds/Adhyay-demo-debug.apk`) is unchanged and remains the fallback.

## Final release: the team-signed artefact (4 Dec 2026)

**Key creation.** The owner created the key in their own Terminal with `scripts/release/create-academic-signing-key.sh` (commit `16ad602`):

- keystore at `~/Library/Application Support/Adhyay/signing/adhyay-academic-upload.p12`, owner-only;
- password in the macOS Keychain;
- `key.properties` holding only the path and alias (git-ignored).

**A disclosed exposure.** The password itself was afterwards typed into the assistant chat by mistake. The owner chose to keep the key; it had signed nothing yet. The password is not written anywhere in the repository or its documents. Treat the transcript as sensitive, and keep the keystore file private.

| Item | Value |
|---|---|
| Built with | `scripts/release/build-academic-demo.sh` (password from the Keychain for one build; Gradle daemons stopped afterwards and checked) |
| File | `Adhyay-AI-Final-Delivery/apk/adhyay-v1.0.0-2-academic-demo-api8016-signed.apk` (outside the repository) |
| SHA-256 | `8d2a0ebc9b418c01d5e118239de85f4e8392636405e0ab260fc997d58202f426` |
| Identity | `bd.adhyay.adhyay.academicdemo`, "Adhyay Academic Demo", `1.0.0-academic-demo`, network policy `network_academic_demo` |
| Signer | `CN=Asif Zaman, O=East Delta University, C=BD` (team key; not the debug key) |
| Secrets | No API key strings (`verify-apk.sh`) |
| Targets | API `127.0.0.1:8016` and Auth Emulator `127.0.0.1:9199` (project `demo-adhyay-instructor`) through `adb reverse` |

**Device verification of the exact artefact.** The APK pulled back from the Android 16 emulator matched the file byte for byte.

- **Backend.** To avoid writing test data into the instructor demo, the device's ports 8016 and 9199 were tunnelled to a disposable rehearsal stack running under the same Firebase project name.
- **Verified:**
  - sign-in (test-auth notice shown);
  - library and class selection;
  - book and reader;
  - original PDF page;
  - AI Teacher answer (labelled as a prepared demonstration answer);
  - practice on the Water changes book;
  - server grading (`/v1/attempts/{id}/submit` returned 200; result 2 of 6);
  - profile;
  - sign-out, which returned to Sign in.
- **Screens:** `Adhyay-AI-Final-Delivery/evidence/signed-apk-journey/`.

During the run, the external SSD disconnected (see `DEMO-STABILITY-REPORT.md`, final section). The rehearsal stack was restarted and the practice and grading steps were repeated; a stale sign-in token was correctly rejected with 401 until the account signed out and back in.
