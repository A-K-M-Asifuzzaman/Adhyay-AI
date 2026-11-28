# Reviewer guide: textbook pages and reference transcriptions

This guide is for the people who check textbook pages before the app may use them: teachers, subject specialists and trained team members. It covers two jobs:

1. **Page review.** Decide, page by page, whether the text the app stored from a scan is correct.
2. **Reference transcription.** Type out 100 sample pages exactly, so the project can measure how accurate its text recognition really is.

Work on NCTB books starts only after NCTB has given written permission for local processing and the project owner has recorded it as a grant for that exact book file. Until then, you practise on the self-authored rehearsal books. The tools refuse any book without a current grant.

Review material contains textbook text. Keep it on the project computer. Do not upload it, email it, paste it into chat or AI tools, or put it in Git.

## 1. Page review

### What you receive

The owner creates a review package for one book:

```
python -m services.ingestion.review package --database-url URL --blob-dir DIR \
    --revision REVISION --out nctb-data/review/packages/BOOK
python -m services.ingestion.review sheet --database-url URL \
    --revision REVISION --out nctb-data/review/packages/BOOK/sheet.csv
```

For each page, the package folder holds:

- `page-NNNN.png`: the page image, from the official PDF;
- `page-NNNN.json`: the stored text, quality flags, formula-like lines, book, chapter, printed page number, and blank `decision`, `correction` and `note` fields.

`sheet.csv` lists every page with its flags and a `needs_second_reviewer` column, for a spreadsheet. You can record decisions in the JSON files or in the sheet; use one or the other.

### How to decide

Open the page image and the stored text side by side. Read the whole text against the image, not just a skim.

| Decision | When |
|---|---|
| `accept` | The stored text matches the page exactly in meaning: every word, number, unit, symbol and line order that matters. |
| `correct` | Anything is wrong, and you can see what it should be. Write the **complete** corrected page text, not just the changed part (in the JSON `correction` field, or a `.txt` file named in the sheet's `correction_file` column). |
| `exclude` | The page cannot be represented as text faithfully, for example a full-page diagram, a map or a photograph with labels, or the scan is unreadable. |

Write a short `note` whenever you correct or exclude a page, saying what was wrong.

Never accept a page because the recognition confidence is high, because it looks plausible, or to save time. A decision is yours alone; do not copy another reviewer's decision.

### Mathematics, science and numbers

Most recognition errors that change meaning are in numbers and formulas. On every page with numbers:

- **Check every digit** against the image. Bangla books print Bangla digits (০–৯). Recognition often swaps ৪ and 8, ০ and 0, and ১ and 1. A Latin digit in a Bangla-digit book is almost always wrong.
- **Decimal points.** "৩.৫" is often read as "৩।৫" (a danda). Restore the point.
- **Exponents and subscripts** are lost or turned into other characters: `x2` or `x?` for x², `H2O` or `H,O` for H₂O, `10°` for 10⁶. Write them with Unicode superscripts and subscripts (² ³ ⁻ ₁ ₂ ₃ ₄) or, if unavailable, as `x^2` and `H_2O`. Use one style throughout a page.
- **Fractions** stacked on two lines become two separate lines of numbers. Write them as `a/b`, with brackets where needed: `(x+1)/(x-1)`.
- **Equations.** Keep the operators exactly: × ÷ − = ≠ ≤ ≥ √ π. Do not "simplify" or fix the textbook's own maths.
- **Units.** Check each unit and its position (সে.মি., কি.গ্রা., m/s², °C).
- **Tables.** Keep one table row per line, with cells separated by ` | `, in the printed order.
- **Diagrams.** Labels are read, but not what they point to. If the page's meaning depends on the diagram, choose `exclude`.
- **Chemistry.** Check element symbols, charges and arrows (→, ⇌) character by character.

### Assignments, the two-person rule and adjudication

The coordinator assigns pages before review, by stage (usually one chapter at a time):

```
python -m services.ingestion.review assign --database-url URL --revision REVISION \
    --stage "science8-stage3" --assigned-by "Coordinator's full name" \
    --first "Reviewer A,Reviewer B" --second "Reviewer C" --chapter CHAPTER_ID
```

Every page gets a **first** reviewer. Every page marked `needs_second_reviewer` (numbers, formulas, tables or labels the quality gate did not trust) also gets a **second** reviewer, always a different person. Once a page is assigned, only its assigned people can record decisions on it, in their role.

Your latest decision on a page is your vote. You can change it by recording a new decision; the earlier one stays in the record.

| Votes on the page | State |
|---|---|
| none | unreviewed |
| first reviewer accepted a flagged page, no second vote yet | waiting for the second check |
| all accept (two people for a flagged page) | **accepted** |
| one accepts and another corrects or excludes | **disputed** |
| all correct or exclude | corrected or excluded: needs a new revision |

A disputed page goes to an **adjudicator**: a third person who has not voted on that page and is not assigned to it.

```
python -m services.ingestion.review adjudicator --database-url URL --revision REVISION \
    --page N --reviewer "Adjudicator's full name" --assigned-by "Coordinator's full name"
```

The adjudicator checks the image and decides. Their decision settles the dispute. An adjudicator cannot be assigned to a page that is not disputed, so the role can never stand in for the second reviewer.

A book can become technically validated only when **every** page is accepted. Progress is shown per chapter (`review progress`) for planning, but a chapter is never approved on its own. Corrected or excluded pages are applied by importing a new revision of the book, which is then reviewed again where it changed.

### Chapter and page numbers

Also check, on the pages where they appear:

- the **printed page number** in the package against the number printed on the page (front matter often has none, or roman numerals);
- the **chapter**: the page's chapter matches the book's contents page, and chapter numbers do not skip or repeat.

Report any mismatch in the `note` field, starting with `MAPPING:`. The PDF page index stays the navigation key and is never changed; mapping fixes are applied by the owner.

### Recording your decisions

```
python -m services.ingestion.review import --database-url URL \
    --package nctb-data/review/packages/BOOK --reviewer "Your full name"
```

(or `--package .../sheet.csv`). Each decision is stored with your name, the time and the exact text you saw. If the stored text changed after the package was made, the decision is refused, and you need a fresh package. Nothing you do changes the PDF or the stored text, and every decision stays in the audit trail, including ones later superseded.

## 2. Reference transcription (100 pages)

### Purpose

The project has never measured its recognition accuracy against text typed by a person. The 100-page plan, `docs/phase-d/reference-sample-plan.json`, was drawn from book metadata across subjects, classes, versions and content types (prose, tables, formulas, diagrams). A finished sample gives the real error rates. On its own it does not approve any book: books still need page review.

### Blank sheets

```
python -m services.ingestion.groundtruth sheets --plan docs/phase-d/reference-sample-plan.json \
    --out nctb-data/ocr-gt/reference
```

Every page gets two sheets, `RNNN-a.json` and `RNNN-b.json`, for **two different people**. Each person transcribes independently: do not look at the other sheet or at the app's stored text, and work only from the page image. Open the book's official PDF at `pdf_page_number` (the page number a PDF viewer shows).

### Format

Fill in the sheet:

```json
{
  "id": "R001",
  "slot": "a",
  "token": "...",
  "pdf_page_index": 74,
  "transcriber": "Your full name",
  "transcribed_at": "2026-12-01",
  "content_type": "prose | formula | table | diagram | mixed",
  "text": "Everything printed on the page, in reading order",
  "uncertain": ["exact parts you could not read with certainty"],
  "notes": ""
}
```

- Type **everything** printed on the page, including the running header, the page number and captions, in reading order: top to bottom, and column by column for two-column pages.
- Use the rules in "Mathematics, science and numbers" above for digits, formulas, tables and units.
- Separate paragraphs with a blank line.
- Copy exactly, including the book's own spelling and errors. Do not correct the textbook.
- List in `uncertain` any part you could not read with certainty, word for word as you typed it.

### Agreement and disagreement

```
python -m services.ingestion.groundtruth check --plan docs/phase-d/reference-sample-plan.json \
    --sheets nctb-data/ocr-gt/reference
```

For each page, the result is one of:

| State | Meaning |
|---|---|
| `missing` | One or both sheets are not done. |
| `invalid` | A sheet is incomplete, or the same person filled both. |
| `agreed` | The two transcriptions have identical digits and differ by at most 1% of characters. |
| `needs_adjudication` | They disagree: any digit differs, or more than 1% of characters. |
| `adjudicated` | A third person, who did neither transcription, settled it in `RNNN-adjudication.json`. |

To adjudicate, look at both transcriptions and the page image, then write the correct full text in a new adjudication sheet (same format, `"slot": "adjudication"`, your name). Never pick a version without checking the image.

### Acceptance criteria for the sample

- All 100 pages are `agreed` or `adjudicated`.
- No transcriber did both copies of a page, and every adjudicator is a third person.
- The disagreement rate is reported with the results (pages needing adjudication out of 100).

The owner then scores the stored text (`groundtruth score`, which requires the local-processing permission) and records CER, WER and digit error rate by subject.

## 3. Audit trail and honesty

- Use your real full name. Do not record decisions under someone else's name, and do not let a script decide for you.
- Every decision, correction, exclusion and rights change is kept with its name, time and evidence.
- If you are unsure, do not accept the page: correct it if you can, or write the doubt in `note` and leave the decision blank.
