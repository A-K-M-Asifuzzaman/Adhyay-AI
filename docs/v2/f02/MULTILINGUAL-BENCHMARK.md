# F-02 multilingual benchmark

The fixture is [questions.tsv](questions.tsv). It contains 60 intent groups, each expressed in English, Bangla and Banglish, for 180 developer-authored queries. The known sky-color failure is a development regression case. The corpus remains self-authored and class-6 scoped, which limits claims about the broader curriculum.

| Partition | Intent groups | Queries | Expected relevant pages |
| --- | ---: | ---: | --- |
| Development | 20 | 60 | Scope-specific references from pages 1–9 and 27 |
| Calibration | 20 | 60 | Scope-specific references from pages 10–17 and 28 |
| Frozen | 20 | 60 | Scope-specific references from pages 18–26 and 29 |

Each split has 39 answerable and 21 negative queries, of which six are incorrect-premise queries. Group siblings stay in the same split. Page references are printed labels within the correct English or Bangla book and evaluated against the saved PDF/page checksums. Banglish uses the Bangla book. The `scope` column names the permitted chapter or exact page. A hyphen means no in-scope evidence answers the question. Categories cover facts, reasoning, paraphrases, numbers, terms, multi-page evidence, incorrect premises and scope errors. Exact labels expose the intended answers to maintainers. This is a freeze-before-run developer benchmark, not a teacher-blind evaluation.

Use the [preregistered numerical acceptance criteria](acceptance.json). Use development data for diagnosis and implementation, then calibration data to select the admissibility settings. On a paired frozen run, report set-based recall at 1/5/10, fixed-denominator P@5, first-ranked reciprocal rank, binary-relevance nDCG@10, and all-required-page coverage. By-language and category metrics use the same denominators. For the extractive path, usefulness means exactly the expected pages with verified unchanged excerpts. A post-verifier quotation on an incorrect-premise query counts as leakage in this proxy. It does not measure whether a generated answer would assert the premise.

Confirm the expected pages and wording with independent Bangla/English educators. In particular, teachers should check regional Banglish spellings, conceptual equivalence, numeric phrasing and whether excerpts alone adequately answer the multi-page questions. Freeze fresh teacher-authored questions before externally validating generation. No new paid outputs were acquired for this fixture.
