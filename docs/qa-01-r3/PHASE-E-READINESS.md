# Phase E readiness: live RAG on authorised textbooks

**Status:** prepared, **not activated**.
- No NCTB material was processed, read or sent anywhere in QA-01-R3.
- No permission was changed, and no paid or external model call was made.
- This checklist is built from the existing code and documentation only.

## What already exists

| Capability | Where | State |
|---|---|---|
| Ingestion: PDF extraction, OCR study and quality gates, chunking, mapping | `services/ingestion/` (`nctb.py`, `importer.py`, `quality.py`, `ocr_eval.py`, `mapping.py`) | Built in earlier phases. An NCTB working set from those phases exists outside the repository (`Adhyay-Workspace/nctb-data`); R3 did not touch it. |
| Human review packets and terminology | `review.py`, `review_packet.py`, `terminology.py` | Built. Review is a human step. |
| Rights: default-deny grants, audience, expiry, withdrawal, excerpt allowance | `services/api/rights.py` | Enforced on every content route; mutation-tested (QA-01, R2) |
| Hybrid retrieval: BM25 + dense + RRF, Banglish expansion, abstention | `services/api/retrieval.py` | Working. R3 fixed function words outranking content words. The current embedder is the offline hash stand-in. |
| Vector index | Qdrant client (`qdrant-client==1.20.0`), `services/ingestion/index.py` | Built; local path mode |
| Paid generation and embeddings | `openai_tutor.py`, `OpenAIEmbedder` | Disabled by default. Needs a key, a positive monthly cap and a verified price (settings validation). Per-call ledger in `Budget`. |
| Claim verification | `claim_check.py` (rules, R3 clause-level), `verify_answer` | Conservative; not semantic entailment (see `RAG-RELIABILITY-REPORT.md`) |
| Citations | Server-issued, per learner, excerpt-limited | Enforced and tested |

## Activation checklist

Every item needs the named decision or work. None is done by this phase.

| # | Step | Gate | Owner |
|---|---|---|---|
| 1 | Written authorisation for the specific NCTB books, classes and uses (display, offline, PDF download, AI excerpts) | Legal and rights | Owner and rights holder |
| 2 | Record grants for exactly those revisions (`rights.py`), with audience and expiry | After 1 | Owner |
| 3 | Select the books; confirm extraction quality (OCR gate) for each | After 1 | Team |
| 4 | Human review of extracted text and terminology (review packets) | After 3 | Team (genuine reviewers) |
| 5 | Choose the embedding model. A paid OpenAI model needs approval of cost and of sending text to OpenAI. A local model needs evaluation on this host's memory. | After 1. **Sending NCTB text to any external service needs explicit permission.** | Owner |
| 6 | Generate embeddings and build the Qdrant index for the authorised revisions only | After 2, 4, 5 | Team |
| 7 | Retrieval evaluation in Bangla and English on held-out questions written before indexing (recall@k, MRR, abstention) | After 6 | Team |
| 8 | Context engineering: answer template, citation format, refusal wording, excerpt allowance per grant | After 7 | Team |
| 9 | Live generation provider: paid (key, cap and verified price, runtime ledger) or local model | Owner approval of spend; reliability gate 10 | Owner |
| 10 | **Reliability gate:** claim verification measured on a fresh unseen Bangla and English set of generated answers. Contradiction acceptance near zero, **and** supported-claim acceptance reported (an all-rejecting verifier must fail). | After 9 | Team, with independent review |
| 11 | Runtime spending protection: monthly cap, per-turn token limit and budget-exceeded behaviour verified with a mocked provider, then one capped live smoke test | After 9 | Team |
| 12 | Enable for a named audience in a demo deployment; monitor | After 10 and 11 | Owner |

## If NCTB authorisation is still unavailable

The repository already holds authorised, self-authored demo books in English and Bangla, with recorded grants. Live RAG on them needs only:
- **Retrieval:** works today in the hybrid configuration. It is extractive: the AI Teacher answers with verified excerpts and page citations, which is genuine retrieval over the books.
- **Generation:** needs a model.

| Option | Cost | Risk on this host | State |
|---|---|---|---|
| OpenAI (existing `OpenAITutor`) | Paid; needs approval | None for memory | Built, disabled; no approval |
| Local model through Ollama (installed: Qwen 3.5 2B, 9B and 27B; `embeddinggemma`) | Free; text stays on the machine | **High.** Loading the 2B model during R3 pushed swap to its limit (15.5 of 16.4 GB). The instructor API crashed during that window (SIGBUS, the fourth time; see `DEMO-RELIABILITY.md`). | Evaluated as a claim judge only (`scripts/eval/semantic_judge.py`); not wired as a tutor |

**Recommendation:**
- Keep generation off for the instructor demonstration.
- If live generation must be shown, use a session where only the demo stack runs, on the internal disk, or with an approved paid provider.
- Either way, pass gate 10 first.
