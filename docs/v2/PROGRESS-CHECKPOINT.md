# Adhyay AI v2 progress checkpoint

Updated 10 December 2026, after R-01 (advanced RAG) on `feature/v2-next-phase` (worktree `Adhyay-AI-next`, from N-01B `48325d6`). Start here when resuming, whether you are Claude or Codex.

## Where things are

- **Worktree:** `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-v2`, branch `feature/adhyay-ai-v2-nctb-learning-platform` (local; not pushed). The Git store is shared with `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish`.
- **RC3 instructor demo:** `~/Adhyay-AI-Instructor-Demo` stays pinned to `0772315` (ports 8016/9199). Never start, stop, migrate or repoint it for v2 work.
- **F-01:** `6640350`. **F-02:** see the [final report](f02/PHASE-F02-FINAL-REPORT.md). **Database head:** `0019` (N-01B: learner library).
- **NCTB:** default-deny. Zero NCTB revisions have serving, indexing or AI permission. The coverage registry is metadata, not a grant. Nothing has been imported, indexed or sent.

## F-02 state

**Retrieval (selected, `final-policy.json`).** BM25 + Qwen3-Embedding-0.6B (local, CPU) with RRF, then a local `bge-reranker-v2-m3` cross-encoder (Apple GPU), which reranks and decides answerability. Banglish is scored through a Bangla-script pivot. Premise and quantity checks follow, then exact citations. Enable it with:
- `ADHYAY_RETRIEVAL=multilingual`
- `ADHYAY_LOCAL_EMBEDDING_SNAPSHOT=<…/Qwen--Qwen3-Embedding-0.6B/97b0c614…>`
- `ADHYAY_LOCAL_RERANKER_SNAPSHOT=<…/bge-reranker-v2-m3/snapshots/953dc6f6…>`

Model files, on the internal disk:
- `~/Library/Application Support/Adhyay/models/Qwen--Qwen3-Embedding-0.6B/97b0c614be4d77ee51c0cef4e5f07c00f9eb65b3`
- `~/.cache/huggingface/hub/models--BAAI--bge-reranker-v2-m3/snapshots/953dc6f6f85a1b2dbfca4c34a2796e7dde08d41e`

Install the opt-in models group with `uv sync --group ml` (torch 2.14.0, transformers 5.17.0).

**Evaluation.**
- **The original frozen split is consumed** (Codex, 15:58, `e1e674c`; failed the criteria).
- The fresh `holdout2` was frozen in `a1b6218` before changes and **run once** against `f517e51`: R@5 97.4%, useful 92.3%, citation validity 100% (pass); **negative rejection 85.7% (fail; false premises)**.
- **Do not reuse holdout2 for tuning.** The next unseen claim needs a new, preferably teacher-authored, set.

**Jev.** Shadow-only, offline (`decision_shadow.py`, `scripts/eval/f02_jev_shadow.py`). No call has been made. The key is in `~/Library/Application Support/Adhyay/private-live/jev.env` (mode 600; never print or commit it). A paid run needs owner approval, a ceiling and the approved manifest. Excerpt cases also need a `typesafe` processor on the books' `third_party_ai` grant.

**Multi-user.** Admission allows 2 active, 18 queued, a 6 s wait and one turn in flight per learner. With real models, 20 simultaneous chapter questions gave p99 3.7 s and 0 errors. Results: [multi-user report](f02/MULTI-USER-PERFORMANCE-REPORT.md).

**Paid experiments.** None authorized. See the [paid-experiment preflight](f02/PAID-EXPERIMENT-PREFLIGHT.md), which has token and request counts. By project rule, no money figures go in the repository.

## Session of 6 Dec 2026 (approved experiments, F-02 targets, F-03, F-04)

**Approved paid experiments, done:**
- **OpenAI embeddings:** 4 requests, within the approved ceiling; vectors cached privately in `v2-f02/openai-cache`. With the cross-encoder, neither model beats local Qwen on useful answers (development and calibration: 92.3% vs 94.9%). Serving stays local. Results: `f02/runs/emb-*.json`.
- **Jev:** 78 question-only cases. No excerpt was sent, because the self-authored books' grants do not name `typesafe`. Intent accuracy 74.4%, median 256 ms, 31,143 metered input tokens (about 300 tokens of overhead per case beyond the estimate). Jev stays shadow-only. Results: `f02/runs/jev-shadow-intent-devcal.json`.

**Entailment model:** `MoritzLaurer/mDeBERTa-v3-base-xnli-multilingual-nli-2mil7`, MIT licence, pinned at `b5113eb`, safetensors only, at `~/Library/Application Support/Adhyay/models/…`. Enable it with `ADHYAY_LOCAL_ENTAILMENT_SNAPSHOT`.

**F-02 false premises.** A contradicted premise now yields an evidence-grounded correction (notice `misconception`) instead of an answer.
- **Holdout3** (12 new concept groups, frozen in `2a1903c`, run once):
  - false premises handled: 38.9% with rules only, **88.9%** with the entailment model;
  - true why/how questions: 100% useful, 0 false corrections.
- **Holdout2** (consumed): 3 Bangla or Banglish false corrections. Known limitation.

**F-03:**
- `POST /v1/math/solve`: a safe parser with no eval; exact steps for arithmetic, fractions, percentages, linear and quadratic equations and simplification; Bangla or English.
- `POST /v1/photo/text`: Bangla+English Tesseract on the server; consent required; not stored.
- In the app:
  - a maths solver screen;
  - the photo screen reads the question into editable text, then solves it or sends it to the AI Teacher;
  - a misconception label.
- Live generation and vision are prepared but not run: `f03/LIVE-GENERATION-VISION-PREFLIGHT.md`.
- Voice input and text-to-speech are **not implemented yet**: they need new native plugins and device testing.

**F-04:**
- Migration `0015` adds numeric and short-answer kinds and timed exams.
- Question bank: 40 items × 2 editions = 80 questions for the self-authored books, each checked against its page (`services/ingestion/question_bank.py`; loaded by `demo_books`).
- Server grading of typed answers: Bangla or English digits, fractions, percentages, tolerance; normalised short answers.
- Exams are refused after the deadline plus 30 s.
- App: typed answers, a countdown with automatic submission, and a timed-test button.

## Session of 9–10 Dec 2026 (live AI validation, F-03 to F-06, NCTB readiness)

**Approved paid experiments, done** (spend in chat only):
- **Live generation:** 90 frozen questions (`ef445af`). Citations 100% valid; no unsupported or contradicted sentence shown; out-of-scope questions abstain. Useful answers **37/69 vs 41/69 for the extractive baseline (A4 failed)**: multi-page retrieval supplies only one of the needed pages. See [results](f03/LIVE-AI-AND-VISION-RESULTS.md).
- **Vision:** 60 synthetic photos (`6815fe2`). Character error rate: local OCR 73.4%, vision 3.1%, hybrid 9.4%. The hybrid fallback was adopted as a design (`POST /v1/photo/vision`, consent required, **disabled** unless `ADHYAY_PHOTO_VISION=approved` with the live gate).

**F-02 misconception integration** ([report](f02/MISCONCEPTION-INTEGRATION.md)):
- Compound questions and content-free premises are no longer "corrected".
- Sentence-level NLI was rejected on the fresh holdout4, which is now consumed.
- Bangla premise detection is still weak.

**F-03** ([report](f03/PHASE-F03-REPORT.md)):
- Voice dictation (on-device first; online only with permission), editable transcript, read-aloud.
- The solver is offered when the AI Teacher abstains on maths.
- Phone-sized photos are accepted (fixed in `b334373`).

**F-04** ([report](f04/PHASE-F04-REPORT.md)):
- True/false and fill-in-the-blank questions; review status; 140 checked questions.
- Adaptive, weak-topic and mistakes selection.
- Grading agreement measured per answer type; short answers are not semantic.

**F-05** ([report](f05/PHASE-F05-REPORT.md)): uncalibrated BKT per concept, recommendations, deterministic planner, analytics.

**F-06** ([report](f05/PHASE-F06-REPORT.md)): notes with page-checked passages, FSRS-4.5 flashcards, cards from mistakes.

**NCTB** ([readiness](NCTB-ACTIVATION-READINESS.md)): official textbooks by link are live. The ingestion, grant, review, indexing and serving workflow is ready. No grant exists.

**Jev:** no new requests. [Passage proposal](f02/JEV-PASSAGE-PROPOSAL.md) only.

**Verified:**
- backend 1,014 passed;
- Flutter 724 passed, 4 skipped;
- iOS simulator and Android emulator learning-loop journeys ([device package](device/V2-DEVICE-TEST-PACKAGE.md));
- 20 simultaneous learners with no errors ([load](f05/v2-load-20-learners.json)).

## H-01 AppLink (10 Dec 2026, branch `feature/appquest-omnichannel-learning`)

**Verdict: H01_IMPLEMENTED_AWAITING_PROVISIONING.**

**Built:**
- two-way SMS learning (quiz, answer, feedback, score, ask, link, stop) and USSD menus over the real question bank, grader and learner model;
- token-guarded callbacks;
- phone linking with one-time codes;
- the app screen "Learn without internet".

**Docs:** [report](applink/H01-IMPLEMENTATION-REPORT.md).

**Account:** the owner's AppLink account has **no application**: no `applicationId`, key or codes.

**Next owner steps:**
1. Approve a VPS with a static IP and an HTTPS edge ([deployment guide](applink/CALLBACK-DEPLOYMENT-GUIDE.md)).
2. Create the app ([provisioning guide](applink/PROVISIONING-GUIDE.md)).
3. Run the bounded test ([evidence](applink/PROVIDER-TEST-EVIDENCE.md)).
4. Confirm the [hackathon disclosure](applink/HACKATHON-DISCLOSURE.md).

**Deadline:** 14 Dec 2026, 11:59 PM BST (the page defines BST as UTC+6).

**Verified:** backend 1,035 passed; Flutter 729 passed, 4 skipped.

## N-01 NCTB corpus and indexing (10 Dec 2026, branch `feature/n01-nctb-corpus`)

**Verdict: N01_INFRASTRUCTURE_READY_CONTENT_AUTHORIZATION_PENDING.**

**Worktree:** `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-n01`, from `5629796`. Report: [N-01 report](nctb/N01-IMPLEMENTATION-REPORT.md).

**Corpus:** 198 listings, 162/162 PDFs hash-verified, 24,629 pages, 90,044 chunks (65,532 eligible). Numbers only, in the [registry](nctb/nctb-corpus-registry-2026.json).

**Rights:** 0 NCTB books have a basis.
- Grants now record `basis` (`holder_grant` / `statutory_exception`); a statutory basis must cite section + rule.
- The s.70(1) rules were not found in an official source.
- The official books list returns `availability`; all are `official_link`.

**Index:** `services/ingestion/corpus_index.py`, Qwen3 + BM25 sparse in one Qdrant collection, RRF, filtered per request to permitted SHA-256s.
- Validated on a 65,648-chunk generated fixture: 6.3 chunks/s on MPS, 784 MB, resume proven, verify ok.
- Fixture and index are in `Adhyay-Workspace/n01-fixture` (outside Git).
- **0 NCTB chunks indexed.**

**Evaluation:** [N-01 evaluation](nctb/FULL-CORPUS-EVALUATION.md).
- English and Bangla R@1 1.000 (development) and 0.973 (holdout); 0 restricted-copy hits; citations 100%.
- Banglish as typed is weak.
- Embedded Qdrant: 4.4 s per search, 20 users p95 99.7 s, 0 errors, 0 leaks. **A Qdrant server is needed before multi-user serving.**

**Verified:** backend 1,041 passed; Flutter 731 passed, 4 skipped.

## R-01 advanced RAG (10 Dec 2026, branch `feature/v2-next-phase`)

**Verdict: R01_PARTIAL.** [Report](r01/R01-REPORT.md).

**Built:**
- Deterministic question decomposition (`query_parts.py`, at most 3 parts) and partial answers ("Not covered in this book: …").
- Ambiguous-question clarification and bounded follow-ups.
- "Why can X" premises, checked by rule only.
- Shared `tutor.answer_turn`, used by both the endpoint and `scripts/eval/r01_eval.py`.

**Holdout** (synthetic, run once on `c7ce58f`): baseline → R-01.
- Correctly handled: 62.5% → 91.1%.
- Multi-part coverage: 42.9% → 92.9%.
- Abstention: 100% → 100%.
- Citation validity: 100% → 100%.
- Refusals: 9 → 1.

**Open:**
- Learning modes (only `explain` exists).
- 20-learner latency with multi-part questions: p95 9.3 s burst, 12.0 s sustained (target 6 s, met at 10 learners); medians unchanged, the tail is decomposed questions reranking up to 3 times. Library index embedded and verified (65,116 points, N-01 `e9a5ae5`).
- Banglish (62.5%).
- Unlabelled false premises (13/45 on the F-02 holdout).

**Databases:** `adhyay_r01_eval` (copy of `adhyay_v2_eval` migrated to 0019) for evaluation; `adhyay_next_test` for pytest in this worktree.

## N-01B NCTB library and retrieval performance (10 Dec 2026, same branch)

**Content policy** (`services/api/content_policy.py`, the one place for content-use decisions):
- An official book is processed once and opened to a learner only when their library holds that exact file. The app downloads it from NCTB's own share (`drive.egovcloud.gov.bd/.../download`), checks the SHA-256 and registers it, or matches a PDF the learner imports by hash (only the hash is sent).
- The official PDF itself always comes from NCTB, never from this API.
- Recorded grants still govern everything else: external AI, SMS/USSD, redistribution, and showing a book to someone who does not hold it.

**Library** (database `adhyay_n01_library`; blobs in `Adhyay-Workspace/n01-library/blobs`):
- 160 of 162 files imported: 24,338 pages, 89,384 blocks (65,116 quotable), 1,311 chapters.
- 2 files are refused by the PDF safety check (`/AcroForm`): Class 6 Sanskrit and Class 9–10 History & World Civilization. They stay links.
- Quotable blocks are being embedded into the Qdrant server collection `n01-corpus-…` (started 10 Dec, about 3 h on the Apple GPU). A re-run of the same command resumes: stored points are skipped. Then run it with `--verify`.
- Commands: `scripts/n01_library_chunks.py` (export), then `services.ingestion.corpus_index --chunks …/library-chunks.jsonl --qdrant-url http://127.0.0.1:6333 --database-url postgresql+psycopg:///adhyay_n01_library --device mps`.

**Qdrant server:**
- `qdrant/qdrant:v1.20.0` (arm64, pinned by digest), container `adhyay-qdrant`, volume `adhyay-qdrant`, bound to 127.0.0.1:6333/6334, telemetry off.
- Collections: `n01-corpus-…` (library) and `n01-fixture-…` (65,648-chunk scale fixture, evaluation only).

**Retrieval** (`corpus_retrieval.py`):
- Qdrant dense + BM25 candidates feed the app's ranking, with the six reranked passages taken in RRF order.
- `SharedCorpusIndex` reuses stored vectors in the app (`ADHYAY_CORPUS_QDRANT_URL`).
- One GPU lock; batched embedding and rerank passes; float16 reranker on the GPU.

**Measured** on the fixture, app path, holdout, with Banglish recovery ([results](nctb/n01-eval-server.json)):
- R@1 EN 0.946, BN 0.919, Banglish 0.622 (0.054 without recovery).
- Correct-page answers 94.6%; citation validity 100%.
- 0 restricted hits, 0 leaks.
- Single learner p50 0.30 s.
- 20 learners: classroom burst p95 **6.2 s**; sustained, no pause p95 **7.9 s**. Search p95 under 0.1 s; the reranker on the GPU is the limit.

**Not done:**
- Server-side processing of arbitrary uploaded PDFs: the server parser is for approved local PDFs only, and needs a sandbox first.
- Arabic OCR: Tesseract configurations tested were no better (54.2 vs 52.5/44.5); a different OCR engine is needed.

## R-02 educational intelligence and retrieval performance (11 Dec 2026, branch `feature/v2-next-phase`)

**Verdict: R02_PARTIAL.** Full report: [r02/R02-REPORT.md](r02/R02-REPORT.md).

**Done:**
- **Reranking:** length-sorted passes, 2.8× faster with identical scores. A question's parts share model passes. Identical pairs are scored once across learners. Abandoned requests are dropped.
- **Learning modes:** seven modes with a server-verified `study` block ([contract](r02/LEARNING-MODES-CONTRACT.md)). All seven produce verified blocks on 22/22 real development questions.
- **Real-textbook suite:** 120 questions on the embedded NCTB books, frozen in `4d4f01b`, holdout run once.
  - Holdout correct 78.0% → 79.3%.
  - Abstention 100% and citations 100% valid.
  - Banglish 63% → 68%.
- **Health check:** `scripts/ops/check_services.sh`, read-only.

**Open:**
- **20-learner p95:** cold 8.7 s burst and 8.1 s sustained with multi-part questions; 5.4 s and 6.4 s mostly single-part. Warm 3.3 s and 4.4 s when questions repeat.
- **Real multi-part coverage** 71% (the কাকে fix came after the holdout and is not re-measured).
- **False-premise labels** 12/16.
- **Docker Desktop automatic update** is on: the owner decides.

## R-03 tutor services and learning intelligence (11 Dec 2026, branch `feature/v2-next-phase`)

**Verdict: R03_PARTIAL.** Report: [r03/R03-REPORT.md](r03/R03-REPORT.md). Frontend handoff: [r03/FRONTEND-INTEGRATION.md](r03/FRONTEND-INTEGRATION.md).

**Done:**
- **Conversations:** list, open, turns, rename, delete (migration 0020; history re-verified under today's permissions).
- **Feedback:** `POST/DELETE /v1/feedback`.
- **Cancellation:** server-side (`POST /v1/tutor/sessions/{id}/cancel`, plus client disconnect).
- **Modes:** `tutor_modes` in capabilities, modes per turn.
- **Follow-ups:** answered from the previous answer's evidence.
- **Mode fixes:** Guide Me never reveals early; Test Me keeps its question state.

**Fresh suite** (101 questions, frozen in `4cba853`):
- holdout 72.3% → 76.9% correct;
- part coverage 100%;
- citations 100% valid;
- mode checks 5/10 → 8/10.

**Open:**
- **20-learner cold p95:** 7.4 s burst, 8.3 s sustained (P-01).
- **False premises:** 4/7 labelled; 2 valid questions wrongly corrected.
- **Bangla:** neighbouring-page citations.
- **Docker automatic updates:** owner decision ([r03/OPERATIONS.md](r03/OPERATIONS.md)).

## How to run things (disposable, never the instructor stack)

| Thing | How |
|---|---|
| PostgreSQL cluster | `~/Library/Application Support/Adhyay/v2-f02/pg`, port 55480, socket in that folder: `PGHOST="$HOME/Library/Application Support/Adhyay/v2-f02" PGPORT=55480` |
| Databases | `adhyay_v2_test` (pytest; destructive), `adhyay_v2_eval` (seeded self-authored books; blobs in `v2-f02/blobs`), `adhyay_f02_load` (load harness; blobs in `v2-f02/load-blobs`) |
| Retrieval evaluation | `python -m scripts.eval.f02_retrieval --method f02-qwen-rerank --model <qwen> --reranker <bge> --split development calibration --blobs … --out …` |
| Load | `python -m scripts.eval.f02_load [--chapter-scope] [--embedding-snapshot … --reranker-snapshot …] --blobs … --out …` |
| Codex's original temporary artefacts | Preserved in `~/Library/Application Support/Adhyay/private-evidence/f02-codex-recovered-20261204` |

Keep emulators and the local models from running at the same time on the 18 GB Mac, and expect Spotlight indexing to slow things after large copies.

## Next

1. **Owner:**
   - send the NCTB permission request;
   - restart the RC3 demo if needed (`START_ADHYAY_DEMO.command`);
   - run the [phone checklist](device/V2-DEVICE-TEST-PACKAGE.md), especially voice in Bangla and real photos.
2. Multi-page retrieval: question decomposition so each part retrieves its own page. Then repeat the live-generation comparison on a fresh set.
3. A teacher-written Bangla premise set (large enough to calibrate per language) and teacher review of the question bank.
4. Learner-facing live AI: needs the independent review and the owner's activation decision.
5. NCTB pilot once a written grant or a cited s.70(1) rule exists: record it (`review grant --basis`), index (`corpus_index --database-url`, about 3 h), then run the Qdrant server and re-measure load before serving.
