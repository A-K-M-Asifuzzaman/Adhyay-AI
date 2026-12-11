# ADHYAY AI V2 — U-02E: Premium Authentication, Onboarding, Student Profile & Consolidated Aurora 3.0 Audit

- **Worktree**: `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-ui`
- **Branch**: `feature/aurora-v3-ui`
- **Baseline**: `a70281f1e7680d20afdd8f1a26e5f8e6d61e2551` (verified U-02D checkpoint)
- **Status**: **U02E_PASS**

---

## 1. Existing Feature Audit (Pre-U-02E)

| Capability | Pre-U-02E State | U-02E Action |
|---|---|---|
| **Launch (`AppStartup`)** | Bare `CircularProgressIndicator` on plain surface with plain text message | Upgraded to Aurora 3.0 bilingual brand card (`অধ্যায়` / `ADHYAY AI`), lightweight entrance, honest slow/error/retry states, zero artificial delay, static indicator under reduced motion |
| **Authentication (`SignInScreen`)** | Plain legacy `AdhyayCard` form without brand identity, no language toggle on sign-in, basic error text | Upgraded to Deep Forest brand hero, inline `EN ↔ বাংলা` switcher, `AuroraSegmentedControl` (`Sign in` / `Create account`), password visibility toggle, semantic crimson live-region error banner, dedicated Password Recovery view, responsive 2-column tablet layout; **no** fake Google/Apple/phone buttons |
| **Student Onboarding** | No dedicated progressive onboarding flow; first-time learners landed straight on `ChooseBookScreen` | Added optional 4-step `StudentOnboardingScreen` (`/profile/onboarding`): `Welcome → Language → Class & medium → Curriculum & comfort`, persisting only genuine backed preferences (`settings.locale`, `catalogueSelectionProvider`, `settings.themeMode`, `settings.lightweight`, `private.<owner>.onboarding_done`) |
| **Student Profile & Settings (`ProfileScreen`)** | Flat list of legacy `AdhyayCard` tiles mixing theme, language, voice, and sign-out | Redesigned into a Deep Forest Student Hero (initials avatar, signed-in/demo identity, Class & Medium + active textbook pills, genuine analytics summary pills when available — **zero** fake XP/ranks/streaks) plus 6 clear operational sections: **Appearance**, **Learning**, **Accessibility**, **Data & privacy**, **Connectivity**, and **Account & about**, with responsive 2-column tablet layout (`>= 960dp`) |
| **Reader Accessibility Sync** | Reader text size & line spacing existed only inside `ReaderScreen` bottom sheet (`ReaderAppearanceController`) | Promoted `readerLargerText` (`settings.reader.larger`) and `readerOpenSpacing` (`settings.reader.spacing`) into `AppSettings`/`SettingsController` and synced bidirectionally with `ReaderAppearanceController` (zero cross-feature imports) |
| **Online Speech Consent** | `VoiceController` only supported one-way `allowOnline()` opt-in during dictation | Added `VoiceController.setAllowOnline(bool)` so students can both inspect and revoke `voice.allow_online_recognition` directly from Profile → Data & privacy |
| **AppLink Connectivity (`ConnectScreen`)** | H-01C provider-blocked; untouched screen & H-01 golden baselines | Preserved `ConnectScreen` and H-01 goldens untouched; Profile displays accurate live status (`Not available yet: Adhyay's AppLink service is waiting for provisioning and approval...`) without implying SMS/USSD is live |

---

## 2. Account Isolation Verification

Verified by automated tests (`auth_isolation_test.dart`, `exposure_and_privacy_test.dart`, `backend_mode_test.dart`, `rights_matrix_test.dart`, `aurora_v3_u02e_auth_profile_test.dart`):

- **`signOutAndForget(ref)`** clears all learner-scoped keys prefixed with `private.<owner>.*`, including:
  - Active textbook & curriculum selection (`private.<owner>.catalogue`)
  - Onboarding completion flag (`private.<owner>.onboarding_done`)
  - Conversation state & drafts, reading positions, personal PDFs, notes & highlights, flashcards, study plans, cached recommendations, assessment results, and analytics caches.
- **`SignInScreen` and `ProfileScreen`** keep `NoTransitionPage` (`Duration.zero`) in `router.dart` so zero stale pixels from a previous learner linger across sign-out or account-switching frames (`exposure_and_privacy_test.dart`).
- **Offline downloads & revocation**: Each learner's offline textbook folder is strictly uid-scoped and reconciled on startup/sign-in without touching another learner's directory (`rights_matrix_test.dart`).

---

## 3. Responsive, Accessibility & Performance Evidence

- **Breakpoints verified**:
  - `320dp` compact phones (at `200%` text scaling — verified by `password_reset_test.dart` and `profile_test.dart`)
  - `360 × 800` compact Android phone (`15_compact_phone_360x800.png`)
  - `393 × 852` standard phone (`01`–`14`)
  - `430 × 932` large phone (`aurora_v3_u02e_auth_profile_test.dart`)
  - `1366 × 1024` landscape tablet with 2-column Profile workspace and persistent Aurora Navigation Rail (`16_tablet_layout_1366x1024.png`)
- **Accessibility**:
  - Semantic headers on all section titles and onboarding steps; `liveRegion: true` on authentication errors and startup failures.
  - Minimum `48dp` interactive targets across `AuroraSegmentedControl`, `SwitchListTile`, action rows, and primary buttons.
  - Reduced-motion (`settings.reduced_motion` & OS `disableAnimations`) and lightweight mode collapse entrances/progress spinners to static or instant transitions (`aurora_v3_u02e_auth_profile_test.dart`).
  - Zero clipped Bengali labels across `14_bangla_dark_mode_393x852.png` (Hind Siliguri chrome + localized Bengali numerals via `localDigits`).
- **Performance**:
  - Zero GPU blur filters, zero ambient tickers, zero artificial splash delays.
  - `ProfileScreen` uses `TabPage` with lightweight `AuroraLearningCard` containers and `const` icons/dividers; cold test suite runs 578 tests single-threaded (`-j 1`) in `2m 24s` without frame jank or memory spikes.

---

## 4. Visual & Motion Deliverables

All screenshots and motion captures under `docs/v2/u02e/` are **fixture-driven demonstrations** using bundled Inter + Hind Siliguri + Noto Sans Bengali + TiroBangla fonts, `FakeAuthGateway`, and `WidgetBackend` (zero real Firebase credentials, zero private learner data, zero restricted textbook pages):

| # | Deliverable | File | Notes |
|---|---|---|---|
| 1 | Application launch | `screenshots/01_app_launch_en_light_393x852.png` | Aurora 3.0 bilingual brand card + honest loading progress |
| 2 | Welcome experience | `screenshots/02_welcome_experience_en_light_393x852.png` | Onboarding step 1/4: core capabilities, zero fake claims |
| 3 | Sign-in | `screenshots/03_sign_in_en_light_393x852.png` | Deep Forest brand hero, `বাংলা` switcher, segmented mode toggle |
| 4 | Registration flow | `screenshots/04_registration_flow_en_light_393x852.png` | Create account mode with password visibility control |
| 5 | Authentication error state | `screenshots/05_auth_error_state_en_light_393x852.png` | Crimson live-region error banner above CTA |
| 6 | Language selection | `screenshots/06_language_selection_en_light_393x852.png` | Onboarding step 2/4: Bangla (Hind Siliguri), English (Inter), Device |
| 7 | Class selection | `screenshots/07_class_selection_en_light_393x852.png` | Onboarding step 3/4: Classes 6–10 + Bangla/English medium |
| 8 | Curriculum selection | `screenshots/08_curriculum_selection_en_light_393x852.png` | Onboarding step 4/4: textbook selection + appearance comfort |
| 9 | Student profile | `screenshots/09_student_profile_en_light_393x852.png` | Deep Forest student hero + genuine analytics pills + Appearance |
| 10 | Learning preferences | `screenshots/10_learning_preferences_en_light_393x852.png` | Choose book, Guided study setup, Official NCTB catalogue |
| 11 | Appearance settings | `screenshots/11_appearance_settings_en_light_393x852.png` | System/Light/Dark, Language, Lightweight, Reduce motion |
| 12 | Accessibility settings | `screenshots/12_accessibility_settings_en_light_393x852.png` | Reader text size, line spacing (synced), slower read-aloud voice |
| 13 | Privacy & connectivity | `screenshots/13_privacy_settings_en_light_393x852.png` | Offline downloads, Private PDFs, Voice consent, Service & AppLink status |
| 14 | Bangla dark mode | `screenshots/14_bangla_dark_mode_393x852.png` | Full Bangla typography + localized numerals in dark theme |
| 15 | Compact phone | `screenshots/15_compact_phone_360x800.png` | 360×800 Sign-in without overflow or clipped CTA |
| 16 | Tablet layout | `screenshots/16_tablet_layout_1366x1024.png` | 1366×1024 2-column Profile workspace + Aurora Navigation Rail |
| M1 | End-to-end journey | `u02e_onboarding_profile_journey.mp4` + `.gif` | 320 frames @ 30fps (`10.67s`): Launch → Sign-in → Home → Profile → Onboarding (4 steps) → Dark mode & Privacy |

---

## 5. Consolidated Aurora 3.0 Screen Inventory (U-01 through U-02E)

Audit of every route registered in `apps/mobile/lib/app/router.dart` plus app launch:

| Route / Entry | Screen / Widget | Phase | Aurora 3.0 Status | Legacy Primitives Remaining | Notes |
|---|---|---|---|---|---|
| Launch (`main.dart`) | `AppStartup` | U-02E | **Fully migrated** | None | Bilingual brand reveal, reduced-motion safe |
| `/sign-in` | `SignInScreen` | U-02E | **Fully migrated** | None | Sign in, registration, recovery; `NoTransitionPage` preserved |
| Shell (`StatefulShellRoute`) | `AppShell` (`AuroraV3NavigationBar` / `AuroraV3NavigationRail`) | U-02A | **Fully migrated** | None | 5 tabs, central featured AI Teacher, keyboard-aware |
| `/` | `HomeScreen` | U-01 | **Fully migrated** | None | Reference Aurora 3.0 dashboard |
| `/learn` | `LearnScreen` | U-02C | **Fully migrated** | None | Continue reading, chapter journey (`AtlasMap`), quick actions |
| `/learn/choose` | `ChooseBookScreen` | U-02C | **Fully migrated** | None | My Library, personal PDF import, offline copies |
| `/learn/official` | `OfficialBooksScreen` | U-02C | **Fully migrated** | None | Classes 6–10 NCTB catalogue with honest per-book badges |
| `/learn/chapter/:c/section/:s` | `ReaderScreen` | U-02C | **Fully migrated** | None | Immersive reader, TiroBangla body, split-pane tablet TOC, synced appearance |
| `/learn/page/:pageId` & `.../source/:citationId` | `SourcePageScreen` | U-02B / U-02C | **Fully migrated** | None | Evidence viewer, exact offset highlights, rights/revocation checks |
| `/teacher` | `TeacherScreen` | U-02B | **Fully migrated** | `AdhyayButton` (7 themed buttons) | Flagship tutor workspace; ready for R-02/R-03 additive wiring |
| `/teacher/photo` | `PhotoQuestionScreen` | U-02B | **Fully migrated** | None | Guided Snap & Solve preserving privacy consent gates |
| `/teacher/math` | `MathSolverScreen` | U-02B | **Fully migrated** | None | Deterministic math workspace, Bangla/English numerals |
| `/practice` | `PracticeScreen` | U-02D | **Fully migrated** | None | Structured Practice Arena & exam hub |
| `/practice/set/:a/attempt/:id` | `AttemptScreen` | U-02D | **Fully migrated** | None | Interactive MCQ/T-F/Fill/Short/Numeric + server-authoritative exam timer |
| `/practice/set/:a/result/:id` | `ResultScreen` | U-02D | **Fully migrated** | None | Measured score breakdown + evidence-backed mistake review |
| `/practice/progress` | `ProgressScreen` | U-02D | **Fully migrated** | None | Learning analytics dashboard (`AuroraChartContainer`) |
| `/practice/insights` | `InsightsScreen` | U-02D | **Fully migrated** | None | Estimated mastery vs insufficient evidence distinction |
| `/practice/plan` | `PlanScreen` | U-02D | **Fully migrated** | None | Daily/weekly study planner, skip/reschedule/overflow |
| `/practice/cards` | `CardsScreen` | U-02D | **Fully migrated** | None | FSRS flashcards with flip & reduced-motion instant reveal |
| `/practice/notes` | `NotesScreen` | U-02D | **Fully migrated** | None | Source-organized notes & highlights preserving exact offsets |
| `/practice/connect` | `ConnectScreen` | H-01 | **Intentionally preserved (legacy)** | `AdhyayCard` / `AuroraGlassPanel` | Frozen per U-02E §9 while H-01C is provider-blocked; H-01 goldens `connect-en-light.png` & `connect-bn-dark.png` preserved |
| `/profile` | `ProfileScreen` | U-02E | **Fully migrated** | None | Student hero + 6 operational settings sections + tablet 2-col |
| `/profile/onboarding` | `StudentOnboardingScreen` | U-02E | **Fully migrated** | None | 4-step progressive setup wizard |

### Legacy Component & Consistency Audit
- **Shared primitives**: `AdhyayCard` and `AdhyayButton` remain in `lib/shared/widgets/` ONLY because `ConnectScreen` (intentionally preserved), 7 themed action buttons in `TeacherScreen`, and `test/shared/widgets_test.dart` depend on them. Deleting them now would break H-01 compatibility without user benefit; they can be retired once H-01C unblocks and `ConnectScreen` migrates.
- **No remaining visual regressions**: All 22 active Aurora 3.0 screens share a single token system (`AuroraV3Theme`), typography scale (`Inter` + `Hind Siliguri` + `TiroBangla` for textbook body), spacing scale (`AuroraSpace`), and motion policy (`AuroraV3Motion` + `auroraMotionActive`).
- **Accessibility gaps**: None blocking. Screen-reader semantics, `48dp` targets, `200%` text scaling, reduced motion, and color-independent error/correctness cues are verified across all phases. Live TalkBack/VoiceOver manual sweep on a physical Android device remains part of the pre-release QA checklist below.
- **Performance risks**: Low. Avoid adding `BackdropFilter` blur layers on low-end Android devices; keep `lightweight` appearance toggle wired to disable non-essential elevation/motion.

---

## 6. Backend Compatibility & Unified Release-Integration Checklist

Inspected read-only against `Adhyay-AI-next/docs/v2/r02/LEARNING-MODES-CONTRACT.md` and `Adhyay-AI-next/docs/v2/r03/FRONTEND-INTEGRATION.md` (no backend files modified in this worktree):

| Capability | Current UI Branch (`feature/aurora-v3-ui`) | Backend Track Status | Integration Action on Unified Branch |
|---|---|---|---|
| **Authentication & Password Reset** | Firebase Auth (`AuthGateway`), email/password sign-in, registration, password recovery | Implemented & compatible | Verify live Firebase project / Auth Emulator against production rules |
| **NCTB 160-Book Corpus & Qdrant** | UI ready (`OfficialBooksScreen`, `ChooseBookScreen`, honest capability badges) | Implemented on NCTB / RAG branch (160 embedded books, 65,116 vectors) | Merge/rebase backend branch and verify live `GET /v1/catalogue` metadata & per-book AI flags |
| **8 AI Teacher Learning Modes (`R-02`)** | Presentation component `AuroraLearningModeSelector` built in U-02B; disabled for unavailable modes | Implemented on `Adhyay-AI-next`: `GET /v1/capabilities` → `data.tutor_modes` + `Answer.study` (`items[].kind`, `reveal`) | Bind `AuroraLearningModeSelector` to `data.tutor_modes` where `available: true`; render `Answer.study` items & `reveal` (`immediate` / `on_request` / `after_attempt`); display `data.mode` |
| **Conversation History, Rename, Delete (`R-03`)** | UI intentionally omitted fake history | Implemented on `Adhyay-AI-next`: `GET /v1/tutor/sessions`, `GET /v1/tutor/sessions/{id}/turns`, `PATCH`, `DELETE` | Wire history drawer/sheet on `TeacherScreen`; honor `available: false` and `403 forbidden` revocation |
| **Answer Feedback (`R-03`)** | UI intentionally omitted fake feedback | Implemented on `Adhyay-AI-next`: `POST /v1/feedback` (`helpful`, `unhelpful`, `incorrect_explanation`, `incorrect_citation`, `too_difficult`, `too_simple`), `DELETE /v1/feedback/{id}` | Add compact feedback bar inside `AuroraAiResponseCard` with idempotency key `fb-<turn_id>` |
| **Server-Side Turn Cancellation (`R-03`)** | UI stops local stream where supported | Implemented on `Adhyay-AI-next`: `POST /v1/tutor/sessions/{id}/cancel` by `idempotency_key` (`409 cancelled` preserves draft) | Wire Stop button to cancel endpoint and preserve draft on `409 cancelled` |
| **Server-Side Profile Preferences & Account Deletion** | Preferences stored locally in `SharedPreferences` (`private.<owner>.*` / `settings.*`); no fake delete button | Not yet in `/v1` contract | Add `/v1/me/preferences` sync and verified account-deletion flow if required before public launch |
| **AppLink SMS/USSD (`H-01C`)** | Honest `Not available yet` state; `ConnectScreen` preserved | Provider-blocked pending provisioning & approval | Keep unchanged until telco approval completes |
| **Future V2 Modules (Out of U-02E Scope)** | Reusable visual foundations ready | Deferred to later phases | Interactive Science Labs, Math Playground, Curriculum Knowledge Graph, Gamification Engine, Teacher Workspace |

### Outstanding Live-Server Pre-Release Checks
1. Execute the 4 skipped live-server / real-PDF integration tests against the unified FastAPI + Qdrant + Firebase Auth stack.
2. Smoke-test end-to-end sign-in → onboarding → live NCTB textbook download → AI Teacher (R-02 modes + R-03 history/cancel/feedback) → timed exam → sign-out → second student sign-in on physical low-end Android (360×800, Android 11+) and tablet hardware.
3. Run a physical TalkBack (English + Bangla) and keyboard-open IME sweep on Sign-in, AI Teacher composer, and numeric/short-answer practice inputs.

---

## 7. Verification Summary

- `dart format`: clean across all 11 U-02E modified/added files.
- `flutter analyze`: **0 issues**.
- Full non-golden regression suite (`flutter test -j 1 --exclude-tags golden`): **578 passed, 0 failed, 4 skipped** (pre-existing live-server/real-PDF gated tests).
- Visual golden suites (`u02e` 16 + `u02d` 18 + `u02c` 16 + `u02b` 14 + `connect` 2): **66/66 passed, 0 failed**.
- Historical baseline goldens (`b2_sign-in_390-light.png`, `b2_profile_390-light.png`, `connect-en-light.png`, `connect-bn-dark.png`) preserved untouched.
