# Phase F-04: assessment engine (implementation report)

## Built
- **Question kinds:**
  - multiple choice;
  - true/false (two options);
  - fill in the blank (exact match after normalisation);
  - numeric (Bangla or English digits, fractions, percentages, tolerance);
  - short answer (normalised match plus a one-slip allowance for words of 5 letters or more).

  Migrations `0015` and `0016`.
- **Every question carries:** difficulty, concept tag, explanation (rationale), cited source page (its block), and a review status (`draft`, `developer_checked`, `teacher_reviewed`, `rejected`). Only checked questions reach learners.
- **Bank:** 70 self-authored items × 2 editions = **140 questions** (46 MCQ, 30 true/false, 30 fill-in, 22 numeric, 12 short answer). Each answer is verified against its page when loaded (`services/ingestion/question_bank.py`). Concept prerequisites are authored with the bank.
- **Selection** (`AssessmentCreate.selection`):
  - `random`;
  - `adaptive` (F-05 interface);
  - `weak`: concepts below 50% with at least 3 answers, plus their weak prerequisites;
  - `mistakes`: questions the learner last answered wrongly.

  Every chosen question carries its reasons.
- **Timed exams:** the server refuses a submission after the deadline plus 30 s. The app has a countdown with automatic submission.
- **History and review:** exam history (attempt list shows `use` and `selection`), review of incorrect answers (result screen; "My mistakes" practice), retry of weak topics.
- **Server-authoritative grading:** keys never leave the server before submission; each answer is checked against the question's kind.
- **Generated-question workflow (prepared, no generation run):** `candidate_problems()` rejects a candidate whose answer is not on its cited page, or that duplicates an existing prompt (word overlap of 0.8 or more). A passing candidate can only become a `draft`.

## Grading evaluation (`scripts/eval/f04_grading.py`; developer-labelled, not teacher-reviewed)
| Type | Cases | Agreement with a human judgement | Wrongly accepted | Wrongly rejected |
|---|---|---|---|---|
| Numerical | 24 | 91.7% | 0 | 2 (number words: "four", "চারটি") |
| Exact (fill in the blank) | 10 | 80.0% | 0 | 2 (a typo; the synonym "alveoli") |
| Subjective (short answer) | 15 | **60.0%** | 0 | 6 (correct paraphrases) |

Short-answer grading is **not semantic**. It never accepted a wrong answer here, but it rejects correct paraphrases. Treat it as exact-term checking. Semantic grading would need a model and a teacher-labelled set.

## Tests
- `test_practice_kinds.py`;
- `test_learning.py` (kinds, drafts hidden, selection modes);
- contract snapshot;
- Flutter: `practice_kinds_test.dart` and the practice goldens.
