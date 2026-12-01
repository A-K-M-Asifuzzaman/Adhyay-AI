# Phase UI-05 · Aurora Learning Arena and Academic Intelligence

**Decision** `PHASE_UI_05_READY_FOR_VISUAL_REVIEW`

| Repository evidence | Value |
| --- | --- |
| Checkout | `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish` |
| Local branch | `feature/ui-05-aurora-learning-arena` |
| Verified clean base | `c53c8bf1d27084d89af45e5c73e1ed386282d8fe` |
| Required security ancestor | `1f13365` |
| Implementation commit | `620b224c73a7521218cffad35f65ac65b504f1f8` |
| GitHub visibility | Private, confirmed before and after implementation |

The production Practice route now shows the Arena hub, actual chapter practice, question navigation, review, confirmed submission and editorial results. Academic Intelligence shows recorded practice results, reading activity and the backend's revision links. The assessment still uses the same question and answer IDs, order, scoring and logical submission keys. The UI displays no mastery prediction, ranking or fabricated trend.

## Scope of changes

- `apps/mobile/lib/features/practice/presentation/{practice,attempt,result,progress}_screen.dart` contains the redesigned screens and state presentation.
- `apps/mobile/lib/core/progress/practice_repository.dart` reads the existing attempt endpoint, applies the existing access deadline to current views, and preserves submission retry and owner isolation.
- `apps/mobile/lib/app/router.dart`, `core/navigation/routes.dart` and `features/reader/presentation/source_page_screen.dart` keep Practice-linked sources bound to the current result and exact revision. `shared/widgets/evidence_plate.dart` now serves both results and the existing Teacher.
- `apps/mobile/lib/l10n/` adds English and Bangla copy and regenerated classes. `apps/mobile/integration_test/phase_b2_test.dart` adds an opt-in capture and timing run to the authenticated device journey.
- `apps/mobile/test/` retains the earlier tests, adds ten focused tests and eleven production-widget goldens, and updates sixteen inspected Practice and Progress references. The exact prior hub golden is preserved in the baseline folder.
- `docs/ui-05/` holds the six reports, widget evidence, native captures, baseline and recording.

## Verification

| Check | Result | Exit code |
| --- | --- | ---: |
| Full Flutter suite | 648 passed, 4 opt-ins skipped by design | 0 |
| Golden comparisons | 189 passed, included in the Flutter total | 0 |
| Focused Practice, progress, authorization and accessibility suite | 248 passed, included in the Flutter total | 0 |
| Full backend with disposable socket-only PostgreSQL | 615 passed, 4 warnings | 0 |
| Four opt-ins with isolated Auth Emulator and demo FastAPI | 4 passed separately | 0 |
| Native iPhone 17 authenticated assessment, evidence and progress | 1 selected journey passed; the unrelated offline-restart and camera steps were not selected | 0 |
| Flutter analyzer and Dart formatting | Clean | 0 |
| Flutter dependencies and Python lockfile | Verified offline | 0 |
| Android debug and iOS simulator builds | Both passed | 0 |
| Ruff lint and backend formatting | Passed | 0 |
| Whole-repository Ruff formatting | Four inherited formatting differences | 1 |

The inherited Ruff formatting differences are `apps/mobile/tool/brand/make_icons.py`, `apps/mobile/tool/demo_content/build_demo_textbook.py`, `apps/mobile/tool/figma/export_design_package.py`, and `docs/report/build_report.py`. The Android debug build emitted the inherited Firebase Kotlin Gradle Plugin migration warning.

An intermediate full Flutter run, alongside a focused run, exited 1 when the existing withdrawal test `a deletion that fails stays pending; nothing is acknowledged` hit a `PathNotFoundException` while `OfflineLibrary.entries` read the modification time of `rights.json.part`. Both the focused run and the final standalone full run passed it. UI-05 leaves the offline library and this assertion intact. The filesystem timing failure remains recorded for independent review.

The result UI reauthorizes its score and evidence instead of showing the in-memory submission payload. Tests cover a revoked open explanation and source, delayed response, disabled and duplicate submission, history redaction, catalogue refresh during confirmation, background privacy and authorization on resume. No server schema or permission changes were introduced.

The iPhone debug capture measured 35.33 ms UI p95 and 8.20 ms raster p95. Seventeen of 111 frames exceeded the 16.67 ms reference in either phase, with no settled idle frames. The physical-device profile remains unverified. Widget QA covered 200% text, Bangla and mixed script, keyboard selection, 48dp targets and phone and tablet layouts. The Android build passed, while Android runtime visuals and native screen readers remain untested.

## Review material

- [Before the change](screenshots/baseline/practice-ui04-390-dark.png), [new native Practice hub](screenshots/simulator/iphone17-practice-hub.png), [tablet question map](screenshots/widget/tablet-portrait-question-map.png), and [native recording](motion/ios-learning-arena.mp4).
- [Native result](screenshots/simulator/iphone17-result.png), [expanded evidence](screenshots/simulator/iphone17-expanded-evidence.png), [Academic Intelligence](screenshots/widget/analytics-landscape.png), and [full visual QA](VISUAL-QA-REPORT.md).
- [Assessment UX](ASSESSMENT-UX-ARCHITECTURE.md), [analytics data contract](ANALYTICS-DATA-CONTRACT.md), [security](ASSESSMENT-SECURITY-REPORT.md), and [performance](PERFORMANCE-REPORT.md).

All work was local in the private publish checkout. The previous UI branches were preserved. There were no pushes, merges, deployments, production database access, external textbook processing, paid API calls or Meshy credits.
