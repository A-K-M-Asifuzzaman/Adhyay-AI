# R-01 report: advanced educational RAG and answer intelligence

**Verdict: R01_PARTIAL.**

The reasoning core works:
- multi-part evidence coverage 92.9% on holdout (target ≥ 90%);
- genuinely unanswerable questions 100% abstained;
- citation validity 100%;
- no regression on single questions.

Still missing for a pass:
- learning-mode behaviour;
- latency at 20 learners: p95 9.3 s burst, 12.0 s sustained with multi-part questions (target 6 s; met at 10 learners);
- Banglish multi-part retrieval;
- false-premise labelling (64% on the consumed F-02 holdout).

**Branch:** `feature/v2-next-phase`, from `48325d6`.
**Commits:** `3800d0d` (suite frozen), `c7ce58f` (implementation), and the report commit.

## What the AI Teacher does now (non-live path, no model calls added)

1. **Normalise:** NFC and digits, as before.
2. **Resolve context:**
   - A follow-up that names its subject by pronoun ("explain it…") binds to the previous turn's pages, as before.
   - **New:** so does one that only asks for more ("give another example", "explain more simply"). Only those pages are used; no conversation text is resent.
   - **New:** a question naming no topic, with no conversation ("Explain the process."), gets "Which topic do you mean?".
3. **Decompose** (`query_parts.py`, deterministic):
   - Clauses joined by *and / এবং / আর / ar* that each ask something become parts.
   - A comparison becomes one part per compared concept.
   - At most 3 parts; a plain single-concept question is untouched.
4. **Retrieve each part** with the existing pipeline:
   - dense and BM25, fused, cross-encoder rerank of the top 6, Banglish pivot, answerability floor and premise check, with one bounded retry per question;
   - at library scale, Qdrant candidates and the RRF order from N-01B;
   - no passage is reranked twice within a question.
5. **Assemble evidence:** up to 4 passages, one per page, deduplicated, within the byte budget.
6. **Answer:**
   - Exact textbook excerpts, each claim tied to its cited passage.
   - A contradicted premise gets the contradicting page, labelled as a correction.
   - **New:** a part with no evidence no longer drops the answer. The covered parts are answered, the answer is `partial`, and it says "Not covered in this book: …".
7. **Verify:** every citation is re-checked against the stored page (now also for `partial` answers, including replay).

**Premise checks.** "Why can X…" now presupposes "X can…", checked by rule only, so a page saying "cannot" contradicts it. Attract/repel opposites were added in Bangla and Banglish (from the development set).

## Evaluation (synthetic: Adhyay's self-authored books, not NCTB text)

**Protocol:** [EVALUATION-PROTOCOL.md](EVALUATION-PROTOCOL.md).
- **Suite:** [questions-v1.tsv](questions-v1.tsv), 112 questions written by the development agent and checked against the page text. **No teacher validation.**
- **Freezing:** frozen in `3800d0d` before any change.
- **Tuning:** on development only. Holdout was run **once**, on the frozen `c7ce58f`.
- **Models:** local only, on CPU (the GPU was embedding the library).

| | Development baseline | Development R-01 | **Holdout baseline** | **Holdout R-01** |
|---|---|---|---|---|
| Correctly handled | 64.3% | 100% | 62.5% | **91.1%** |
| Multi-part evidence coverage | 61.9% | 100% | 42.9% | **92.9%** |
| Correct abstention (unanswerable + ambiguous) | 90.9% | 100% | 100% | **100%** |
| False answers | 1 | 0 | 0 | **0** |
| Unnecessary refusals | 5 | 0 | 9 | **1** |
| Unsupported claim rate | 0% | 0% | 0% | 1.1% (one wrong-page claim) |
| Citation validity | 100% | 100% | 100% | **100%** |
| R@5 | 1.00 | 1.00 | 1.00 | 1.00 |
| R@1 | 1.00 | 0.956 | 0.956 | 0.867 * |

\* In decomposed questions, the fused ranking interleaves the parts, so the first gold page can sit at rank 2–3 while every part is answered from its correct page (h09, h10, h41, h42). For multi-part questions, part coverage is the meaningful measure.

**Holdout by category, baseline → R-01:**

| Category | Baseline | R-01 |
|---|---|---|
| Single | 91.7% | 91.7% |
| Maths | 100% | 100% |
| Unanswerable | 100% | 100% |
| Ambiguous | 100% | 100% |
| Multi-part | 28.6% | 85.7% |
| Comparison | 16.7% | 83.3% |
| Multi-page | 0% | 66.7% |
| Partial | 0% | 100% |
| Follow-up | 50% | 100% |
| False premise | 80% | 80% |

**Holdout by language:**

| Language | Baseline | R-01 | R-01 part coverage |
|---|---|---|---|
| English | 65.8% | 94.7% | 96.4% |
| Bangla | 60% | 100% | 100% |
| Banglish | 50% | 62.5% | 66.7% |

**Holdout failures** (not tuned on):
- h16: "how rain forms" retrieved the rainbow page, not the water cycle.
- h23: "Why do bases taste sour?" is not flagged; the opposite-term list has no sour/bitter pair.
- h50: a Banglish single question is refused, as in the baseline.
- h51 and h52: Banglish multi-part questions, where one part's page is not found. They are correctly labelled partial.

### The earlier "46/75 false accepts"

That N-01 figure was **retrieval-only at library scale**: the 0.3 floor, without the premise and claim checks, and with every answer to a "no answer" item counted as false. The full pipeline on the same F-02 sets ([f02-no-answer-full-pipeline.json](f02-no-answer-full-pipeline.json), measurement only, sets consumed):

| | Development | Holdout |
|---|---|---|
| Out of scope / wrong chapter: abstained | 23/24 | **24/24** |
| False premise: answered as a correction (the intended behaviour) | 11/12 | 29/45 |
| False premise: answered without the correction label | 1/12 | 13/45 |
| False premise: abstained | 0/12 | 3/45 |

Most of those items are false premises, where a correction with the contradicting page is the right answer. No genuinely unanswerable holdout question is answered. The remaining weakness is **unlabelled** false premises (29%): the right page and the right fact are shown, but without the "correction" label.

## Performance

**Development measurement (CPU only, the GPU was busy):**

| Run | p50 | p95 |
|---|---|---|
| Holdout R-01 | 1.37 s | 7.62 s |
| Holdout baseline | 1.18 s | 6.08 s |

Decomposed questions cost one retrieval round per part, at most 3. Single questions keep the fast path. Peak memory 3.6 GB.

**Serving load (run after the library embedding finished):** app retrieval path, Qdrant server, 65,648-chunk fixture, query embedder on CPU, reranker on MPS (as in N-01B). `scripts/eval/n01_corpus_eval.py --pool`:
- [load-r01-pool.json](load-r01-pool.json): the R-01 suite's 86 answerable non-follow-up questions, 42 decomposing into 2–3 parts.
- [load-f02-pool.json](load-f02-pool.json): N-01B's single-part F-02 pool, 16 of 189 now decomposing.

p95 in seconds (p50 in brackets). Target: p95 ≤ 6 s at 20 learners.

| Learners | R-01 pool, burst | R-01 pool, sustained | F-02 pool, burst | F-02 pool, sustained | N-01B (F-02), burst | N-01B (F-02), sustained |
|---|---|---|---|---|---|---|
| 1 | 0.74 (0.52) | 1.21 (0.53) | 0.61 (0.38) | 0.69 (0.35) | 0.57 (0.40) | 0.81 (0.34) |
| 5 | 2.04 (1.76) | 2.98 (1.82) | 2.07 (1.35) | 2.19 (1.25) | 1.83 (1.17) | 1.96 (1.08) |
| 10 | 4.61 (2.92) | 5.86 (3.19) | 3.89 (2.26) | 4.46 (2.13) | 4.23 (2.44) | 3.81 (2.00) |
| 20 | **9.30** (5.79) | **11.98** (5.89) | 6.80 (4.34) | 10.13 (3.91) | 6.20 (4.01) | 7.87 (3.95) |

- **The 6 s target is not met at 20 learners.** It is met at 10 (R-01 pool p95 4.6 s burst, 5.9 s sustained).
- Medians on the F-02 pool are unchanged from N-01B. The tail grew because decomposed questions rerank up to three times on the one GPU.
- 0 errors and 0 scope leaks in all 1,440 load requests. The isolation checks pass, the restricted copy is never returned, and citation validity is 100%.
- Fixture holdout R@1 0.838 (N-01B 0.829): EN 0.946, BN 0.919, Banglish 0.649.
- Next levers, not attempted here: one batched rerank per question across its parts, or a cap on parts under load.

## Not done in R-01

- **Learning modes:** the app has no mode buttons. The API accepts only `explain`; any other mode returns "not available". Guide Me hints, Test Me and the rest are not implemented. Step-by-step maths remains the existing separate solver.
- **Generation:** live generation stays off and paid calls are not activated. Answers are exact excerpts, so claim-to-evidence links are exact by construction.
- **Banglish:** single 62.5%; multi-part partial. It needs a fresh Banglish set; the R-01 holdout is now consumed.
- **Real NCTB evaluation:** this is synthetic. Real NCTB questions need a labelled set once learners use the library.
- **Isolation:** not re-measured in this harness. N-01B measured 0 leaks in 360 load requests, and the backend tests cover cross-account isolation.

## Tests

- Backend: 1,056 passed, including the new `test_r01_reasoning.py`.
- Lint and format clean.
- No Flutter change in R-01. The app already shows answer limitations and treats `partial` like `grounded`.

## Ready for U-01?

The backend is ready for UI work, with the limitations above carried forward.
