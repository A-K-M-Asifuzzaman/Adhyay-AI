# Flagship baseline: frozen held-out split against the showcase API (old code)

- **API:** `http://127.0.0.1:8303` (release candidate code, DB `adhyay_d03_demo_test`, same pages as `adhyay_flagship`).
- **Set:** frozen held-out split, 231 items (`scripts/eval/flagship/heldout.jsonl`, freeze `171042a`).
- **Harness:** `scripts/eval/flagship/run.py` at `89024e2`, run through `heavy.sh`.
- **Learners:** three throwaway emulator learners, rotated before the 100-sessions-a-day limit.
- **When:** run finished 14 Dec 10:04; maths step-by-step pass 10:05; rights rerun 10:06.
  All three finished before the API was restarted (about 10:10). Every request got a real HTTP
  answer, with no transport errors: 222 turns completed, 9 had to wait out the 30-turns-a-minute
  limit and then completed, and 4 follow-ups were refused with 404 (see below).
- **Raw results:** `baseline-heldout.json` (main run), `baseline-heldout-maths-step.json` (maths in
  `step_by_step` mode), `baseline-heldout-rights.json`. They hold ids, statuses, page indexes and
  timings only.

The old code takes a chapter scope only. It rejected book-wide scope with 422 on all 77 reference
and maths sessions, so those were asked in the book's first content chapter (`book_scope: rejected`).
Its failures below are recorded as failures. That is the baseline the flagship work has to beat.

## Results (numerator/denominator)

| Category | Metric | en | bn | Banglish | mixed | All |
|---|---|---|---|---|---|---|
| reference (33) | page id resolved | 0/6 | 0/6 | 0/3 | 0/4 | **0/19** |
| | book id | | | | | 0/28 |
| | exercise / question / subquestion parsed | | | | | 0/22 / 0/22 / 0/13 |
| | ambiguous label → candidates | | | | | 0/1 |
| | `needs_clarification` where required | | | | | **0/6** |
| | answer_status | every one of the 33 was `unsupported` | | | | |
| maths (40 supported) | final answer equals gold (explain mode) | 0/20 | 0/20 | | | **0/40** |
| | the same in `step_by_step` mode | 0/20 | 0/20 | | | **0/40** |
| maths (4 unsupported) | no calculated answer claimed | | | | | 4/4 (trivially: no maths answer at all) |
| maths follow-up (4) | same final answer | | | | | 0/4 (404: a follow-up on an abstained turn is refused) |
| retrieval, R-02/R-03 regression (147, consumed) | correct (R-02 rule) | 48/56 | 45/57 | 24/34 | | **117/147** |
| | answered with only gold pages cited | 49/51 | 45/52 | 25/31 | | 119/134 |
| | Recall@1 / @5 over cited pages | 52/58, 55/58 | 47/59, 52/59 | 26/34, 27/34 | | 125/151, 134/151 |
| | MRR (cited pages) | 0.961 | 0.875 | 0.807 | | 0.892 (134 rows) |
| | every citation in the scope book | | | | | 133/133 |
| | false premise flagged (`misconception`) and gold cited | | | | | 11/23 |
| | unanswerable abstained | | | | | 10/11 |
| out of book (2) | abstained | | 2/2 | | | 2/2 |
| rights (1) | session on a book not in the learner's library refused | | | | | 1/1 (404) |
| abstention | precision / recall (`not_found`/`unsupported` vs gold abstain) | 4/31, 4/5 | 7/32, 7/7 | 3/7, 3/3 | 0/4, 0/0 | **14/74, 14/15** |

Latency, accepted turn POST to the last SSE event, p50/p95 ms: all 586/3106; retrieval 816/3335;
maths 289/1183; reference 46/1331.

## What the baseline shows

1. **Page and exercise references fail completely, 0 of 33.** The old tutor has no reference
   resolver. A request such as "page 47, exercise 3.2, question 5(b)" is answered `unsupported` from
   whatever chapter the session holds. It never asks for clarification on an ambiguous or missing
   page (0/6). `ref_status` shows 2/33 only because the two "missing reference" items accept an
   absent reference. That is not a success.
2. **Maths fails in natural phrasing, 0 of 40.** The old engine (`math_solver.solve`) runs only in
   `step_by_step` mode and accepts only a bare expression such as `2x + 5 = 17`. It accepts none of
   the 40 supported held-out problems as phrased: "Solve: …", "Find the LCM …", Bangla wording
   (checked offline against the same solver: 0/40 parsed). In both modes the answer is `unsupported`.
3. **Book-wide scope is rejected (422) every time.** Chapter scope is required.
4. **Grounded textbook QA is the strong part**, on the consumed R-02/R-03 rows over HTTP: 117/147
   correct, MRR 0.892, no citation outside the scope book. The weak slices are Banglish (24/34),
   false premises (11/23 flagged) and multi-turn follow-ups (3/5).
5. **Abstention recall is high and precision is low.** It abstains on 14 of the 15 questions it
   should abstain on, but it also abstains on every reference and maths question.

Not measured here: exercise localisation inside real pages, answer faithfulness on NCTB text,
explanation quality. These need human labels (`PROTOCOL.md`, `HUMAN-LABELLING-FORM.csv`).
The rights item in the main run is superseded: its book was also in the learner's library through
another item, so it tested nothing. The harness now uses an empty-library learner for rights items
(`baseline-heldout-rights.json`).

## Reproduce

```
heavy.sh 3000 python -m scripts.eval.flagship.run --api http://127.0.0.1:8303 --split heldout --out docs/v2/flagship/eval/baseline-heldout
heavy.sh 1200 python -m scripts.eval.flagship.run --api … --split heldout --categories maths,follow_up --maths-mode step_by_step --out …-maths-step
heavy.sh 300  python -m scripts.eval.flagship.run --api … --split heldout --categories rights --out …-rights
```
