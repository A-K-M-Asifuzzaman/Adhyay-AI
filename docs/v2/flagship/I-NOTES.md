# Workstream I: ingestion notes (stopped early by coordinator)

No Qdrant write, no snapshot, no database row was made. Qdrant count unchanged at 65,116.

## Link-only books (Class 6 Sanskrit `3cnILGxDh25rewK`, Class 9-10 History `SGAdFc4XqQodUUY`)
- Downloaded from the official `drive.egovcloud.gov.bd/.../download` URL; SHA-256 equals the manifest
  (`8d355553...a123`, `8ea648cb...bb78`).
- Structure: not encrypted, no /Sig, /ByteRange, /Perms, /OpenAction, /AA, /Names, /Launch or
  embedded files; /AcroForm is empty (0 fields) and no page has annotations or actions.
- Sanitized copies (only /AcroForm removed): sha `933ed0b2...42cd` (58 pages) and `4c110d43...16e7`
  (233 pages). Every page renders byte-identical to the original at 60 dpi (0 of 58, 0 of 233 differ).
  Files are in `Adhyay-Workspace/i-ingest-data/{orig,safe,pdf}` (outside Git).
- Rights decision (implemented, tested): the revision keeps the OFFICIAL file's SHA-256, so grants,
  library `source_sha256` matching and the catalogue still bind to the file the learner holds.
  `store_blob(official, safe=...)` stores both (`<sha>.pdf`, `<sha>.safe.pdf`); the official hash is
  verified, the safe copy passes `check_book_pdf` with equal page count, and the reader serves the safe
  copy. Importer flag `--sanitized`. Test: `services/api/tests/test_sanitized_blob.py` (1 passed).
- Not done: OCR (started, stopped before finishing), import, embedding, API verification.
  Resume: `ocr()` from `services.ingestion.nctb` on `i-ingest-data`, then
  `python -m services.ingestion.importer --library --sanitized safe/<token>.pdf ...`.

## Arabic and Pali (0 points)
- Root cause: `quality.gate` flags every chunk of an `ara` OCR book `arabic_ocr_partial`, so every block
  is `pdf_fallback` (Arabic 594/110 blocks, Pali 7 537, no paragraphs). Pali 7 is `source_limited`
  (72 ppi scan, mean conf 51.6).
- Pali is printed in Bengali script (indexed Pali books are 98% Bengali characters); OCR `ben`.
- Threshold fixed before measuring: a page is acceptable if conf >= 70, expected-script share >= 0.95
  and Bangla-dominant (Arabic < 50%); a book qualifies if >= 60% of pages are acceptable, then a
  re-OCR agreement check (25 seeded pages, median similarity >= 0.80).
- Acceptable pages: Arabic 9-10 54/346, Sahaj 7 39/78 (0.50), Sahaj 8 65/149 (0.44),
  Sachitra 6 96/118 (0.81), Pali 7 3/114. Only Sachitra 6 qualified; its agreement median was 0.779
  (min 0.257, 40% of pages >= 0.8), below the threshold. Vision model not measured.
- Outcome: none indexed. Also, those revisions already hold `pdf_fallback` rows; indexing needs
  changing existing block rows, which was outside the authorization.
