# N-01 implementation report: full NCTB corpus and semantic indexing

**Date:** 10 December 2026.
**Branch:** `feature/n01-nctb-corpus`, from `5629796` (H-01 AppLink), which contains the educational checkpoint `a019606`. Local only: not pushed, not merged.

## Verdict: **N01_INFRASTRUCTURE_READY_CONTENT_AUTHORIZATION_PENDING**

**What is ready:**
- The corpus is verified, and every book is accounted for.
- The indexing pipeline is built and validated at the corpus's full size.
- Serving is filtered by rights inside the index, and the filter is proven exact.
- The app labels each book honestly.

**What is pending:**
- No basis exists to process NCTB text, so **no NCTB book is indexed or served**.
- Serving the full corpus to many learners also requires the Qdrant server, which has not been measured yet (see "Blockers").

## Numbers

| Measure | Value |
|---|---|
| Official 2026 catalogue listings, Classes 6–10 | **198** |
| PDFs inventoried / SHA-256 verified | **162 / 162** |
| PDF pages / OCR page records matching | **24,629 / 24,629** (162 / 162 books match) |
| Chunks / machine-eligible | **90,044 / 65,532** |
| Books with an established usage basis for processing | **0** |
| Books restricted | **162** (all) |
| Pages newly processed (OCR) in N-01 | **0** (existing artifacts verified, numbers only) |
| NCTB chunks embedded / indexed | **0 / 0** |
| NCTB pages or chunks accessible to learners | **0** |
| Books shown as "Link only" in the app | 198 listings (162 files) |
| Fixture chunks embedded and indexed at full scale | **65,648** (verify: 0 missing, 0 stale, 0 orphans, 0 bad vectors) |
| Failures | 0 hash mismatches, 0 page-count mismatches, 0 orphan chunks, 0 indexing errors |

## What was built

1. **Corpus registry** ([`scripts/nctb_n01_registry.py`](../../../scripts/nctb_n01_registry.py) → [registry JSON](nctb-corpus-registry-2026.json)).
   - Re-hashes every PDF and reconciles OCR pages with PDF pages.
   - Per book, records: OCR confidence, low-confidence and empty pages, running headers and footers, broken-Bangla and digit signals, formula, table and figure flags, duplicates, and printed-page status.
   - Writes numbers only. See the [quality report](CORPUS-QUALITY-REPORT.md).
2. **Usage basis per operation** ([decision matrix](CONTENT-USAGE-DECISION-MATRIX.md)).
   - Grants now carry a `basis`: `holder_grant` or `statutory_exception` (migration `0018`).
   - A statutory basis must cite both the section and the rule (বিধি) in force. Citing the Act alone, a section alone, or "free download" is refused.
   - Copyright Act 2023 s.70(1) leaves its purposes to rules, which were not found in an official source, so nothing was recorded.
3. **Shared hybrid index** ([`services/ingestion/corpus_index.py`](../../../services/ingestion/corpus_index.py)).
   - One Qdrant collection holds Qwen3 dense vectors and BM25 sparse vectors, fused by RRF.
   - Rights are gated at index time.
   - Every query is filtered to the SHA-256s permitted at that moment; an empty set returns nothing.
   - Also covers: identity pinning, batching, resume, dedup, vector validation, retries and `--verify`.
   - The embedder takes a device; MPS indexing gives the same vectors as CPU, at cosine ≥ 0.9999998.
   - See the [embedding report](EMBEDDING-INDEX-REPORT.md).
4. **Full-scale fixture** ([`scripts/n01_scale_fixture.py`](../../../scripts/n01_scale_fixture.py)).
   - 65,532 generated chunks shaped like each NCTB book. The real chunk lengths were read; the real text was not.
   - The 58 self-authored gold pages.
   - 58 never-permitted restricted copies, used to test isolation.
5. **Evaluation** ([`scripts/eval/n01_corpus_eval.py`](../../../scripts/eval/n01_corpus_eval.py)).
   - Development and holdout reported apart; nothing tuned.
   - Isolation checks, and a load test at 1, 5, 10 and 20 users.
   - See the [evaluation](FULL-CORPUS-EVALUATION.md).
6. **Honest availability in the app.**
   - `GET /v1/nctb/official-books` gives each book `availability: ai_teacher | official_link`, from `rights.student_visible` per request.
   - Flutter shows "In the AI Teacher" or "Link only: not in the AI Teacher yet", in English and Bangla. There was no redesign.
   - Evidence screens: [English, light](screens/official-books-en-light.png) and [Bangla, dark](screens/official-books-bn-dark.png).

## Performance (fixture, 18 GB Apple-silicon Mac)

**Indexing:**
- 6.3 chunks/s on MPS, at a peak of 3.06 GB; 60,912 chunks in 2 h 42 min after a resume.
- 784 MB on disk.
- The real corpus is projected at about 2.9 h.

**Retrieval quality:**
- English and Bangla, reranked: R@1 1.000 in development and 0.973 in holdout; R@5 1.000 in both.
- Restricted-copy hits: 0. Citation validity: 100%.
- Banglish as typed (no pivot): R@1 0.16–0.30, the weak spot.

**Latency:**
- Single user: p50 5.7 s, of which 4.4 s is embedded-Qdrant search.
- 20 users: p95 99.7 s, with 0 errors and 0 scope leaks. Searches are serialized in embedded mode.

## Tests

| Suite | Result |
|---|---|
| Backend (pytest) | **1,041 passed** |
| Flutter | **731 passed, 4 skipped**; `flutter analyze` clean |
| Ruff | check clean; N-01 files formatted |
| New tests | `test_corpus_index.py` (3): index, resume, dedup and verify; permitted-set filtering; identity mismatch; NCTB chunk refused without a grant. `test_rights_conditions.py` (+2): statutory basis citation; official list availability through publish and revoke. Flutter: availability parse and widget tests; goldens. |

## Rules kept

- **No paid API call.** No network transmission of content. Nothing uploaded to Kaggle or anywhere else.
- **No permission record fabricated.** No grant was recorded for any NCTB book.
- **No new OCR.** No NCTB text was read into any index. The fixture generator read chunk lengths only.
- **AppLink not interrupted.** cloudflared (41385), the callback server (47236/47238) and caffeinate (47331) ran untouched throughout, and the callback database was not modified.
- **RC3 instructor demo untouched.**
- No push, merge, deployment or history rewrite.

## Blockers

1. **Content basis (owner or NCTB).** Either NCTB's written permission for the named books and uses, or the published rule under Copyright Act 2023 s.70(1), cited by number. Then:
   - record it with `review grant --basis …`;
   - run `corpus_index --database-url …` (about 3 h);
   - add a `student_display` grant for the audience.
2. **Qdrant server before multi-user serving.** Embedded mode serializes searches and scans filters in Python, at about 4.4 s per query and 0.21 req/s. Run the official Qdrant server (pulling its image needs approval), point the client at it, and re-run the 1/5/10/20-user load against the F-02 target (20 users, p99 3.7 s).
3. **Banglish at scale.** Measure it again with the app's Bangla pivot on a real corpus once one is permitted.
4. **Quality before display.** Human review of mathematics and science formulas, and re-OCR of the four Arabic books (0 eligible chunks).

N-01 stops here.
