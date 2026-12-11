# NCTB content usage decision matrix (N-01)

**Date:** 10 December 2026.
**Scope:** the 162 locally held 2026 NCTB textbook PDFs for Classes 6–10 (198 official catalogue listings).

**Decision.** Only two things have an established basis:
- **linking** to the official catalogue;
- **aggregate verification** of the files already held.

Every operation on the books' text is **restricted**, because no basis that covers it has been documented. Restricted means local processing, indexing, display, AI transmission and redistribution. Adhyay enforces this in code; it is not just a policy statement.

## Sources read

- **Copyright Act 2023 (Act 34 of 2023), Section 70**, from the official text on bdlaws ([act-chapter-print-2424](http://bdlaws.minlaw.gov.bd/act-chapter-print-2424.html)):
  - **70(1):** reproduction, adaptation, broadcast, display, publication or use of a work does not infringe copyright when done **"according to the purposes and conditions specified in the rules" (বিধিতে উল্লিখিত উদ্দেশ্য ও শর্ত অনুসারে)**. The section itself names no educational purpose; the purposes are left to the rules.
  - **70(2):** accessible formats (such as Braille) made by people or bodies serving visually impaired people, distributed on a non-profit basis. This does not describe Adhyay's general product.
- **The rules Section 70(1) refers to:** **not located in an official source.** Two web searches on 10 December 2026 found no gazette or bdlaws text of the rules. They found only secondary commentary saying the exceptions now depend on rules.
- **Earlier project evidence:**
  - [NCTB activation readiness](../NCTB-ACTIVATION-READINESS.md);
  - [permission matrix](../NCTB-PERMISSION-MATRIX.md);
  - the draft permission letter, which has not been sent.
  - No written grant from NCTB is on record.

## Per-operation basis

| Operation | Basis | Status in Adhyay | Enforced by |
|---|---|---|---|
| Course or project approval (the instructor asked for functional textbooks) | Academic approval of the project. **Not a copyright licence**, and it does not decide any use below. | Recorded as context only | — |
| Linking learners to the official nctb.gov.bd page for each book | **Established:** a link copies nothing | **Active** for all 198 listings, Classes 6–10 | `GET /v1/nctb/official-books` |
| Holding the 162 PDFs locally (downloaded in earlier phases from the free official site) | A free public download allows reading. It does **not** by itself permit the uses below. | Held privately on the project SSD. Never served and never redistributed. | Files outside Git and outside every serving path |
| Aggregate verification of held files: SHA-256, page counts, quality counters | Integrity checking of files already held. Produces numbers only, with no text, excerpt or derivative. | **Done in N-01.** No new OCR. | `scripts/nctb_n01_registry.py` (numbers only) |
| Local OCR, chunking, import, review packets (`local_processing`) | **Not established.** It needs an NCTB grant, or the Section 70(1) rule cited by number. | **Restricted.** OCR and chunk files from earlier phases stay private and are not used for serving. No new processing was done. | `importer.py` needs a `local_processing` grant |
| Local embeddings and the shared index | **Not established**, for the same reason | **Restricted. 0 NCTB chunks embedded or indexed in N-01.** | `corpus_index.py`: NCTB chunks need `--database-url` and a current grant per file |
| Private academic display to the instructor and the team (`student_display`, audience `project_team`) | **Not established** | **Restricted** | `rights.student_visible` |
| Access for many learners (`all_learners` / `pilot_testers`) | **Not established** | **Restricted.** Every book shows "Link only" | `availability` in the official list; `student_visible` |
| Sending text to an external AI (OpenAI and others) (`third_party_ai`) | **Not established.** It needs processor terms as well. | **Restricted.** Nothing was sent. | `may_send_to_ai` and the paid activation gate |
| External compute, such as Kaggle | **Not established** | **Restricted.** Nothing was uploaded. | Not run (see the [embedding report](EMBEDDING-INDEX-REPORT.md)) |
| Offline packs and PDF download (`redistribution`) | **Not established** | **Restricted** | `may_offline` / `may_download_pdf` |
| Delivering text over SMS/USSD to AppLink | **Not established** | **Restricted** | AppLink content gate (self-authored or an `applink` grant only) |

## How a basis is recorded when one exists

A basis is recorded per book file (book ID plus SHA-256) and per use, with an audience and dates:

```
python -m services.ingestion.review grant --database-url URL --revision REV \
    --use local_processing --basis holder_grant|statutory_exception \
    --rights-holder "..." --evidence "..." --effective-from 2026-..T..+06:00 --recorded-by NAME
```

- **`holder_grant`:** NCTB's written permission. The evidence is where the signed reply is kept.
- **`statutory_exception`:** new in N-01, migration `0018`.
  - The evidence **must** cite both the section and the rule (বিধি) that specifies the permitted purpose and conditions.
  - A citation of the Act alone, or of "section 70(1)" without its rule, is refused (tested).
  - The holder field names the statute.
- Grants are never wildcards. A different edition (another SHA-256) has no rights. Expiry and revocation take effect on the next request.

Once a `local_processing` grant exists for a book, its indexing is one command (`corpus_index --database-url`). Serving then needs a `student_display` grant for the intended audience.

## Exact outstanding issue

> **No basis covers processing the NCTB text.** Either NCTB's written permission for the named books and uses, or the published rule under Copyright Act 2023 s.70(1) that specifies an educational purpose and its conditions (cited by rule number), must be documented. Until then, local processing, indexing, display, multi-user access, AI transmission and redistribution of NCTB textbooks stay disabled.

Per the brief, project permission was not requested again from the instructor.

## Legacy local artifacts (disclosed)

These were made in earlier phases and are not touched by N-01:
- OCR text, chunk files and a hash-vector Qdrant collection (`chunks-o0-hash-v1`, 512-dimensional) are on the project SSD under `Adhyay-Workspace/nctb-data`.
- None is reachable from any serving path. N-01 neither extended nor served them.
- Their deletion is the owner's decision.
