# Flagship eval: heldout against http://127.0.0.1:8303

Run 2026-12-14 10:05 (git 89024e2), 48 items, maths mode `step_by_step`, book-wide scope: {'rejected': 44}.

| Category | Metric | Result |
|---|---|---|
| maths | math_correct | 4/44 |
| maths:unsupported | math_correct | 4/4 |
| follow_up | math_correct | 0/4 |
| all | abstention precision / recall | 0/40 / 0/0 |

| Slice | n | p50 ms | p95 ms |
|---|---|---|---|
| all | 48 | 262 | 450 |
| follow_up | 4 | 17 | 17 |
| maths | 44 | 271 | 450 |

Per-language and per-subcategory numerators/denominators are in the JSON.
