# Phase F-02 final report: multilingual retrieval, evaluation, Jev shadow and multi-user (4 Dec 2026)

**Verdict: F-02 retrieval improves sharply and meets three of the four preregistered criteria on a fresh holdout. Negative rejection (85.7% against 95%) fails because of false-premise questions. Jev shadow infrastructure is ready; no paid call has been made.**

Codex started F-02 and Claude finished it after a takeover. Every check here is the implementers' own. None is independent.

## 1. Recovered Codex work

| Item | State found | Action |
|---|---|---|
| `be12768` frozen benchmark, `e1e674c` multilingual RAG (BM25, Qwen3-Embedding-0.6B, RRF, scoped index, bounded admission, load and eval harnesses, Flutter teacher changes) | Committed | Kept |
| `decision_shadow.py` (Jev adapter) and a ledger price hook | Uncommitted, 896 tests passing | Committed as `47330d1`, then finished |
| Frozen split | **Consumed at 15:58 against `e1e674c`**, results only in `/private/tmp` | Results preserved privately and in `runs/codex-frozen-*.json`; reported in §4 |
| Load test 1/5/10/20 (hash embedder, 55 ms mocked tutor) | Artefact only | Verified against the artefact and reproduced (§6) |
| iOS native performance journey; backend 896; Flutter 707 + 4 skipped | Logs only | Recorded; re-run in §7 |
| Codex's leftover API (port 8092), Auth Emulator and `/tmp` PostgreSQL | Idle for 76 min, Codex not editing | Stopped; replaced with a durable disposable cluster on the internal disk |
| Qwen run environment | Borrowed another project's virtualenv; not reproducible | Opt-in `ml` dependency group (torch 2.14.0, transformers 5.17.0); model copied to the internal disk |

## 2. Retrieval architecture (selected)

Implemented in `services/api/multilingual_rag.py`, `cross_encoder.py`, `banglish.py`, `multilingual_index.py`. Policy: `final-policy.json`.

1. **Normalization and scope:** NFC, Bangla and Arabic digits mapped to ASCII. Book, chapter and page come from the session scope. Only authorized, rights-checked revisions are used (`licensed_documents`, `may_retrieve`).
2. **Query handling:** explicit page or exercise references, follow-up binding to the prior turn's pages, decomposition into at most two parts, and Banglish recovery of uniquely matching words.
3. **Candidates:** BM25 plus dense Qwen3-Embedding-0.6B (local, 1024-d, versioned Qdrant collection with metadata filters), fused with RRF.
4. **Multilingual reranking and answerability:** local `BAAI/bge-reranker-v2-m3` cross-encoder over the top 6. It reorders them and decides whether the best passage answers the question: score ≥ 0.3, or the legacy gate's choice with score ≥ 0.05.
5. **Banglish:** scored in a **Bangla-script pivot** built from the authorized book's own vocabulary. Never shown to the learner.
6. **Admissibility:**
   - quantities and units in the question must appear on the page;
   - the premise of why/how questions (English) and কেন/কীভাবে questions (Bangla) is checked by `claim_check`;
   - modal questions are excluded;
   - only a rule contradiction blocks.
7. **Bounded retry:** one alternate query. Multi-part questions need evidence for every part.
8. **Context engineering:** at most 4 deduplicated passages and 12 KB, with exact source-page citations. The existing hybrid semantic verifier (`gpt-5.4-mini`) is unchanged for generated answers.

No question-specific rules. The sky-colour question is rejected on every split, because its passages score below the floor.

**Runtime:**
- the reranker runs on the Apple GPU when present; its float32 scores are identical to CPU at about 3× the speed;
- Qwen stays on CPU, so the evaluated dense scores are unchanged;
- models load at startup through a content-free warm-up, which removes a 9.6 s first-question stall;
- turn admission allows 2 active turns, 18 queued and a 6 s wait, and now at most **one turn in flight per learner**.

## 3. Method

| Step | What happened |
|---|---|
| Diagnosis | Development and calibration splits only |
| Fresh holdout | `holdout2.tsv` (60 queries, same composition as the frozen split). Frozen by SHA-256 in `a1b6218`, **before** any Claude change |
| Selection | On calibration. The rule was fixed before the remaining sweep results were read: highest calibration rejection with calibration usefulness ≥ 90%, then higher usefulness, then lower p95 |
| Holdout run | **Once**, paired across five methods, from a snapshot of committed `f517e51` |

**Disclosure:** before tuning I ran one holdout premise ("acids taste bitter") through the rule checker while exploring. Nothing was changed because of it, and that item remained a failure in the final run.

## 4. Results

### Fresh holdout2 (unseen by the selection, run once)

| Method | R@1 | R@5 | R@10 | P@5 | MRR | nDCG@10 | Neg. rejection | Premise excerpts | Useful | False refusal | Citation validity | p50 | p95 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| F-01 hybrid (hash) | 83.3% | 100.0% | 100.0% | 21.5% | 0.927 | 0.946 | 57.1% | 83.3% | 12.8% | 35.9% | 100.0% | 5 ms | 22 ms |
| BM25 only | 61.5% | 66.7% | 66.7% | 14.4% | 0.654 | 0.657 | 52.4% | 66.7% | 5.1% | 33.3% | 100.0% | 3 ms | 4 ms |
| F-02 hash control | 79.5% | 92.3% | 92.3% | 19.5% | 0.876 | 0.881 | 76.2% | 66.7% | 61.5% | 38.5% | 100.0% | 9 ms | 18 ms |
| F-02 Qwen, legacy gate | 91.0% | 97.4% | 97.4% | 21.0% | 0.957 | 0.958 | 76.2% | 66.7% | 76.9% | 20.5% | 100.0% | 145 ms | 340 ms |
| **F-02 Qwen + cross-encoder (selected)** | 93.6% | 97.4% | 97.4% | 21.0% | 0.974 | 0.974 | 85.7% | 50.0% | 92.3% | 5.1% | 100.0% | 341 ms | 744 ms |

P@5 is capped near 20% by construction (one to two relevant pages out of 5). "Useful" means exactly the expected pages, no unrelated page, and verified exact excerpts.

| Acceptance (`acceptance.json`) | Target | Selected on holdout2 | Result |
|---|---|---|---|
| Recall@5 | ≥ 90% | 97.4% | Pass |
| Useful answerable | ≥ 90% | 92.3% | Pass |
| Negative rejection | ≥ 95% | 85.7% | **Fail** |
| Citation validity | 100% | 100% | Pass |
| Contradiction acceptance | ≤ 5% | Not measured (extractive path; no generation) | — |

| Language | R@5 | Neg. rejection | Useful | False refusal |
|---|---:|---:|---:|---:|
| English | 100% | 85.7% | 100% | 0% |
| Bangla | 100% | 85.7% | 100% | 0% |
| Banglish | 92.3% | 85.7% | 76.9% | 15.4% |

By category:
- Concept, fact and paraphrase: 100% useful.
- Terminology: 88.9% useful.
- Numeric: 83.3% useful.
- Multi-part: 66.7% useful.
- Out of scope and wrong scope: 100% rejected.
- **False premise: 50% rejected.** All three false accepts are one question ("Why do acids taste bitter?"; the page says *bases* taste bitter).

Per-language comparisons with every method are in `runs/holdout2-*.json` ("slices").

### Development and calibration (selection data)

Selected configuration:
- useful answers 84.6% → **94.9%** compared with Codex's committed Qwen pipeline;
- false refusals 15.4% → 5.1%;
- negative rejection 71.4% → 78.6%;
- p95 861 ms.

The full sweep is in `final-policy.json` and `runs/devcal-*.json`.

### Original frozen split: consumed, **not unseen**

| Run | R@5 | Neg. rejection | Useful | False refusal | p95 |
|---|---:|---:|---:|---:|---:|
| F-01 hybrid (Codex, 15:58) | 100.0% | 57.1% | 5.1% | 38.5% | 25 ms |
| BM25 (Codex) | 66.7% | 52.4% | 5.1% | 33.3% | 5 ms |
| F-02 hash (Codex) | 97.4% | 81.0% | 61.5% | 35.9% | 25 ms |
| F-02 Qwen (Codex, `e1e674c`) | 97.4% | 81.0% | 76.9% | 23.1% | 241 ms |
| Selected (Claude, re-run on the consumed set) | 98.7% | 100.0% | 79.5% | 17.9% | 785 ms |

Codex's frozen run failed the preregistered criteria. The last row is reported for completeness only.

### Resources

| Item | Value |
|---|---|
| Qwen snapshot | 1.19 GB |
| Reranker snapshot | 2.27 GB |
| Process RSS with both models | about 2.7 GB (the reranker's GPU allocations use unified memory beyond RSS) |
| Index | 615 KB for 58 passages (Qwen), built in about 19 s and cached by revision; hash control 378 KB |
| Retrieval latency | p50 341 ms, p95 744 ms (after warm-up) |

Details in `EMBEDDING-MODEL-COMPARISON.md`.

## 5. Jev

Shadow-only and tested. See `JEV-INTEGRATION-REPORT.md` for the full detail.
- **Dry run:** 318 decision cases on development plus calibration. 78 question-only cases are sendable now; 240 excerpt cases need a `typesafe` grant.
- **Estimated input:** 7,523 tokens now, or about 56,000 with the grant (amounts given to the owner, not recorded here).
- **Local baseline to beat:** on answerability, local B already reaches F1 0.906 and false rejection 5.3%, against A at F1 0.842.

## 6. Multi-user

See `MULTI-USER-PERFORMANCE-REPORT.md`.
- **Codex's model-free result:** reproduced.
- **With the real local models:** 20 simultaneous chapter-scoped learners had 0 errors, turn p95 3.6 s and p99 3.7 s, within the 6 s admission bound.
- **Isolation and spending:** every account was isolated, and the ledger accepted 2 of 20 simultaneous reservations.

The two-turn AI concurrency limit is unchanged: the local models are serialized, so raising it would add nothing.

## 7. Tests

| Suite | Result |
|---|---|
| Backend `pytest` | **919 passed** (896 before F-02 completion, plus 23 new), disposable `adhyay_v2_test`, no keys in the environment |
| Ruff, format, lockfile | ruff check and format clean; `uv lock --check` OK |
| Flutter analyze and test | `flutter analyze` no issues; **707 passed, 4 opt-in live tests skipped** (no app change was needed: chapter, page, highlighted-text and follow-up questions, citations, insufficient-evidence states and offline recovery already exist) |

New tests:
- `test_f02_rerank.py` (13): cross-encoder gate, fallback, Banglish pivot, premise extraction, admissibility, pinned snapshot, per-learner admission;
- `test_jev_shadow.py` (10).

## 8. Remaining blockers and next steps

1. **False premises.** A rule checker cannot catch them reliably (attract/repel, sour/bitter). Options:
   - evaluate a local multilingual NLI cross-encoder, which needs your approval to download;
   - test Jev claim classification in shadow mode, which needs a bounded paid approval and a `typesafe` grant;
   - accept the extractive behaviour, which shows the correcting passage.
2. **Banglish:** 76.9% useful. Numeric and multi-part Banglish questions need better transliteration, for example a reviewed Banglish lexicon from teachers.
3. **Evaluation independence:** all sets are developer-authored and the corpus is one class-6 book pair. Teacher-authored, blind sets are required before external claims.
4. **NCTB:** still default-deny. No grant exists, nothing was imported, indexed or sent. The pipeline is book-agnostic (versioned index per revision, rights-checked); activation needs a written pilot grant and OCR verification (`NCTB-PERMISSION-MATRIX.md`).
5. **Paid experiments:** awaiting approval (`PAID-EXPERIMENT-PREFLIGHT.md`).

**F-03 readiness:** ready to start on the self-authored catalogue: AI Teacher generation over the new context, teacher-labelled evaluation, and the remaining native journeys. Blocked for NCTB content until permission arrives.
