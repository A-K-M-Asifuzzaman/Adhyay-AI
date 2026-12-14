# Workstream F: evaluation and the 162-book reconciliation

## Status

- [x] Frozen flagship eval set v1 (`scripts/eval/flagship/`, manifest `MANIFEST.sha256`,
  protocol `docs/v2/flagship/eval/PROTOCOL.md`): dev 142, held-out 231.
- [ ] Baseline of the held-out split against :8303 (`docs/v2/flagship/eval/BASELINE.md`).
- [ ] Reconciliation of the official catalogue (`docs/v2/flagship/RECONCILIATION.md` + CSV).

## Decisions

- The R-02/R-03 holdouts were consumed in earlier phases. They are reused by row id as regression
  rows (`consumed: true`) and never as fresh evidence.
- Reference gold comes from DB structure only: the printed label maps to the page id. Exercise
  location is not derivable without reading pages, so it goes to the human labelling form.
- Maths gold is worked by hand and rechecked by SymPy (`check_maths.py`). Only structured final
  answers are scored: `math.final_answer`, or the old `math_answer` study item.
- Book-wide scope is requested for reference/maths items. A 422 falls back to the first content
  chapter and is counted as `book_scope: rejected`.

## Resume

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
