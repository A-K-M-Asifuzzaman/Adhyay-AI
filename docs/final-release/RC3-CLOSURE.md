# Release candidate 3: consistency and safety closure (4 Dec 2026)

Closes the confirmed findings of the RC2 adversarial self-review (`RC2_INDEPENDENT_REVIEW_BLOCKED`). No new features. All checks below were done by Claude and are **not independent**.

## 1. Paid-path activation gate

**Correction to the RC2 review.** The review said the paid claim verifier could run without the live gate. It could not: `Settings` already refused `ADHYAY_CLAIM_VERIFIER=hybrid` unless `ADHYAY_TUTOR=openai`, which requires the full gate. The inventory found two real gaps instead:

| Gap | Before (RC2) | After (commit `0772315`) |
|---|---|---|
| Paid embeddings in the app | `ADHYAY_EMBEDDER=openai` with the demo tutor needed only a key and a monthly cap | Every paid path calls `Settings.live_limits()`, which requires activation, an independent review reference and every limit, and refuses paid embeddings outright (live answers use the evaluated hash embedder) |
| NCTB evaluation tool (`services/ingestion/evaluate.py`) | `--tutor openai` / `--embedder openai` sent OCR'd NCTB text to OpenAI with a key and a cap, without any rights check | No paid mode: free and offline only |
| Paid indexing (`services/ingestion/index.py`) | Ledger and cap, rights checked per book, but no owner approval variable | Also needs `ADHYAY_INDEX_APPROVED_CAP_USD`, checked before the key is read |

Inventory of every request to a paid provider (three endpoints: generation and claim checks via the Responses API, embeddings via the Embeddings API) and how each is gated: `docs/phase-e-03/LIVE-ACTIVATION-PREFLIGHT.md`, "Scope of the gate". There is no external reranker.

**Tests** (`services/api/tests/test_paid_activation_gate.py`, 42, all mocked): tutor disabled refuses an independently configured paid verifier; paid embeddings are refused with the demo or the OpenAI tutor; every paid path fails closed without activation, a review reference, a key, or any spending limit; the complete configuration is accepted; an unauthorised source reaches neither the generator nor the verifier; the extractive demo answers with no request leaving the machine; the NCTB evaluation tool rejects every paid option; paid indexing refuses without the approval variable and never reads the key. Run against the RC2 code, the embedding and owner-tool cases fail (the gap) and the generation and verification cases pass (already gated).

**Scientific evidence unchanged.** `semantic_verifier.py`, `claim_check.py`, `grounding.py`, `retrieval.py`, `openai_tutor.py` and the R4/R5 evidence files are byte-identical to RC2. The offline checker gives 61/61 and the 920 stored verifier replies replay to the same decisions. The consumed benchmark was not re-run.

## 2. Instructor demo backend upgrade

The demo previously ran the backend pinned at `0af21ce` (2 Dec), without the semantic verifier, the spending ledger or the response notices. It now runs **application commit `077231543a4c2ca6694b64fecd44de0f543a8d83`** (`0772315`).

| Final instructor configuration | Value |
|---|---|
| Location | `~/Adhyay-AI-Instructor-Demo` on the internal disk; `runtime/` is a `git archive` of `0772315` (alembic.ini, apps, contracts, firebase.json, pyproject.toml, scripts, services, uv.lock); `source-commit` and `PINNED-DEMO-MANIFEST.json` updated |
| Python environment | `~/Library/Application Support/Adhyay/venvs/instructor-rc3-0772315` (internal disk; `uv.lock` SHA-256 `eafc9591…8eece`) |
| Runtime settings | `ADHYAY_ENV=development`, `ADHYAY_DEMO_ENABLED=true`, `ADHYAY_AUTH_MODE=firebase_emulator`, project `demo-adhyay-instructor`, `ADHYAY_RETRIEVAL=hybrid`, `ADHYAY_EMBEDDER=hash`, `ADHYAY_TUTOR=demo`, `ADHYAY_RETRIEVAL_K=2`; no OpenAI variable |
| Ports | API 8016, Auth Emulator 9199 (hub 4411, logging 4511) |
| Database | `adhyay_instructor_ui06r3`, migrated `0012` → `0013` (one new, empty table `ai_spend`) |
| Rollback | Previous runtime kept in `runtime-0af21ce/`, previous launcher in `START_ADHYAY_DEMO.command.before-rc3`; private checkpoint with a database dump at `0012`, the Auth Emulator data and checksums; steps in the package's `RC3-BACKEND-UPGRADE.md` |

**Migration review.** Between `0af21ce` and `0772315` the only migration is `0013_ai_spend` (create one table and two indexes; downgrade drops them). The API contract changed additively only (an optional `notice`, a nullable `cost_usd`).

**Rehearsal (isolated: a restored copy of the instructor database, the PDF blobs and the Auth Emulator data; API 8046, Auth 9229; its own environment).**

| Check | Result |
|---|---|
| Migration and database integrity | `0012` → `0013`; every table's row count identical, plus `ai_spend` (0 rows) |
| PDF storage | Blob checksums identical |
| External SSD | 0 native libraries or open files under `/Volumes` |
| Live AI | Off: `ADHYAY_TUTOR=demo`, no OpenAI variable, `ai_spend` stayed empty |
| HTTP learner journey (`api_smoke.py`) | 19/19: sign-up, 401 without a token, catalogue, library (no NCTB book), chapters, sections, original PDF, AI Teacher session, grounded answer with citations, citation lookup, deterministic provider, off-book refusal, practice assessment without the answer key, submission, server grading, learning event, progress |
| Team-signed APK (`8d2a0ebc…f426`) on the Android 16 emulator, `adb reverse` 8016→8046 and 9199→9229 | Passed: synthetic sign-up; library; reader ("The water cycle"); original page; AI Teacher "Prepared demonstration answer" with 2 sources; cited page "The quote matches this page's text exactly"; off-book refusal; reading progress on Home; Water changes practice, 6 answers, "1 of 6 correct, checked on the server"; profile; dark mode; "You seem to be offline" with Try again when the API tunnel was cut, then a successful retry; sign-out |
| Crash recovery | `kill -9` on the API: back in 4 s |
| Shutdown and startup | Stop released every port; start migrated nothing further; learner rows (3 attempts, 10 turns, 3 events) intact |
| Server errors | None, apart from the intended 503 of `/v1/me` (no server-side profile) |

Two rehearsal observations, neither a defect in the release: (1) the emulator was starved by macOS Spotlight indexing and needed a cold restart; (2) because the rehearsal Auth Emulator used the instructor's project ID, Firebase's export on exit read the **running instructor** emulator's (empty) account list into the rehearsal folder. Export is read-only, and the instructor emulator and its data were confirmed unchanged. Airplane mode does not cut an `adb reverse` tunnel, so the offline check removed the tunnel instead.

**Cutover (after every rehearsal check passed).** Graceful STOP through Terminal (0 accounts exported, matching the checkpoint) → `runtime/.demo-run` moved into the new runtime → runtime swapped → START through Terminal.

| Check on the real instructor demo | Result |
|---|---|
| Readiness | `ready`, migrations current (`0013`) |
| Integrity | Row counts identical to the checkpoint, plus empty `ai_spend`; PDF blobs and APKs byte-identical |
| Isolation | 82 native libraries from the RC3 environment, 0 from `/Volumes`; `ADHYAY_TUTOR=demo`; no OpenAI variable; keep-awake attached to the supervisor |
| Crash recovery | `kill -9`: back in 3 s, still from the internal environment |
| Signed APK on ports 8016/9199 | Synthetic sign-up, library, reader, original page, AI Teacher answer with sources, cited page with the exact-quote check, Water changes practice graded on the server, sign-out |
| Stop and start | Ports released and keep-awake ended on STOP; on START the Auth Emulator imported the account; the same account signed in and its practice result ("1 of 6 correct") was still shown |

A synthetic account `rc3.instructor.check@example.test` (1 practice attempt, 2 turns, 1 progress event) remains in the instructor demo for traceability. Screenshots: `Adhyay-AI-Final-Delivery/evidence/rc3-instructor-backend/` (`rehearsal/` 21, `instructor/` 10).

**Not re-run:** the older debug APK and iOS simulator build in the demo package (built from `0af21ce`). No physical phone.

## 3. Test results (RC3)

| Check | Before (RC2) | RC3 |
|---|---|---|
| Backend `pytest` (code commit `0772315`, disposable database, no key in the environment) | 840 passed | **882 passed** (+42 activation-gate tests); ruff clean; `uv lock --check` OK |
| Flutter `analyze` / `test` (no app change since RC2) | 703 passed, 4 skipped | **No issues; 703 passed, 4 opt-in live tests skipped** |
| Offline R5 evidence checker | 61/61 | **61/61** |
| Stored verifier replies replayed (`test_trace_integrity.py`) | 920 | **920**, same decisions |
| Gate tests against the RC2 code (mutation check) | n/a | Embedding and owner-tool cases fail; generation and verification cases pass |
| Signed APK | Verified; emulator journey | Unchanged (SHA-256 `8d2a0ebc…f426`); journey re-run against the RC3 backend (rehearsal and instructor) |
| iOS journeys | Both passed (RC2) | Not re-run: no app change |
| Paid calls | 0 | **0**; no key read; NCTB untouched |

## 4. Remaining limitations

- No independent review. Every check here is the implementer's own.
- No physical phone; the emulator was heavily loaded by macOS indexing during this run.
- Older debug and iOS builds in the demo package were not re-run against the RC3 backend.
- Evaluation sets remain small and self-authored; NCTB permission is pending; the repository history question is open (`REPOSITORY-PRIVACY-REPORT.md`).
