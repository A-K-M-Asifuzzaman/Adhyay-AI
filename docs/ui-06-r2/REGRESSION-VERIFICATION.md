# Regression verification

## Security boundaries

Phase D-R2.3 keeps authorization with the server and scopes it to the account and exact revision. A pending practice authorization must still obscure old answers and questions when that scope is invalidated. The same requirements apply to Reader, citations, PDF, replayed tutor responses and app-switcher privacy. The documented freshness intervals, explicit rights-holder excerpts, download synchronization, withdrawal coordination and installation identity retain their existing authority.

[Source rights and attribution](../adr/0005-source-rights-and-attribution.md) · [Withdrawal coordination](../adr/0007-withdrawal-coordinator-and-answer-freshness.md) · [Installation trust and deadlines](../adr/0008-installation-bound-trust-and-access-deadlines.md)

| Invariant | Runnable evidence |
| --- | --- |
| Fresh access, deadlines and switcher privacy | Section and original-page exposure bounds, hanging request, inactive cover, no outgoing-account transition and native snapshot hooks. [Exposure and privacy tests](../../apps/mobile/test/security/exposure_and_privacy_test.dart) |
| Authorization isolation and transport | Account switches during token refresh and late requests, no-account refusal, safe redirect and request-origin handling. [Session tests](../../apps/mobile/test/security/auth_isolation_test.dart) · [Transport tests](../../apps/mobile/test/security/redirect_test.dart) |
| Rights-holder grants and exact revisions | Rights-denial policy, corrupt or missing cached copies, revision replacement, scoped withdrawal and invalidation during active download. [Rights matrix](../../apps/mobile/test/security/rights_matrix_test.dart) · [Withdrawal cases](../../apps/mobile/test/security/withdrawal_integrity_test.dart) |
| Installation-bound downloads and reconciliation | Restored foreign records, an absent or changed installation identity, a missing ledger, and atomic publication. [Installation tests](../../apps/mobile/test/security/restore_trust_test.dart) · [Publication tests](../../apps/mobile/test/security/publication_race_test.dart) |
| Practice replay and citation evidence | Pending or refused access obscures the previous answer, rationale and relevant original page. Revoked submission stays disabled and an accepted retry is graded once. [Practice UI tests](../../apps/mobile/test/features/aurora_arena_test.dart) · [Practice request tests](../../apps/mobile/test/features/practice_test.dart) |
| Excerpts and citation issuance | Backend suite covers explicit excerpt grants and source lineage. The authenticated journey also resolves a numbered citation and verifies the page-text match. [Backend test directory](../../services/api/tests) · [Native harness](../../apps/mobile/integration_test/aurora_motion_journey_test.dart) |

## Negative controls

- The current offline test, copied into the exact historical UI-05 source, reproduced both missing-file exceptions at inventory stat after atomic rename. The historical run exited 1 with two failures.
- The current catalogue overlay test, copied into exact UI-06 with its Riverpod 3.4.3 lock, reproduced the provider-scope assertion and exited 1. The production lock retains both Riverpod packages at 3.5.0 and the test remains in the repo.
- Independent security approval is outside the performance gate and remains pending.

[Riverpod resume correction](https://github.com/rrousselGit/riverpod/pull/4884) · [R1 catalogue analysis](../ui-06-r1/RIVERPOD-ASSERTION-ROOT-CAUSE.md)

## Backend and live checks

The full backend suite used a socket-only PostgreSQL database and exited 0 with 615 passed and four warnings. The four live opt-ins used their own seeded database and loopback API port. Rights refusal, session isolation, Tutor Stop and concurrent verified PDF download passed with exit 0. Pinned Ruff lint and formatter checks passed. The Flutter manifest and lock were unmodified from R1 and the backend lock check passed offline. These service checks never used the production database or a paid provider.

[Backend suite](evidence/backend-suite.log) · [Local opt-ins](evidence/local-live.log) · [Catalogue negative](evidence/catalogue-negative.log) · [Offline publication negatives](evidence/offline-negative.log)

## Automated verification

| Check | Observed result | Exit |
| --- | --- | ---: |
| Full Flutter suite | 657 passed, four live opt-ins skipped by default. [Log](evidence/full.log) | 0 |
| Golden comparisons | 189 passed with the tracked images. [Log](evidence/golden.log) | 0 |
| Focused security, design, reader, zoom and Practice | 291 passed. [Log](evidence/focused.log) | 0 |
| Standalone offline inventory, catalogue and PDF regressions | 13 passed, including both atomic publication tests, the former provider assertion and ten PDF checks. [Log](evidence/offline-catalogue-pdf-positive.log) | 0 |
| Practice and its goldens | 33 passed. [Log](evidence/practice.log) | 0 |
| Local authenticated opt-ins | Four passed in an independent fixture. [Log](evidence/local-live.log) | 0 |
| Backend | 615 passed, four warnings. [Log](evidence/backend-suite.log) | 0 |
| Flutter analyzer and Dart format | No findings. 146 files checked with zero changes. [Analyzer](evidence/analyze.log) · [Formatter](evidence/format.log) | 0 |
| Flutter and backend dependency locks | Flutter passed offline lock enforcement. Backend resolved 80 locked packages offline. [Flutter](evidence/lock.log) · [Backend](evidence/toolchain-backend.log) | 0 |
| Ruff 0.13.3 | Lint clean in `services contracts`. 94 files passed formatting. [Log](evidence/toolchain-backend.log) | 0 |
| iOS debug simulator build | Runner.app built. [Log](evidence/ios-build.log) | 0 |
| Android debug build | Debug APK built. Gradle reported Kotlin migration notices for existing plugins. [Log](evidence/apk-build.log) | 0 |

## App and test boundaries

The product code and backend are byte-for-byte the R1 Git versions. The tracked application change in this phase is an opt-in integration benchmark inside the existing native harness. The existing functional Practice tests retain the stable route across a permission change, one submission for duplicate activation, immediate removal of withdrawn material, and lost-response recovery with the same idempotency key. A fixed debug-simulator frame threshold is kept out of the widget suite because that would conflate test behavior with host timing.

The final fixed-order change is scoped to the benchmark mode and a fixture-only executable under the report. Analyzer and the 13 standalone regression checks ran at `6925331`. The ordinary native journey ran at `2c9d392`. The native mode and production code are identical at both revisions.

[Final harness analyzer](evidence/final-harness-analyze.log)

The accessibility inventory covers English and Bangla, narrow viewports and 200% text, 48 dp controls and labels, keyboard selection and focus, reduced motion, lightweight appearance, and semantics of questions, answers and results. Spoken TalkBack and VoiceOver remain open device checks.

[Practice UI and withdrawal](../../apps/mobile/test/features/aurora_arena_test.dart) · [Cross-app accessibility](../../apps/mobile/test/features/journey_accessibility_test.dart) · [Physical device scope](PHYSICAL-DEVICE-PROFILING.md)

## Native journey and PDF proof

The authenticated journey creates a synthetic learner, selects the verified demo edition, opens the Library and Reader, sends a tutor question and resolves the cited source page, completes Practice through a server grade and visits Academic Intelligence. It opens the original PDF, zooms to 150%, dispatches a pan, closes zoom and returns to the expected Reader section. It then uses the host OS to background and resume, waits for a usable Reader after the privacy cover clears, signs out, creates a second learner and checks for the absence of the first learner's question, sources and Practice history.

The native integration sends an actual pan gesture and verifies the Reader return. The deterministic PDF suite additionally checks observed canvas translation, stable authorized base-image identity during zoom ticks, pinpoint detail loading, 48 dp labelled controls and reduced motion. The focused rights and deadline suites check denied or withdrawn originals even when the local copy exists. Native OS rotation, hardware pinch latency and a manual app-switcher inspection remain outside these runs.

[PDF gesture tests](../../apps/mobile/test/features/f07_pdf_zoom_test.dart) · [App switcher and PDF exposure tests](../../apps/mobile/test/security/exposure_and_privacy_test.dart)

The iPhone 17 on iOS 26.5 completed the entire authenticated journey at the verified test source `2c9d392`. It exited 0 with zero framework errors, one observed partial tutor update, a genuine OS pause, verified Reader access after resume and second-learner isolation. The first launch attempt in the final check queue stopped before starting the test because the simulator had shut down between checks. Booting the verified audit instance resolved that precheck.

iOS original-page opening and zoom had a debug UI/raster p95 of 19.083/1.006 ms, with two over-budget frames out of 24. Pan and return had a UI/raster p95 of 16.847/0.994 ms, with one of 19 over budget. R1's two final iOS PDF opening and zoom observations were 20.57/1.29 ms and 26.69/1.64 ms, each with two over-budget frames. The same PDF optimization remains present, and this capture shows no directional regression in the combined open and zoom stage. A single recording-enabled observation does not establish a zoom-only hardware speedup.

[iOS checkpoints](evidence/emulators/ios-checkpoints.log) · [iOS timings](evidence/emulators/ios-timings.json) · [Native 150% PDF](evidence/emulators/ios-pdf-zoom.png) · [Reader on resume](evidence/emulators/ios-reader-resume.png) · [Practice video](evidence/emulators/practice-ios.mp4)

The Android arm64 API 36 audit emulator completed the same authenticated checkpoints at 390 × 844 logical pixels, with SwiftShader. It exited 0 with zero framework errors and one partial tutor update. Launcher was the top activity after Home, Flutter logged the paused event, and the app returned to the authorized Reader and then isolated the second learner. Android reported `mInputShown=true` while the real soft keyboard covered the AI Teacher composer. Its debug PDF open and zoom UI/raster p95 was 21.359/2.558 ms, with two of 32 frames over budget. Pan and return measured 17.596/2.236 ms, with one of 19 over budget. These are specific to the Android emulator.

[Android checkpoints](evidence/emulators/android-checkpoints.log) · [Android timings](evidence/emulators/android-timings.json) · [Native keyboard](evidence/emulators/android-teacher-keyboard.png) · [Native 150% PDF](evidence/emulators/android-pdf-zoom.png) · [Server-graded result](evidence/emulators/android-practice-result.png) · [IME state](evidence/emulators/android-ime.log) · [Launcher state](evidence/emulators/android-launcher.log)
