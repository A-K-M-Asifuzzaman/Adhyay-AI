# NCTB textbook ingestion

Local and free: the official NCTB pages, the government cloud files they link to, Tesseract and tiktoken. Nothing here calls a paid API or publishes text to learners. Design: [ADR 0004](../../docs/adr/0004-rag-pipeline.md).

```sh
D=/path/outside/the/repo/nctb-data
uv run python -m services.ingestion.nctb manifest --data "$D"   # official class pages -> manifest.json
uv run python -m services.ingestion.nctb fetch    --data "$D"   # PDFs + SHA-256 + page counts
uv run python -m services.ingestion.nctb ocr      --data "$D"   # 300 dpi Tesseract, per-page confidence
uv run python -m services.ingestion.nctb count    --data "$D"   # chunks + exact cl100k_base tokens
uv run python -m services.ingestion.evaluate      --data "$D"   # retrieval + answer evaluation (free)
```

`--only TOKEN ...` limits `fetch` and `ocr` to some files. You'll need `pdftoppm` (poppler) and `tesseract` with the `ben` and `eng` language data.

## Provenance in `manifest.json`

| Field | Meaning |
|---|---|
| `source_page` | The official nctb.gov.bd class page the row was read from |
| `egov_url` / `drive_url` | The official download links on that page |
| `token` | The egovcloud share token, used as the file ID |
| `grade`, `title`, `serial` | As printed on the official page |
| `versions` | `bangla`, `english` or both, when one file serves both versions |
| `sha256`, `bytes`, `page_count`, `retrieved_at` | Measured from the downloaded file |
| `ocr/<token>.meta.json` (sidecar) | Engine version, languages, dpi, page count, mean word confidence, empty pages, `state: unreviewed_ocr` |

Chunks keep the file token, the 0-based PDF page index, a code-point span into that page's OCR text, and the **printed** page number students cite (`printed_page`, with `printed_page_status` `read` or `inferred`; see ADR 0004 §1a).

## Not done

- **QA review of OCR text.** No text is approved for learners.
- **Import into the serving database.** Its schema is demo-sized; see ADR 0004.
- **Dakhil, technical and higher-secondary books.** The manifest covers general secondary, Classes 6–10.
