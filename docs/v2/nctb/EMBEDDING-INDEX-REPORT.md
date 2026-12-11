# N-01 embedding and shared index

**Date:** 10 December 2026.
**Code:** [`services/ingestion/corpus_index.py`](../../../services/ingestion/corpus_index.py).

**Pipeline:**
- **Embedding:** local Qwen3-Embedding-0.6B.
- **Lexical search:** BM25, stored as sparse vectors in the same Qdrant collection.
- **Fusion:** RRF, done inside Qdrant.
- **Reranking:** the local BGE-Reranker-v2-M3 reranks the fused top 20.

**What was indexed.** **No NCTB text.** No NCTB book has a usage basis for local processing (see the [decision matrix](CONTENT-USAGE-DECISION-MATRIX.md)), so the indexer refuses NCTB chunks unless a grant exists.

The engine was instead run at the NCTB corpus's full size on a **generated fixture** of 65,648 chunks ([`scripts/n01_scale_fixture.py`](../../../scripts/n01_scale_fixture.py)):

| Part | Chunks | Content |
|---|---|---|
| Gold | 58 | Adhyay's own self-authored demonstration pages, in English and Bangla |
| Restricted copy | 58 | The same 58 pages under another file identity. They are indexed but never permitted, so they test isolation. |
| Generated distractors | 65,532 | One fixture book per NCTB file (162). Each has the same class, subject family, OCR language and eligible-chunk count as its NCTB file, and each chunk is as long as the real one it stands for. The text is seeded random sentences from a small word list. |

The fixture generator read only the character **length** of each eligible NCTB chunk, never its text. Nothing from the fixture or from NCTB left the machine.

## Pipeline

| Concern | How it is handled |
|---|---|
| Rights at index time | `select_chunks(a, "local")`. A chunk with an official NCTB link is indexed only with `--database-url`, and only for a file (book ID + SHA-256) with a current `local_processing` grant. Without one the run exits with "local-processing right" (tested). |
| Embedding identity | The collection records the model, snapshot revision, dimensions and input policy, plus the BM25 parameters. A run with a different identity is refused, not mixed in (tested). |
| Batching | 64 chunks per batch. Each batch is upserted with `wait=True`. |
| Resumability | Point ID = chunk ID + text hash. A re-run looks up each batch first and embeds only missing points. **The store is the checkpoint**, so an interruption loses at most one batch. |
| Dedup | Identical texts are embedded once per run and the vector is reused (tested). Changed payloads are rewritten without re-embedding. |
| Validation | Every vector is checked for count, dimension 1024, finite values and unit norm before upsert. Device or I/O errors are retried 3 times with backoff; a bad vector is never retried. |
| Verification | `--verify` scrolls the whole collection and reports missing, stale-payload, orphan and bad-vector points. |
| Serving filter | `search()` takes the set of SHA-256s permitted for this request now, and filters inside Qdrant on it, plus optional class and subject. An empty set returns nothing without a query. Every hit is checked against the set again before it is returned. |
| Revocation | Revocation removes a file's SHA-256 from the permitted set on the next request, whatever is stored. `review.py revoke --qdrant-path` can delete the points. |
| Payload | Chunk ID, book token, SHA-256, class, title, PDF page and printed page, plus subject family, versions, chapter, section, OCR confidence, source kind and authorization label. No user data. |

## Device benchmark (before the full run)

128 self-authored texts, about 245 Qwen tokens each, batch 8:

| Device / precision | Chunks/s | Max RSS | Cosine to CPU fp32 |
|---|---|---|---|
| CPU fp32 | 3.0 | 3.4 GB | 1 (reference) |
| Apple GPU (MPS) fp32 | 6.1 | 5.4 GB | 0.9999998 |
| MPS fp16 | 7.1 | — | 0.999995 |

**Decision.** Index on MPS in fp32. It gives the same vectors as the pinned CPU spec (cosine ≥ 0.9999998), at twice the speed. fp16 would gain 16% for a measurable drift, so it was not used.

Queries are still embedded on CPU, matching the F-02 serving policy. `LocalQwenEmbedder(path, device)` takes the device, and its output always comes back to CPU.

## Full-scale run

Hardware: one 18 GB Apple-silicon Mac. The index is on the external project SSD.

| Measure | Value |
|---|---|
| Chunks selected / excluded as unauthorized | 65,648 / 0 (fixture, no NCTB chunks given) |
| First run | 4,736 points, then **deliberately interrupted** (SIGINT) to test resume |
| Resume run | **skipped 4,736 already stored, added 60,912**, re-embedded 0 of the stored ones |
| Resume run time | 9,710 s (2 h 42 min), 6.3 chunks/s on MPS |
| Peak resident memory (indexing) | 3.06 GB |
| Points in the collection | **65,648** |
| `--verify` | missing 0 · stale 0 · orphans 0 · bad vectors 0 · **ok**; 28 s; 4.4 GB peak |
| Disk (Qdrant directory) | 784 MB, about 12 KB per chunk (1024 fp32 dims + BM25 terms + payload) |
| BM25 average document length | 108.07 terms |

The duplicate-text counter reads 0 for the resume run. The 58 gold/copy text pairs were embedded once in the first run, before the interrupt; dedup itself is covered by `test_corpus_index.py`.

**Projection for the real corpus once a basis exists:**
- 65,532 eligible chunks: about 2.9 h on MPS, or about 6 h on CPU, on this Mac.
- About 0.8 GB of disk.
- One command: `corpus_index --database-url …`.

## Resources and external compute

- **Local is enough.** The full corpus fits in one overnight run on this machine with 45 GB of disk free. No paid GPU is needed.
- **Kaggle / Colab:** not used. **No NCTB material was uploaded**, and none may be until an external-compute basis exists.
  - The same command runs there unchanged (`--device cpu`; CUDA would need a one-word device addition).
  - It can be used for permitted content only.
  - Because the store is the checkpoint, an interrupted notebook session resumes where it stopped.
- **Qdrant mode.** The run used **embedded (local-file) Qdrant**. Two limits follow:
  - Payload indexes have no effect in local mode, so filters scan.
  - Queries must be serialized.

  Qdrant itself warns above 20,000 points. For multi-user serving at this size, run the **Qdrant server** (same collection definition and code, with `QdrantClient(url=…)`), which enables payload indexes, HNSW and concurrent queries. The evaluation's latency figures are for local mode.

## Reproduce

```
python -m scripts.n01_scale_fixture --registry docs/v2/nctb/nctb-corpus-registry-2026.json \
    --coverage docs/v2/nctb-coverage-2026.json --lengths-from <chunks-o0.jsonl> --out fixture-chunks.jsonl
python -m services.ingestion.corpus_index --chunks fixture-chunks.jsonl --qdrant-path qdrant \
    --model-path <Qwen snapshot> --device mps
python -m services.ingestion.corpus_index --chunks fixture-chunks.jsonl --qdrant-path qdrant \
    --model-path <Qwen snapshot> --verify
```

The fixture (83 MB) and the index (784 MB) are kept outside Git, in `Adhyay-Workspace/n01-fixture`.
