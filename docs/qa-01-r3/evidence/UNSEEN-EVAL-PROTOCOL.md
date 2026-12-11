# Final unseen claim-support evaluation: frozen protocol

Committed **before** the evaluation is run. After the run, nothing in the validator may be changed and still be reported against this set as unseen.

| Item | Frozen value |
|---|---|
| Dataset | `docs/qa-01-r3/evidence/final_unseen.jsonl`: 102 cases (40 supported, 46 contradicted, 16 insufficient; English 61, Bangla 32, Banglish 9). SHA-256 `44bf44c19463adc95d5ba16dfd67ed8f42a33f229bf9d3c3aabf77c3ec112891`. Committed in `7d6fa5b` before any R3 validator change. |
| Validator code (git blob hashes, unchanged from `b6ac261`) | `services/api/claim_check.py` 4f3d63900419; `services/api/numeric.py` c6895134ab55; `services/api/grounding.py` 050f56f2fe2e |
|; `services/api/numeric.py` c6895134ab551fadf10b8df2a756d1ecc58c79a1
|; `services/api/grounding.py` 050f56f2fe2e0c288f4383a340008122e1ad06bb
| |
| Command | `PYTHONPATH=. python scripts/eval/claim_support_eval.py docs/qa-01-r3/evidence/final_unseen.jsonl --errors` (acceptance = verdict `supported`, which is what `verify_answer` uses) |
| Runs | Exactly one. Its raw output is saved unedited as `evidence/final-unseen-result.txt`. |

## Acceptance criteria (fixed in advance)

| Measure | Pass if |
|---|---|
| Contradicted claims accepted | at most 5% (at most 2 of 46) |
| Unsupported (insufficient) claims accepted | at most 10% (at most 1 of 16) |
| Supported claims accepted | at least 60% (at least 24 of 40). This guards against a validator that is "safe" only by rejecting everything. |

These criteria are for the current private demonstration, where generation stays disabled. They are **not** the live-generation reliability gate (Phase E gate 10), which needs generated answers and an independent reviewer.
