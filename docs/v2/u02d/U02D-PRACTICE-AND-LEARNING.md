# ADHYAY AI V2 — U-02D: Practice Arena, Examinations & Learning Intelligence Dashboard

**Phase:** U-02D (`feature/aurora-v3-ui`, worktree `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-ui`)  
**Baseline checkpoint:** `8839d8cf0706de19bd5789d42ec7c62bbb492461` (U-02C)  
**Scope:** Practice Arena, Interactive Question Workspace (all 5 backend-supported kinds), Timed Examinations, Server-Graded Results & Mistake Review, Progress & Learning Analytics Dashboard, Personalized Study Planner, FSRS Flashcards, and Textbook-Linked Notes & Highlights.  
**Out of scope (preserved untouched):** Authentication redesign, Interactive Science Laboratories, Mathematical Playground, Knowledge Graph, Gamification engine, FastAPI/PostgreSQL/Qdrant/RAG backend code, and AppLink (`ConnectScreen` H-01 presentation and golden baselines).

---

## 1. Existing Feature Audit

Before making UI changes, all existing routes, providers, repositories, widgets, and automated tests were audited:

| Surface | Existing Implementation | Strengths Preserved | Visual / UX Weaknesses Addressed in U-02D |
|---|---|---|---|
| **Practice Arena** (`practice_screen.dart`) | `PracticeScreen`, `ArenaIntro`, `_ChapterPractice`, `AttemptTile` | Server-only grading (`practiceRepositoryProvider == null` offline notice), idempotent set/attempt creation, 4 selection modes (`random`, `adaptive`, `weak`, `mistakes`), timed exam launcher (`10 min`), authorization-stripped history tiles | Heavy painted hill backdrop; 5 stacked identical single-row `StudyHub` cards pushed chapter drills below the fold; no in-progress attempt resume spotlight; no pre-exam overview showing duration/rules before starting |
| **Question & Timed Exam Workspace** (`attempt_screen.dart`) | `AttemptScreen`, `_Attempt`, `_Question`, `_Review`, `_TypedAnswer`, `ExamClock`, `kindsOf` | All 5 question types (`mcq`, `true_false`, `numeric` with `unit`, `fill_blank`, `short_answer`), server-authoritative timing with 15s early auto-submit, `AnimationStyle.noAnimation` revocation-aware confirmation dialog, Tab+Space radio keyboard accessibility, per-learner isolation | Unframed floating option cards; no visible question-type badge or option letter markers (`A`/`B`/`C`/`D`); plain `LinearProgressIndicator`; basic `Chip` timer; multiline `short_answer` lacked `TextInputType.multiline` |
| **Results & Mistake Review** (`result_screen.dart`) | `ResultScreen`, `_ScoreSummary`, `_Item`, `_Again` | Server-only grading, zero-question `fraction == null` safeguard (no ring/percentage), strict `evidenceCredit` + `bookId`/`revisionId` verification before showing excerpts, `EvidencePlate` source jump | Used raw `CircularProgressIndicator` instead of `AuroraV3ProgressRing`; plain text breakdown without icons; no semantic left accent rail or distinct answer comparison box for incorrect answers |
| **Progress & Learning Analytics** (`progress_screen.dart`, `study_screens.dart`) | `ProgressScreen`, `InsightsScreen`, `MasteryBar`, `WeeklyChart` | `withoutRetainedData` refresh safety on `ProgressScreen`; explicit non-mastery framing on `ProgressScreen`; honest BKT estimate disclaimer & separate `insufficient_data` group on `InsightsScreen` | Raw `LinearProgressIndicator` bars; unstyled minimal bar chart; plain list tiles for question-type breakdown; no tablet 2-column analytics workspace |
| **Study Planner** (`PlanScreen`) | Date picker, daily minutes slider, chapter checkboxes, daily schedule, Done/Skip/Tomorrow actions, `recalculate` | Real server schedule, workload overflow `unscheduledMinutes`, deterministic state transitions | Plain checkbox list and raw day text rows; lacked visual Today emphasis, completion ratio badge, and calm non-guilt overflow framing |
| **Flashcards & FSRS** (`CardsScreen`) | Deck listing, mistakes deck, due queue, front/back reveal, 4 FSRS ratings (`1..4`) + elapsed ms | Exact FSRS-4.5 wire ratings and duration reporting; mistake-derived deck generation | Instant unstyled text swap; generic outlined rating buttons without semantic differentiation; no reduced-motion-aware flip primitive |
| **Notes & Highlights** (`NotesScreen`) | Search (`notesQueryProvider`), create/edit dialog, delete, chapter/page label & quote | Exact textbook passage quotes and learner-scoped CRUD | Plain cards without textbook/page pills or structured passage quote framing |

---

## 2. Implemented Changes

### A. Reusable Aurora 3.0 Educational Primitives (`lib/design/aurora/aurora_v3_components.dart` & `lib/shared/widgets/next_activity.dart`)
- **`AuroraBreakdownPill`**: Icon + label + tabular count semantic pill (Correct / Incorrect / Unanswered) so outcomes never depend on color alone.
- **`AuroraExamTimerBadge`**: Server-authoritative countdown pill with tabular figures, amber warning shift (`<= 3 min`), and crimson urgent shift (`<= 60 s`, `liveRegion: true`).
- **`AuroraMetricTile`**: Clean metric card for counts and measured study time (never places raw counts inside progress rings).
- **`AuroraHorizontalBarMetric`**: Animated horizontal performance bar with tabular percentage/fraction readout and screen-reader summary.
- **`AuroraFlashcardSurface`**: Tactile card surface with perspective `rotateY` flip transition on reveal that automatically collapses to an **immediate content swap** (`auroraReducedMotion(context)`) with zero pending animation frames.
- **`NextActivityCard`**: Upgraded to `AuroraLearningCard(variant: AuroraCardVariant.tinted)` with semantic icon badges per recommendation kind (`flashcards`, `read`, `study_plan`, `practice`), preserving exact route and copy contracts.
- **`AuroraQuickActionButton`**: Extended subtitle wrap limit to 3 lines so English and Bangla descriptions never truncate prematurely.

### B. Practice Arena, Question Workspace, Timed Exam & Results
- **`practice_screen.dart`**:
  - Deep Forest `ArenaIntro` hero with active textbook grade/edition badge and book metadata pill.
  - Prominent **`_ContinuePracticeSpotlight`** card when an unsubmitted attempt exists in `practiceHistoryProvider`.
  - Compact 2-column responsive **`StudyHub`** bento grid (`My learning`, `Study plan`, `Flashcards`, `My notes`) + full-width AppLink strip, bringing chapters and exam launchers far higher on the screen.
  - Upgraded **`_ChapterPractice`** cards with numbered index badges, direct `Start practice` & `Timed test (10 minutes)` CTAs, selection-mode chips (`For me`, `Weak topics`, `My mistakes`), and an expandable **Timed Examination Overview** panel displaying duration, question count, and server-grading rules.
  - Upgraded **`AttemptTile`** with `AuroraV3ProgressRing` on graded scores while preserving stripped-title authorization fallbacks.
- **`attempt_screen.dart`**:
  - Crisp question header card showing Practice vs Timed Test badge, localized Question Kind badge (`Multiple choice`, `True or false`, `Number answers`, `Fill in the blank`, `Short answer`), `AuroraExamTimerBadge`, and `AuroraReadingProgressBar`.
  - Animated `_OptionTile` (`Material`-wrapped `RadioListTile<String>` preserving Tab+Space keyboard accessibility) with emerald selected border/fill and `A`/`B`/`C`/`D` markers.
  - Upgraded `_TypedAnswer` supporting Bangla & English digits, `unit` suffix, `TextInputType.multiline` for `short_answer`, and tap-outside keyboard dismissal.
  - Structured `_Review` question map with answered vs unanswered status rows, `scrollable: true` revocation-aware `AlertDialog` (`AnimationStyle.noAnimation`), and `AuroraV3ErrorState` retry recovery.
- **`result_screen.dart`**:
  - Deep Forest `_ScoreSummary` hero using `AuroraV3ProgressRing` when `result.fraction != null` (strictly omitting rings and `CircularProgressIndicator` when `fraction == null`), paired with semantic `AuroraBreakdownPill` badges (Correct / Incorrect / Unanswered).
  - Left-accented `_Item` cards (emerald correct, crimson incorrect, amber unanswered) with icon + text badges, structured learner-vs-expected answer box, `readingStyle` explanation, and `EvidencePlate` verified citations preserving all `evidenceCredit` and revision checks.

### C. Learning Intelligence, Study Planner, Flashcards & Notes
- **`progress_screen.dart`**: Preserves `progressProvider.withoutRetainedData` refresh clearing and honest non-mastery copy; adds 2-up `AuroraMetricTile` summary, highlighted Continue Reading card, `AuroraHorizontalBarMetric` weak-chapter cards with section re-read chips, and reading history cards.
- **`study_screens.dart`**:
  - **`InsightsScreen`**: Accuracy ring card + measured Study Time & Chapters Completed `AuroraMetricTile`s; **`WeeklyChart`** powered by **`AuroraChartContainer`**; **`By question type`** horizontal accuracy bars (`AuroraHorizontalBarMetric`); **`MasteryBar`** powered by **`AuroraMasteryIndicator`** (`Secure`, `Developing`, `Needs practice`); visually distinct **`Not enough answers yet`** muted card; responsive 2-column tablet layout (`>= 960dp`).
  - **`PlanScreen`**: Clean setup form (`Material`-wrapped chapter checkboxes, date picker, daily-minute slider) and active daily schedule with exam countdown, non-guilt amber overflow callout (`planUnscheduled`), prominent `Today` section, and one-tap `Mark as done` / `Move to tomorrow` / `Skip` actions.
  - **`CardsScreen`**: Deck cards highlighting `My mistakes` vs subject decks with due counts, plus an immersive review session using `AuroraFlashcardSurface` and 4 color-coded FSRS rating cards (`Again`, `Hard`, `Good`, `Easy`) sending exact ratings `1..4` and duration ms.
  - **`NotesScreen`**: Search bar + `New note` CTA, textbook chapter/page badge pills, amber-bordered textbook passage quote callouts, edit dialog, and delete control.
- **`connect_screen.dart`**: Isolated private `_ConnectPage` and `_ConnectIntro` so H-01 AppLink remains visually identical and its historical golden baselines pass with 0px diff.

---

## 3. Data Visualization & Epistemic Integrity Details

- **No progress rings for raw counts**: `AuroraV3ProgressRing` is used exclusively for bounded `[0, 1]` ratios (graded accuracy and score percentages). Study time (`60 min`) and completed chapters (`4`) use `AuroraMetricTile`.
- **Weekly trend (`WeeklyChart`)**: Uses `AuroraChartContainer` over genuine server `WeekPoint` values (`correct / answered * 100`), with latest-week `correct/answered` badge and accessible summary string. No fabricated historical weeks are generated.
- **Question-type accuracy (`By question type`)**: Uses `AuroraHorizontalBarMetric` per kind (`mcq`, `true_false`, `numeric`, `fill_blank`, `short_answer`) with semantic emerald/amber/crimson tones.
- **Estimated mastery vs. insufficient evidence**: `MasteryBar` (`AuroraMasteryIndicator`) explicitly states `"Each bar is the estimated chance that you know the topic"` (uncalibrated BKT). Concepts with `< 3` observed answers (`!enoughEvidence`) are never plotted as low mastery; they render in a separate muted `Not enough answers yet` container.
- **No fabricated rankings, percentiles, badges, or streaks**: Zero leaderboard, peer comparison, or gamification elements were introduced.

---

## 4. Responsive & Accessibility Verification

Verified via automated widget & golden tests across:
- **320 × 640 at 200% text scale**: `practice_test.dart` (`320dp at 200% text: question, review and result fit` — including `AlertDialog(scrollable: true)`), `aurora_v3_u02d_practice_learning_test.dart` (`PracticePage` + `StudyHub`). Zero `RenderFlex` overflow.
- **360 × 800 & 393 × 852 phones**: All 17 phone goldens + `aurora_arena_test.dart` (`long 200% assessment` with `androidTapTargetGuideline` and `labeledTapTargetGuideline`).
- **768 × 1024 & 1366 × 1024 tablets**: Two-column `AttemptScreen` (question + live review map), two-column `ProgressScreen`, two-column `InsightsScreen` (`18_tablet_study_workspace_1366x1024.png`), and keyboard Tab+Space option selection (`aurora_arena_test.dart`).
- **Reduced motion (`disableAnimations: true`)**: Verified `AuroraFlashcardSurface` removes `AnimatedSwitcher` and completes content swap immediately with `hasScheduledFrame == false`.
- **Bangla & Dark mode**: Verified `17_bangla_dark_mode_393x852.png` (`Locale('bn')`, `Brightness.dark`) with `Hind Siliguri` / `Inter` / `TiroBangla` and Bengali numeral formatting (`localDigits`), plus Bangla numeric input (`৪`).

---

## 5. Backend Compatibility Matrix (Including R-02 & R-03 Read-Only Audit)

Read-only inspection of `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-next/docs/v2/r02/LEARNING-MODES-CONTRACT.md`, `r03/EVALUATION-PROTOCOL.md`, and `PROGRESS-CHECKPOINT.md` confirmed the following contract boundary (no backend files were modified):

| Capability | Current UI Worktree (`feature/aurora-v3-ui`) | Backend Track (`Adhyay-AI-next`: F-04/F-05/F-06/R-02/R-03) | Integration Status & Contract Notes |
|---|---|---|---|
| **Practice sets & 5 question kinds** (`mcq`, `true_false`, `numeric` + `unit`, `fill_blank`, `short_answer`) | Fully wired (`POST /v1/assessments`, `POST /v1/attempts`, `POST /v1/attempts/{id}/submit`, `GET /v1/attempts/{id}/result`) | Live on F-04 (`0015` migration, 140 checked questions, deterministic numeric/normalised grading) | **Live & compatible** |
| **Selection modes** (`random`, `adaptive`, `weak`, `mistakes`) & **Timed exams** (`mode: exam`, `time_limit_minutes: 10`) | Fully wired (`PracticeRepository.createSet`, `ExamClock` 15s early auto-submit) | Live on F-04 (server-enforced deadline + 30s grace) | **Live & compatible** |
| **Learning Analytics, Uncalibrated BKT Mastery & Recommendations** | Fully wired (`GET /v1/learning/analytics`, `GET /v1/learning/mastery`, `GET /v1/learning/recommendations`) | Live on F-05 (`bkt-uncalibrated-v1`) | **Live & compatible** |
| **Personalized Study Planner** | Fully wired (`GET/POST /v1/learning/study-plan`, `PATCH .../activities/{id}`, `POST .../recalculate`) | Live on F-05 (`greedy-constrained-v1`) | **Live & compatible** |
| **Flashcards & FSRS-4.5 + Mistake Cards** | Fully wired (`GET/POST /v1/flashcards/decks`, `GET /v1/flashcards/queue`, `POST .../reviews`, `POST /v1/flashcards/from-mistakes`) | Live on F-06 (FSRS-4.5 ratings `1..4` + `duration_ms`) | **Live & compatible** |
| **Textbook-Linked Notes & Quotes** | Fully wired (`GET/POST /v1/notes`, `PATCH/DELETE /v1/notes/{id}`) | Live on F-06 (page-checked passages) | **Live & compatible** |
| **Advanced AI Teacher Learning Modes** (`explain_simply`, `deep_dive`, `step_by_step`, `guide_me`, `summarize`, `test_me`, `correct_understanding`) | UI presentation shells prepared in U-02B; unsupported modes stay gated | Implemented on R-02/R-03 (`POST /v1/tutor/sessions` `mode` + additive `Answer.study` with `reveal`, `items[].kind`, `follow_up_to`) | **Awaiting controlled branch integration** (`Adhyay-AI-next` -> UI branch) |
| **Semantic Short-Answer Grading** | UI truthfully shows server `correct`, `given`, `expected`, `rationale` without claiming semantic grading | Not yet implemented (F-04 uses normalised exact/keyword matching; paraphrases may be marked wrong) | **Requires future backend phase** |
| **Conversation Persistence & Answer Feedback** | Not fabricated in UI | Not yet added to `/v1/tutor/*` v1 contract | **Requires future backend phase** |
| **Advanced Analytics (historical cross-term trends, calibrated BKT, reading-time telemetry)** | UI explicitly notes `"reading time isn't measured"` and BKT is uncalibrated | `reading_time_measured: false`, `bkt-uncalibrated-v1` | **Requires future backend phase** |
| **Gamification (XP, streaks, badges, leaderboards)** | Explicitly excluded from U-02D | Not in backend | **Deferred to separate future phase** |
| **Teacher-Assigned Examinations & Past Board Papers** | Explicitly excluded from U-02D | Not in backend | **Deferred to separate future phase** |

---

## 6. Visual Deliverables & Fixture Transparency

All 18 screenshots and 2 motion recordings under `docs/v2/u02d/` are **fixture-driven Flutter widget renders** using the real bundled `Inter`, `Hind Siliguri`, `Noto Sans Bengali`, and `TiroBangla` fonts and in-process mock adapters (no live production backend calls, no private learner records, no unauthorized NCTB excerpts):

### Screenshots (`docs/v2/u02d/screenshots/`)
1. `01_practice_arena_en_light_393x852.png` — Practice Arena hero, StudyHub 2-column grid, AppLink strip
2. `02_recommended_practice_en_light_393x852.png` — Recommended practice (`NextActivityCard`) + In-progress Continue spotlight
3. `03_mcq_question_en_light_393x852.png` — Multiple-choice question with `A`/`B`/`C`/`D` badges & emerald selection
4. `04_true_false_question_en_light_393x852.png` — True or false question
5. `05_numeric_short_answer_en_light_393x852.png` — Numerical question with `°C` unit suffix & tabular input
6. `06_correct_answer_explanation_en_light_393x852.png` — Correct-answer explanation & verified `EvidencePlate`
7. `07_incorrect_answer_review_en_light_393x852.png` — Incorrect-answer mistake review (`Your answer` vs `Correct answer`, explanation, evidence)
8. `08_exam_overview_en_light_393x852.png` — Chapter card with expanded Timed Examination Overview panel & history ring
9. `09_active_timed_exam_en_light_393x852.png` — Active timed examination with `AuroraExamTimerBadge` countdown
10. `10_exam_results_en_light_393x852.png` — Timed examination results summary (`AuroraV3ProgressRing`, breakdown pills)
11. `11_learning_analytics_en_light_393x852.png` — Learning Analytics dashboard (`AuroraChartContainer` weekly trend, metric tiles)
12. `12_subject_mastery_en_light_393x852.png` — Estimated concept mastery (`AuroraMasteryIndicator`) + distinct `Not enough answers yet` card
13. `13_daily_study_planner_en_light_393x852.png` — Daily Study Planner (exam countdown, overflow callout, Today tasks & actions)
14. `14_flashcard_deck_en_light_393x852.png` — Flashcard deck discovery (`My mistakes` + subject decks + due badges)
15. `15_flashcard_review_en_light_393x852.png` — Flashcard review session (`AuroraFlashcardSurface` + 4 semantic FSRS rating cards)
16. `16_notes_highlights_en_light_393x852.png` — Notes & textbook-linked passage highlights
17. `17_bangla_dark_mode_393x852.png` — Bangla dark mode Practice Arena (`Locale('bn')`, `Brightness.dark`)
18. `18_tablet_study_workspace_1366x1024.png` — Tablet 2-column Learning Intelligence workspace

### Motion Recordings (`docs/v2/u02d/`)
- `practice_journey.mp4` (288 KiB, 588×1278 H.264 30fps, 7.2s) & `practice_journey.gif` (368 KiB, 392×852 15fps): Practice Arena → Start chapter practice → Question 1 selection → Question 2 selection → Review answers → Confirm submission → Results & explanation → Expand source excerpt.
- `study_loop_journey.mp4` (313 KiB, 588×1278 H.264 30fps, 6.6s) & `study_loop_journey.gif` (423 KiB, 392×852 15fps): Study Planner → Mark Today's task done → Flashcards decks → Review due cards → Reveal card flip → Rate Good → Next card reveal → Rate Easy → Session complete.

---

## 7. Remaining Limitations

1. **Short-answer grading** remains normalised string matching on the server (no semantic equivalence grading yet).
2. **Reading-time measurement** is not recorded by the backend (`reading_time_measured: false`); Analytics explicitly labels study time as practice & flashcards only.
3. **Uncalibrated BKT parameters** remain standard defaults until real learner calibration data is collected; mastery bars are explicitly presented as probabilistic estimates.
4. **Notes deep-link to exact PDF page offsets** requires the server's `Note` DTO to include `page_id` / `chapter_id` (currently `Note` exposes `chapter_title` and `printed_page_label` only).
5. **R-02/R-03 learning modes** live on `Adhyay-AI-next` and await controlled branch integration before live activation in the UI worktree.
