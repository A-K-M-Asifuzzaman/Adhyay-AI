# NCTB textbooks: permission evidence

Investigated 2026-11-27 for the owner. This is a record of evidence, not legal advice.

## Decision this informs

These three uses need permission that has **not** been established:

- sending NCTB textbook text or page images to a third-party AI service (OpenAI) for indexing or answering;
- showing NCTB text inside the app;
- redistributing NCTB PDFs.

Local processing on this machine is the only use made so far: download, OCR, chunking, local search and the local test database. None of it transmits or redistributes textbook content.

## Evidence

| Source | What it says | Date checked |
|---|---|---|
| Imprint page of every 2026 book checked (OCR of front matter, 100+ books) | **"[All rights reserved by the Publisher]" / "প্রকাশক কর্তৃক সর্বস্বত্ব সংরক্ষিত"**; the publisher is NCTB | 2026-11-26 |
| The same imprint pages | **"For free distribution by the Government of the People's Republic of Bangladesh" / "বিনামূল্যে বিতরণের জন্য"** | 2026-11-26 |
| nctb.gov.bd (home page, 2026 textbook page, class pages) | Links to the PDFs (government cloud and Google Drive). **No terms of use, licence or copyright notice found** on these pages | 2026-11-26 |
| Third-party textbook apps on Google Play (search results) | Several redistribute the books and claim "fair use" or "officially published for educational purposes". Some say they are unofficial and not authorised. **None found shows an NCTB licence** ([example](https://play.google.com/store/apps/details?id=com.mmrbd.nctbbooks&hl=en), [example](https://play.google.com/store/apps/details?id=com.bdmyschool.nctb&hl=en_US)) | 2026-11-27 |
| Bangladesh law | The **Copyright Act 2023 replaced the Copyright Act 2000** ([Daily Star](https://www.thedailystar.net/law-our-rights/news/fair-use-the-copyrighted-works-bangladesh-3577331), [JnU journal](https://www.jnu.ac.bd/journal/assets/pdf/5_2023_557.pdf)) | 2026-11-27 |
| Bangladesh law | The 2000 Act's **section 72** allowed fair dealing for private study and research ([Act text](https://www.bangladeshtradeportal.gov.bd/kcfinder/upload/files/Legal_1518532132.pdf)). Sources disagree on how the 2023 Act restates the exceptions; the 2023 text was not verified here ([Copyright Atlas](https://copyrightatlas.com/details?slug=bd&type=country)) | 2026-11-27 |

## Reading

- Free distribution by the government is not a licence to copy, adapt or redistribute. The books reserve all rights.
- A university project processing the books locally for its own study is the use most likely covered by fair dealing. Sending the text to a commercial AI provider, or publishing it in an app, is not something fair dealing clearly covers.
- That the Play Store apps exist shows only that others redistribute the books; it is not evidence of permission.

## How to establish permission

1. **Ask NCTB in writing.** Write to the Chairman's office, nctb.gov.bd. Describe:
   - the non-commercial university project (CSE 464);
   - local OCR and indexing;
   - sending excerpts to OpenAI's API, which accepts no training use by default; `store: false` is set on every request;
   - showing cited excerpts with page links back to the official PDF.

   Ask specifically about (a) AI processing, (b) display in the app, and (c) offline caching of the PDF.
2. **Ask the course instructor** whether the project may use NCTB content for the demo, and under what conditions.
3. **Until then,** demonstrate the AI Teacher with self-authored content (as in Phase A), and keep NCTB books unapproved in the app. The importer default ensures this.

## What the code enforces

| Safeguard | Where |
|---|---|
| NCTB books are imported unapproved, and unapproved books are invisible to the app | `services/ingestion/importer.py`; test `test_an_unapproved_book_is_invisible` |
| Paid calls need a backend key and a cap. No tool sends NCTB text to OpenAI without an explicit run by the owner | `services/api/settings.py`; `services/ingestion/index.py` (`--embedder openai` requires a ledger and a cap) |
| Phase A used only self-authored passages | `services/ingestion/eval/phase-a/corpus.json` |
