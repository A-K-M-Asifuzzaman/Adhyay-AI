# Flagship eval: heldout against http://127.0.0.1:8310

Run 2026-12-14 20:39 (git 9dac150), 231 items, maths mode `explain`, book-wide scope: {'accepted': 77}.

| Category | Metric | Result |
|---|---|---|
| all | answer_rate | 153/196 |
| all | correct | 168/230 |
| all | citations_verified | 132/132 |
| all | faithfulness | 736/1061 |
| all | faithful_answer | 36/132 |
| retrieval | faithfulness | 734/1059 |
| reference | ref_status | 32/33 |
| reference | ref_book | 27/28 |
| reference | ref_page | 18/19 |
| reference | ref_exercise | 22/22 |
| reference | ref_question | 20/22 |
| reference | ref_subquestion | 11/13 |
| reference | clarification_correct | 5/6 |
| maths | math_correct | 19/44 |
| maths:unsupported | math_correct | 4/4 |
| follow_up | math_correct | 0/4 |
| retrieval | correct | 116/147 |
| retrieval | citation_pages_correct | 117/134 |
| retrieval | recall@1 | 122/151 |
| retrieval | recall@3 | 131/151 |
| retrieval | recall@5 | 131/151 |
| retrieval | cites_scope_book_only | 131/131 |
| out_of_book | correct | 2/2 |
| out_of_book | abstained | 2/2 |
| reference | correct | 31/33 |
| maths | correct | 19/44 |
| rights | refused | 1/1 |
| retrieval | MRR (cited pages) | 0.8769 (134 rows) |
| all | abstention precision / recall | 14/61 / 14/15 |
| all | answer_kind | deterministic_math 25, extractive 108, generative_verified 24, none 7, unsupported 67 |

| Slice | n | p50 ms | p95 ms |
|---|---|---|---|
| all | 230 | 5375 | 12804 |
| follow_up | 4 | 68 | 74 |
| maths | 44 | 4356 | 16528 |
| out_of_book | 2 | 502 | 686 |
| reference | 33 | 738 | 12119 |
| retrieval | 147 | 7595 | 12571 |

Per-language and per-subcategory numerators/denominators are in the JSON.
