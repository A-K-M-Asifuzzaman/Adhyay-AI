# NCTB corpus coverage

Snapshot date 4 December 2026. Scope is the 2026 official Classes 6–10 catalogue. The authoritative input is the [NCTB 2026 secondary, Dakhil and technical catalogue](https://nctb.gov.bd/pages/static-pages/695b98afc4774958d7b7044c). [The machine-readable registry](nctb-coverage-2026.json) records each official row and locally inventoried PDF, including textbook title, subject family, medium listing, class group, source URL, chapter-page mapping evidence and status.

| 2026 stream | Official rows by class group | Local files | Matched official rows | Missing local listings |
| --- | --- | ---: | ---: | ---: |
| General secondary | 6: 44, 7: 44, 8: 44, 9–10: 66 | 162 | 198 | 0 |
| Dakhil | 6: 16, 7: 16, 8: 16, 9–10: 22 | 0 | 0 | 70 |
| Technical | 6: 1, 7: 1, 8: 1, 9: 60, 10: 60 | 0 | 0 | 123 |

General secondary contains 35 files each for Classes 6, 7 and 8 and 57 files for the shared Classes 9–10 group. Thirty-six files are shared across the Bangla and English catalogue listings, each of which has 99 rows. No duplicate-byte group or unmanifested PDF was found. The Dakhil and technical pages have a single listing column for each title, so the registry leaves version unset. It does not infer duplicates, translated editions or language from the title. Other academic years were outside the snapshot.

| State | NCTB count | Basis |
| --- | ---: | --- |
| Inventoried | 162 | Existing filenames reconciled against the local manifest |
| PDF identity checked | 162 | SHA-256, file bytes, structural page count and official title, grade grouping and version agreed |
| Human validated for learning | 0 | No book has a documented page-by-page acceptance in this phase |
| Authorized, learner-accessible, indexed for serving | 0 each | No applicable grants were located or created |
| Historical vectors | 90,044 stored points | Read-only SQLite row count, legacy `chunks-o0-hash-v1`; no point payloads loaded and no collection exposed |

Totals are 6,797,199,366 bytes and 24,629 PDF pages. The canonical no-overlap chunk artifact has 90,044 unique IDs, all tied to known source tokens, of which 65,532 carry the existing machine-eligibility flag. This flag is neither a human validation nor a serving permission. The PHASE C recorded OCR and lineage audits remain source material for the registry. The current OCR metadata uses Bengali 78, English 63, Bengali+English 17 and Bengali+Arabic 4. Current OCR records sequence correctly for all 162 files and include 581 pages below confidence 60. The earlier audit recorded 614 flagged pages before OCR revisions. The conservative legacy review gates remain in force. Readable printed labels were reported on 20,383 PDF pages, with 3,139 inferred and 1,107 unlabelled. Of the chapter mappings, 6 were consistent with the contents check, 69 needed review and 87 had no readable contents comparison. See [Phase C corpus evidence](../phase-c/PHASE-C-CORPUS-READINESS-REPORT.md) for known digit, Arabic, Pali, table and formula errors and the absence of human OCR ground truth.

The registry command consumes already-saved official catalogue HTML and existing artifacts. It rehashes files, reads PDF structure and counts derived metadata locally. It performs no OCR, embedding, import, external content transmission or rights activation.

```sh
python -m services.ingestion.coverage_registry \
  --data /path/to/nctb-data --html-dir /path/to/official-html-snapshots \
  --output docs/v2/nctb-coverage-2026.json
```

Use the URL map in the script to save each class page as `nctb-6.html`, `nctb-dakhil-6.html` or `nctb-technical-6.html`, and so on. Download catalogue HTML only. Keep working HTML copies, PDFs, OCR, vectors and review materials outside Git. When the official catalogue changes, compare the exact row differences before accepting a newer manifest.
