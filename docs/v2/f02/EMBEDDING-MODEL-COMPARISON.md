# Embedding and reranking model comparison (F-02)

All candidates ran on the same two authorized self-authored books (58 passages, class 6 science and maths, English and Bangla) and the same questions. Every model is local: no network call, no paid request. Selection used the calibration split. The fresh holdout2 ran once afterwards (`PHASE-F02-FINAL-REPORT.md`).

## Candidates

| Candidate | Type | Size on disk | Device | Revision |
|---|---|---|---|---|
| Hash embedder (F-01) | Deterministic hashed n-grams | — | CPU | `hash-v1` |
| BM25 | Lexical | — | CPU | — |
| `Qwen/Qwen3-Embedding-0.6B` | Dense, multilingual, 1024-d, last-token pooling, instruction prefix for queries | 1.19 GB | CPU (float32) | `97b0c614be4d77ee51c0cef4e5f07c00f9eb65b3` |
| `BAAI/bge-reranker-v2-m3` | Cross-encoder, multilingual (XLM-R), pairs up to 384 tokens | 2.27 GB | Apple GPU when present (float32), else CPU | `953dc6f6f85a1b2dbfca4c34a2796e7dde08d41e` |

**Not run:**
- OpenAI `text-embedding-3-small` and `-large`: paid, awaiting approval (`PAID-EXPERIMENT-PREFLIGHT.md`).
- Other cached models (`bge-base-en-v1.5`, `ms-marco-MiniLM`): English-only, so unsuitable for Bangla.

## Fresh holdout2 (60 queries, run once)

| Pipeline | R@1 | R@5 | MRR | nDCG@10 | Neg. rejection | Useful | False refusal | p50 | p95 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| BM25 only | 61.5% | 66.7% | 0.654 | 0.657 | 52.4% | 5.1% | 33.3% | 3 ms | 4 ms |
| F-01 hybrid (hash + BM25) | 83.3% | 100.0% | 0.927 | 0.946 | 57.1% | 12.8% | 35.9% | 5 ms | 22 ms |
| F-02 hash control | 79.5% | 92.3% | 0.876 | 0.881 | 76.2% | 61.5% | 38.5% | 9 ms | 18 ms |
| F-02 Qwen + BM25, legacy gate | 91.0% | 97.4% | 0.957 | 0.958 | 76.2% | 76.9% | 20.5% | 145 ms | 340 ms |
| **F-02 Qwen + BM25 + cross-encoder** | **93.6%** | **97.4%** | **0.974** | **0.974** | **85.7%** | **92.3%** | **5.1%** | 341 ms | 744 ms |

The dense model raises first-rank precision and makes answers useful in Bangla (legacy gate: 92.3% Bangla, 76.9% English). The cross-encoder is what turns good ranking into correct **answer or abstain** decisions:
- English and Bangla reach 100% useful;
- Banglish rises from 61.5% to 76.9%;
- rejection of unrelated or out-of-scope questions is 100% (premise questions are the remaining failures).

## Why the cross-encoder (development and calibration evidence)

For the top shortlist passage, the cross-encoder's score separated the cases cleanly:

| Case | Score range |
|---|---|
| Answerable, English and Bangla | ≥ 0.52 (almost all > 0.6) |
| Out-of-scope or wrong-scope negatives | ≤ 0.22 |
| Romanized Banglish, as typed | Near 0, even when correct |
| Banglish in its Bangla-script pivot | Mostly 0.58–0.99 |
| False-premise questions | 0.73–0.99: topically relevant, factually wrong, so a relevance model cannot reject them |

| Threshold sweep, calibration | Rejection | Useful | Dev+cal p95 |
|---|---:|---:|---:|
| **Floor 0.3, fallback 0.05 (selected)** | 85.7% | 97.4% | 861 ms |
| Floor 0.5, fallback 0.05 | 85.7% | 94.9% | 720 ms |
| Floor 0.7, fallback 0.05 | 85.7% | 92.3% | 792 ms |
| Floor 0.5, no fallback | 85.7% | 89.7% | 3,769 ms (extra retries) |

## Resource use (M3 Pro, 18 GB)

| Item | Value |
|---|---|
| Peak process RSS, Qwen + cross-encoder evaluation | 2.7 GB (the reranker's GPU allocations use unified memory beyond RSS) |
| Qwen index | 615 KB for 58 passages, about 19–22 s to build, versioned by model, revision, dimensions and input policy; persistent with `ADHYAY_QDRANT_PATH` |
| Cross-encoder, 6 pairs | 167 ms on the Apple GPU vs 566 ms on CPU (identical scores) |
| Cold start | About 10 s for the first question without warm-up. Fixed with a startup warm-up |

Avoid running these models alongside an Android emulator. During F-02 the emulator plus Spotlight indexing starved the CPU.

## Decision

Serve **Qwen3-Embedding-0.6B + BM25 + RRF, reranked and gated by bge-reranker-v2-m3**, with the Banglish pivot (`final-policy.json`). It is chosen on measured results, not reputation:
- it beats every other candidate on usefulness and rejection in every language;
- latency stays under 1 s at p95 for a single learner.

The paid OpenAI embeddings remain an optional ablation. Replace the local dense model only if a fresh holdout shows a gain.
