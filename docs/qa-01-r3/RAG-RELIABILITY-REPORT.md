# RAG reliability (M02 and the QA-01-R2 validator defects)

**Who did what:**
- Implementation and measurement: Claude.
- The QA-01-R2 evidence was also produced by Claude (not by Codex), so nothing here is an independent review.
- The final unseen set was written and hashed **before** any R3 validator change (`7d6fa5b`, SHA-256 `44bf44c1…2891`) and evaluated **once**, at the end.

## 1. The eight defects recovered from QA-01-R2, and what R3 did

All eight are documented with reproductions in `docs/qa-01-r2/INDEPENDENT-RAG-EVALUATION.md` §4–5. None were invented here.

| ID | Defect (R2) | R3 change (`b6ac261`) | Pinned by |
|---|---|---|---|
| D1 | Negation compared over a whole contrastive sentence | Claim and evidence split into clauses at contrast and ", and" boundaries. An elliptical clause keeps the previous predicate; a subject-less clause keeps the previous subject. Sibling-clause words don't count as support. | `test_r3_rule_corrections` (magnet, salt/sand) |
| D2 | Opposite-list words exempt from the new-vocabulary check | Such a word is new vocabulary unless its partner is cited | boils → freezes case |
| D3 | Comparative and order reversals checked only when an opposite word flipped | Order judged by what the marker attaches to (`than X`, `after X`, `X-এর চেয়ে`), with or without a flip | water/air comparative |
| D4 | Reordered list or passive voice read as a swap | Items of a coordinated list may move; a passive restatement is not a swap | seed list case |
| D5 | before/after converse rejected | Handled with D3 as a converse | tadpoles; "After the war, …" |
| D6 | Number words not normalised | four, চারটি, charti → 4. "একটি" (the article "a"), bare নয়/noy (negation) and "one" are deliberately not mapped. | চারটি/৪টি |
| D7 | Khanda ta spelling variant | ৎ → ত before matching | বিদ্যুৎ/বিদ্যুত |
| D8 | Synonym list tiny | **Not expanded on purpose** (no brittle keyword growth). Left to a semantic layer: see §3. | n/a |

**Also corrected:**
- "it is not true that X" is read as "not X";
- a claim that restates only the evidence's condition ("If a plant gets no sunlight, …" → "A plant gets no sunlight.") is insufficient;
- English stems drop a final "e" (dissolve/dissolves).

**Retrieval (`ece37e1`):** BM25 no longer scores function words. That was the cause of the one-page answer behind R1's journey stop.

## 2. Measurements on the development sets

These sets guided the design, so they are **not** unbiased.

| Set | Validator | Contradicted accepted | Unsupported accepted | Supported accepted |
|---|---|---|---|---|
| R1 dev (62) | R1 | 0/34 | 0/11 | 17/17 |
| R1 dev (62) | **R3** | **0/34** | **0/11** | **17/17** |
| R1 held-out (49) | R1 | 0/27 | 0/9 | 11/13 |
| R1 held-out (49) | **R3** | **0/27** | **0/9** | **11/13** |
| R2 independent (126) | R1 | 13/64 | 1/22 | 18/40 |
| R2 independent (126) | **R3** | **1/64** | **0/22** | **30/40** |

- **The remaining R2 miss:** x100, a Bangla causal reversal of two adjacent noun phrases ("মাটির ক্ষয় বন উজাড় ঘটায়").
- **The 10 supported claims still rejected:** synonyms and paraphrases (leads to, take in, without, found, roughly … go around, soluble, ছাড়া) and one numeric phrasing ("One half of ten is five").

The R2 set is now a pinned regression fixture: no wrong acceptance except x100, and at least 30/40 supported.

**Latency:** about 0.2 ms per claim.

## 3. Semantic verifier: evaluated, not adopted

**What was tried:** a controlled natural-language-inference judge using a **local** model (Ollama on loopback only; a non-loopback URL is refused, so text never leaves the machine). It is in `scripts/eval/semantic_judge.py`, with cached judgments collected by `scripts/eval/judge_cache.py`.

**Results, Qwen 3.5 2B, against the R3 rules on the R2 set:**

| Policy | Supported accepted | Contradicted accepted | Unsupported accepted |
|---|---|---|---|
| Rules (R3) | 30/40 | 1/64 | 0/22 |
| Model alone | 37/40 | 6/64 | 12/22 |
| Rules, model may veto | 27/40 | 1/64 | 0/22 |
| Rules, model may rescue vocabulary rejections | 36/40 | 1/64 | **6/22** |

**Decision:**
- The 2B model is too lenient on "not enough information" to be trusted with rescue, and veto only loses good answers. **Not wired into the product.**
- The 9B model was **not** evaluated: loading the 2B model already drove swap to its limit, and the instructor API crashed during that window (`DEMO-RELIABILITY.md`).
- Evaluating 9B is a follow-up for a session with the demo stopped.

**Is a semantic verifier preferable to more rules?**
- For paraphrase (D8) and Bangla word-order reversals (x100), yes: rules cannot cover them without unbounded keyword lists.
- It is only acceptable once a model is measured to keep unsupported acceptance near zero on unseen data. The 2B model does not.
- Until then, the rules stay as the conservative gate.

## 4. Final unseen evaluation (102 cases, evaluated once)

**Protocol:** `evidence/UNSEEN-EVAL-PROTOCOL.md`, committed in `062f39c` and `c8b628c` **before** the run.
- **Validator:** blob hashes verified unchanged at run time (`claim_check.py` 4f3d63900419, `numeric.py` c6895134ab55, `grounding.py` 050f56f2fe2e).
- **Dataset:** SHA-256 `44bf44c1…2891`.
- **Run:** exactly one, 3 Dec 2026, 20:22:15. Raw output unedited in `evidence/final-unseen-result.txt`.

| Measure | R3 result | Rejection rate | Criterion (fixed in advance) | Outcome |
|---|---|---|---|---|
| Contradicted claims accepted | **6/46 (13.0%)** | 87.0% rejected | ≤ 5% | **FAIL** |
| Unsupported claims accepted | **0/16 (0%)** | 100% rejected | ≤ 10% | PASS |
| Supported claims accepted | **21/40 (52.5%)** | n/a | ≥ 60% | **FAIL** |

**Per language (R3):**

| Language | Supported accepted | Non-supported accepted |
|---|---|---|
| English | 8/24 | 4/37 |
| Bangla | 9/12 | 2/20 |
| Banglish | 4/4 | 0/5 |

**Confusion matrix (rows are the gold label, columns the verdict):**

| Gold | contradicted | insufficient | supported |
|---|---|---|---|
| supported | 10 | 9 | 21 |
| contradicted | 31 | 9 | 6 |
| insufficient | 1 | 15 | 0 |

**Latency:** 0.28 ms per claim.

**Comparison, not part of the protocol:** R1's validator (`e02af87`, blob `897271d`) on the same set accepts 14/46 contradicted, 1/16 unsupported and 18/40 supported (`evidence/final-unseen-r1-validator-comparison.txt`). **R3 is better than R1 on unseen data on every measure, but it does not meet the criteria.**

**Contradictions accepted (6):**

| ID | Evidence | Accepted claim | Cause |
|---|---|---|---|
| u016 | "…Language Movement … in 1952, and … independence in 1971." | "The Language Movement took place in 1971." | A number is attested anywhere in the evidence, not in the matched clause |
| u024 | "…deer are herbivores, and tigers are carnivores that eat deer." | "Deer are carnivores." | Role ignored: "deer" is the object of the clause matched |
| u055 | "Seven is a prime number …, but nine is not prime." | "Nine is a prime number." | Number words become digits, and digits are not matching content, so the claim is matched to the wrong clause. This is a side effect of the R3 D6 normalisation. |
| u058 | same | "Seven is not a prime number." | Same cause, other direction |
| u082 | "সাত একটি মৌলিক সংখ্যা, কিন্তু নয় মৌলিক সংখ্যা নয়।" | "নয় একটি মৌলিক সংখ্যা।" | Same, in Bangla. "নয়" is both "nine" and "not". |
| u088 | "বাঘ হরিণ খায়, আর হরিণ ঘাস খায়।" | "হরিণ বাঘ খায়।" | Bangla adjacent subject–object swap (as x100) |

**Supported claims rejected (19), by class:**
- **Paraphrase and synonyms**, 10 cases: rises, falls, using, returns, plant-eaters, roughly, begun, hills, most, থেমে / ভাঙলে.
- **Unit abbreviations** not normalised, 3 cases: km, m, cm².
- **Compound number words**, 1 case: "two hundred and six".
- **Word-order restatements read as swaps**, 2 cases: u001 "There are 206 bones in …"; u086, a Bangla reordering.
- **A Bangla comparative converse**, 1 case: u071, "অনেক ধীরে".
- **The pronoun "its"** standing for a cited entity, 1 case: u010.
- **"roughly" read as a universal**, 1 case: u009.

**Conclusion:**
- The rule-based validator is safer than R1's but **not reliable enough to gate live generative answers**: it accepts 13% of contradictions on unseen data.
- It is not tuned further against this set, which is now spent as an unseen measure. A new set is needed for any future claim.
- In the current demonstration, the validator only confirms verbatim cited excerpts: the extractive tutor's claims are the quotes themselves. So this result does not affect the demo's answers. **It does block enabling live generation** (Phase E gate 10).

## 5. Generative tutoring

- **Still disabled.** Production has no provider (`createTurn` → 503 `capability_disabled`). The demo uses the deterministic extractive tutor, whose claims are verbatim cited excerpts. OpenAI stays gated by key, cap and verified price, with no approval.
- **No paid call was made in R3.**
- The validator is not semantic entailment and must not be presented as hallucination prevention.
