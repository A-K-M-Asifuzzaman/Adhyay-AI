# 01 Existing system audit

Audited on 24 December 2026 against `dev` at `5ad28fb`. Test and load figures marked [M] were run for this audit; the commands and raw output are in [`evidence/W00-BASELINE.md`](evidence/W00-BASELINE.md). Figures marked [R] come from earlier reports in the repository and were not re-run.

## Verdict in one paragraph

The backend is the project's main asset and should be kept. It has a generated, drift-checked HTTP contract, strict per-learner isolation, rights enforcement per exact file, exact-quote citation checks, server-side grading and 1,455 passing tests [M]. Its weaknesses are product-level, not structural: no roles beyond "the signed-in learner", no browser access path, answers computed before anything is streamed, slow generation on official books, weak scanned-maths reading, an uncalibrated learner model and no official textbook permissions. The Flutter app is complete for its scope and stays as it is. Nothing needs to be rewritten from scratch.

## Classification

**1** Reuse unchanged · **2** Reuse with improvements · **3** Replace, with justification · **4** Missing · **5** Deferred: depends on an external permission or approval

| Component | Code | Class | Evidence and reasoning |
|---|---|---|---|
| HTTP contract | `contracts/build.py`, `contracts/openapi.yaml` | 2 | OpenAPI 3.1, 65 operations, 174 schemas, generated from code and drift-checked in CI [M]. Add operations for roles, cohorts, annotations, audit; type the SSE events for generators ([06](06-API-CONTRACTS.md)) |
| FastAPI application and middleware | `services/api/app.py` | 2 | Request IDs, JSON logs with allowlisted fields, body limits (16 KiB; 7.1 MB for photos), `no-store`, `nosniff`, controlled error bodies. Missing for the web: same-origin routing (no CORS by design), security headers for HTML, metrics |
| Route pattern | contract operations bound in `app.py`; unbuilt ones answer 503 `capability_disabled` | 1 | Clean and honest; keep |
| Identity | `identity.py`, `firebase_identity.py` | 2 | Firebase Admin verification with revocation check and bounded token lifetime, even for emulator tokens; emulator mode accepts loopback clients only. The principal is a UID only: roles must be added ([ADR 0013](../adr/0013-server-side-roles-and-cohort-authorisation.md)) |
| Authorisation and learner isolation | owner checks in every learner query (`owner_uid == user.uid`) | 2 | Cross-account reads denied in every load run [M]. Extend to teacher and admin access with explicit membership and consent checks |
| PostgreSQL schema and migrations | `services/api/migrations/versions/0001`–`0022`, 32 tables | 2 | Integrity rules in the database; immutable revisions; owner keys. Missing: roles, cohorts, consent, annotations, concepts, audit, jobs, block geometry ([05](05-DATA-ARCHITECTURE.md)) |
| Rights and content policy | `rights.py` (705 lines), `content_policy.py` | 1 | One grant per use, per exact file hash, with basis, audience, expiry and revocation. Everything not granted is denied. Keep exactly; add web delivery rules ([ADR 0014](../adr/0014-official-textbooks-on-the-web.md)) |
| Ingestion and OCR | `services/ingestion/` (7,000 lines): import, integrity, OCR quality gate, page labels, coverage, review packets | 2 | Works for text PDFs. Scanned pages are the weak point: in maths books 4,617 of 5,291 blocks come from the scanned-page fallback [R]. Add layout-aware parsing and geometry ([07](07-ADVANCED-RAG-ARCHITECTURE.md)) |
| Qdrant collections | `multilingual_index.py` (`VersionedIndex`, keyed by embedding spec), `corpus_retrieval.py` (shared corpus over gRPC) | 1 | Versioned by model, revision and text recipe |
| BM25, dense retrieval, fusion | `retrieval.py`, `multilingual_rag.py` | 2 | BM25 with Bangla stems, Qwen3-Embedding-0.6B, reciprocal rank fusion. On a 60-query fresh holdout the selected pipeline reached R@1 93.6 %, R@5 97.4 %, MRR 0.974 [R] ([comparison](../v2/f02/EMBEDDING-MODEL-COMPARISON.md)). Improve chunking and query handling; keep the pipeline shape |
| Reranking and relevance gate | `cross_encoder.py` (bge-reranker-v2-m3), `Relevance` | 1 | Calibrated floor 0.3; negative rejection 85.7 % on the same holdout [R] |
| Bangla and Banglish processing | `banglish.py` (608 lines), source-named terminology fixtures | 2 | Works but is the weakest language: 25 of 37 held-out and 7 of 20 unseen Banglish items correct [R]. Needs a larger transliteration resource and its own evaluation slice |
| Generation | `generative_teacher.py` (local model through Ollama, `qwen3.5:2b`), `openai_tutor.py` (off by default), `grounding.DeterministicTutor` | 2 | Grounded, schema-constrained, cited sentences. Only 24 of 231 held-out final answers were generated and verified; 108 fell back to labelled extracts [R]. Provider interface needed ([ADR 0017](../adr/0017-model-provider-independence.md)) |
| Claim verification | `claim_check.py`, `entailment.py` (mDeBERTa NLI), `numeric.py`, `quantities.py`, `grounding.py` | 1 | Unsupported sentences are removed before display; citations quote their page exactly (132 of 132 held-out [R]). On a 28-statement check, 12 of 14 true claims accepted and 1 of 14 false claims wrongly accepted [R]. Keep; improve recall without loosening precision |
| Tutor modes | `modes.py` | 2 | Eight modes, implemented as deterministic transformations of verified evidence (simple, deep dive, guide me, test me and others). Reliable, but not yet a teaching dialogue; quality per mode is unmeasured |
| SSE streaming | `tutor.py` `read_events` | 2 | Typed events, `Last-Event-ID` replay, revocation re-check on replay, owner check. But the answer is computed inside `POST .../turns` and only then replayed, so nothing is visible until the turn ends [M] ([ADR 0012](../adr/0012-progressive-verified-tutor-streaming.md)) |
| Turn admission and timeouts | `turn_admission.py` | 1 | 2 active and 18 queued turns per process, 6 s wait, then 429. Turn budget 15 s by default, at most 45 s |
| Maths solver | `math_solver.py` (SymPy), `visualization.py` | 2 | Typed problems solved and verified by substitution; supported types are linear, quadratic, simultaneous, factorising, percentage and basic measurement. Maths correct 19 of 44 held-out, 22 of 38 unseen [R] |
| Exercise reading from page images | `exercise.py`, `vision_exercise.py` | 2 | In the coverage run it located the asked exercise in 10 of 10 books but solved and cited an item read from the page in 0 of 10 [R]. A later change reads one numbered part from its own crop; it worked for a tested exercise on page 51 of the Class 9–10 English-version Mathematics book and not for page 19 [R]. Output is marked provisional and needs student confirmation |
| Photo questions | `study_tools.py` (Tesseract OCR), `readPhotoVision` (hosted vision, off) | 2 | No image quality check, no maths transcription from photos, no evaluation set |
| Practice and grading | `practice.py`, `practice_bank.py`, `practice_generator.py` | 2 | Server-side grading, no key on the client, idempotent submission; item kinds MCQ, true/false, numeric, short answer, fill-in. Bank is small and self-authored. NCTB-derived practice is off for lack of permission |
| Learner model | `learning.py` (BKT), `progress.py` | 2 | Per-concept BKT with fixed defaults, labelled `bkt-uncalibrated-v1`; "insufficient data" below three answers. No concept graph, no calibration data ([08](08-ADAPTIVE-LEARNING-ARCHITECTURE.md)) |
| Study tools | notes, flashcards with a spaced-repetition scheduler, study plan | 1 | Exists with tests |
| Conversations | `conversations.py` | 1 | Rename and delete; deletion erases question and answer text |
| AI spend ledger | `ai_ledger.py` | 1 | Reserves the worst case before each paid call and fails closed; 2 of 20 concurrent reservations accepted against a ceiling of 2 [M] |
| SMS and USSD channel | `applink/` | 5 | Built and tested; provider acceptance is pending. Out of scope for the web plan |
| Flutter app | `apps/mobile/` (about 40,000 lines in `lib/`, 103 test files) | 1 | 671 tests pass [M]; academic submission history depends on it. Kept as it is; it gains new API features only if a later phase chooses to |
| Mobile design system (Aurora) | `apps/mobile/lib/design/aurora/` | 2 | Source of brand colours and type choices for the web tokens ([10](10-DESIGN-SYSTEM-STRATEGY.md)); not code-shared |
| CI | `.github/workflows/ci.yml` | 2 | Backend, mobile, goldens, OSV dependency check, OpenAPI drift; all actions pinned by commit. Goldens fail (below). Web jobs to be added in W01 |
| Dependency security | `scripts/ci/osv_check.py` over both lockfiles | 2 | Runs in CI and now fails: three advisories published after the last `dev` run (D-09). The check has no way to record an accepted risk with an expiry. Dependabot alerts and updates are disabled on the repository |
| Secret handling | `.env.example`, settings with `SecretStr`, keys only in the backend | 2 | No secret in the client. GitHub secret scanning and push protection are disabled on a public repository |
| Evaluation tooling | `scripts/eval/` (31 scripts), `docs/v2/flagship/eval/` | 2 | Frozen held-out and unseen sets, fixed scorer, single runs. Items were written within the project and not reviewed by teachers |
| Teacher workspace | none | 4 | No roles, cohorts, assignments or teacher views |
| Administration | CLI tools only | 4 | No admin interface, no audit log, no user export or deletion |
| Web frontend | none | 4 | Built from W01 |
| Bookmarks and highlights | none on the server | 4 | Not in the schema |
| Concept graph and misconceptions | concept IDs as strings in the question bank | 4 | No reviewed concepts or prerequisites |
| NCTB content use | `rights.py` refuses without a grant | 5 | No NCTB book holds a grant; a permission request was drafted and not sent ([permission matrix](../v2/NCTB-PERMISSION-MATRIX.md)) |
| Production Firebase project and hosting | emulator only | 5 | Owner decision and accounts |
| Paid AI providers | implemented, off | 5 | Owner approval with a cap is required for any paid call |

No component is classed 3 (replace). The two candidates considered were the deterministic tutor modes and the replay-only stream. Both are better improved in place: the modes become the safe fallback of a generative teaching dialogue, and the stream keeps its protocol while changing when events are emitted.

## Repository and process

| Item | Finding |
|---|---|
| Visibility | **Public**, default branch `dev` |
| Branches | `dev` (143 commits ahead of `main`), `main` (last merge 11 December), 17 other remote branches |
| Pull requests | 19 merged, 1 open: #20 `showcase/s01-hardening` (8 commits ahead of `dev`, 2 behind). It adds a single question embedding when two indexes are searched, a configurable embedder device, a kept-loaded teacher model after a page read, and fallback reason logging. It is not in the W00 baseline |
| Reviews | 0 reviews across all PRs |
| Branch protection | None on `dev` or `main` |
| Commit style | 456 of 470 non-merge commits on `dev` follow Conventional Commits; the exceptions are mainly showcase records |
| Commit metadata | Some commits carry personal email addresses in author metadata. Rewriting published history is not proposed; the owner decides |
| Local worktrees | Over 30 worktrees exist on the development machine for past phases. Housekeeping only; no effect on the repository |

## Test baseline

| Suite | Local [M] | CI on `5ad28fb` [R] |
|---|---|---|
| Backend | 1,455 passed in 5 min 51 s | 1,454 passed, 1 skipped |
| Backend lint, format, OpenAPI validity and drift | Pass | Pass |
| Mobile unit and widget | 671 passed, 4 skipped in 1 min 10 s | 671 passed, 4 skipped |
| Mobile analyze and format | Clean | Clean |
| Mobile goldens | Not run (baselines are for the CI runner) | **1 passed, 284 failed** |

No line coverage figure exists for either codebase.

## Known defects

| ID | Defect | Impact | Planned |
|---|---|---|---|
| D-01 | 284 of 285 golden tests fail on CI. Two causes: the committed images were rendered on a developer Mac, not on the CI runner that checks them (145 differ only in text smoothing), and 140 also predate the redesign that followed. The planner golden also contained today's date | CI is red on every push; real visual regressions would be hidden | Addressed in the W00-G01 remediation pull request: reviewed baselines rendered on the CI runner, and a fixed clock for the planner |
| D-02 | The tutor event stream replays a finished answer | No early feedback; long silent waits on official books | ADR 0012, W04 |
| D-03 | Every factorise item returned HTTP 503 in the last evaluation (2 held-out, 4 unseen) [R] | Maths answers failed for a supported type | Commit `cbc2bf0` on `dev` addresses it, with tests; the evaluation was not re-run. Re-measure in W05 |
| D-04 | Four maths follow-up items returned 404 in both baseline and final runs [R] | Follow-ups on maths answers failed | Same commit `cbc2bf0`; re-measure in W05 |
| D-05 | False-premise questions are answered without correction in 4 of 7 cases [R] | Misconceptions can be reinforced | W04, W09 |
| D-06 | Official-book answers took 20 to 38 s on the phone [R] | Unusable wait for many students | W04, W09 |
| D-07 | A page-19 exercise is located but not read automatically [R] | Students must type the problem | W05 |
| D-08 | No server-side account deletion or export | Cannot honour a deletion request fully | W02 (deletion), W10 (export) |
| D-09 | The OSV check fails on the locked pypdf 6.21.4 and transformers 5.17.0 (high) and pillow 13.0.0 (moderate) [M on CI] ([evidence](evidence/W00-BASELINE.md#ci-on-the-w00-branch)) | Backend CI is red on every branch, including `dev`; the affected functions are not used on untrusted input today | Upgrade pypdf and transformers, re-run the backend suite; for pillow, wait for a fix or add a dated accepted-risk entry to the check (addressed in the W00-G01 remediation pull request) |

## Limitations of this audit

- Live generation, the real embedding and reranking models and the phone were not exercised in W00; their figures are recorded results from 14 and 15 December.
- PR #20's changes were read but not tested in W00.
- The NCTB cross-origin finding is one observation on one date.
- Dependency vulnerability status was not re-checked locally. The OSV job passed on CI for `5ad28fb` on 15 December and failed on the W00 branch on 24 December with an unchanged lockfile (D-09).
