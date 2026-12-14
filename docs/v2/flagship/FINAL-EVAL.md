# Flagship final evaluation

Baseline: :8303, the old code, from before the sprint. Final: :8310 (local_llm qwen3.5:2b, 45 s server turn limit). The held-out pair uses the same 231 items, the same scorer and the same denominators; the baseline was rescored with the final scorer, with no API calls. The unseen subset was frozen before it was run. Each run was made once.

| Measure | baseline held-out | final held-out | final unseen |
|---|---|---|---|
| answer rate | 132/196 | 153/196 | 69/125 |
| answer correctness | 125/230 | 168/230 | 113/150 |
| citation pages correct (retrieval) | 119/134 | 117/134 | 46/53 |
| citations verified (answered) | 133/133 | 132/132 | 52/52 |
| faithfulness, sentences (own NLI) | n/a | 736/1061 | 264/398 |
| faithful answers, all sentences (own NLI) | n/a | 36/132 | 16/52 |
| retrieval correct | 117/147 | 116/147 | 46/53 |
| retrieval recall@1 | 125/151 | 122/151 | 46/53 |
| retrieval recall@5 | 134/151 | 131/151 | 46/53 |
| reference resolved status | 2/33 | 32/33 | 38/42 |
| reference page | 0/19 | 18/19 | 38/42 |
| reference exercise | 0/22 | 22/22 | 20/20 |
| reference question | 0/22 | 20/22 | 10/20 |
| reference subquestion | 0/13 | 11/13 | 10/20 |
| reference fully correct | 2/33 | 31/33 | 32/42 |
| clarification correct | 0/6 | 5/6 | 4/4 |
| maths correct (SymPy gold) | 4/44 | 19/44 | 22/38 |
| maths follow-up correct | 0/4 | 0/4 | n/a |
| off-topic / unanswerable declined | 2/2 | 2/2 | 10/10 |
| false premise corrected or declined | n/a | n/a | 3/7 |
| rights refused | 1/1 | 1/1 | n/a |
| abstention precision | 14/74 | 14/61 | 10/65 |
| abstention recall | 14/15 | 14/15 | 10/10 |
| latency p50 ms (all) | 586 | 5375 | 4229 |
| latency p95 ms (all) | 3139 | 12804 | 10743 |

## By language (answer rate / correctness / faithful answers)

| Language | baseline held-out | final held-out | final unseen |
|---|---|---|---|
| banglish | 30/34 / 24/37 / n/a | 30/34 / 25/37 / 8/30 | 6/18 / 7/20 / 4/5 |
| bn | 52/79 / 51/99 / n/a | 63/79 / 72/99 / 12/53 | 31/55 / 52/66 / 9/24 |
| en | 50/79 / 50/90 / n/a | 60/79 / 67/90 / 16/49 | 32/52 / 54/64 / 3/23 |
| mixed | 0/4 / 0/4 / n/a | 0/4 / 4/4 / n/a | n/a / n/a / n/a |

## Answer kind share

- baseline held-out: none 231
- final held-out: deterministic_math 25, extractive 108, generative_verified 24, none 7, unsupported 67
- final unseen: deterministic_math 23, extractive 37, generative_verified 15, none 4, unsupported 71

## Timeouts and the 45 s server limit

- baseline held-out: {"harness_timeouts": 0, "turns_at_or_over_45s": 0, "no_answer_status": 4, "terminal_events": {"complete": 226, "None": 5}}
- final held-out: {"harness_timeouts": 0, "turns_at_or_over_45s": 0, "no_answer_status": 6, "terminal_events": {"complete": 224, "None": 7}}
- final unseen: {"harness_timeouts": 0, "turns_at_or_over_45s": 0, "no_answer_status": 4, "terminal_events": {"complete": 146, "None": 4}}

## Faithfulness by answer kind (own NLI: supported sentences, fully faithful answers)

- final held-out: extractive 667/987 sentences, 17/108 answers; generative_verified 69/74 sentences, 19/24 answers
- final unseen: extractive 228/356 sentences, 6/37 answers; generative_verified 36/42 sentences, 10/15 answers

## Items with no answer status (HTTP status of the turn)

- baseline held-out: math-lin2-en-followup (404), math-quad1-bn-followup (404), math-sim1-en-followup (404), math-pct2-bn-followup (404)
- final held-out: math-fac1-en (503), math-fac1-bn (503), math-lin2-en-followup (404), math-quad1-bn-followup (404), math-sim1-en-followup (404), math-pct2-bn-followup (404)
- final unseen: u-math-ufac1-en (503), u-math-ufac1-bn (503), u-math-ufac2-en (503), u-math-ufac2-bn (503)

## Reading these numbers

- **Answer rate:** the denominator is the items whose gold expects an answer. For maths, a solver final answer counts even when the status is `not_found`.
- **Faithfulness:** computed by this harness's own NLI over every shown sentence, so it is stricter than the API's verification. Generative answers score high. Extractive answers score low on fully faithful answers. Their text is sentences cut from the page, and sentence fragments and labels often do not stand alone as entailed statements. This is a property of the measure on extractive text, not a finding of invented content. Citation verification (133/133, 132/132, 52/52) is the API's own exact-quote check.
- **Factorise:** every factorise item (2 held-out, 4 unseen) got HTTP 503 from :8310 on the turn. They count as errors in every denominator.
- **Maths follow-ups:** all 4 got HTTP 404 in both the baseline and the final run (`follow_up_to`). The pair is unaffected, but these 4 measure nothing.
- **False premise:** 3/7 handled well (1 corrected with the misconception notice, 2 declined). The other 4 were answered from the book without the notice.
- **45 s limit:** no turn reached it, and the harness recorded no timeouts.
- **Single runs:** each run was made once; no rerun.

Per category, per language and per subcategory numerators and denominators are in each run's JSON (`summary.metrics`).
