# Phase F-06: intelligent revision (implementation report)

## Notes (`services/api/revision.py`, `/v1/notes`)
- **Create, edit, delete and search** (body and saved passage), organised by chapter. A note belongs to a chapter, or to a page (whose chapter it then takes).
- **Saved passages:** a passage is kept only if it is the page's own words and fits the book's excerpt allowance. The server checks against the page text, so a note cannot smuggle text from elsewhere into the app.
- **Where in the app:** Practice → My notes, plus "Save to my notes" on every original page.

## Flashcards and spaced repetition
- **Decks and cards:** learner-written, or "Make cards from my mistakes". The latter copies the self-authored question, its answer and the book's explanation; there is no generation. Cards keep their concept and source page.
- **Scheduling: FSRS-4.5** with the published default weights and desired retention 0.9.
  - Ratings: Again, Hard, Good, Easy.
  - Again sends a card to relearning in 10 minutes.
  - Otherwise the interval is the FSRS interval in days.
  - Every review is stored (`flashcard_reviews`: rating, elapsed and scheduled days, stability, difficulty, duration). That is the log a future per-population optimisation would need. The weights are not fitted to Adhyay learners.
- **Daily queue:** due cards, with weak-concept cards first (from the F-05 model). The planner and recommendations surface due cards too.

## Isolation and evidence
- **Owner checks:** every note, deck, card and review is owner-checked. Another learner gets 404, tested in API tests and under load.
- **Tests:**
  - `test_learning.py`: FSRS stability ordering and growth, lapse behaviour, queue order, idempotent mistake cards, page-checked passages;
  - Flutter: learning and voice tests;
  - native journeys on iOS and Android.
- **No content-generation request** was made.
