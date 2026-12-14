# Workstream F: evaluation and the 162-book reconciliation

## Status

- [x] Frozen flagship eval set v1 (`scripts/eval/flagship/`, manifest `MANIFEST.sha256`,
  protocol `docs/v2/flagship/eval/PROTOCOL.md`): dev 142, held-out 231.
- [x] Baseline of the held-out split against :8303 (`docs/v2/flagship/eval/BASELINE.md`, `a99439a`):
  references 0/33, supported maths 0/40 (explain and step_by_step), book-wide scope rejected,
  R-02/R-03 regression 117/147 (MRR 0.892), abstention 14/74 precision, 14/15 recall.
- [x] Reconciliation (`docs/v2/flagship/RECONCILIATION.md`, `eval/reconciliation.csv`): 162 unique
  books, 160 processed, 2 link-only (/AcroForm refused), points = quotable blocks in 160/160,
  5 books with 0 points, live probe 160/160 complete (51 grounded, 109 unsupported, 0 cross-book).
- [x] Layered coverage (`docs/v2/flagship/COVERAGE.md`, `eval/coverage.{csv,md}`):
  - 438 locally generated structural-gold probes over 147 books.
  - Recall@1 359/438.
  - 131 books retrieval- and answer-verified.
  - Exercise flow: 0/10 maths books solve with a citation; 10/10 solve provisionally.
  - Practice available to learners: 0 NCTB books.
- [x] Stage-level root cause of the 109 (`diagnose.py`, `eval/diagnosis.{csv,json}`, agrees with the API 160/160):
  102 reranker floor (80 of them are a too-generic query), 7 OCR-gated (COVERAGE.md).

## Decisions

- The R-02/R-03 holdouts were consumed in earlier phases. They are reused by row id as regression
  rows (`consumed: true`) and never as fresh evidence.
- Reference gold comes from DB structure only: the printed label maps to the page id. Exercise
  location is not derivable without reading pages, so it goes to the human labelling form.
- Maths gold is worked by hand and rechecked by SymPy (`check_maths.py`). Only structured final
  answers are scored: `math.final_answer`, or the old `math_answer` study item.
- Book-wide scope is requested for reference/maths items. A 422 falls back to the first content
  chapter and is counted as `book_scope: rejected`.

- The API admits 30 turns a minute and 100 sessions a day per learner. The harness waits out a 429
  (bounded) and rotates throwaway learners. Rights items use a learner with an empty library.
- The probe runs one class per heavy-lock acquisition (`--probe-grade`).

## Resume

Re-score a saved run without the API: `python -m scripts.eval.flagship.run --out x --rescore <path>`.

`python -m scripts.eval.flagship.check_maths`, then
`heavy.sh 3600 python -m scripts.eval.flagship.run --api URL --split heldout --out docs/v2/flagship/eval/<name>`.

## ShikkhaAI classification (read-only reference)

| File | Class | Reason |
|---|---|---|
| `backend/app/services/evaluation.py` | DO_NOT_USE | Every score comes from an LLM judge (faithfulness, relevance, precision, "citation accuracy"), and refusal is a substring match. The contract excludes hosted judging. The one sound idea is to keep unmeasurable items out of a mean and report their n. Our harness already keeps every item in the denominators instead. |
| `backend/scripts/evaluate.py` | DO_NOT_USE | A runner around that judge, with no numerators or denominators and question text in the output. |
| `backend/scripts/eval_retrieval.py` | REFERENCE_ONLY | Recall@{1,5,10} and MRR at page level are the same arithmetic as `run.py`. The question set is LLM-generated from textbook chunks, and faithfulness is LLM-judged. Its lesson (pin the set so runs stay comparable) is already applied here through `MANIFEST.sha256`. |
| `backend/data/eval/retrieval_report_v2.json` | REFERENCE_ONLY | ShikkhaAI's own numbers: 40 generated questions, 12 judged answers, 6 abstention probes. Its metrics JSON was the only file read. Never quoted as an Adhyay result. |
| `backend/tests/` | REFERENCE_ONLY | `test_retrieval.py` Bangla-digit page-number cases are ideas for workstream B's reference parser. `test_confidence.py` treats retrieval cosine as confidence, a known weakness, so it is not used. No license file, nothing ported. |
| `docs/COST.md` | DO_NOT_USE | A paid-API pricing model. Adhyay makes no hosted calls, and spend figures stay out of the repo. |
