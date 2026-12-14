# Flagship eval: heldout against http://127.0.0.1:8303

Run 2026-12-14 10:04 (git 89024e2), 231 items, maths mode `explain`, book-wide scope: {'rejected': 77}.

| Category | Metric | Result |
|---|---|---|
| all | answer_rate | 132/196 |
| all | correct | 125/230 |
| all | citations_verified | 133/133 |
| reference | ref_status | 2/33 |
| reference | ref_book | 0/28 |
| reference | ref_page | 0/19 |
| reference | ref_exercise | 0/22 |
| reference | ref_question | 0/22 |
| reference | ref_subquestion | 0/13 |
| reference | clarification_correct | 0/6 |
| maths | math_correct | 4/44 |
| maths:unsupported | math_correct | 4/4 |
| follow_up | math_correct | 0/4 |
| retrieval | correct | 117/147 |
| retrieval | citation_pages_correct | 119/134 |
| retrieval | recall@1 | 125/151 |
| retrieval | recall@3 | 134/151 |
| retrieval | recall@5 | 134/151 |
| retrieval | cites_scope_book_only | 133/133 |
| out_of_book | correct | 2/2 |
| out_of_book | abstained | 2/2 |
| reference | correct | 2/33 |
| maths | correct | 4/44 |
| rights | refused | 1/1 |
| retrieval | MRR (cited pages) | 0.8918 (134 rows) |
| all | abstention precision / recall | 14/74 / 14/15 |
| all | answer_kind | none 231 |

| Slice | n | p50 ms | p95 ms |
|---|---|---|---|
| all | 230 | 586 | 3139 |
| follow_up | 4 | 19 | 26 |
| maths | 44 | 289 | 1183 |
| out_of_book | 2 | 327 | 338 |
| reference | 33 | 46 | 1331 |
| retrieval | 147 | 816 | 3335 |

Per-language and per-subcategory numerators/denominators are in the JSON.
