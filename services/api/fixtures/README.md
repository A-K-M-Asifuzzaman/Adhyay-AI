# Original demonstration source

`water-demo-r1.pdf` is original text and layout authored for this project on 2026-10-30. It is **DEMONSTRATION CONTENT**, not NCTB material or a reviewed curriculum lesson. No third-party artwork, scanned book, font asset, student recording, OCR or paid service is used. The standard PDF Helvetica font is referenced, not embedded. Use these fixture assets with the project; no external attribution obligation is introduced by the original content.

Rebuild byte-for-byte using `python services/api/fixtures/build_pdf.py` with ReportLab 4.4.9 (already available in the authoring runtime; not installed into the backend). `pypdf` 6.21.4 validates two real pages and exact extracted UTF-8 text; its BSD-3-Clause license is included in its distribution. The committed PDF is the authoritative fixture. Source text in PostgreSQL is extracted from those exact bytes at explicit seed time. Physical pages 0/1 have printed labels D-7/D-8. No geometrical highlight coordinates are claimed.

The negative stale citation is `stale-citation.json`; it is test input and is never approved or seeded. Unknown question example: `What causes solar eclipses?`
