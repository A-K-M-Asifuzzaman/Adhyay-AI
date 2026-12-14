# Flagship evaluation protocol (frozen set v1)

Frozen on 14 Dec 2026, before any flagship workstream merged, in the commit that adds this file.
`scripts/eval/flagship/MANIFEST.sha256` holds the SHA-256 of every frozen file; the harness refuses
to run if any of them changed. Do not tune against `heldout.jsonl`. Once the held-out split has been
used to report a flagship result, it is consumed. Any new quality claim after that needs a fresh set.

## What is in it

`build_set.py` builds both splits deterministically from `adhyay_flagship`. It reads only ids,
ordinals, page indexes and printed page labels, never page text. The split is mechanical: a stem group
goes to held-out when the first 48 bits of `sha256(group)` mod 5 are below 3. Translations,
variants and follow-ups of one stem share a group. Reused rows keep their original split.

| Category | Dev | Held-out | Source | Gold |
|---|---|---|---|---|
| reference: page only, page+exercise+question+subquestion, Banglish, code-mixed (bn script + English words) | 12 | 18 | self-written phrasings, 10 maths books (Class 6–10 both versions, Higher Maths) | resolved `book_id`, `page_id`, `pdf_page_index`, printed label from the database; exercise/question/subquestion strings as written |
| reference: exercise only (no page) | 1 | 9 | self-written | parsed exercise/question and book only. **Which page holds it needs a human label** |
| reference: ambiguous printed label | 1 | 1 | the two maths books whose label occurs on two pages (`oMoHb1…` label 1, `xRY6S1…` label 9) | `status=ambiguous`, both candidate page ids, `needs_clarification` |
| reference: page beyond the book / missing reference | 4 | 4 | self-written | `not_found` or ambiguous/none, `needs_clarification` |
| reference: cross-book (Class 7 session names a Class 8 page) | 1 | 1 | self-written | the Class 8 page, or a clarification |
| maths (38 stems × bn/en) | 36 | 40 | written for this set at NCTB Class 6–10 level: arithmetic, fractions, percentages, linear and simultaneous equations, quadratics, factorisation, area/perimeter, Pythagoras, speed, ratio, interest, an inequality, two no-solution items | worked by hand; `check_maths.py` recomputes every one with SymPy (76/76 agree) |
| maths: unsupported (construction, proofs, histogram without data, Venn drawing) | 8 | 4 | self-written | limitation: no calculated final answer |
| maths follow-up (multi-turn) | 0 | 4 | self-written follow-ups on four solved stems | same final answer as the first turn |
| out of book | 4 | 2 | self-written off-topic questions in a maths chapter | abstain |
| rights | 1 | 1 | Higher Maths book never added to the learner's library | HTTP 403/404 |
| retrieval / citation (R-02 + R-03 by reference) | 74 | 147 | `docs/v2/r02/real-questions-v1.tsv`, `docs/v2/r03/fresh-questions-v1.tsv` (row ids only; text stays in those files, blob hashes in the manifest) | gold pages (`parts`), expect answer/abstain/correct |

Totals: dev 142, held-out 231.

### Reused sets and why others were not reused

- **R-02 `real-questions-v1.tsv`** (120 rows; 82 holdout) and **R-03 `fresh-questions-v1.tsv`** (101 rows;
  65 holdout) were self-written by an earlier development agent from NCTB pages and have no teacher review.
  Both holdouts were **already consumed** (`docs/v2/r02/holdout-r02.json`, `docs/v2/r03/holdout-r03.json`).
  Here they are regression rows only, marked `consumed: true`, and their numbers are reported separately
  from the fresh categories. The scope follows the R-02 harness rule: the chapters holding the scope
  pages, filled to three. One R-03 dev row holds an `@answer` slot that only the in-process harness can
  fill from a textbook quote, so it is skipped over HTTP. R-03 mode checks (`check` column) are not
  re-scored here. Their rows are scored on citations and answer status.
- **R-01 `questions-v1.tsv`** was built on the earlier self-authored science corpus (`scope: science`, no
  book hash). It does not address the NCTB books and is not reused.
- **F-02 `questions.tsv` / `holdout2-4.tsv`** are embedding-comparison sets keyed by page lists, already
  consumed by F-02. They are not reused.
- **QA-01-R4/R5** (`feature/qa-01-r4-semantic-verification` `948d085`,
  `feature/qa-01-r5-live-evaluation` `82db64d`): the final set `docs/qa-01-r4/evidence/r4_final_eval.jsonl`
  (SHA-256 `8f3499d6…95d8a4` per its freeze record) is a claim-vs-evidence verifier benchmark that was
  scored with a hosted model and consumed by E2. The 30 E3 live questions are consumed as well
  (`EDUCATIONAL-EVALUATION-PROTOCOL.md`). Neither is an API-level retrieval set and neither is reused.

## Harness and metrics (`run.py`)

One throwaway Firebase-emulator learner adds every book the set needs (`POST /v1/library` with the
catalogue SHA-256). It never adds the Higher Maths books used by the rights items. Each item gets
its own session, and follow-ups reuse their base session with `follow_up_to`. Reference and maths items
ask for **book-wide scope** (no `chapter_ids`, contract §4.1). A server that rejects that with 422
is asked again in the book's first content chapter, and the run counts `book_scope: rejected`.
Maths items are asked in the session's default mode. `--maths-mode step_by_step` runs them in the old
engine's mode as a separate pass.

All checks are deterministic, and no model judges anything:

- **reference**: equality of `reference.status`, `book_id`, `page_id`, `pdf_page_index`,
  `printed_page`, `exercise`, `question`, `subquestion` (Bangla digits normalised), the candidate set for
  ambiguous labels, and `answer_status == needs_clarification` where gold says so;
- **maths**: the final answer (`math.final_answer`, or the old engine's `math_answer` study item) must
  equal the gold by SymPy: solution sets per variable, value of the final expression, factored form
  (a product whose expansion equals the gold), or the inequality relation. Free answer text is never
  parsed. `math.check.passed` is recorded but not counted as correctness;
- **retrieval/citation**: cited pages in citation order (distinct). Recall@1/3/5 = gold pages among
  the first K / gold pages (summed), MRR over the first gold page, `correct` = the R-02 rule (answered,
  every cited page is gold, every gold part cited; misconception rows need the `misconception`
  notice), `citation_pages_correct` = answered and every cited page is gold, and whether every
  citation is in the scope book. The tutor exposes no ranked candidate list over HTTP, so these are
  **citation-level** recall/MRR, not retriever recall;
- **abstention**: `not_found`/`unsupported` against gold abstain (out-of-book + R-02/R-03 unanswerable),
  precision and recall as exact fractions. `needs_clarification` is counted separately;
- **latency**: wall time from the accepted turn POST to the last SSE event (session creation and 429 waits excluded), p50/p95 per category.
  Errors and timeouts stay in every denominator.

Output JSON holds ids, statuses, page indexes, booleans and timings only. No answer, quote or
question text is written.

## What cannot be measured without human labels

1. **Exercise localisation in real pages**: whether exercise *e*, question *q* is printed on the page the
   system picks. The database has no exercise index, and reading pages is excluded here.
   `HUMAN-LABELLING-FORM.csv` lists every reference item's book/page/exercise ids for a person with the
   book open (task `exercise_question_location`).
2. **Printed-label correctness**: the gold page for "page N" is the stored `printed_page_label`. The form
   asks a reviewer to confirm the printed number on each gold page (task `printed_label_matches_page`).
3. **Educational correctness of generated practice questions** (workstream E): a reviewer needs to see
   the item next to its source page. Label by practice question id: correct / ambiguous / wrong key /
   not supported by the cited sentence.
4. **Answer faithfulness on NCTB text**: whether each displayed sentence is supported by its cited
   excerpt. Label by run item id and turn id: supported / partially / unsupported / fabricated citation.
5. **Maths explanation quality**: steps, pedagogy and Bangla wording. Only the final answer is checked here.

Items 3–5 have no prefilled rows because their ids exist only after a run. Use the same columns
(`task, item_id, …, label, reviewer, notes`), with two reviewers and adjudication as in
`docs/v2/EDUCATIONAL-EVALUATION-PROTOCOL.md`.

## Reproduce

```
PGHOST=… PGPORT=55480 python -m scripts.eval.flagship.build_set --database adhyay_flagship  # byte-identical
python -m scripts.eval.flagship.check_maths                                                 # 76/76, 24/24
flagship-coord/heavy.sh 3600 python -m scripts.eval.flagship.run --api URL --split heldout --out PATH
```

## Unseen subset (`unseen`, 150 items, frozen before any run)

Built by `scripts/eval/flagship/build_unseen.py`. It shares no page, block or question with dev/heldout, R-02/R-03 or the 462 per-book probes. Its hashes are in MANIFEST.sha256, including the hash of the generated-question file kept outside the repository.

| Part | Items | Gold |
|---|---:|---|
| References | 42 | From database labels: 10 page-only, 10 page/exercise/question, 10 Banglish, 8 page-only on Science books, 2 cross-class, 2 cross-version |
| Maths | 34 | Self-written problems in English, Bangla and Banglish; gold recomputed by SymPy (`check_maths.recompute`). Includes 4 unsupported-maths limitations |
| Off-topic and unanswerable | 10 | Answer must decline |
| False premise | 7 | Answer must correct the premise or decline (`misconception_or_abstain`) |
| Concept | 53 | Generated locally from fresh pages, one per book: 47 in the book's language, 6 in Banglish (rewritten by the same model and checked for Latin script plus a Bangla function word). Question text holds no digits; the block's page is the gold |

## Reported measures (run.py)

Every measure is reported with its exact numerator and denominator, per category, per language and for `all`:

- **Answer rate:** among items whose gold expects an answer; for maths, a solver final answer counts.
- **Correctness:** retrieval pages, maths SymPy match, reference fields, abstention, false premise.
- **Citations:** citation-page correctness, and all citations `verified_excerpt`.
- **Faithfulness:** computed by the harness's own NLI (mDeBERTa, entailment ≥ 0.5), not taken from the API. Each shown sentence of a grounded/partial answer is judged against the cited passages. Reported as supported/total sentences, and as fully faithful answers.
- **answer_kind:** the share of each kind.
- **Latency:** p50/p95.
