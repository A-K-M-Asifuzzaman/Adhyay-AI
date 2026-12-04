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
