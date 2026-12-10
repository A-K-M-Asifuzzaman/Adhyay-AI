# R-02 real-textbook evaluation protocol

**Frozen with [real-questions-v1.tsv](real-questions-v1.tsv), before any R-02 retrieval, premise or Banglish change was run against it.**

## Passages

`scripts/eval/r02_sample.py` (seed 2026121) drew 55 passages from the 160 embedded NCTB 2026 books:
- **Cells:** class 6, 7, 8 and 9–10; science, mathematics, humanities and language; Bangla and English version.
- **Two passages per cell:** OCR confidence ≥ 0.85, 200–900 characters, PDF page ≥ 8, no quality flags, preferring passages that define something.

The question writer (the development agent) read only those passages. 12 could not support a fair question and were skipped: dialogue or story text, tables, exercise lists, and Arabic-script OCR. Passage text is not copied into the repository; the suite stores page references only.

## Questions

120 questions, written in the writer's own words. **No teacher has reviewed them.**

| | Development | Holdout |
|---|---|---|
| Questions | 38 | 82 |
| English / Bangla / Banglish | 12 / 16 / 10 | 35 / 28 / 19 |
| Single / multi-part / comparison / maths | 17 / 1 / 2 / 0 | 33 / 8 / 6 / 3 |
| False premise / valid "why" | 9 / 2 | 16 / 7 |
| Unanswerable / ambiguous / follow-up | 2 / 1 / 4 | 7 / 1 / 1 |

- **Split by book, mechanically:** a book is development if its SHA-256 prefix (48 bits) mod 3 is 0, otherwise holdout. No page is in both splits.
- **The 16 holdout false premises** include 13 added before freezing, so the holdout could measure correction labels.

**Fields:**
- `parts`: the PDF page index that answers each part, separated by `|`.
- `scope_pages`: pages whose chapters form the learner's scope.
- `expect`:
  - `answer`: grounded or partial, every part cited on its gold page;
  - `correct`: answered from the gold page and labelled as a correction;
  - `abstain`: no answer.

## How a question runs

The full AI Teacher turn (`services.api.tutor.answer_turn`, non-live, explain mode) runs over the book's real stored pages in `adhyay_n01_library`:
- **Scope:** the chapters holding `scope_pages`, topped up with the following chapters (then preceding ones) to the API's limit of 3.
- **Retrieval:** dense vectors are read from the verified library collection (`SharedCorpusIndex`); BM25, the cross-encoder (GPU) and the entailment model run locally.
- **Follow-ups** carry the previous answer's evidence.
- **Every citation is re-verified** against the stored page text and checksum (`verify_answer`).

**Scored per question:**
- correct;
- part coverage;
- correct abstention;
- false answers (an answer to an `abstain` item);
- unnecessary refusals;
- correction labels (false premise);
- false corrections (valid "why" questions labelled as corrections);
- citation validity;
- full-turn latency.

## Use of the splits

- **Development:** may be run any number of times while premise handling and Banglish are improved.
- **Holdout:** run **once**, at the end, on the frozen implementation commit. Its results are reported whatever they are.

Synthetic-benchmark results (fixture, demo books) are reported separately and never mixed with these.
