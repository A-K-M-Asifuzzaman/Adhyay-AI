# R-03 fresh evaluation protocol

**Frozen with [fresh-questions-v1.tsv](fresh-questions-v1.tsv), before any R-03 correctness change was run against it.**

## Independence from R-02

`scripts/eval/r02_sample.py --seed 2026122 --exclude docs/v2/r02/real-questions-v1.tsv` drew 54 passages that never reuse a page of the frozen R-02 suite. None of the 101 questions repeats an R-02 question. Fifteen passages could not support a fair question and were skipped: stories, dialogue, exercise lists, and mostly unreadable OCR.

## Questions

101 questions, written in the development agent's own words. **No teacher has reviewed them.**

**Split:** by book, mechanically. A book is development if its SHA-256 prefix (48 bits) mod 3 is 1; R-02 used residue 0. That gives 36 development and 65 holdout questions.

**Coverage:**
- classes 6–10;
- science, mathematics, humanities and language;
- English, Bangla and Banglish;
- single, multi-part (including Bangla "X কাকে বলে এবং Y কাকে বলে?") and comparison questions;
- maths, false premises and valid "why" questions;
- unanswerable and ambiguous questions;
- follow-ups ("another example", "আরও সহজভাবে বুঝিয়ে বলো");
- all seven learning modes, two of them across several turns of one conversation (Guide Me hints, then the answer; Test Me question, then a reply).

## Columns

Those added to the R-02 format:
- **`mode`:** the mode this turn is asked in.
- **`check`:** what the mode must do.
  - `study:definition`: the first item is a definition sentence from a gold page.
  - `items:N`: at least N study items, all cited on gold pages.
  - `reveal:on_request` / `reveal:immediate`.
  - `hints:N`: N hints, still without the answer.
  - `question`: a Test Me question was put.
  - `graded:correct` / `graded:incorrect`: the reply was graded so. `@answer` in a question means "reply with the blank's own term".
  - `verdict:disagree` / `verdict:agree`.
  - `math:V`: the maths engine's answer contains V.

For a `mode` row, correct means the turn answered from the gold page(s) (where a page is given) **and** the check holds.

## Running

`scripts/eval/r03_eval.py` runs each question as a served turn: `answer_turn` over the stored NCTB pages, as a learner who holds the books, with every citation verified. It is the R-02 harness plus modes and checks.
- **Development:** may be run while R-03 correctness changes are made.
- **Holdout:** run **once**, at the end, on the frozen implementation commit, and reported whatever it shows.
