# I-01A integration readiness

**Verdict: I01A_PARTIAL.**

**Ready:**
- the backend, the UI and the NCTB index combine without conflicts at the checkpoints below;
- the backend serves the real NCTB library to the app's own API client and to live API checks.

**Not yet done:** owner approval to build the combined tree, then running the UI-driven journeys on it.

All findings come from non-mutating checks. No branch was merged, cherry-picked, pushed or rewritten, and the Gemini worktree was only read.

## 1. Checkpoints (re-verified 11 Dec 2026)

| Track | Worktree | Branch | Commit | Clean |
|---|---|---|---|---|
| Backend (R-03 + I-01A) | `Adhyay-AI-next` | `feature/v2-next-phase` | `e9f02e6` (plus I-01A hardening & documentation closure commit) | yes |
| Aurora 3.0 UI (U-01–U-02E) | `Adhyay-AI-ui` | `feature/aurora-v3-ui` | `0a89830` (advanced cleanly from `a70281f` with U-02E completed: `f69f19c`, `ff36d96`, `0a89830`) | yes |
| NCTB corpus | `Adhyay-AI-n01` | `feature/n01-nctb-corpus` | `e9a5ae5` | yes |
| AppLink | `Adhyay-AI-v2` | `feature/appquest-omnichannel-learning` | `9b90107` | yes |

**Ancestry:**
- backend, UI and NCTB share `48325d6e2545a599a1b9b0c3b8d73df3efd02c58` (the N-01B checkpoint);
- backend and AppLink share `5629796a263d42448165c465aec74fe0cc1a5586`, so the backend already contains AppLink up to its submission.

| Since the shared base | Commits |
|---|---|
| Backend | 24 + I-01A closure |
| UI (through U-02E) | 19 |
| NCTB | 1 (the verify fix) |
| AppLink | 3 (edge logging and documents) |

## 2. Conflict analysis (`git merge-tree`, no worktree touched)

| Merge (verified against latest UI `0a89830`) | Result | Resulting tree |
|---|---|---|
| backend (`e9f02e6`) + UI (`0a89830`) | clean | `0710c99` |
| backend (`e9f02e6`) + NCTB (`e9a5ae5`) | clean | `c1869fd` |
| backend (`e9f02e6`) + AppLink (`9b90107`) | clean | `620a0a5` |
| UI (`0a89830`) + AppLink (`9b90107`) | clean | `ef176f6` |
| backend + UI (`0a89830`) + NCTB (`e9a5ae5`) (chained, academic target) | clean | `a0f4de5` |
| backend + UI (`0a89830`) + NCTB (`e9a5ae5`) + AppLink (`9b90107`) (chained) | clean | `ed8d3bc` |

**Files changed on more than one branch: none (0 overlapping files).**
- The UI branch (including U-02E) changes only `apps/mobile/**` and `docs/v2/u0*/**`.
- The backend branch changes no Flutter file.
- The AppLink commits touch only the edge script, its test and AppLink documents.

**Semantic checks, beyond file conflicts:**

| Area | Finding |
|---|---|
| Flutter dependencies | UI adds only the bundled Hind Siliguri font (pubspec assets); no package changes |
| Shared contract fixtures | The Flutter tests read `contracts/examples/{grades,rights}.json` and `error-*.json`. None changed on the backend. R-03 changed `capabilities.json` and `feedback.json` and added conversation examples; no Flutter test reads them. |
| New error code `cancelled` | The Flutter client keeps codes as strings, so it passes through as an unknown code. **Do not add `error-cancelled.json`** until the app's `statusFor` table knows `cancelled`, or the UI's contract test would fail. |
| Generated contract | `contracts/openapi.yaml` is backend-owned and only additive since `48325d6` |
| Configuration | No new required settings. The NCTB library needs `ADHYAY_RETRIEVAL=multilingual`, `ADHYAY_CORPUS_QDRANT_URL`, the three local model snapshots and `ADHYAY_BLOB_DIR` (see [STARTUP.md](STARTUP.md)). |

## 3. Database migrations

**The combined chain is linear:** 0001–0020, no duplicate numbers, a single head at `0020` (R-03 conversations and feedback).

| Branch | Head |
|---|---|
| Backend | 0020 |
| UI | 0019 (inherited; it adds none) |
| NCTB | 0019 |
| AppLink | 0017 |

**0020 is additive:**
- nullable columns on `tutor_sessions` and `tutor_turns`;
- a new `tutor_feedback` table;
- one index.

It upgrades in place and downgrades cleanly (round trip tested).

**The AppLink callback database** (`adhyay_v2_journey`) is served from the AppLink branch at 0017. It must **not** be migrated by the integrated app: AppLink stays separate.

## 4. Frontend ↔ backend API compatibility

The UI's own matrices (U-02B, U-02C, U-02D) are compared with what the backend serves now. The U-02D report says conversation persistence and feedback are "not yet added": R-03 added them. Full guide: [../r03/FRONTEND-INTEGRATION.md](../r03/FRONTEND-INTEGRATION.md).

| Capability | UI at `0a89830` (U-02E) | Backend now | Integration requirement |
|---|---|---|---|
| Learning modes | `AuroraLearningModeSelector` built, disabled for unavailable modes | `GET /v1/capabilities` → `data.tutor_modes[{id, available}]`; per-turn `mode`; turn response `data.mode` | Bind selector exclusively to entries with `available: true` (`explain`, `explain_simply`, `deep_dive`, `step_by_step`, `guide_me`, `summarize`, `test_me`, `correct_understanding`). Hide legacy unavailable IDs (`guided_lesson`, `hint`, etc.). Send `mode` on session or per-turn POST; render `data.mode` from response (a follow-up can switch mode). |
| `Answer.study` payloads | Presentation shells ready | `Answer.study = {mode, reveal, items[{kind, text, citation_ids, template}], problem?}` | Render structured items by `kind` (`definition`, `example`, `point`, `cause`, `effect`, `step`, `summary`, `hint`, `question`, `feedback`, `verdict`, `correction`, `support`, `math_step`, `math_answer`); tap `citation_ids` to open the cited page. |
| Conversation creation | `POST /v1/tutor/sessions` | unchanged + optional `mode` | Pass optional session default `mode`; keep `scope` unchanged. |
| History and pagination | Not built (intentionally not faked) | `GET /v1/tutor/sessions?limit=20&cursor=...` (`items[{id, title, mode, book_id, revision_id, chapter_ids, grade, medium, created_at, updated_at, turn_count, available}]`, `next_cursor`) | Use backend field names (`id`, `chapter_ids`, `next_cursor`). Render `available: false` rows disabled ("This book is no longer available") without opening turns. |
| Restore learner scope | Not built | `GET /v1/tutor/sessions/{id}` (returns `scope`) + `GET /v1/tutor/sessions/{id}/turns?limit=20&cursor=0` | Restore class, medium, edition, book, revision, and chapters from `scope`; handle `403 forbidden` (revoked book) and `503 dependency_unavailable` cleanly. |
| Rename / delete | Not built | `PATCH /v1/tutor/sessions/{id} {title}` (1–120 chars); `DELETE /v1/tutor/sessions/{id}` | Require explicit confirmation before irreversible `DELETE`; remove conversation immediately on `{deleted: true}`. |
| Answer feedback | Not built | `POST /v1/feedback` (`Idempotency-Key: fb-<turn_id>`, `{turn_id, rating, comment?}`) — upsert one rating per answer (`helpful`, `unhelpful`, `incorrect_explanation`, `incorrect_citation`, `too_difficult`, `too_simple`); `DELETE /v1/feedback/{id}` | Map UI helpful/reason controls to the six contract `rating` values + optional `comment` (<= 1,000 chars); hydrate existing rating from turn `feedback`. |
| Server-side vs client cancel | Stop closes local SSE stream (`client_cancelled`) | `POST /v1/tutor/sessions/{id}/cancel {idempotency_key}` (`cancelled` / `not_running`); pending `POST .../turns` returns `409 cancelled` | On Stop, invoke `/cancel` with the exact turn `Idempotency-Key` in addition to closing the stream; preserve user draft on `409 cancelled`; never claim "cancelled before cost". |
| SSE events | `start`, `status` (`retrieving`/`verifying`/`answering`), `citation`, `delta`, `complete` | unchanged | none |
| Contextual follow-ups | Sends `follow_up_to` | Answered from previous answer's verified pages without re-searching ("explain more simply", "second point", "another example", "compare them", "continue", "test me on this", hints) | Always attach `follow_up_to: <previous turn id>` on in-thread replies so follow-up routing and `Test Me` / `Guide Me` state work. |
| Citations & permissions | `EvidencePlate`, `SourcePageScreen` | unchanged; definition questions prefer defining page; restored turns re-verified under current grants | Preserve exact `source_page_id` and revocation checks; never expose "access denied" vs `404 not_found` on cross-learner IDs. |
| Guide Me withholding | Presentation shell | `study.reveal == "on_request"` until learner asks "show me the answer" (`reveal` becomes `"immediate"`) | Withhold excerpt block while `reveal == "on_request"`; provide "Another hint" and "Show me the answer" quick follow-ups using `follow_up_to`. |
| Test Me reveal rules | Presentation shell | `study.reveal == "after_attempt"`; learner reply sent via `follow_up_to` returns `feedback` (`correct`/`incorrect`) + `support` | Keep supporting excerpts hidden while `reveal == "after_attempt"` until the learner submits a reply turn. |
| Library, catalogue, personal PDF, practice, planner, flashcards, notes, analytics, auth, onboarding, profile | Live and compatible (U-01 through U-02E) | unchanged | Point app at library API (`:8301`) for NCTB books or demo API (`:8000`) for demo practice bank. |

Not in scope (UI's future requests): a recent-books list (`GET /v1/library`), cover images, passage-offset ask, semantic short-answer grading.

## 5. Live verification completed (real backend, I-01A)

The backend ran the R-03 + I-01A code on disposable databases, with real Firebase Auth Emulator tokens, from an isolated stack ([STARTUP.md](STARTUP.md)).

**A. Flutter live-backend tests: 4/4 pass.** These are the four skipped in every normal run. They use the app's own Dart API client over real HTTP against the demo stack.
- **What they cover:**
  - S5: a grant revoked on the server is refused everywhere;
  - F04: Stop before dispatch saves nothing; Stop after acceptance saves once;
  - F03: concurrent cold renders download the real PDF into one verified file;
  - isolation with a really disabled account.
- **Run** from detached worktrees of `a70281f` and again of `0a89830` (U-02E), both 4/4 (Gemini's worktree untouched):
  `flutter test test/live --dart-define=ADHYAY_LIVE=true --dart-define=ADHYAY_LIVE_DB=adhyay_i01a_live`
- **Prerequisites:** the Auth Emulator on 9099, the API on 8000, and a disposable database named `adhyay_*_live` or `adhyay_*test*` carrying the disposable marker; the tests read rows back with `psql`.

**B. Live API checks over the real NCTB library: 38/38 pass** (`scripts/eval/i01a_live_api.py`). Two emulator learners against the library API (160 books, the verified Qdrant collection, local models):
- the official catalogue → add to library → available;
- a wrong SHA-256 is refused;
- English, Bangla and Banglish questions, a multi-part question and a follow-up, all from the right pages with verified citations;
- SSE event order; a citation opens its page and the quote is on it;
- maths steps; Bangla Test Me (the R-03 failing phrase) with correct and wrong replies graded; Guide Me over three turns; Correct My Understanding in Bangla;
- history, restore, rename, feedback and delete;
- every cross-learner path is 404, and learner B cannot open a book not in B's library;
- a real cancel during a running turn (`cancelled` → 409) and an idempotent second cancel.

The first run hit one `504` while a CPU-heavy evaluation ran on the same machine. Re-run on an idle machine with a freshly started server: 38/38, first turn 1.6 s. A second post-hardening verification run of `scripts/eval/i01a_live_api.py` (with graceful non-202 error recording and strict nonzero exit on failure) also passed **38/38** in 19 s on the idle machine. Both the contested-load 504 failure and the idle-machine passes are preserved here; performance acceptance under load remains open (see §8).

**13 Dec:** the checks fell to 18/38 (tutor turns 503) because Docker's disk image had been deleted while Docker was quit, taking both Qdrant collections with it (see [r03/OPERATIONS.md](../r03/OPERATIONS.md#13-dec-incident-docker-disk-image-lost)). After the owner-approved restore (pinned container, fixture copied back, library re-embedded and verified: 65,116 points, 0 missing, stale, orphaned or bad), the checks passed **38/38** again in 18 s against the same server. Both collections are now snapshotted to the SSD with checksums.

**C. Textbook availability, as a new learner sees it through the API** ([textbook-availability.json](textbook-availability.json)):
- 162 PDF books in the official catalogue (264 listings: Class 9–10 books appear under both 9 and 10);
- **160 offered "Add to library"**, matching the database (160 books, 89,384 blocks) and Qdrant (65,116 points, green; restored and re-verified 13 Dec);
- **2 "official link" only**: Class 6 Sanskrit and Class 9–10 History of Bangladesh and World Civilization, refused for PDF form content (the safety rule is kept);
- catalogue oddity: the Sanskrit book is listed under the English version with a Bangla title.

**D. Verified NCTB practice-bank limitation & future development proposal:**
Direct PostgreSQL inspection confirms the exact separation between the real NCTB library and the demonstration bank:
- `adhyay_i01a_library_test` (cloned from `adhyay_n01_library`): **160 `source_revisions`, 0 `practice_questions`, 0 `practice_assessments`**.
- `adhyay_i01a_live` (demo seed): **1 `source_revision`, 6 `practice_questions`** (self-authored demonstration question bank).

No unverified bulk questions are generated during I-01A. A dedicated follow-on phase (**Q-01: Reviewed NCTB Practice Bank**) should build a teacher-reviewed, source-grounded bank per book/chapter covering:
1. **Supported item kinds**: MCQ, True/False, Fill in the blanks, Numerical (tolerance + unit aware), and Short-answer (rubric/key-point grounded).
2. **Chapter-scoped structure**: Linked to `(book_id, revision_id, chapter_id, source_page_id)` so revocation of a revision automatically withdraws dependent items.
3. **Source-grounded explanations**: Every answer key and rationale must carry verified passage citations (`source_page_id` + exact quote offset) checked by the existing verification gate.
4. **Reviewed approval workflow**: `draft → teacher_reviewed → approved → published` states with reviewer attribution; unapproved drafts are never served to learners.
5. **Curriculum & difficulty metadata**: Grade (6–10), medium (`bangla`/`english`), subject, chapter/topic tag, Bloom level, and calibrated difficulty tier (`foundational`, `standard`, `challenge`) to feed adaptive practice and mastery estimation accurately.

**Accuracy and limits:**
- Arabic-script OCR remains weak (Islamic Studies); no configuration tried helped.
- Not every catalogue entry is available to the AI Teacher: only books the learner has added.
- Personal PDFs (not official books) stay on the device; they are read locally and never uploaded. That is client behaviour, covered by the UI's tests.
- Practice, exams, the planner, flashcards and notes use the self-authored demonstration question bank until Q-01 is built.

## 6. Proposed integration procedure and rollback (needs owner approval)

> **Superseded (13 Dec).** The owner integrated the branches on 11 Dec through GitHub pull requests #2–#6 into `dev` (then #1 `dev` → `main` and #7 `main` → `dev`). The integrated code is `dev`; see §9. The procedure below is kept as the record of what was proposed.

Combined-code testing needs the branches applied together in an isolated worktree. **Do not run these commands until the owner authorizes the integration step.** AppLink (`9b90107`) is excluded from the academic presentation branch and its independent callback service on `:8200` remains untouched.

### A. Create isolated integration worktree and merge (local only)

```sh
# 1. Create isolated worktree from the verified I-01A backend checkpoint
git -C "/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-next" worktree add \
  -b integration/i01a "/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-integration" HEAD

cd "/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-integration"

# 2. Merge latest completed Aurora 3.0 UI (U-01..U-02E) and NCTB verify fix (0 conflicts simulated)
git merge --no-ff 0a898304743eca405b21d379f87d457dc765bca2 -m "merge: integrate Aurora 3.0 UI (U-01..U-02E) into integration/i01a"
git merge --no-ff e9a5ae5ce303386255c29eb473f99f790c5c9e4c -m "merge: integrate NCTB corpus verification fix into integration/i01a"
```

*(Optional for hackathon-only builds: `git merge --no-ff 9b901071c6262276eaffc7d96252b2277d3da1a6` — also verified conflict-free.)*

### B. Disposable integration test database configuration

```sh
export PGHOST="$HOME/Library/Application Support/Adhyay/v2-f02" PGPORT=55480
createdb adhyay_integration_test
psql -d postgres -c "COMMENT ON DATABASE adhyay_integration_test IS 'adhyay-disposable-test-database'"
ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_integration_test alembic upgrade head
```

Never point tests at `adhyay_n01_library`, `adhyay_v2_journey`, or any unmarked database.

### C. Verification on `integration/i01a`

1. **Backend:** `ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_integration_test pytest` (full suite + `test_contract.py` + `test_migration_safety.py`).
2. **Flutter:** `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, full `flutter test -j 1 --exclude-tags golden`, Aurora goldens, and the 4 live-backend tests (`flutter test test/live --dart-define=ADHYAY_LIVE=true --dart-define=ADHYAY_LIVE_DB=adhyay_i01a_live`).
3. **Live UI journeys:** Point the Flutter app at the library API (`:8301`) and execute [LIVE-E2E-TEST-PLAN.md](LIVE-E2E-TEST-PLAN.md) on iOS Simulator and Android emulator, plus [ACADEMIC-PRESENTATION.md](ACADEMIC-PRESENTATION.md) dry run.

### D. Rollback procedure

Because `integration/i01a` lives in its own worktree and no existing branch (`feature/v2-next-phase`, `feature/aurora-v3-ui`, `feature/n01-nctb-corpus`, `feature/appquest-omnichannel-learning`) is moved:

```sh
git -C "/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-next" worktree remove \
  "/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-integration"
git -C "/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-next" branch -D integration/i01a
dropdb -h "$HOME/Library/Application Support/Adhyay/v2-f02" -p 55480 --if-exists adhyay_integration_test
```

Nothing is pushed or rewritten.

## 7. Owner approvals required

1. ~~Create the `integration/i01a` branch and perform the merges in §6.~~ Done differently: merged into `dev` through PRs #2–#6 (§9).
2. Docker Desktop update settings ([../r03/OPERATIONS.md](../r03/OPERATIONS.md)); unchanged until approved.
3. ~~Any push or pull request of the integrated branch.~~ Done (PRs #1–#7).
4. AppLink: support's fix for registration (case numbers in the AppLink evidence) before any SMS demonstration.

## 8. Remaining blockers

- **20-learner p95** 7.4 s burst and 8.3 s sustained, against the 6 s target. The GPU reranker is saturated (P-01).
- **Cancellation tracking is per process**; several API workers need a shared registry.
- **The UI-driven journeys** on the integrated code (`dev`) are not yet run. The Android emulator has no system image or virtual device (§9).
- **AppLink** registration and SMS delivery are provider-blocked; only API connectivity is verified.
- **No practice question bank for NCTB books**; no teacher review of answers or modes.
- **Known R-03 quality limits:** false-premise substitutions, and negation scope ("cannot with a ruler").

## 9. Closure record (13 Dec 2026)

**Integrated code.** PRs #2–#6 merged the five branches into `dev` on 11 Dec; #1 merged `dev` into `main` and #7 brought `main` back into `dev` (`80237a7`). Every I-01A commit up to `9f18042` is in `dev` and `main`. The Qdrant recovery documentation was added afterwards through its own pull request.

**Candidate checks** (`dev` plus documentation only; the code is identical to `dev`):

| Check | Result |
|---|---|
| `make check` (ruff lint and format) | pass |
| `pytest -q -rs` (whole repository, empty disposable database) | 1,137 passed, 0 skipped, 0 failed (5 min) |
| OSV check of both lockfiles | pass (231 packages) |
| OpenAPI drift | none |
| Live API checks, candidate server started fresh from this tree | 30/38 cold: the first turn took 15.1 s and hit the 15 s turn timeout (504), and seven dependent checks failed; **38/38** warmed (17 s) |
| Live API checks, the running library API (`:8301`) | 38/38 (28 s) |
| `scripts/ops/check_services.sh` | 18/18 |

The running API on `:8301` was started on 11 Dec from the working tree before `c03351f` was committed, so its exact code cannot be tied to a commit; the candidate server above is the check of the committed code.

**Qdrant.** Both live collections pass `corpus_index --verify` against their source chunk files (library 65,116 against `library-chunks.jsonl`, fixture 65,648 against `fixture-chunks.jsonl`; 0 missing, stale, orphaned or bad). Both SSD snapshots pass their SHA-256 checks and restore cleanly in an isolated container (r03/OPERATIONS.md).

**CI is red on `dev` and `main`** since the merges, for reasons outside I-01A's code:
- backend: the test-database guard refuses the GitHub Actions PostgreSQL service address (172.18.0.2), so collection stops with 40 errors;
- mobile: `dart format` changes five files;
- goldens: 282 macOS golden comparisons differ.

**Not done in I-01A:**
- the tap-through of the UI journeys in LIVE-E2E-TEST-PLAN.md;
- SMS (provider-blocked);
- the 20-learner p95 target (7.4 s burst, 8.3 s sustained against 6 s).

**Tap-through prerequisites:**
- iOS: Xcode 26.5 with iOS 26.5 simulators is available.
- Android: the Android emulator has no system image and no virtual device. They were removed on 12 Dec, the same night Docker's disk image was deleted, and need a download (about 1–2 GB) before an Android run.
- Run the two one at a time: together they exhaust memory on this machine.
- Warm the API with one question before the first timed step.

