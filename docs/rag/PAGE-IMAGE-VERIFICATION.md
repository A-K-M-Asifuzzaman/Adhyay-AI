# Page-image verification workflow (design; nothing paid is active)

## Why

The OCR audit (`CORPUS-COST-REPORT.md` §4) found that OCR is unreliable on:

- numbers (Bangla ৪ ↔ Latin 8);
- exponents and subscripts;
- fractions;
- diagrams.

The quality gate (`services/ingestion/quality.py`) marks those chunks unverified: 34.9% of chunks today. For them, and for "solve page 10 problem 2", the evidence has to be the **page image**, not OCR text.

## Workflow

| Step | Paid? | Status | What happens |
|---|---|---|---|
| 1 | Free | **Built** | Retrieval finds the page from the printed page number or the topic. A chunk without `verified_eligible` is retrievable but marked unverified |
| 2 | Free | **Built** | The importer stores flagged blocks as `pdf_fallback`. The reader shows the original page in place of any `pdf_fallback` block, or any block kind it does not know (`reader_screen.dart`) |
| 3 | Free | Design | The tutor answers from unverified evidence only with an explicit notice: "check the printed page", plus a link to the page image. It never quotes OCR numbers as fact |
| 4 | **Paid, not approved** | Design | **Vision transcription.** Render the cited page crop at 200–300 dpi and send it, with the OCR text, to a vision-capable model. The model returns a corrected transcription with per-line confidence |
| 5 | Free | Design | **Cross-check.** Accept a vision transcription only where it agrees with OCR on everything OCR got right (words and line structure). Disagreements on numbers, exponents and fractions go to a review queue, never straight to learners |
| 6 | Free (people) | Design | **Teacher review.** A reviewer sees the page image beside both transcriptions and approves one. Only approved pages become verified evidence (`review_state: reviewed`) |

## Rules

- **Content:** vision calls (step 4) send page images. They are allowed only after the NCTB permission question (`PERMISSIONS.md`) is settled, a cap is approved, and the call goes through the same fail-closed spend ledger.
- **Caching:** results are cached by page-image SHA-256, so a page is transcribed at most once.
- **Hiding:** the model output is never shown as the textbook until step 6 approves it.

## To decide before step 4

- **Model and price:** verify current image-input pricing for the chosen model, then estimate it per page. The math- and figure-heavy pages are roughly the 34.9% of chunks flagged; the estimate is per page, not per chunk.
- **Which pages:** start with Mathematics and Science for Classes 6–8. Those are the demo scope.
