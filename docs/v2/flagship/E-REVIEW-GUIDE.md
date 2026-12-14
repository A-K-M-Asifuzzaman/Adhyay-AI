# Reviewer guide: generated practice sample (`E-REVIEW-SAMPLE.csv`)

Each row names one generated question by ids only: class, version, subject family, kind
(`mcq` or `fill_blank`), revision, chapter, page (`page_id`, printed page) and block, plus the
SHA-256 of its evidence sentence. `stratum` says why it was picked: `group` (one per class,
version and subject family, both kinds), `nli_near_accepted` (passed the local NLI gate by a
small margin) or `nli_near_rejected` (the gate removed it by a small margin; learners never see
these, review them to tell whether the gate is too strict).

## How to see an item

You need the book. Either open the printed page in the official PDF, or, on a machine holding
the database, run (this prints textbook text: do it yourself, never paste it into a hosted AI or
a shared log):

    python -m scripts.practice_coverage --database-url postgresql+psycopg:///adhyay_flagship --show <block_id>

It prints the block's items: kind, prompt (the sentence with `_____`), options, answer.

## Fill in `verdict` (one value)

- `correct`: the blank is a key term of the sentence; the answer is what the textbook states; for
  an MCQ, exactly one option is right and the three others are plainly wrong in this sentence;
  the sentence reads correctly and is worth practising.
- `ambiguous`: a second option (or, for fill-in, another reasonable word) would also complete the
  sentence truthfully, or the sentence makes no sense without its paragraph.
- `ocr_error`: the sentence, the answer or an option contains a recognition error (broken
  conjunct, wrong letter, merged or split words), even if the meaning survives.
- `scientifically_wrong`: the completed sentence, or the key, states something false for the
  subject (including a distractor that is in fact also true).
- `trivial_or_useless`: correct but not worth learning (a name of a character, a filler word,
  a term the stem gives away).

Use `issue` for a short code if more than one applies (`ocr_error+ambiguous`), and `notes` for
anything else. Do not paste textbook text into the form; it stays ids only so it can be shared.

## What counts as correct for grading

Fill-in answers are marked right only on an exact match after normalisation (case, punctuation,
Bangla/English digits). Note in `notes` if a natural inflected form (for example with a case
ending) should also be accepted.
