# Textbook coverage, by layer

Workstream F, flagship sprint. Every number below is a count of unique books: a file shared by
the Bangla and English versions counts once in totals, and once in each version's row in the
tables. The layers are separate and are never combined into one percentage. No textbook text was
read to produce these numbers. Scripts read text locally and write only ids, page labels, counts,
hashes and timings.

Reproduce:

```
python -m scripts.eval.flagship.diagnose        --out docs/v2/flagship/eval/diagnosis
python -m scripts.eval.flagship.book_probe generate ... ; ... ask --api http://127.0.0.1:8305
python -m scripts.eval.flagship.exercise_probe  --out docs/v2/flagship/eval/exercise-probe.json
python -m scripts.eval.flagship.coverage --exercise docs/v2/flagship/eval/exercise-coverage.tsv \
       --out docs/v2/flagship/eval/coverage
```

## Layers

| Layer | Definition | Books |
|---|---|---|
| catalogued | listed in the NCTB 2026 catalogue (reconciliation.csv) | 162 |
| imported | has an approved source revision in `adhyay_flagship` | 160 |
| readable | at least one quotable block | 155 |
| indexed | Qdrant points for the book equal its quotable blocks | 155 |
| retrieval-verified | at least 2 generated probes, and the gold page cited at rank ≤ 5 in at least max(2, half) of them | 138 (131 before the medium fix) |
| answer-verified | as above, and the answer is grounded/partial with every citation verified | 138 (131 before) |
| exercise located (maths) | the exercise router locates at least one asked exercise item, after the learner picks the page when asked | 10 / 10 |
| exercise solved, cited (maths) | the maths engine solves an item read from the book's page and quotes it | **0 / 10** |
| exercise solved, provisional (maths) | the item is read from a scanned page and the working is offered for the learner to confirm | 10 / 10 |
| practice candidates generated | the local-cloze-v1 generator produced mcq/fill-blank candidates (E-COVERAGE-chapters.csv) and none is learner-available | 157 |
| practice available to learners | stored questions that are shared and learner-ready, from a revision whose practice is shown, with default settings | **0** (only the synthetic demo book: 6 questions) |

Tables by class × version and by class × version × subject family:
[eval/coverage.md](eval/coverage.md); per book: [eval/coverage.csv](eval/coverage.csv).

## Generated per-book probes (structural gold)

- **Sampling:** for each book, up to 3 well-formed paragraph blocks of 200–900 characters, in the book's own script. Selection is round-robin across chapters, content chapters first, in hash order.
- **Question writing:** the local qwen3.5:2b (Ollama, thinking off, temperature 0, seed 7) writes one question per block.
- **Where the questions live:** the questions are kept outside the repository. Only their SHA-256 is recorded: `1aeb710f…91ba`. The block's page is the gold.
- **How they were asked:** through the real API, `adhyay_flagship` on :8305, with the whole book in scope.

Results on 438 questions over 147 books:

| Measure | Count |
|---|---|
| Answer status | grounded 379, partial 5, unsupported 48, not_found 4, needs_clarification 2 |
| Gold page cited at rank 1 | 359/438 |
| Gold page cited at rank ≤ 3 | 361/438 |
| Gold page cited at rank ≤ 5 | 361/438 |
| Gold block cited | 352/438 |
| Answered, with every citation verified and in the book | 384/384 |
| Latency p50 / p95 | 922 / 2289 ms |

Indexed but not retrieval-verified: 17 books after the medium fix (24 before).

**Before the medium fix, 8 books had no probe at all,** because no block in the book's script passed the sampler:
- English For Today 6, 7, 8 and 9-10
- English Grammar & Composition 6, 7 and 8
- Class 6 Maths (English version), which has only 11 quotable blocks

The first seven are English-language books whose shared revision is stored with `medium = bangla`. That is incorrect metadata, and it also makes the tutor reject English answers for them: the question language does not match the revision medium.

**Fixed:**
- **Code:** `services/ingestion/nctb.medium_of` now treats a file listed under both versions as English when its title is in Latin script. The importer uses it.
- **Catalogue:** `reader.visible_revisions` lists every file NCTB lists under a version, whatever its text language. So these books appear in both versions, and English-version learners now also see the shared Bangla books.
- **Data:** the 8 rows in `adhyay_flagship` were set to `english`. One more than first counted: English Grammar & Composition 9-10 is shared too.
- **Not changed:** the Qdrant payload field derived from medium (`versions`) is read by no code, and Qdrant is read-only under the contract, so it was left alone.

**Re-probe of the 8 books** (24 new questions, `eval/book-probe-medium8.json`):
- 22 grounded, 2 unsupported.
- Gold page cited at rank 1 in 21/24 and at rank ≤ 5 in 22/24.
- All 8 books are now retrieval- and answer-verified.

Still unverified:
- Class 6 English-version Maths: unprobed, with 11 quotable blocks.
- 16 probed books: gold page cited in at most 1 of their 3 probes. The per-stage trace is in `eval/weak-trace.{csv,json}`.

## Exercise flow (maths)

[exercise-probe.json](eval/exercise-probe.json) runs the tutor's own deterministic router, `reference.route`, which is the path `answer_turn` takes before any search. For every exercise header on a page, it takes up to 3 question numbers, and asks "exercise N question Q" and, where present, its first subquestion. The asks are in the book's language, with the whole book in scope, and no models are loaded.

1,077 asks over 10 maths books:

| | Question-level asks | Subquestion-level asks |
|---|---|---|
| First outcome | 450 ambiguous (the exercise number heads more than one page) | 180 ambiguous |
| After the learner picks the page | type_it 603, provisional 185, item_missing 6 | type_it 245, provisional 37, item_missing 1 |
| Cited solve | 0 | 0 |

- **type_it:** the item was located, but the engine cannot read the problem, so the learner is asked to type it.
- **provisional:** the problem was read from a scanned (OCR) page and is offered for the learner to confirm.

What this means:
- "Subquestions parsed" (462 of 2,471 in exercise-coverage.tsv) measures parsing only. It is not end-to-end solving.
- No exercise in any official maths book is solved and cited directly from the page.
- Typed problems still go through the maths engine.

## Practice reconciliation

E-COVERAGE.md reports **160 revisions**. In this coverage table the same data gives **157 books with candidates**. Both are correct:
- `adhyay_flagship` holds one revision per imported book, so the 160 revisions are the 160 imported unique books.
- The generator ran over all 160 and accepted at least one item in 157.
- The three with no accepted item are the Arabic books: সচিত্র আরবি পাঠ (Class 6) and সহজ আরবি পাঠ (Classes 7 and 8).

| Stage | Count | Source |
|---|---:|---|
| Revisions scanned by `local-cloze-v1` | 160 (1,311 chapters) | E-COVERAGE-chapters.csv |
| Candidates passing the rules | 9,291 | accepted plus NLI-rejected (854 unclear, 299 distractor entailed) |
| Accepted after the local NLI gate | 8,138 (MCQ 2,884, fill-blank 5,254), in 157 books and 1,040 chapters | same |
| Written to any database | 0 | E wrote nothing; `practice_questions` has 0 NCTB rows in `adhyay_flagship` |
| Earlier 26-question NCTB pilot (`ai_generated_grounded`, `machine_checked`) | 26 rows each in `adhyay_d01_combined_test` and `adhyay_d02_demo_test` only | read-only count over every local `adhyay*` database |
| Available to learners with default settings (`ADHYAY_GENERATED_PRACTICE` off) | NCTB: 0 books, 0 questions; synthetic demo book: 6 questions | coverage.py `served_practice` |

## Weak retrieval: 16 probed books (future work, no change landed)

`weak_trace.py` reran the 48 probes of the 16 weak books in-process through `MultilingualRetriever.plan`, with the whole book in scope ([eval/weak-trace.csv](eval/weak-trace.csv)). In-process, 15/48 hit; this matches the API.

The 33 lost probes, by the stage where the gold page was lost:

| Stage | Probes | What the trace shows |
|---|---:|---|
| Gold block in the reranked top 6, then abstained | 17 | Gold cross-encoder score median 0.88, far above the 0.30 floor. In 5, the admissibility rule rejects the gold block: the question has a number or unit the block does not, often the class number echoed by the question writer. The other 12 abstain after a passing score, and the stages and checks traced here do not explain it (see below). |
| Gold not among the lexical or dense top 20 | 11 | Median scope is 1,026 blocks. In 7, the question also carries a number the gold block lacks. |
| Reranker preferred another page, and that page was answered | 4 | |
| Gold below the rerank depth of 6 | 1 | |

Ruled out on all 48 probes:
- question script differing from the book's (0)
- Banglish (0)
- an OCR-gated gold block (0)
- an OCR-gated block among the top 6 (0)
- context-size overflow (gold alone fits)

Next step, under the scope freeze not attempted:
- Instrument `rank()`'s pick and `build_context` for the 12 unexplained abstentions.
- Regenerate probes with the class number kept out of the question.

No retrieval code changed, so the 438-probe regression rerun was not needed. The medium fix touches only the 8 books re-probed above.

## Root cause of the 109 generic-probe `unsupported` books

`diagnose.py` reran the generic probe in-process, through the API's own `answer_turn`, retriever, cross-encoder and NLI models against `adhyay_flagship`. It records the stage that rejected the answer and the scores ([eval/diagnosis.csv](eval/diagnosis.csv)). The in-process status agrees with the live API probe on **160/160** books (109 unsupported, 51 grounded).

### Rejecting stage

| Rejecting stage | Books | Evidence |
|---|---|---|
| Cross-encoder reranking (max score below the 0.30 floor) | 102 | max score: median 0.049, highest 0.273 |
| OCR quality gate (every block in scope is a `pdf_fallback` OCR block; 0 quotable) | 7 | |
| Retrieval returned nothing, query flagged ambiguous, admissibility rule, NLI misconception, medium mismatch, rights | 0 each | |

### Underlying cause

The rejecting stage is not the same thing as the cause. This table cross-checks the books against the generated, specific probes.

| Cause | Books | Basis |
|---|---|---|
| Query too generic | 80 | rejected by the reranker on the generic question, but answer-verified with specific questions |
| Weak retrieval | 14 | specific probes cite the gold page in at most 1 of 3 |
| Incorrect metadata | 7 | English For Today 6/7/8/9-10 and English Grammar & Composition 6/7/8 were stored with `medium = bangla`. Fixed in code and data; all are now answer-verified |
| Scanned pages, OCR gated, and unsupported script | 5 | Arabic 6, 7, 8 and 9-10, and Pali 7: 0 quotable blocks, every block OCR-gated |
| Scanned pages in the probed chapter | 2 | Class 8 and 9-10 English-version maths: the first content chapter is OCR-only; both books are answer-verified elsewhere |
| Missing text extraction | 1 | Class 6 English-version maths: 4 quotable of 66 blocks in the chapter, 11 in the book, so it is unprobed |
| Missing chapter mapping, entailment rejection, missing evidence, legitimate content restriction, incorrect OCR (separately from the gate) | 0 | |

Total: 109. No threshold was changed.

## Notes

- `adhyay_flagship` was at alembic 0021 while the probes ran. `/ready` reported "migrations pending" for 0022, and the tutor answered regardless. The coordinator applied 0022 afterwards; F did not migrate.
- Practice: generated NCTB practice is off by default (`ADHYAY_GENERATED_PRACTICE`, e7fbedb) pending NCTB permission. "Candidates generated" are not learner-available.
