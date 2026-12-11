# R-02 report: educational intelligence and retrieval performance

**Verdict: R02_PARTIAL.**

**Done:**
- 2.8× faster reranking with identical scores;
- seven verified learning modes, working on real textbook pages;
- a frozen real-textbook evaluation;
- Banglish, follow-up and count fixes;
- 100% correct abstention;
- 100% valid citations;
- zero leaks.

**Not met:**
- **20-learner p95 ≤ 6 s with no repeated questions:** multi-part questions 8.7 s burst, 8.1 s sustained; mostly single-part 5.4 s burst (met), 6.4 s sustained. It is met when a class shares questions.
- **Multi-part evidence coverage on real NCTB pages:** 71.4% (target ≥ 90%). The cause, a missing Bangla question word, was found on the holdout and fixed after it, without re-measuring.
- **Banglish:** 68.4% on the real holdout.
- **False-premise labels:** 12/16 on the real holdout.

**Branch:** `feature/v2-next-phase`, from `37038fc`.

**Commits:**
- `3ee9bfc` perf
- `5502241` modes
- `4d4f01b` suite frozen
- `30a94d0` score reuse
- `bc7a962` reasoning fixes
- `9ece589` harness and development results
- `2ff8483` কাকে fix and holdout results
- `8289154` health check
- `f868327` cache fix
- the report commit

## 1. Retrieval performance

**What limits it:** the GPU cross-encoder. Profiling a 20-learner burst:

| Stage | Busy share of wall time |
|---|---|
| Reranker | 74% |
| Query embedding (CPU) | 31% |
| Qdrant | 36% (overlapping) |

**Implemented, quality-preserving:**

| Change | Effect |
|---|---|
| Length-sorted rerank sub-passes: tokenize once, sort pairs by length, sub-passes of 12, original order restored | 59.5 → 21.5 ms a pair on real textbook passages; **scores identical** (max difference 0 over 240 pairs) |
| A question's parts retrieved together | Parts share embedding and rerank passes; one queue wait per question, not one per part. The single bounded retry still goes, in order, to the first part that needs it, so answers are unchanged. |
| Identical (question, passage) pairs scored once across learners, in flight and afterwards (20,000 pairs) | Exact reuse when a class asks the same question |
| Abandoned requests | A learner cancelled while queued is dropped before its pass. A shared pass is cancelled only when nobody waits for it. Failed passes are never cached. |

Fair scheduling is first come, first served per pass. Bounded concurrency and backpressure come from the passes themselves: at most 48 pairs per pass, 32 texts per embedding pass.

**Tried and not kept:**

| Option | Why not |
|---|---|
| Larger unsorted batches | Slower per pair (44 ms at 6, 70 ms at 96) |
| SDPA vs eager attention | Already in use; +9% in isolation |
| CPU overflow reranker | 85 ms a pair, about +25% throughput, but competes with query embedding |
| Fewer reranked passages, or a smaller model | Not tried: they change quality |

### Load results

App retrieval path, Qdrant server, 65,648-chunk fixture, query embedder on CPU, reranker on Apple GPU. p95 in seconds (p50 in brackets).

**R-01 question pool** (86 questions, 42 multi-part):

| Learners | R-01, burst | R-01, sustained | **R-02 cold, burst** | **R-02 cold, sustained** | R-02 warm, burst | R-02 warm, sustained |
|---|---|---|---|---|---|---|
| 1 | 0.74 (0.52) | 1.21 (0.53) | 1.01 (0.55) | 1.15 (0.44) | 0.23 (0.17) | 2.16 (0.74) |
| 5 | 2.04 (1.76) | 2.98 (1.82) | 2.30 (1.48) | 2.35 (1.34) | 0.64 (0.47) | 1.72 (0.76) |
| 10 | 4.61 (2.92) | 5.86 (3.19) | 4.14 (2.91) | 4.41 (2.14) | 1.42 (0.95) | 2.09 (0.89) |
| 20 | 9.30 (5.79) | 11.98 (5.89) | **8.68 (6.44)** | **8.11 (4.28)** | 3.25 (1.94) | 4.39 (1.97) |
| 20, throughput | | 2.92 req/s | | **3.85 req/s** | | 8.05 req/s |

**F-02 question pool** (189 questions, mostly single-part):

| Learners | R-01, burst | R-01, sustained | R-02 cold, burst | R-02 cold, sustained | R-02 warm, burst | R-02 warm, sustained |
|---|---|---|---|---|---|---|
| 20 | 6.80 | 10.13 | **5.42** | **6.35** | 2.00 | 5.82 |

- **Cold** (`--no-score-reuse`): no pair is ever reused. This is the honest worst case, every learner asking something different.
- **Warm:** with reuse, but the benchmark redraws from a fixed pool of questions, so it is the many-repeats case. A real class falls between the two.
- **Against the target (20-learner p95 ≤ 6 s; stretch 3.7 s):**
  - not met cold with multi-part questions (8.7 s burst, 8.1 s sustained);
  - mostly single-part questions, cold: burst met (5.4 s), sustained just missed (6.4 s);
  - met warm (3.3 s burst, 4.4 s sustained; the burst also meets the stretch).
- **Utilization, 20-learner cold run:**
  - GPU median 95%, maximum 98%;
  - the machine's GPU reads 45% at idle, from other apps;
  - process CPU median 53% of a core, maximum 164%;
  - peak memory 2.44 GB.
- **Quality at fixture scale did not regress:**
  - holdout R@1 0.838 → 0.910 (English 0.946, Bangla 0.919, Banglish 0.649 → 0.865);
  - citation validity 100%;
  - the restricted copy is never returned.
  - These F-02 sets are not new: they were used in earlier phases, and R-02 tuned nothing on them.
- **Isolation:** 0 scope leaks and 0 errors in 2,700 load requests across five runs, and every isolation check passes.

**What would reach 6 s cold:** halving the reranked pairs, or adding reranker hardware. The options:
- rerank 4 instead of 6 per part when a question has several parts;
- run the CPU reranker for overflow (+25%);
- a second GPU or a server GPU.

Each needs a quality check first, so none was enabled.

## 2. Learning modes

Seven modes answer from the same verified evidence and add a `study` block (`services/api/modes.py`). The frontend contract is in [LEARNING-MODES-CONTRACT.md](LEARNING-MODES-CONTRACT.md).

**No text is generated.** Every item is:
- an exact sentence of a cited excerpt;
- a fixed, localized template whose one variable part (a term, a page, a sentence with one blank) is checked against the citation;
- or the deterministic maths engine's output.

`verify_answer` re-derives the block on every answer and replay.

| Mode | Behaviour |
|---|---|
| Explain Simply | The simplest defining sentence (fewest long words) and an example sentence |
| Deep Learning (`deep_dive`) | The page's informative sentences, with its neighbouring blocks; causes and effects labelled |
| Step-by-Step | The maths engine's exact steps and answer (even with no textbook page); for text, the passage's ordered steps |
| Guide Me | Page hint, key-term hint, fill-in-the-blank hint; excerpt on request |
| Summarize | One or two key sentences per source |
| Test Me | A fill-in-the-blank question; the next turn's reply is graded against the cited sentence (typo-tolerant, not paraphrase-aware) |
| Correct My Understanding | The book's verdict on the learner's statement (disagrees / supports / not said directly), with the sentence |

**On real NCTB pages** ([modes-dev.json](modes-dev.json); 22 development questions × 7 modes):
- Every mode returned a verified study block for all 22 questions.
- **Test Me:** asked a question in 17 cases and said "no clear term" in 5. 17/17 correct replies were graded correct and 17/17 wrong replies incorrect.
- **Deep Dive** rarely labels causes or effects on real pages (7 effects, 0 causes in 220 items).
- **Class-appropriate vocabulary:** approximated by choosing the simplest sentence the book contains; nothing is rewritten.

## 3. Real-textbook evaluation

**Protocol:** [EVALUATION-PROTOCOL.md](EVALUATION-PROTOCOL.md). **Suite:** [real-questions-v1.tsv](real-questions-v1.tsv), frozen in `4d4f01b`.
- 120 questions written by the development agent from 55 seeded passages of the embedded NCTB 2026 books: classes 6–10; science, mathematics, humanities, language; English, Bangla and Banglish.
- **No teacher review.**
- Split by book: development 38, holdout 82.
- The holdout was run **once** on the frozen `9ece589`, and once on the pre-R-02 `37038fc` for comparison.

**How each question runs:**
- the full served turn (`answer_turn`) over the book's stored pages, scoped to the chapters a learner would open;
- as a learner who has added those books to their library (rows rolled back);
- every citation verified against the stored page text, checksum and PDF SHA-256.

| | Development before | Development R-02 | **Holdout before** | **Holdout R-02** |
|---|---|---|---|---|
| Correct | 76.3% | 78.9% | 78.0% | **79.3%** |
| Answered from the gold page(s) | 77.1% | 80.0% | 83.8% | **85.1%** |
| Multi-part evidence coverage (≥ 90%) | 83.3% | 83.3% | 71.4% | **71.4%** |
| Unanswerable/ambiguous abstained (≥ 95%) | 100% | 100% | 100% | **100%** (8/8) |
| False answers | 0 | 0 | 0 | **0** |
| Unnecessary refusals | 4 | 0 | 3 | **2** |
| False-premise correction labels | 7/9 | 7/9 | 12/16 | **12/16** |
| False corrections of valid questions | 0 | 0 | 2 | **2** |
| Citation validity | 100% | 100% | 100% | **100%** (75) |

**Holdout by language** (before → R-02):

| Language | Correct | Correction labels |
|---|---|---|
| English | 82.9% → 82.9% | 6/9 |
| Bangla | 82.1% → 82.1% | 4/4 |
| Banglish | 63.2% → 68.4% | 2/3 |

**The development-split fixes moved one holdout question** (Banglish r093). The R-02 changes mostly fixed development cases that the holdout's books do not exercise.

**Holdout failures (not tuned on):**
- **Multi-part "X কাকে বলে এবং Y কাকে বলে?" answered one part** (r059, r073, r081). কাকে ("what is called") was not a question word for decomposition. Fixed afterwards (`2ff8483`, tested), **not re-measured**: the holdout is consumed.
- **A neighbouring page cited instead of the gold page:** distance/displacement, periodic motion, radius, hard water (development).
- **Banglish single questions refused:** "miskin kader bole?".
- **False premises not labelled:** 4. Examples:
  - "multiplied by their common factor" (the page says divided);
  - "all lateral faces of an oblique prism are rectangular";
  - "heavy rain in Kharif-1";
  - "rombos er charti bahu keno osoman".
- **False corrections:** a valid maths "why" and a valid Banglish "why".

**Full-turn latency** (one learner, GPU reranker, real books): holdout p50 0.78 s, p95 1.86 s (before: 0.57 s, 1.63 s).

**No regression on the synthetic suite:** R-01 development is still 100% after all R-02 changes.

## 4. False premises

**The 13 of 45 unlabelled cases** (F-02 holdout, measurement only; per-case list in [f02-no-answer-misses.json](f02-no-answer-misses.json), self-authored demo text) are substitutions: the page states the premise's subject with a different predicate.

| Pattern | Cases | Example |
|---|---|---|
| Attribute swap, no opposite pair known | 3 | "acids taste bitter" (sour) |
| Wrong cause | 2 | light vs gravity |
| Wrong object | 2 | protein vs starch |
| Direction | 2 | lava stays vs rises |
| Bangla negation | 1 | "gas has a fixed shape" |
| Role, effect, number | 3 | |

**R-02 added Bangla and Banglish short counts** (দুটি/duti = 2), so a wrong count contradicts the page.

**Not added: a general substitution rule.**
- The only safe signal is the page's own sentence about the premise's subject.
- The existing "number not on this passage counts as contradicted" rule already fires broadly.
- Checking premises against more passages would raise false corrections.

**On the real holdout:** 12/16 labelled (75%), with 2 false corrections among valid questions, unchanged from before R-02.

## 5. Banglish

**Fixes:**
- **Romanized questions are searched (BM25 and dense) in their Bangla-script reading.** Before, that reading was only used to rerank.
- **Simpler-retelling follow-ups bind to the previous answer**, in Bangla ("বুঝিয়ে বলো") and Banglish ("bujhiye bolo").
- **কাকে/kake split** multi-part definitions.

**Results:**
- real holdout Banglish 63.2% → 68.4%;
- fixture holdout Banglish R@1 0.649 → 0.865.

**Banglish stays the weakest language:**
- single questions with uncommon spellings are refused;
- multi-part questions find one part.

## 6. Operations

Docker Desktop's backend was killed (SIGKILL, wait status 9) at 18:09 on 10 Dec, which stopped Qdrant (SIGTERM). macOS kept no memory-pressure record, so the cause is unknown.

Docker Desktop's **automatic update is on**: it downloaded an update after the restart, and installing it would restart Docker and stop Qdrant again. **The owner should decide whether to turn automatic updates off** for this machine.

`scripts/ops/check_services.sh` is a read-only check: Docker, the Qdrant container, both collections with exact point counts, the callback edge, cloudflared and caffeinate. It never restarts anything; the restore steps are in its header.

## 7. Tests

- **Backend:** 1,082 passed, including:
  - learning modes through the API;
  - tampered-study rejection;
  - score sharing, cancellation and capacity;
  - the R-02 reasoning fixes.
- **Contract:** `contracts/openapi.yaml` regenerated (additive: new mode values, `Answer.study`).
- **Lint and format:** clean.
- **Flutter:** unchanged (the Aurora UI belongs to the separate Gemini worktree).

## 8. Remaining blockers

1. 20-learner cold p95 is 8.7 s. Reaching 6 s needs fewer reranked pairs or more reranker hardware (section 1), each with a quality check.
2. Real-textbook multi-part coverage needs a fresh measurement after the কাকে fix (a new frozen split).
3. False-premise substitutions and Banglish spellings need a fresh labelled set and, ideally, teacher review.
4. The frontend must adopt `study` and `reveal` ([LEARNING-MODES-CONTRACT.md](LEARNING-MODES-CONTRACT.md)).
5. The live (paid) path does not apply learning modes; live generation stays off.
