# Learning modes: API contract for the frontend (R-02)

For the Aurora 3.0 UI integration. Every change is additive: explain-mode sessions and their answers are byte-for-byte unchanged, and existing clients keep working.

## Choosing a mode

`POST /v1/tutor/sessions` accepts these new values in `mode`:

| `mode` | Shown as | What the learner gets |
|---|---|---|
| `explain` (default) | Explain | The verified textbook excerpts (unchanged) |
| `explain_simply` | Explain Simply | The simplest defining sentence, plus an example sentence when the page has one |
| `deep_dive` | Deep Learning | Every informative sentence of the page, causes and effects labelled; the page's neighbouring blocks are included |
| `step_by_step` | Step-by-Step | For a maths problem, the maths engine's exact steps and answer (even when no textbook page matches); for text, the passage's own ordered steps |
| `guide_me` | Guide Me | Hints first: the page, the key term, then a fill-in-the-blank sentence. The excerpt only when asked |
| `summarize` | Summarize | One or two key sentences per source, as revision notes |
| `test_me` | Test Me | A fill-in-the-blank question; the learner's next turn is graded |
| `correct_understanding` | Correct My Understanding | The book's verdict on the learner's statement (disagrees / supports / not said directly) and the sentence it rests on |

The older values `guided_lesson`, `hint`, `practice_review`, `exam_review`, `remediate` and `compare_chapters` still return `503 capability_disabled`.

## What the answer carries

`Answer.study` is present only in a learning-mode session:

```json
"study": {
  "mode": "test_me",
  "reveal": "after_attempt",
  "items": [
    {"kind": "question", "text": "Fill in the blank: ____ changes liquid water into water vapour.",
     "citation_ids": ["…"], "template": "question"}
  ]
}
```

**`items[].kind`** is one of:
- `definition`, `example`, `point`, `cause`, `effect`, `step`, `summary`;
- `hint`, `question`, `feedback`, `verdict`, `correction`, `support`;
- `math_step`, `math_answer`.

The UI can label items by kind; the text needs no further processing.

**`reveal`** says when to show the answer's excerpts (`answer.text`, `claims`, `citations`):
- `immediate`: as today.
- `on_request` (Guide Me): show the hints, and a "Show the answer" control that reveals the excerpts.
- `after_attempt` (Test Me): reveal after the learner replies.

The excerpts are always in the response, so this is presentation, not secrecy; it is a learning aid, not an exam.

**`problem`** is set only for maths steps.

The citations are the same verified citations as in explain mode. Each item's `citation_ids` point into `answer.citations`, so tapping an item can open the cited page exactly as citations do today.

## Test Me: answering a question

Send the learner's reply as a new turn in the same session, with `follow_up_to` set to the question turn's id:

```json
POST /v1/tutor/sessions/{id}/turns
{"question": "evaporation", "language": "en", "follow_up_to": "<question turn id>"}
```

The answer's `study.items` are:
- a `feedback` item ("Correct! The book says “…”." or "Not quite. The book's answer is “…”.");
- a `support` item: the sentence the question was cut from.

Grading is exact after normalisation, with typo tolerance for words of 5 letters or more; a correct paraphrase is marked wrong. The next question comes from a new "test me on …" turn.

## Guarantees the UI can rely on

**No generated text.** Every item is one of:
- an exact sentence of a cited excerpt;
- a fixed, localized template whose single variable part (a term, a page label, a sentence with one blank) the server has checked against the cited excerpt;
- the deterministic maths engine's own output.

The server re-verifies the whole block on every answer and every replay (`services/api/modes.py`, `verify_study`).

**An abstention stays an abstention.** A mode never adds content to `not_found` / `unsupported`, except maths steps for a maths problem.

## Not in this contract

- **Mode switching inside a session:** the mode is fixed per session, as before.
- **Paid live generation:** the live provider path does not apply modes yet. Live generation is off.
