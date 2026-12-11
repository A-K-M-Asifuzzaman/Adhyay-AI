# Phase UI-04 · Aurora Intelligence

**Decision** `PHASE_UI_04_READY_FOR_VISUAL_REVIEW`

| Repository evidence | Value |
| --- | --- |
| Checkout | `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish` |
| Local branch | `feature/ui-04-aurora-intelligence` |
| Verified clean base | `0638ad3b0511fa24d34bf294d16d79c29358a8ce` |
| Required ancestors | Security `1f13365` and UI-02 `7d4656c` |
| Local implementation commit | `dda311642739fe2cfbe4a497e7c6bd59a16f880a` |
| GitHub visibility | Private |

The production AI Teacher now uses the Aurora Forest workspace. It includes chapter-scoped suggestions, an accessible multiline composer, an editorial answer surface, numbered expandable evidence and a real tablet evidence column. The existing demonstration and abstention disclosures, Stop and Retry behavior, authorized original-page navigation and local-only Photo Question workflow remain active.

## Changed files

- `apps/mobile/lib/features/tutor/` covers the production screen, photo screen, presentation gates in the existing controller and chapter-scoped samples in the existing demo repository.
- `apps/mobile/lib/l10n/` carries Bengali and English text with regenerated localization classes.
- `apps/mobile/test/` retains the existing coverage and adds seven functional cases and eleven production goldens. Eleven existing Teacher and Photo references were updated after inspection. The UI-03 baseline was preserved separately.
- `apps/mobile/integration_test/` includes the native Teacher journey, optional VM trace in the existing reader journey and the new title in the existing shell journeys.
- `docs/ui-04/` contains this handoff, six supporting reports, the native captures and recording, the before image, and the widget screenshot matrix.

## Verification

| Check | Result | Exit |
| --- | --- | ---: |
| Flutter default suite | 627 passed, 4 opt-in checks skipped by design | 0 |
| Golden-only comparison | 178 passed, included in the Flutter total | 0 |
| Focused security, tutor, photo, reader and accessibility | 235 passed, included in the Flutter total | 0 |
| Backend against socket-only disposable PostgreSQL | 615 passed, 4 warnings | 0 |
| Four opt-in Flutter checks against loopback services | 4 passed, executed separately | 0 |
| iPhone 17 simulator | UI-03 reader and PDF zoom journey and UI-04 Teacher journey passed | 0 |
| iOS simulator and Android debug builds | Both produced app artifacts | 0 |
| Flutter analyzer and Dart format check | No diagnostics or formatting changes | 0 |
| Offline Flutter dependency and Python lock checks | Both passed | 0 |
| Ruff lint and backend formatting | Both passed | 0 |
| Whole-repository Ruff formatting | Four inherited formatting differences in tooling and report scripts | 1 |

The protected-answer checks cover removal at replay start, unchanged access deadlines, refresh during streaming, stopped and withdrawn streams, recovery after a permitted replay, identity changes and citation denial. Only the current authorized payload can populate the inline inspector. There is no backend contract change.

The iPhone capture recorded Teacher p95 at 48.01 ms on the UI thread and 8.00 ms on raster, with 15 of 87 frames over the reference budget in either phase. The unrecorded final-code run measured 37.67 ms UI p95 and 8.83 ms raster p95, with 11 of 87 frames over budget. Both settled idle windows produced zero frames. The reader trace located expensive build and layout during Learn and chapter entry. Native PDF decode and physical-device profiles remain unresolved. The Android debug build emitted the existing Firebase Kotlin Gradle Plugin migration warning.

## Review material

- [Before the change](screenshots/baseline/teacher-ui03-390-dark.png), [production landing](screenshots/simulator/iphone17-landing.png), [completed answer](screenshots/simulator/iphone17-answer.png) and [expanded evidence](screenshots/widget/numbered-expanded-evidence.png).
- [Native iPhone recording](motion/ios-teacher-journey.mp4) and [complete visual QA matrix](VISUAL-QA-REPORT.md).
- [UX architecture](AI-TEACHER-UX-ARCHITECTURE.md), [conversation data contract](CONVERSATION-DATA-CONTRACT.md) and [citation and evidence UX](CITATION-AND-EVIDENCE-UX.md).
- [Security regressions](SECURITY-REGRESSION-REPORT.md) and [frame and timeline results](PERFORMANCE-REPORT.md).

The review evidence covers responsive widget layouts, Bangla and mixed script, 200% text, semantics, focus and 48dp targets. Android runtime visuals, physical VoiceOver or TalkBack, physical camera interaction, and on-device profile measurements remain unverified. This decision is scoped to owner visual review.

Work was local to the private publish checkout. Previous branches were preserved. There were no pushes, merges, deployments, OpenAI calls, Meshy credits, production data access or external textbook activation. UI-04 incurred zero paid API cost.
