# CSE 464 compliance matrix (evidence-based)

**Source:** *CSE 464 Mobile App Development, Project Course Outline*, East Delta University, Fall 2026. The PDF is in the team's private coordination folder; it is not in the repository. Every row cites the outline section.

**Status words:**

- **Met:** verified in this repository during Phase B4.
- **Partial:** some of the requirement is met, with a gap.
- **Not met:** the requirement is missing.
- **Team action:** only the team or the instructor can do it.

Updated 2026-11-28 at Phase B4-R1 (rows 2, 4, 5, 23, 31, 32, 33 and 36 revised).

| # | Requirement (outline §) | Implemented feature | Evidence | Status | Remaining action |
|---|---|---|---|---|---|
| 1 | Git repo from day 1, shared with the instructor (2.1) | GitHub `A-K-M-Asifuzzaman/Adhyay-AI` | `git remote -v` | Met | Confirm the instructor has the link |
| 2 | Feature-branch workflow: main ← dev ← feature/fix (2.1) | Feature and upgrade branches plus `integration/unified` | `main` and `dev` still at `0c54fbb`; all work on `integration/unified` (no pushes from this working copy) | Partial | Team: follow `TEAM-WORKFLOW.md` (owner publishes, then PR `integration/unified → dev` with a real teammate review, then release PR `dev → main`). PR template added in B4-R1 |
| 3 | Conventional commits (2.1) | `feat:`, `fix:`, `docs:` … | 86 of 96 commits on `integration/unified` match the pattern | Met | — |
| 4 | Every member commits from a personal account (2.1, 6.1, 8.1) | — | Commits come from two identities of the owner only | **Team action** | `TEAM-WORKFLOW.md` §3 lists the genuine remaining tasks per role. Never rewrite existing authorship |
| 5 | PR review by a teammate before merging into dev (2.1) | `.github/pull_request_template.md` with reviewer checklist | No PRs yet | **Team action** | As in row 2 |
| 6 | Clean `.gitignore` (build/, .dart_tool/, .env, keys) (2.1, 2.9) | Root and Android `.gitignore` | `git check-ignore` confirms build/, .dart_tool/, .env, node_modules/, `android/key.properties`, `*.jks` | Met | — |
| 7 | Runs on Android **and** iOS (2.2) | Flutter app | Android 16 emulator and iPhone 17 / iPad Pro 13" simulators; journeys in `docs/screenshots/` | Met (emulators) | Physical-device runs are preferred for the final demo (8.0 "live device demo") |
| 8 | Phone and tablet without layout breaking; portrait and landscape (2.2) | Adaptive layouts: rail and two columns ≥ 840 dp | Goldens at 320@200%, 390 light/dark, 700×450@200%, tablet, landscape tablet; iPad journey | Met | — |
| 9 | At least 5 distinct screens with a meaningful journey (2.2) | 14+ screens | `docs/screens.md`; journeys | Met | — |
| 10 | Loading, error and empty states (2.2) | Throughout | Widget tests; the offline and retry journey step (09, 10) | Met | — |
| 11 | Firebase Auth email/password (2.3) | `firebase_auth` | Sign up and sign in on devices (journey 01) | **Partial** | Works against the **local Auth Emulator** only. A production Firebase project is an owner decision |
| 12 | Google Sign-In (recommended, 2.3) | — | — | Not met (optional) | Optional |
| 13 | Session persistence (2.3) | Firebase persisted session | `integration_test/session_persistence_test.dart`; verified across restarts in Phase B2 device runs | Met (emulator) | — |
| 14 | Password reset by email (2.3) | "Forgot password?" | Journey 12 `password-reset-sent` | Partial | Real email delivery needs production Firebase |
| 15 | Error messages for failed login (2.3) | Mapped `SignInError` messages | Widget tests | Met | — |
| 16 | Persistent real data source (2.4) | Firebase Auth + FastAPI/PostgreSQL REST backend | Backend suite (460 tests) | Met, with an **instructor check** | Confirm FastAPI is acceptable as the "REST API backend" (the outline names Node.js or Django) |
| 17 | Data model diagram (2.4, 7.3) | ER diagram generated from models | `docs/data-model.md` | Met | Export to an image for the report |
| 18 | Cloud storage for user-uploaded media (2.4) | Photos are kept on the device by design (privacy); no upload | `photo_question_screen.dart` | Partial / by design | Explain the design choice in the viva |
| 19 | No hard-coded secrets (2.4, 2.9) | OpenAI key server-only in `.env`; no Firebase secrets | `.gitignore`, ADR 0003 | Met | — |
| 20 | Two native device features (2.5) | (1) Local storage and offline caching (`shared_preferences`, offline book store); (2) camera and image picker; plus deep linking | Android and iOS B2 journeys: offline reader, photo screen; iOS camera-denied step | Met | A real camera capture on a physical phone is still unverified |
| 21 | Structured state management, consistently (2.6) | Riverpod 3 throughout | `docs/state-management.md`; `layering_test.dart` | Met | — |
| 22 | Unit, widget (≥3) and integration tests; single command; testing report (2.7) | `flutter test`, `pytest`, `integration_test/` | Test evidence (`TEST-EVIDENCE.md`) | Met | — |
| 23 | Working **release APK** submitted (2.8, 8 "Signed APK runs on device") | Release build pipeline with a signing guard; TEST and DEMO builds rebuilt in B4-R1 | `ANDROID-RELEASE.md`: release-mode APK builds, installs and runs, but is **debug-signed (TEST)** | **Awaiting user action** | Owner: `APK-SIGNING.md` (create key, `key.properties`, build, `apksigner` verify, checksum, publish) |
| 24 | iOS Simulator build (2.8) | — | iPhone 17 and iPad journeys | Met | — |
| 25 | Play Store assets: icon 1024², feature graphic 1024×500, ≥3 screenshots (2.8) | Generated | `docs/design/store/`; screenshots in `evidence/` | Met (assets) | Listing text and privacy policy (owner) |
| 26 | Firebase Security Rules (2.9) | Not applicable: no Firestore or Storage. Server-side authorisation instead | Isolation tests (for example `test_learners_cannot_access_each_others_objects`) | N/A, with justification | Confirm with the instructor |
| 27 | Input validation, client and server (2.9) | Form validators; Pydantic models | Widget tests; contract tests | Met | — |
| 28 | Passwords never in plain text (2.9) | Firebase Auth | — | Met | — |
| 29 | HTTPS in production (2.9) | Release builds reject non-`https` origins | `api_client.dart` `apiBaseUrlProvider` | Met (enforced in code) | A deployment is needed for a real HTTPS API |
| 30 | Accessible and responsive UI: semantics, 48 dp targets, contrast, dark mode (1.2, 4.1.5) | Jamdani theme | `contrast_test.dart`, goldens, semantics tests | Met | — |
| 31 | README contents (7.1) | README with status, submission links, quick demo script, team-table placeholder | `README.md` | Partial | Team: names, roles, GitHub profiles; APK and Figma links; banner screenshot or GIF |
| 32 | **Figma file** with View link: all screens, prototype arrows, colour and type styles, light and dark, ≥5 annotations (7.2) | Figma-ready package plus delivery checklist (B4-R1) | `docs/design/figma/`: tokens, vectors, 66 renders matching the current app, `FIGMA-DELIVERY-CHECKLIST.md` (screen order, components, auto layout, flows, 8 decisions) | **Not met (file not created)** | Team: build in your own Figma account; paste the View link |
| 33 | Final report, 10–15 pages, sections per 7.4 | **Draft written** (B4-R1): 15 body pages plus title and references; editable DOCX and PDF | `docs/report/` | **Partial: draft** | Team: fill highlighted placeholders (team, instructor, contributions, links), review every section, rebuild the PDF |
| 34 | AI feature live in the APK, documented, technique explained (5) | AI Teacher: grounded retrieval with citations and abstention | Device journeys; `docs/rag/*`; the B2 live evaluation (recorded) | Partial | The APK demo uses the **deterministic excerpt tutor**, not live LLM generation. Live generation needs a deployed backend and an approved spend cap. Present honestly |
| 35 | Groups of 3–4; documented roles (6.1) | — | — | **Team action** | Group form and roles in the README and report |
| 36 | Live demo on a real device; viva (8) | Demo kit, reproducible launch scripts, physical-device checklist | `DEMO-KIT.md`, `scripts/demo/`, `PHYSICAL-DEVICE-CHECKLIST.md` | Partial | Run the physical-device checklist; rehearse; each member explains their own code |
| 37 | Peer evaluation (8.1) | — | — | Team action | Week 12 form |
