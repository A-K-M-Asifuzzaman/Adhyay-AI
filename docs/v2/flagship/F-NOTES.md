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
