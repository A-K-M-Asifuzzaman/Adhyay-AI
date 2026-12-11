# N-01 full-corpus retrieval evaluation

**Date:** 10 December 2026.
**Harness:** [`scripts/eval/n01_corpus_eval.py`](../../../scripts/eval/n01_corpus_eval.py). Raw results: [n01-eval.json](n01-eval.json).
**Network:** none; every model and the index are local.

## Read this first

**These numbers measure the retrieval engine at the NCTB corpus's full size. They are not NCTB retrieval accuracy.** No NCTB text is indexed, because no basis exists (see the [decision matrix](CONTENT-USAGE-DECISION-MATRIX.md)).

**The index** is the 65,648-chunk fixture described in the [embedding report](EMBEDDING-INDEX-REPORT.md):
- 58 self-authored gold pages;
- 58 never-permitted restricted copies of those pages;
- 65,532 generated distractors with the NCTB corpus's per-book shape.

**What it shows:**
- whether the right page is still found among 65,000 other chunks;
- whether filtering keeps unauthorized books out;
- what latency and memory look like at that size.

**What it cannot show:**
- accuracy on real textbook wording;
- OCR-damaged text;
- near-duplicate pages across classes.

Generated distractors are easier to tell apart than real neighbouring chapters. No claim is made about curriculum-wide quality.

**The questions** are the F-02 trilingual sets: English, Bangla and Banglish versions of the same question.
- **Development:** `questions.tsv` rows `calibration` + `development`; 40 questions × 3 languages = 120.
- **Holdout:** `questions.tsv` `frozen` + `holdout2–4`; 62 × 3 = 186.
- The two are reported apart. **N-01 tuned nothing.** The F-02 policy was used as frozen: rerank floor 0.3, rerank depth 20, fusion depth 50. Holdout2 had already been run once in F-02, so it is not an unseen set.

**Banglish is scored as typed.** The app's Bangla-script pivot is not applied in this harness, so Banglish numbers are a lower bound. They also pull the all-language averages down.

**Stack:** Qwen3-Embedding-0.6B queries on CPU, Qdrant dense + BM25 fused by RRF, then the BGE-Reranker-v2-M3 (Apple GPU) over the top 20. Qdrant ran in embedded local mode.

## Quality: development (120 queries, 78 answerable, 42 with no answer in the books)

| Scope | Stage | R@1 | R@5 | R@10 | MRR | nDCG@10 | P@5 |
|---|---|---|---|---|---|---|---|
| All books | fused | 0.679 | 0.744 | 0.756 | 0.710 | 0.719 | 0.159 |
| All books | reranked | 0.731 | 0.731 | 0.744 | 0.734 | 0.734 | 0.156 |
| Class 6 filter | reranked | 0.756 | 0.769 | 0.795 | 0.764 | 0.769 | 0.164 |

| Language (all books, reranked) | R@1 | R@5 | R@10 | MRR |
|---|---|---|---|---|
| English | **1.000** | 1.000 | 1.000 | 1.000 |
| Bangla | **1.000** | 1.000 | 1.000 | 1.000 |
| Banglish (as typed) | 0.192 | 0.192 | 0.231 | 0.202 |

## Quality: holdout (186 queries, 111 answerable, 75 with no answer)

| Scope | Stage | R@1 | R@5 | R@10 | MRR | nDCG@10 | P@5 |
|---|---|---|---|---|---|---|---|
| All books | fused | 0.640 | 0.730 | 0.730 | 0.679 | 0.692 | 0.153 |
| All books | reranked | 0.703 | 0.730 | 0.730 | 0.716 | 0.720 | 0.153 |
| Class 6 filter | reranked | 0.748 | 0.766 | 0.775 | 0.758 | 0.762 | 0.160 |

| Language (all books, reranked) | R@1 | R@5 | R@10 | MRR |
|---|---|---|---|---|
| English | **0.973** | 1.000 | 1.000 | 0.986 |
| Bangla | **0.973** | 1.000 | 1.000 | 0.986 |
| Banglish (as typed) | 0.162 | 0.189 | 0.189 | 0.176 |

P@5 is capped near 0.2, because most questions have exactly one gold page.

## Errors, rejection and citations

| Measure | Development | Holdout |
|---|---|---|
| Top-1 from the wrong book (all books, reranked) | 20 of 78. English 0, Bangla 0, Banglish 20 (16 of them generated distractors) | 33 of 111. English 1, Bangla 1, Banglish 31 (30 distractors) |
| No-answer questions rejected by the 0.3 floor alone | 27 / 42 (64%) | 41 / 75 (55%) |
| Answerable questions kept by the floor | 52 / 78 (67%) | 73 / 111 (66%) |
| Top citation valid (stored chunk of a permitted file, with page) | 100% | 100% |
| Restricted-copy chunks in any result | **0** | **0** |

**Rejection.** The floor alone is weaker than F-02's full answerability gate, which adds premise and quantity checks. The kept-answerable rate is low mainly because Banglish queries scored as typed fall below the floor. **No answerability claim is made from these numbers.** They show the floor does not collapse at 65,000 chunks; they do not show it is calibrated.

**Cross-book errors in English and Bangla:** 0 in development. In holdout, 1 per language, and that one is the other language's copy of the same page, not a generated book.

## Authorization isolation (unauthorized rejection)

Each restricted copy holds exactly the same text as a gold page, so a leak in the filter would put it at rank 1.

| Check | Result |
|---|---|
| Empty permitted set | returns **0** results; Qdrant is not queried |
| Permitted set = the restricted copies only | sees **only** restricted chunks; the filter is exact, not a ranking effect |
| Normal permitted set, which excludes the restricted copies | **0** restricted chunks returned in 612 quality queries and 360 load requests |
| Load: odd-numbered users not permitted the Bangla book | **0** scope leaks across all 360 requests |

## Latency and memory (single user, embedded Qdrant)

| Stage | p50 | p95 |
|---|---|---|
| Query embedding (CPU) | 233 ms | 366 ms |
| Hybrid search over 65,648 points | **4,360 ms** | 4,633 ms |
| Rerank top 20 (Apple GPU) | 1,029 ms | 1,862 ms |
| **Total** | **5,698 ms** | 6,609 ms (p99 7,211 ms) |

With the class filter added: total p50 6,488 ms, p95 7,599 ms.

- **Process peak:** 4.68 GB resident with both models and the index loaded.
- **Index open:** 8.2 s.
- **On disk:** 822 MB.

**Where the search time goes** (measured separately on the same index):

| Query | Time |
|---|---|
| Dense, no filter | 0.05–0.18 s |
| Dense with the permission filter | 1.35 s |
| BM25 sparse | 1.37 s |
| BM25 sparse with the filter | 2.67 s |

Embedded Qdrant evaluates filters and sparse search in Python, without payload indexes (it warns that it is not meant for more than 20,000 points). The Qdrant server evaluates the same filter on payload indexes. This was **not measured**: no server image is installed, and pulling one is a download that was not authorized in N-01.

## Multi-user load (embedded Qdrant, searches serialized)

10 requests per user. Each user draws random answerable questions. Odd-numbered users are not permitted the Bangla book.

| Users | Requests | Errors | Scope leaks | p50 | p95 | p99 | Throughput |
|---|---|---|---|---|---|---|---|
| 1 | 10 | 0 | 0 | 6.2 s | 7.3 s | 7.3 s | 0.16 req/s |
| 5 | 50 | 0 | 0 | 23.9 s | 28.3 s | 30.3 s | 0.21 req/s |
| 10 | 100 | 0 | 0 | 46.7 s | 51.4 s | 52.6 s | 0.21 req/s |
| 20 | 200 | 0 | 0 | 92.5 s | 99.7 s | 102.9 s | 0.21 req/s |

**Correctness under concurrency holds:** 0 errors and 0 leaks at every level.

**Latency does not hold.** The embedded store allows one search at a time, so throughput flattens at about 0.21 requests/s and latency grows linearly with users. That misses the F-02 target (20 learners, p99 3.7 s, measured at self-authored scale) by more than an order of magnitude.

**The Qdrant server is a precondition for serving the full corpus to many learners.** The code needs no other change: `QdrantClient(url=…)` and the same collection definition. Load must be measured again on it before any activation.

## Reproduce

```
python -m scripts.eval.n01_corpus_eval --qdrant-path <qdrant> --fixture <fixture-chunks.jsonl> \
    --model-path <Qwen snapshot> --reranker-path <BGE snapshot> --out docs/v2/nctb/n01-eval.json \
    --load 1,5,10,20
```

The run took 93 minutes, with a peak of 4.68 GB.
