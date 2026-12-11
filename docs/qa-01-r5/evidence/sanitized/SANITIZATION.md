# Sanitised R5 evidence

| File | SHA-256 | Relationship |
|---|---|---|
| `../e3-records.json` (original, committed `15663f3`, unchanged) | `e1b88340c4d6db335e6a34bd8bd2dc366f727129a08d87f0705e31ce114ce40e` | The evaluation record of the QA-01-R5 E3 run |
| `e3-records.json` (this folder) | `d3a56bfe55fde6c04fd7cb6626b00d94ae04adb8fc5969b9549defd9457f0e7e` | The original with its 30 `cost_usd` fields removed, and nothing else |

Produced by `scripts/privacy/sanitize_evidence.py`. Equality "original minus `cost_usd` = sanitised" was checked when it was written.

Kept unchanged: token counts, model identifiers, request and turn IDs, judgments and verdicts, latencies, error records, citations and evidence references.

The original and every other R5 evidence file are also held, byte for byte, with a SHA-256 manifest, in the owner's private evidence store outside the repository. That store's directories are readable only by the owner; its location is given to the owner directly.

For a repository snapshot shared beyond the owner, use this sanitised file in place of the original (see `docs/phase-e-02/REPOSITORY-PRIVACY-REPORT.md`). Removing the original from history needs the owner-approved history remediation; a new commit alone does not remove it.
