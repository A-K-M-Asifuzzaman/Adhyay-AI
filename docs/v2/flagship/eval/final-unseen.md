# Flagship eval: unseen against http://127.0.0.1:8310

Run 2026-12-14 21:03 (git 9dac150), 150 items, maths mode `explain`, book-wide scope: {'accepted': 144}.

| Category | Metric | Result |
|---|---|---|
| all | answer_rate | 69/125 |
| all | correct | 113/150 |
| all | citations_verified | 52/52 |
| all | faithfulness | 264/398 |
| all | faithful_answer | 16/52 |
| retrieval | faithfulness | 232/336 |
| reference | ref_status | 38/42 |
| reference | ref_book | 38/42 |
| reference | ref_page | 38/42 |
| reference | ref_exercise | 20/20 |
| reference | ref_question | 10/20 |
| reference | ref_subquestion | 10/20 |
| reference | clarification_correct | 4/4 |
| maths | math_correct | 22/38 |
| maths:unsupported | math_correct | 4/4 |
| retrieval | correct | 46/53 |
| retrieval | citation_pages_correct | 46/53 |
| retrieval | recall@1 | 46/53 |
| retrieval | recall@3 | 46/53 |
| retrieval | recall@5 | 46/53 |
| retrieval | cites_scope_book_only | 46/46 |
| out_of_book | correct | 10/10 |
| out_of_book | abstained | 10/10 |
| false_premise | correct | 3/7 |
| reference | correct | 32/42 |
| maths | correct | 22/38 |
| retrieval | MRR (cited pages) | 0.8679 (53 rows) |
| all | abstention precision / recall | 10/65 / 10/10 |
| all | answer_kind | deterministic_math 23, extractive 37, generative_verified 15, none 4, unsupported 71 |

| Slice | n | p50 ms | p95 ms |
|---|---|---|---|
| all | 150 | 4229 | 10743 |
| false_premise | 7 | 7250 | 9007 |
| maths | 38 | 4150 | 5784 |
| out_of_book | 10 | 523 | 940 |
| reference | 42 | 79 | 7385 |
| retrieval | 53 | 8650 | 12761 |

Per-language and per-subcategory numerators/denominators are in the JSON.
