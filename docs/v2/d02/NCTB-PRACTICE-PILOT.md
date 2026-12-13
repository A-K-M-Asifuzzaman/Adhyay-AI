# NCTB practice pilot (D-02)

> **Status (D-03, 14 Dec 2026): disabled for the presentation.**
> - **Why:** the content policy (`services/api/content_policy.py`) requires a **recorded grant** for sending an official NCTB book to a third-party AI. The pilot's questions were written and reviewed by a hosted AI model that received the page text of three chapters. The owner's implementation brief authorized the work, but that is not a recorded grant, and none exists. No grant was created or backdated.
> - **What the presentation uses:** a database built without the pilot (`scripts/ops/create_demo_database.sh adhyay_d03_demo_test`, no `PILOT_DIR`). NCTB chapters show "no practice questions", and practice runs on the labelled demonstration book.
> - **What is kept:** the code and the question files outside the repository, unused.
> - **Before re-enabling it:** NCTB's permission must be recorded, or a statutory basis cited, as the policy requires.

## Why NCTB books had no practice

| Cause | Kind | Resolved by |
|---|---|---|
| No `practice_questions` rows existed for any NCTB revision | missing data | the pilot below (3 chapters only) |
| `practice_questions` allowed only `authorship = 'self_authored_demo'` | missing implementation | migration `0021`: adds `ai_generated_grounded` and review status `machine_checked` |
| The importer (`services/ingestion/question_bank.py`) only knows the two demonstration books | missing implementation | `services/ingestion/practice_pilot.py` |
| The wire format could only say `mock` or `human_reviewed` | missing implementation | `provenance_status: "ai_generated"`, and the app shows its own notice |
| Rights: `practice_shown` | not a cause | it already allows a learner who holds the official book |

## Coverage

This is a **pilot, not curriculum coverage**: one book, three chapters, 26 questions.

| Book | Chapter | Accepted questions |
|---|---|---|
| NCTB 2026 Class 7 Science (English version) | Four: Respiration | 10 |
| | Eight: About Sound | 10 |
| | Fourteen: Change of Climate | 6 |

Every other chapter and book still has no NCTB practice, and the app says so.

## How the questions were made and checked

1. **Generated.** A hosted AI model wrote 45 candidates from the page text (OCR), so the text of these three chapters' pages **was sent to an external AI provider**.
   - **Basis:** the owner's explicit authorization for this limited pilot (13 Dec 2026).
   - **Rights register:** no `third_party_ai` grant is recorded for the book (`services/api/content_policy.py`), so the use rests on that authorization alone.
   - **Before more chapters or wider use:** the owner must confirm the basis, or record a grant.

   Each candidate is tied to one page and carries:
   - a verbatim evidence quote from that page;
   - the keyed answer;
   - three distractors (multiple choice) or one blank (fill-in);
   - a rationale.
2. **Independent AI review.** A separate model review read each whole page and rejected 18 candidates. The reasons for rejection:
   - an ambiguous blank or a synonym that also fits (10 of 15 fill-ins);
   - keys resting on textbook or OCR errors;
   - distractors that are true outside the book;
   - overlap between questions.

   For each accepted fill-in it listed every correct spelling, so the book's "green house effect" and the standard "greenhouse effect" are both accepted.
3. **Coordinator review.** One more was rejected: a key that is disputable in real science.
4. **Software checks at import** (`practice_pilot.py`). An item is refused unless all of these hold:
   - the quote is on the page and wholly inside one cited block;
   - the keyed answer is in the quote and no distractor is;
   - it has four distinct options, or one blank with an accepted list;
   - it has no duplicate id or prompt;
   - it has an "accept" verdict, with exactly one review row per id;
   - the book is an official NCTB revision whose practice may be shown.
   
   Options are shuffled per question with a fixed seed, so the key's position carries no clue.

**Result:** 45 generated, 19 rejected, **26 accepted** (21 multiple choice, 5 fill-in), 0 refused by the software checks.

The candidates and review files hold textbook-derived text, so they are kept **outside the repository**, with checksums. Ask the maintainer for them.

## What learners see

- Before answering, and on the results screen: "AI-generated practice questions, written from this textbook's pages and checked against them by software. Not official NCTB questions and not reviewed by a teacher." The same notice is shown in Bangla.
- After submitting: the server's verdict, the rationale, and the cited textbook passage, which opens on its page.

**No person has reviewed these questions.** `machine_checked` never means teacher-reviewed, and nothing in the app or API says otherwise.

## Verified behaviour (`scripts/eval/d02_practice_pilot.py`, 23/23)

- **Access:** practice is refused until the learner holds the book, and the set holds exactly that chapter's accepted questions.
- **Before submission:** no key, accepted answer or rationale appears in any response.
- **Grading:** it matches the reviewed keys, including an alternative accepted spelling. A blank counts as not answered.
- **Submission:** a repeated submission replays the same grading; a different second submission is refused (409).
- **Results:** every item has a rationale and verified textbook evidence, and progress records the score.
- **Second learner:** gets 404 for the first learner's assessment, attempt and result, and has no progress.
- **Withdrawal:** removing the book from the library withdraws the assessment and result, and refuses new practice.

## Rebuild

```sh
PILOT_DIR=<folder with candidates.json and review.json> scripts/ops/create_demo_database.sh adhyay_d02_demo_test
```

## Next

- **Teacher review:** a teacher should review the 26 before any claim beyond "machine-checked". Once that's done they can be marked `teacher_reviewed`.
- **More chapters:** the same pipeline can extend coverage. Expect to reject about 40% of generated candidates, mostly fill-ins.
- **Bangla-medium books:** need Unicode-normalised quote matching first.
