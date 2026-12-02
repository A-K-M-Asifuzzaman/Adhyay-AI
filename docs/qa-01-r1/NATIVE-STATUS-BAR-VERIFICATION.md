# Native status-bar verification (L08)

## Isolation

| Platform | Device | Notes |
|---|---|---|
| iOS | iPhone 17 Simulator, iOS 26.5 (`198AB959…`) | The instructor uses "Adhyay UI-06 Audit Phone". Its keychain was reset to clear a stale QA session, as UI-07 did. |
| Android | Disposable AVD `qa01r1_isolated` on `emulator-5590` | A skinless copy of `Pixel_3a_XL`'s configuration on the installed android-36 image. The instructor's `Adhyay_UI06_Audit` stays on 5580. |

**Backend:** the rehearsal stack (API 8036, Auth 9219, project `demo-adhyay-r1test`, database `adhyay_qa01r1_demo`). `adb reverse` was applied to 5590 only.

**Probe:** `apps/mobile/integration_test/status_bar_probe_test.dart`. It walks the real app, prints the style Flutter last requested at each step, and a host script takes a native screenshot about 1 s later. Text colour was measured on the iOS clock region; the method was validated on UI-07's own captures (it flags `ios-teacher-answer` and `ios-teacher-evidence` as dark). Android was checked by eye, because content under the transparent status bar confuses the measurement.

## Reproduction and root cause

| Run | Path | Requested by Flutter on dark screens | Native result |
|---|---|---|---|
| iOS, default path | Reader → ask → type → send → evidence → Home → Teacher | light icons | **Light text throughout.** Not reproduced: typing alone is not the trigger, which corrects the QA-01 hypothesis. |
| iOS, UI-07 path (reader set to **Warm paper** first) | as above | **dark icons from the first Teacher frame**, through keyboard, answer, evidence, **Home**, Teacher again | **Dark text on a dark background**, reproducing the UI-07 captures |
| iOS, Warm paper, then an explicit resend of the theme's style | — | light | Recovers |
| Android (code before the fix), Warm paper | as above | dark icons on the Teacher, keyboard, answer, evidence, Home, Teacher again | **Dark icons on a dark background** (`android-before-fix-warm-paper.jpg`) |

**Root cause:**
- The reader's app bar (`reader_screen.dart:140`) correctly requests dark icons over its light Warm-paper background.
- The Teacher, Home and the other shell screens have no app bar, and production declared no `AnnotatedRegion<SystemUiOverlayStyle>`.
- Flutter changes the status bar only when it finds an annotated style at the top of the screen, so after leaving the reader its request stayed in force on every dark screen.

The defect is in Flutter-level state, not a native divergence after typing. The earlier audit harness switched tabs without visiting the paper reader, which is why it saw correct requests.

## Correction

`apps/mobile/lib/app/app.dart`: the app root wraps the router output in `AnnotatedRegion<SystemUiOverlayStyle>`, using `appStatusBarStyle(Theme.of(context).brightness)` (light icons for the dark theme, dark icons for the light theme; status-bar fields only, so the navigation bar is untouched).

- **Not a global override:** an app bar's own region is found first, so the paper reader and any other screen that requests its own style still decide.
- **Untouched:** the design system and theme.

## Verification after the fix

| Step | iOS native | Android native |
|---|---|---|
| Reader on Warm paper | dark text (correct on paper) | dark icons (correct) |
| Teacher entered | light | light |
| Question field focused (keyboard up) | light | light |
| Typed | light | light |
| Sent; keyboard closed; answer shown | light | light |
| Evidence open | light | light |
| Home | light | light |
| Back to the Teacher | light | light |
| Theme switched to light | dark text (correct on light) | dark icons (correct) |
| Theme back to dark | light | light |
| Background (other app) and resume | light | light |

**Evidence:** `docs/qa-01-r1/evidence/status-bar/`:
- `ios-before-fix-warm-paper.jpg`, `ios-after-fix-warm-paper.jpg`, `ios-default-path.jpg`, with `*-measure.txt` text measurements;
- `android-before-fix-warm-paper.jpg`, `android-after-fix-warm-paper.jpg`;
- `*-requested.txt`: Flutter's requested style per step.

**Regression test:** `apps/mobile/test/app/status_bar_test.dart`, 3 tests:
- for iOS and Android, a Warm-paper reader followed by the dark Teacher, Home and Practice tabs gives light icons, while the paper reader keeps dark icons;
- the light theme gets dark icons on screens without an app bar.

All three **fail on the code before the fix** (verified) and pass after it. Other screens' contrast is preserved: every screen with its own app bar keeps its request, and the full widget and golden suites pass (final verification).

## Unconfirmed issues (QA-01 hypotheses)

| ID | Result |
|---|---|
| H4: question field hidden by the native keyboard | **Not reproduced on iOS:** the field stays above the keyboard with the typed text (`keyboard-android-ios.jpg`). **Android inconclusive:** a fresh-emulator system sheet ("Try out your stylus") covered the screen in the capture. The QA-01 widget harness already shows the field above a 300 dp inset. Remains a device check. |
| H1: startup retry with real plugins | Not exercised: it needs a fault injected after native Firebase initialisation on a device or simulator. Remains a hypothesis. |
| H2: Android 12 and older app-switcher snapshots | Not verifiable: only android-36 images are installed. Remains a device gate. |

None of these is claimed as physical-device verification.
