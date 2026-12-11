# Adhyay AI Phase UI-06 implementation report

**PHASE_UI_06_CHANGES_REQUIRED**

Aurora now shares motion roles and policy across production Flutter surfaces, the offline inventory race has a deterministic regression, and the PDF viewer limits transform updates to the viewer and its controls. The complete Flutter and backend suites pass. The authenticated native journey still records a Riverpod overlay-build assertion. On the exact iOS subject, stage diagnostics locate it in the catalogue selection checkpoint. The harness completed all functional checkpoints, including return from native PDF zoom, before failing on the retained framework error. Practice navigation and several other debug interaction samples also miss the frame-budget target.

## Repository and local commits

| Item | Value |
| --- | --- |
| Repository | `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish` |
| Subject branch | `feature/ui-06-aurora-motion-engine` |
| Parent branch | `feature/ui-05-aurora-learning-arena` |
| Exact base | `0cb0cad0cd23d1e01ec0d06446fcf48da0d76bc6` |
| Exact final source used for widget suites and iOS runtime | `d3e61f1f364fdbfc5714602b3ba3e4e44ca1534c` |
| Preserved ancestry | Security `1f13365` and UI-01 through UI-05 checkpoints `d83ed8d`, `7d4656c`, `0638ad3`, `c53c8bf`, `0cb0cad` |

The named checkout started clean. The parent ref stayed at the required base, the local no-reply identity was verified without exposing it, and GitHub visibility is private. The baseline was an archive in a temporary directory. The older checkout was outside the audit scope. The final evidence commit is documentation and measured artifacts only.

| Local commit | Scope |
| --- | --- |
| `e3fe342` | Repository-pinned Ruff formatting for asset/report tools |
| `74b9be7` | Offline inventory race fix and deterministic filesystem test |
| `607b95e` | Aurora policy, protected transitions, scoped PDF transform and regression harness |
| `d3e61f1` | Immediate account routes, sign-out regression and per-stage native diagnostics |

The production change inventory is `app/{app,router,shell}.dart`, `core/content/offline_library.dart`, `design/aurora/{aurora_content,aurora_glass,aurora_motion}.dart`, `features/home/presentation/atlas_map.dart`, `features/practice/presentation/{attempt_screen,practice_screen,result_screen}.dart`, `features/reader/presentation/{pdf_zoom_viewer,reader_appearance}.dart`, `features/tutor/presentation/teacher_screen.dart` and `shared/widgets/{adhyay_button,evidence_plate,states}.dart`, all below `apps/mobile/lib/`. Tests cover the native [journey](../../apps/mobile/integration_test/aurora_motion_journey_test.dart), shared motion, protected Reader, PDF rebuild behavior, Home settlement, account routing and the offline race. The exact inventory is available with `git diff --name-status 0cb0cad..HEAD`.

The isolated formatting commit touches `apps/mobile/tool/brand/make_icons.py`, `apps/mobile/tool/demo_content/build_demo_textbook.py`, `apps/mobile/tool/figma/export_design_package.py` and `docs/report/build_report.py`. All four Python ASTs, including type comments, matched their base versions. Backend architecture, contract and demo-book checks were rerun after the formatting commit.

## Validation results

| Check | Result | Exit |
| --- | --- | ---: |
| Flutter full suite from final source | 655 passed, four local live cases skipped here | 0 |
| Original golden comparisons | 189 passed, existing reference images unchanged | 0 |
| Focused security, design, reader, PDF and accessibility | 268 passed, overlaps full suite | 0 |
| Opt-in local live checks | Four passed for rights withdrawal, session isolation, Tutor Stop and concurrent verified PDF download | 0 |
| Backend full suite | 615 passed, four existing warnings, isolated PostgreSQL | 0 |
| Backend post-format subset | 60 passed, one existing warning | 0 |
| Flutter analyzer and Dart formatter | No analyzer issues and all 145 files formatted | 0 |
| Pinned Ruff 0.13.3 | Lint passed and all 98 files formatted | 0 |
| Dependency locks | Flutter offline enforced and uv offline lock check passed | 0 |
| Standard Android APK and iOS simulator builds | Both succeeded | 0 |
| iOS authenticated native path, matched base and subject | Reached all checkpoints and produced paired timings. Both retained a Riverpod assertion. | 1 each |
| iOS authenticated native path, exact final source | Reached all checkpoints and came back from zoom. Retained assertion at catalogue selection. | 1 |
| Android authenticated native path, API 36 arm64 | Completed the visible fixture checkpoints, including native PDF. Retained the same framework assertion. | 1 |
| Android standalone APK smoke, exact final source | Cold launch, actual Home background, app resume and Android soft keyboard verified separately | 0 |
| Offline reproduction on exact base | Both inventory cases reproduced missing-file stat | 1 expected |
| Offline focused retry after fix | 49 passed | 0 |

Intermediate runs exposed a harness import error, a retained iOS audit Keychain session, an Android sign-in form readiness race, an Android port conflict and a test-runner resume that stayed at the splash screen. The later standalone Android smoke establishes lifecycle and keyboard behavior outside that harness. The production Home ticker settlement defect introduced during development was repaired by preserving reveal child identity. Three exact golden mismatches of 1–2 pixels disappeared when initially suppressed reveals retained the static render path. The repository-pinned Ruff version is authoritative for this task. A check with an unrelated newer system Ruff emitted rules outside the pinned set.

## Evidence and review priorities

1. **Native runtime reliability.** Reproduce the catalogue transition in a short authenticated integration test and resolve the Riverpod provider refresh raised during overlay build while preserving fail-closed class and edition changes. Use the exact iOS [stage result](performance/ios-final-frame-timing.json) and Android [authenticated result](performance/android-frame-timing.json). This audit did not establish a protected-content exposure from the assertion.
2. **Rendering.** The controlled PDF base-image rebuild regression fails on UI-05 and passes on UI-06. The matched iPhone PDF stage measured UI p95 18.41 → 16.30 ms and layout-span p95 10.29 → 7.20 ms. Practice navigation moved from 11.80 → 20.18 ms. The dashboard sample is too small for a no-regression conclusion. Rerun practice and catalogue on a physical representative device in profile mode after the catalogue fix. See [stage measurements and trace interpretation](PERFORMANCE-OPTIMIZATION-REPORT.md).
3. **Accessibility and security.** The widget checks cover policy, privacy, permission revocation, exact sources, offline trust, reduced motion, Bangla, English and large text. Native screen-reader behavior, long-run memory, tablet gestures, and high-refresh profile measurements remain outstanding. See [security and motion](SECURITY-AND-MOTION-REGRESSION.md).

## Deliverable index

- [Motion architecture](AURORA-MOTION-ARCHITECTURE.md) and [interaction specification](INTERACTION-SPECIFICATION.md)
- [Baseline and controls](PERFORMANCE-BASELINE.md), [optimization report](PERFORMANCE-OPTIMIZATION-REPORT.md) and [measurement files](performance/)
- [Offline reliability investigation](OFFLINE-RELIABILITY-INVESTIGATION.md) and [security regression](SECURITY-AND-MOTION-REGRESSION.md)
- [Visual QA](VISUAL-QA-REPORT.md), [iPhone motion recording](motion/ios-primary-motion-journey.mp4) and [native screenshots](screenshots/)

All native and server evidence uses existing self-authored or bundled demo material. Paid external API usage was $0. The OpenAI backend-provider decision stays in the existing project contract. This phase performed no remote publication, push, merge, deployment or further phase work.
