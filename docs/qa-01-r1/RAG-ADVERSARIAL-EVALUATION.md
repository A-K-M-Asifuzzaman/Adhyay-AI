# RAG adversarial evaluation (claim support)

## Data

| Set | Cases | Language mix | Labels | Role |
|---|---|---|---|---|
| `services/api/tests/fixtures/claim_support/dev.jsonl` | 62 | English 38, Bangla 21, Banglish 3 | contradicted 34, supported 17, insufficient 11 | Rules and the synonym list were designed and tuned on this set |
| `services/api/tests/fixtures/claim_support/heldout.jsonl` | 49 | English 28, Bangla 18, Banglish 3 | contradicted 27, supported 13, insufficient 9 | **Frozen in commit `a77e8f4` before any rule existed**; evaluated once; unchanged since |

**Categories:** negation, reversal, quantity, unit, date, entity, subject–object order, comparison, cause, condition, generalisation, partial, mixed, fabricated citation, paraphrase and synonym.

All sentences are self-authored. There is no NCTB content and no paid call.

**Limitations:**
- One author wrote both sets, after studying the failure classes, so held-out is not independent in authorship.
- Sets are small: per-category counts are 1–7.
- Bangla and Banglish coverage is thinner than English.
- Three validator corrections were made after the single held-out run. Each was driven by failures in the existing suite (numbers-only worked examples, "so" as a connective, the turns/changes synonym), not by held-out errors, and the held-out results did not change.

## Results

Acceptance means the verdict is `supported`.

| Set | Validator | Contradicted accepted (false acceptance) | Insufficient accepted | Supported accepted | Latency |
|---|---|---|---|---|---|
| Held-out | Legacy (QA-01 audited) | **20/27 (74 %)** | 5/9 (56 %) | 12/13 (92 %) | ~0.4 ms |
| Held-out | **New** | **0/27 (0 %)** | **0/9 (0 %)** | **11/13 (85 %)** | ~0.2 ms |
| Dev (tuned on) | Legacy | 26/34 | 7/11 | 17/17 | ~0.6 ms |
| Dev (tuned on) | New | 0/34 | 0/11 | 17/17 | ~0.2 ms |

### Held-out by language (new validator)

| Language | Supported accepted | Unsupported (contradicted + insufficient) accepted |
|---|---|---|
| English | 7/8 | 0/20 |
| Bangla | 3/4 | 0/14 |
| Banglish | 1/1 | 0/2 |

### Held-out by category (new validator; unsupported accepted / total, supported accepted / total)

| Category | Unsupported accepted | Supported accepted |
|---|---|---|
| negation | 0/6 | 1/2 |
| reversal | 0/1 | — |
| subject–object order | 0/1 | — |
| quantity | 0/4 | 1/1 |
| unit | 0/2 | — |
| date | 0/2 | — |
| entity | 0/2 | — |
| comparison | 0/4 | 1/1 (converse "the horse is lighter than the elephant") |
| cause | 0/3 | — |
| condition | 0/3 | — |
| generalisation | 0/3 | — |
| partial | 0/2 | — |
| mixed | 0/1 | — |
| fabricated citation | 0/2 | — |
| paraphrase | — | 8/8 |
| synonym | — | 0/1 |

### Confusion matrix, held-out (gold × verdict)

| Gold \ verdict | contradicted | insufficient | supported |
|---|---|---|---|
| supported | 0 | 2 | 11 |
| contradicted | 27 | 0 | 0 |
| insufficient | 0 | 9 | 0 |

### Important errors

| Case | Gold | Verdict | Cause | Effect |
|---|---|---|---|---|
| h20 "Plants take up water…" (evidence: "absorb") | supported | insufficient | Synonym not in the list (deliberately not added after seeing held-out) | Safe false rejection |
| b17 "কাঁচ বিদ্যুতের পরিবাহী নয়" (evidence: "বিদ্যুৎ পরিবহন করে না") | supported | insufficient | Bangla spelling variant (ৎ vs ত after a suffix) and a derived noun | Safe false rejection |

There are no false acceptances on held-out. The risks that remain are those outside the rule classes, described in the integrity report.

Raw outputs: `docs/qa-01-r1/evidence/claim-support-{dev,heldout}-{new,legacy}.txt`.

**Reproduce:** `PYTHONPATH=. .venv/bin/python scripts/eval/claim_support_eval.py services/api/tests/fixtures/claim_support/heldout.jsonl --errors`

**Regression test:** `services/api/tests/test_claim_support.py`. It requires zero accepted unsupported claims on both sets, all supported dev claims accepted, and at least 11/13 supported held-out claims accepted.

## Existing self-authored RAG evaluations

The frozen retrieval and abstention sets (Banglish/mixed-script, held-out and instructor-script sets in `docs/evaluation/README.md`) measure pre-generation retrieval decisions. The claim validator does not affect them: it only acts on generated `model_cited` claims, and the delivered tutor never produces those. They run inside the backend suite (`test_rag`, `test_phase_b2`, `test_phase_b3`), which passes in full (see the final regression verification).
