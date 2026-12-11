# ADHYAY AI V2 — U-02B: Premium AI Teacher & Intelligent Learning Workspace

**Branch:** `feature/aurora-v3-ui`  
**Worktree:** `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-ui`  
**Baseline Checkpoint:** `96b6ecc40df9ac0dcf9029ec63a4fc16003c4280` (U-02A verified shell)  
**Scope:** Aurora 3.0 redesign of AI Teacher (`TeacherScreen`), Evidence & Citations (`EvidencePlate`, quick preview sheet, `SourcePageScreen`), Snap & Solve (`PhotoQuestionScreen`), and deterministic Math Solver (`MathSolverScreen`), plus reusable Aurora 3.0 tutor & math components. Backend APIs, PostgreSQL, Qdrant, RAG models, embeddings, and AppLink services were **not modified**.

---

## 1. Pre-U-02B UI & UX Audit

Inspecting the pre-U-02B tutor workspace (`TeacherScreen`, `EvidencePlate`, `SourcePageScreen`, `PhotoQuestionScreen`, `MathSolverScreen`) revealed:

1. **Generic chatbot / flat form visual hierarchy:** The welcome view opened as a plain left-aligned text block with standard outlined chips and no clear AI Teacher identity, chapter-grounding cue, or visual distinction between AI-generated explanations, verified textbook excerpts, and misconception corrections.
2. **Crowded mobile composer:** On compact phones (`360–393dp`), placing the text field alongside Voice, Math, Photo, and Send buttons squeezed the input field to ~148dp, causing long Bangla words (e.g., `সালোকসংশ্লেষণের`) to break mid-word.
3. **Flat citation presentation:** Evidence cards lacked numbered source badges, scannable verified-status pills, and a quick in-context passage preview sheet prior to leaving the conversation for `SourcePageScreen`.
4. **Disconnected utility workspaces:** `PhotoQuestionScreen` (Snap & Solve) and `MathSolverScreen` used basic vertical `Column` forms with unstyled step lists and lacked quick mathematical symbol insertion or bottom-bar scroll clearance for the Aurora 3.0 floating navigation bar.
5. **Accessibility & motion edge cases discovered and fixed during U-02B:**
   - `AuroraInteractiveCard` wrapped `GestureDetector` inside `Semantics(button: true)` without wiring `onTap`, preventing screen readers from activating cards directly.
   - `_AuroraShimmerSkeletonState` recreated its `AnimationController` inside `didChangeDependencies()`, risking duplicate-ticker assertions on locale/theme changes.
   - `SelectableText` inside short math step containers created `26dp` editable-text semantics nodes below Android's `48dp` tap target guideline; replacing with `SelectionArea(child: Text / Text.rich)` preserves full text copy/selection and `RichText` test contracts while meeting all touch-target guidelines.

---

## 2. Aurora 3.0 Design Rationale & Implemented Architecture

### 2.1 Reusable Aurora 3.0 Components (`apps/mobile/lib/design/aurora/`)
- **`AuroraAiResponseCard`** (`aurora_v3_components.dart`): Upgraded with semantic 3px top accent stripe, flexible `headerWidget`, rich `content` slot, and semantic `AuroraSemanticTone` (backward-compatible with U-01 callers).
- **`AuroraTeacherIdentity`** (`aurora_v3_components.dart`): Calm Deep-Forest → Violet radial emblem with crisp sparkle icon and subtle concentric halo, using a single one-shot bloom entrance (zero continuous background tickers; settles in `0ms` under reduced motion or lightweight appearance).
- **`AuroraLearningModeOption` & `AuroraLearningModeSelector`** (`aurora_v3_components.dart`): Reusable horizontal mode selector honoring `available` flags, `48dp` touch targets, semantic selection state, and subtle haptics — ready for R-02 backend integration without fabricating unavailable modes in production UI today.
- **`AuroraMathExpressionView`, `AuroraMathStepCard`, `AuroraMathSymbolBar`** (`aurora_v3_components.dart`): Tabular-figure mathematical display card, numbered step cards with `SelectionArea`, and a single-row horizontally scrollable `48dp` symbol insertion bar (`+ − × ÷ = ^ ( ) % x`).
- **Motion & Accessibility Fixes** (`aurora_v3_motion.dart`): Added `onTap` semantics forwarding to `AuroraInteractiveCard` and lifecycle-safe single `AnimationController` initialization in `_AuroraShimmerSkeletonState`.

### 2.2 AI Teacher Workspace (`teacher_screen.dart`)
- **Welcome Hero (`_WelcomeHero`):** Distinctive `AuroraTeacherIdentity`, `"Aurora Intelligence"` badge, real curriculum metadata (book title, class, edition year, Demo vs Verified pill), and real connected quick actions (Snap & Solve, Math Solver, Back to Reading, Library). Zero fabricated stats or fake chat history.
- **Learning Context & Suggestions:** Elevated chapter-scope switcher card (`_LearningContext`) and tactile prompt suggestions (`_Suggestions`) grounded in real chapter metadata.
- **Truthful Answer-Generation Stepper (`_Sending`):** Reflects actual backend SSE stages (`retrieving` → `verifying` → `answering`, or truthful generic starting state when stage is absent). Shows a single progress ring on the active stage only (`auroraLoadingValue(context)` under reduced motion), calm static content placeholders, honest `_UncheckedDraft` framing for partial SSE `delta` tokens, and working `Stop` button.
- **Structured Educational Answers (`_Answer`):** Wrapped in `AuroraAiResponseCard` with semantic `AnswerKindNote`:
  - **Violet (`aiContent`)**: AI explanation checked against cited pages.
  - **Emerald (`verifiedEvidence`)**: Direct verified textbook excerpts.
  - **Amber (`warning`)**: False-premise / misconception correction (`"Your book says otherwise"`) or AI-unavailable fallback.
  - **`_EducationalClaim`**: Renders readable English, Bangla, and mixed-language prose, highlights equations/chemical formulas with tabular figures, preserves inline `[1]`/`[১]` citation markers and `SelectionArea` copyability.
  - **Truthful Actions:** Copy Answer (`Clipboard.setData` + haptic + snackbar confirmation), Edit Question, Follow-up (when online/supported), and `ListenBar` (read aloud + slower toggle).
- **Responsive Intelligent Composer (`_Composer`):** Adapts cleanly to phone widths and `200%` text scaling. When Snap & Solve or Math Solver tools are active on phones (`width < 480dp` or large text), Row 1 pairs a full-width multiline `TextField` with the circular violet `Send` button (`Icons.arrow_upward`), while Row 2 aligns the active chapter scope with `Voice`, `Math`, and `Photo` (`48×48dp` targets). Draft preservation across tab switches and keyboard dismissal remain intact.

### 2.3 Evidence, Citations & Source Page (`evidence_plate.dart`, `source_page_screen.dart`)
- **`EvidencePlate`:** Elevated Aurora 3.0 card with Deep-Forest tabular index badge, printed & PDF page labels, semantic verified/unverified pill, verbatim `SourceCredit`, collapsible bordered editorial excerpt (`ExpansionTile`), `OutlinedButton.icon` (`"Open page ..."`), and a new **Quick Source Preview Sheet** (`showAuroraV3BottomSheet`) allowing students to inspect the cited passage without losing their scroll position before opening the full source page.
- **`SourcePageScreen`:** Elevated `_SourceHeader` with book title, class/edition/revision provenance, semantic `_MatchBanner` (explicitly noting that quote matching checks wording, not answer truth), editorial `_QuoteCard`, framed `PdfPageImage` with `Zoom page` (`Icons.zoom_in`), and `_PageText` preserving exact UTF-16 `utf16Range` highlight spans and all catalogue/rights/revocation access checks.

### 2.4 Snap & Solve (`photo_question_screen.dart`)
- Guided Aurora 3.0 workspace preserving every privacy and learner-isolation guarantee:
  - Tinted local-only privacy notice (`photoLocalOnly` + `photoNotice`).
  - Camera & Gallery capture card with framed preview, `Retake`, and `Remove` (temporary file discarded on dispose if unsaved).
  - Explicit-consent `"Read the question"` OCR card (`POST /v1/photo/text` is invoked **only** on explicit tap; Tesseract confidence pill is rendered **only** when `mean_confidence != null`; extracted text is editable with direct `"Solve step by step"` and `"Ask the AI Teacher"` handoffs).
  - Optional local note + device-only saved photo list isolated per `sessionOwnerProvider`.

### 2.5 Deterministic Math Solver (`math_solver_screen.dart`)
- Elevated Aurora 3.0 mathematical workspace with `AdhyayTextField`, `AuroraMathSymbolBar`, full-width `"Solve step by step"` button, truthful supported-operations badges matching `services/api/math_solver.py` verbatim (`Arithmetic`, `Fractions`, `Percentages`, `Powers`, `Linear & quadratic`), `AuroraMathExpressionView`, numbered `AuroraMathStepCard`s, and Emerald Final Answer banner. Supports English (`0-9`) and Bangla (`০-৯`) numerals and preserves deterministic SymPy validation.

---

## 3. Frontend-to-Backend API Compatibility Matrix

No backend code, schema, embedding pipeline, or endpoint was modified in U-02B. Every active UI control maps directly to an existing verified endpoint; unsupported capabilities are intentionally excluded from production UI and documented below for **R-02** integration.

| Feature / Capability | Frontend Surface | Current Backend Endpoint & Payload | Status Today | Required R-02 Integration Contract (When Ready) |
| :--- | :--- | :--- | :--- | :--- |
| **Start tutor session** | `TeacherController` (`ApiTutorRepository`) | `POST /v1/tutor/sessions` `{ book_id, edition_id, chapter_id, mode: "explain" }` | **Active** (`mode` defaults to `"explain"`) | Pass selected mode ID (`"explain"`, `"guided_lesson"`, `"hint"`, `"practice_review"`, `"exam_review"`, `"remediate"`, `"compare_chapters"`). |
| **Ask / Follow-up turn** | `_Composer`, `_Answer` | `POST /v1/tutor/sessions/{id}/turns` `{ question, language: "bn"\|"en", allow_broader_scope: false, follow_up_to? }` | **Active** | Optionally return `mode_applied` in turn metadata so UI can display which pedagogy generated the answer. |
| **SSE Processing Stages & Draft** | `_Sending`, `_UncheckedDraft` | `GET /v1/tutor/turns/{id}/events` — `status`: `"retrieving" \| "verifying" \| "answering"`, `delta`, `complete` | **Active** | UI strictly reflects backend-emitted stages; any new stage strings should include stable enum codes in `status` events. |
| **Grounded Answer & Citations** | `_Answer`, `EvidencePlate`, `SourcePageScreen` | `Answer` payload: `answer_status` (`grounded\|partial\|not_found\|unsupported`), `notice` (`ai_unavailable\|usage_limit\|misconception\|null`), `claims[]`, `citations[]`, `limitations[]`, `usage` | **Active** | Support optional structured blocks (`key_takeaways`, `definitions`, `tables`) in `Answer` if R-02 emits them; preserve `claims[]` + `citations[]` compatibility. |
| **Learning Mode Selector** | `AuroraLearningModeSelector` (reusable component built & tested; **hidden** from live `TeacherScreen` until R-02 differentiates modes) | `SessionCreate.mode` schema accepts 7 values, but backend currently routes all modes identically | **UI component ready; excluded from live screen to stay truthful** | Add `GET /v1/capabilities` or `tutor_modes: string[]` in `/v1/health` / session response listing actually differentiated modes, e.g. `["explain", "guided_lesson", "hint", "practice_review"]`. Frontend will bind `AuroraLearningModeSelector` only to server-advertised modes. |
| **Snap & Solve OCR** | `PhotoQuestionScreen` | `POST /v1/photo/text` `{ image_base64, content_type, languages: "bn+en", consent: true }` → `{ text, mean_confidence }` | **Active** (explicit user consent required; not stored on server) | No change required; optional structured math-LaTeX extraction field if added in future. |
| **Deterministic Math Solver** | `MathSolverScreen` | `POST /v1/math/solve` `{ problem, language }` → `{ normalized, steps[], answer }` | **Active** (SymPy deterministic engine) | No change required. |
| **Page Bookmarks / Notes** | `SourcePageScreen` (`savePageNote`) | `POST /v1/learning/notes` (via `learningRepositoryProvider.addNote`) | **Active** | Preserve existing page-note contract. |
| **Conversation History & Restoration** | — | No `GET /v1/tutor/sessions` list/detail endpoint in current API | **Excluded** (not faked) | `GET /v1/tutor/sessions?limit=&cursor=` → `{ items: [{ session_id, book_id, chapter_id, mode, title, updated_at, turn_count }] }` and `GET /v1/tutor/sessions/{id}/turns` → `{ turns: [...] }`, scoped strictly to authenticated learner ID. |
| **Answer Feedback / Thumbs** | — | No feedback endpoint | **Excluded** (not faked) | `POST /v1/tutor/turns/{id}/feedback` `{ helpful: bool, reason?: string }`. |
| **Server-Side Turn Cancel** | `_Sending` Stop button | Client closes SSE stream (`StreamSubscription.cancel()`) | **Active client-side** | Optional `POST /v1/tutor/turns/{id}/cancel` to abort server-side LLM generation early. |
| **Image Crop / Rotate** | `PhotoQuestionScreen` | Not implemented in Flutter dependencies | **Excluded** (not faked) | Add lightweight client cropper only when explicitly scoped. |

---

## 4. Visual Evidence & Fixture Transparency

All 14 screenshots under `docs/v2/u02b/screenshots/` and the animation recording (`docs/v2/u02b/ai_teacher_journey.mp4` and `.gif`) are **fixture-driven Flutter visual verification captures** rendered with the real Flutter engine, real bundled **Inter + Hind Siliguri + Noto Sans Bengali** fonts, and real demo textbook PDF page renders (`PageImageRenderer`), using controlled `ControlledTutor` / `demoBundle` / `FakeStudyTools` fixtures rather than live production LLM API calls.

| # | Capture | Scenario & Fixture Basis |
| :-: | :--- | :--- |
| 01 | `screenshots/01_welcome_en_light_393x852.png` | AI Teacher welcome state (EN Light, 393×852) — real `demoBundle` metadata + `FakeStudyTools` quick actions |
| 02 | `screenshots/02_conversation_en_light_393x852.png` | English conversation (checked AI explanation, Violet verified card, `ControlledTutor`) |
| 03 | `screenshots/03_conversation_bn_light_393x852.png` | Bangla conversation (real `demoBundle` grounded Bangla answer & Bengali numerals `[১]`, `[২]`) |
| 04 | `screenshots/04_detailed_educational_answer_393x852.png` | Detailed step-by-step educational explanation with chemical formula formatting (`ControlledTutor`) |
| 05 | `screenshots/05_multiple_citations_393x852.png` | Multi-citation answer + action bar (`Edit question`, `Copy`, `Read aloud`, `Slower`) + expanded `EvidencePlate` |
| 06 | `screenshots/06_false_premise_correction_393x852.png` | False-premise / misconception correction (Amber `"Your book says otherwise"` card, `ControlledTutor`) |
| 07 | `screenshots/07_insufficient_evidence_393x852.png` | Insufficient-evidence abstention (`"Your book doesn't answer this"`, `ControlledTutor`) |
| 08 | `screenshots/08_loading_stage_393x852.png` | Truthful SSE processing stepper (`retrieving` checked, `verifying` active, `answering` pending, `Stop` button) |
| 09 | `screenshots/09_keyboard_composer_393x852.png` | Keyboard-open intelligent composer with mixed Bangla + chemical formula (`সালোকসংশ্লেষণের সমীকরণ কী? 6CO₂ + 6H₂O`) |
| 10 | `screenshots/10_snap_and_solve_393x852.png` | Snap & Solve with textbook photo preview, explicit consent notice, `90%` confidence badge, editable OCR text & handoffs |
| 11 | `screenshots/11_math_solver_393x852.png` | Math Solver with symbol bar, supported badges, numbered step cards & Emerald `Answer: x = 4` card |
| 12 | `screenshots/12_source_page_preview_393x852.png` | `SourcePageScreen` in Bangla with highlighted cited passage & real rendered textbook PDF page |
| 13 | `screenshots/13_dark_mode_bn_393x852.png` | Midnight Dark theme Bangla AI Teacher conversation |
| 14 | `screenshots/14_tablet_layout_1366x1024.png` | Tablet 1366×1024 extended navigation rail + side-by-side answer and Sources column |
| — | `ai_teacher_journey.mp4` / `.gif` | Real 30fps Flutter frame recording (209 frames, 6.97s): Welcome → Ask → SSE Stages → Checked Answer → Expand Source → Preview Sheet → Full Source Page |

---

## 5. Verification Summary

- **Formatting (`dart format`):** Clean across all modified Dart files.
- **Static Analysis (`flutter analyze`):** **0 issues**.
- **Full Non-Golden Regression Suite (`flutter test -j 1 --exclude-tags golden`):** Complete suite re-run after final visual polish (all unit, widget, AI Teacher, Snap & Solve, Math Solver, Source/Citation, Privacy/Access, Navigation, Responsive, and Accessibility F1–F7 checks).
- **U-02B Visual Goldens (`test/visual/aurora_v3_u02b_goldens_test.dart`):** **14/14 passing**.
- **U-02A Historical Shell Baselines (`test/visual/aurora_v3_shell_goldens_test.dart`, read-only audit):** **8/8 non-AI-Teacher screens match pixel-for-pixel** (Home EN/BN Light/Dark, Profile, Compact 360×800, Tablet 1024×1366, Wide 1280×800); **3/3 AI Teacher captures differ intentionally** due to the U-02B redesign. All historical U-01 and U-02A baseline PNGs remain preserved untouched.
- **Performance & Rendering:** Zero infinite background animations on idle tutor surfaces; single `AnimationController` lifecycle in shimmer skeleton; reduced-motion settles in `0ms` with `hasScheduledFrame == false`; single-threaded `-j 1` test runs kept host CPU impact minimal alongside background services.
