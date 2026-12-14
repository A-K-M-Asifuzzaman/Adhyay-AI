# Workstream B (reasoning backend): notes

Branch `flagship/b-reasoning`, worktree `Adhyay-AI-fl-b-reasoning`. Contract: `flagship-coord/CONTRACT.md`.

## Status

Done and tested (`services/api/tests/test_flagship_reasoning.py`):

- **Book-wide scope (4.1).** `Scope.chapter_ids` is optional and omitted from the wire when absent, so
  existing session fingerprints are unchanged. `reader.validate_scope` keeps the revision, edition, grade,
  medium and learner-copy checks; `evidence()` loads the whole book (the largest book has fewer than 2,000
  blocks, under `MAX_SCOPE_BLOCKS`); `grounding.in_scope` accepts any chapter of the revision. Practice keeps
  named chapters through `ChapterScope` (`AssessmentCreate.scope`), so E's code is untouched.
- **References** (`services/api/reference.py`). `parse` reads class, version, subject, printed page,
  exercise, question and subquestion in Bangla, English and mixed text. `resolve_page` matches
  `printed_page_label` (never the PDF index); the chapter comes from the page. Not exactly one page means
  `answer_status: needs_clarification` with `reference.status` `not_found`/`ambiguous`/`none` and
  candidates. A question naming another class, version or subject than the session's book is a
  clarification whose candidates are the learner's own matching library books. Class 10 matches the
  class 9-10 books (stored as grade-9).
- **Exercise location** (`services/api/exercise.py`). Header, numbered question and subquestion spans;
  an exercise that runs over to the next one or two pages is followed. `maths_problem` extracts the
  solvable expression (or a word formula). Developed only on synthetic fixtures.
- **Maths pathway.** Typed problems and extracted exercise items go to `math_solver`, not the tutor. New:
  two simultaneous linear equations, linear inequalities, factorise/expand, unit-aware rectangle/square/
  triangle/circle measures, Pythagoras, speed-distance-time (one unit, no conversion). `explain()` builds
  the 4.2 `math` object with an independent `check` (substitution, re-evaluation or equivalence) and a
  limitation saying the check confirms the final answer, not every step. An exercise from an unreliable OCR
  block, or a maths item that does not parse, asks the learner to type it (reference points at the page).
- **Verification indicators** on every answer (`reference.indicators`), including the eight existing
  modes and the live path. `verify_answer` re-derives `math`, the indicators and a resolved reference's page
  on every replay (`reference.verify_extras`); tampering fails verification.
- **Intents.** `practice` returns `action: {"intent": "practice", "chapter_id": ...}`; `prerequisite`
  answers in `explain_simply` with an action pointer (the legacy guided_lesson/remediate modes are not
  offered); `visualize` sets an action and fills `visualization` when `services/api/visualization.py`
  (workstream D) is importable; otherwise the slot stays empty.

- **Scan-read exercises.** NCTB maths pages are OCR (4,617 of 5,291 maths-book blocks are `pdf_fallback`),
  which is never quoted as evidence. When an exercise item located in such a block still parses, the answer
  is `needs_clarification` with the provisional `math` working, the resolved `reference` (page to open) and
  a note that the problem was read from the scan; `verification.source` is `insufficient`. A missing
  subpart falls back to its whole question only if exactly one problem parses there.

## Measured (structural only)

- Coverage (`scripts/ops/exercise_coverage.py --maths-only`, 10 maths books): 2,562 pages, 365 with an
  exercise header, 2,469 numbered questions and 2,471 lettered/roman subquestion markers inside exercise
  sections; the engine parses a problem in 462 of 2,471 subquestion segments. Not a correctness measure.
- Live :8304 (5 books: class 6/8 Bangla maths, class 7/9 English maths, class 8 English science; plus class
  9 Bangla and class 7 Bangla maths): every reference case resolved or clarified in 13-1,436 ms; printed
  page 19 resolved to PDF index 23 in the class 8 Bangla and class 9 English/Bangla books; duplicate printed
  labels gave `ambiguous` with 2 candidates; another version gave the learner's matching book as candidate.
  Class 9 English Mathematics p.19 q1(a): correct book/page/question, but no lettered part and no parseable
  problem on that OCR page, so the learner is asked to type it. Book-wide topic turns: 26.2 s (English,
  `unsupported`, OCR), 0.9 s (Bangla, grounded, 1 citation).

## Answer shape decisions (for A)

- A typed maths problem has `answer_status: not_found` (no textbook source) with `math`, and
  `verification.source: unavailable`. An exercise solved from the page is `grounded`: its excerpt is the
  cited claim and `math` carries the working.
- `action` is the intent pointer; `needs_clarification` answers never cite (the page is in `reference`).
- `ConversationSummary.chapter_ids` is `[]` for a book-wide conversation.
- No answer cache was added.

## Page-image reading (scanned maths exercises)

- `services/api/vision_exercise.py`: when the resolved exercise page is OCR (or the item does
  not parse), the page is rendered locally with pdftoppm and sent to a loopback Ollama vision
  model (`ADHYAY_EXERCISE_VISION_URL`; off when unset, refused when not loopback). Two reads
  (`qwen3.5:2b`, then `qwen3.5:9b`), `think: false`, `num_predict` 200, `keep_alive` 60 s,
  20 s per read. Output is untrusted: only a parser-accepted expression and a bounded
  `problem_text` are kept.
- Every image reading is `provisional`. Agreement is not proof: the working is attached only
  when both reads agree and every check passes (symbols, brackets, numbers, variables,
  fractions, powers against the transcribed text, labels, no figure needed). Otherwise the
  candidate is shown without working; a figure-dependent or unreadable item is `failed`, never
  made up. A follow-up turn (`follow_up_to`) with "yes" confirms the reading; an edited
  expression is solved as `learner_typed`.
- Answer payload `transcription`: status, problem_text, math_expression, read_method
  (`page_image_local_model` | `text` | `learner_typed`), page_id, printed_page, checks, models,
  read_ms. Replay checks the expression matches the maths shown and a failed one carries none.
- Synthetic images (own text, PIL), 8 cases per model: `qwen3.5:2b` parsed 7/8, labels matched
  3/8, matched the expected expression on 2 of the 5 cases that have one, and read an item not
  on the page (rejected by the labels check); `qwen3.5:9b` 0/8, every read hit the 12 s limit
  used then (now 20 s).
- Live on :8304, first two runs (adhyay_flagship, structural fields only): 6/6 turns resolved
  the right book, printed page 19 = PDF index 23 and the requested item; 6/6 image reads were
  `failed` with nothing made up. Cause found afterwards: the renderer's output root "-" made
  pdftoppm write a file named `-.png` (deleted unopened) instead of stdout, so the models got
  an empty image. Fixed (private temp directory, covered by a test); those read results are
  void.
- Live after the fix and the merge (:8304 started and stopped inside heavy.sh): owner case and
  its Bangla-question variant both resolved to printed page 19 = PDF index 23, item 1(a), and
  returned `provisional` readings from both models in 32-38 s with 8/10 checks passed. The two
  reads did not agree and neither named the item (`reads_agree` and `labels_match` failed), and
  the transcribed text was 3 characters long, so no working was shown. A "yes" follow-up
  (`follow_up_to`) returned `confirmed` in 110-194 ms with `calculation: verified`; the script
  confirms without checking the book, so this shows the mechanism works, not that the reading
  is right. Bangla edition 1(ক): `failed` (no expression), then a self-made typed expression
  gave `confirmed`/`learner_typed` with verified working. 0 citations throughout: the page is
  linked by reference, never quoted.

## Tools

- `scripts/ops/exercise_coverage.py`: aggregate per-book counts only (run through `heavy.sh`).
- `scripts/ops/flagship_b_live.py`: live structural check against :8304.
- Tests use a private disposable DB `adhyay_flb_test` (created empty for this workstream).

## Resume

Run `services/api/tests/test_flagship_reasoning.py` plus `test_r02_modes`, `test_r03_conversations`,
`test_grounding`, `test_slice`, `test_study_tools`, `test_contract`, `test_practice`.
