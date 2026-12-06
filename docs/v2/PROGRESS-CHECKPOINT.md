# Adhyay AI v2 progress checkpoint

Updated 4 December 2026, after Phase F-02 (Codex started it; Claude finished it after a takeover). Start here when resuming, whether you are Claude or Codex.

## Where things are

- **Worktree:** `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-v2`, branch `feature/adhyay-ai-v2-nctb-learning-platform` (local; not pushed). The Git store is shared with `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish`.
- **RC3 instructor demo:** `~/Adhyay-AI-Instructor-Demo` stays pinned to `0772315` (ports 8016/9199). Never start, stop, migrate or repoint it for v2 work.
- **F-01:** `6640350` (database head `0014`). **F-02:** see the [final report](f02/PHASE-F02-FINAL-REPORT.md).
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

## How to run things (disposable, never the instructor stack)

| Thing | How |
|---|---|
| PostgreSQL cluster | `~/Library/Application Support/Adhyay/v2-f02/pg`, port 55480, socket in that folder: `PGHOST="$HOME/Library/Application Support/Adhyay/v2-f02" PGPORT=55480` |
| Databases | `adhyay_v2_test` (pytest; destructive), `adhyay_v2_eval` (seeded self-authored books; blobs in `v2-f02/blobs`), `adhyay_f02_load` (load harness; blobs in `v2-f02/load-blobs`) |
| Retrieval evaluation | `python -m scripts.eval.f02_retrieval --method f02-qwen-rerank --model <qwen> --reranker <bge> --split development calibration --blobs … --out …` |
| Load | `python -m scripts.eval.f02_load [--chapter-scope] [--embedding-snapshot … --reranker-snapshot …] --blobs … --out …` |
| Codex's original temporary artefacts | Preserved in `~/Library/Application Support/Adhyay/private-evidence/f02-codex-recovered-20261204` |

Keep emulators and the local models from running at the same time on the 18 GB Mac, and expect Spotlight indexing to slow things after large copies.

## Next (F-03)

1. False-premise rejection:
   - a local multilingual NLI check (download needs approval);
   - or a Jev shadow test (paid approval plus grant).
2. Banglish lexicon reviewed by teachers.
3. AI Teacher generation over the new context, with teacher-labelled evaluation.
4. NCTB pilot once a written grant exists.
5. Physical-phone and remaining native journeys.
