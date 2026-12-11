# ADR 0003: OpenAI as the primary embedding and generation provider

Date: 2026-10-30 (Asia/Dhaka)
Status: Accepted (product owner decision). Implemented behind off-by-default flags on 2026-11-26, see [ADR 0004](0004-rag-pipeline.md). No paid request has been made.
Contract: `1.0.0-draft.1`. ADR 0004 widens `Usage` and adds the `model_cited` claim status.

## Decision

1. The official OpenAI API is the primary provider for embeddings and generative AI.
2. Retrieval embeddings: `text-embedding-3-large` is the quality-first candidate. It is benchmarked against `text-embedding-3-small` on the same corpus and query set before one is chosen for production.
3. Grounded tutor generation uses the OpenAI **Responses API**.
4. The backend implements:
   - a provider abstraction for embedding and generation, so tests and future providers plug in without touching retrieval or tutor logic;
   - hybrid retrieval: Qdrant dense vectors plus BM25 lexical search, with results fused;
   - citation verification: every citation shown to a learner resolves to stored source text before it is returned;
   - rate limits per learner and per service;
   - usage metering and per-request cost tracking (tokens and model per call, attributed to the request).
5. The OpenAI API key lives only in the FastAPI backend's runtime secrets. It never appears in Flutter code, assets, build configuration or responses.
6. Normal automated tests use mocked provider clients. They make no network call to OpenAI.
7. No paid OpenAI request is made until the product owner authorises a bounded experiment with an explicit spending cap.

This decision carries into every later architecture and implementation plan.

## Consequences

- The Flutter client talks only to the Adhyay API. Provider errors reach it as the contract's existing errors: `quota_exceeded` (429, retryable), `dependency_unavailable`, `capability_disabled`, `timeout`. The client shows the honest state (see the Phase 0A teacher error and abstain states) and never a provider message.
- Tutor output must keep the existing stream shape: `status` stages, `citation` events, and `complete` with `answer_status`, `claims[{text, citation_ids}]`, `citations` and `limitations`. Generation is asked for structured claims mapped to retrieved chunk ids; verification runs on the server before `complete` is sent.
- Qdrant stays a rebuildable derived index (ADR 0001); PostgreSQL remains the authority for content, citations and usage records.
- The embedding benchmark needs a held-out Bangla and English query set over approved content, retrieval metrics reported per model and per retrieval mode (dense, BM25, hybrid), and the measured cost of indexing and querying. Its spending cap is set before it runs.
- Student data sent to the provider is minimised: no names, emails or IDs in prompts. Provider-side storage and retention settings (for example the Responses API `store` option) are chosen deliberately and documented before the first live call.

## Open questions

1. Spending cap and duration for the first authorised benchmark.
2. Which generation model the Responses API calls, and whether it differs between tutor answers and question generation.
3. Whether learners see a usage allowance (for example questions left today) or only a retryable "try again later" when a limit is hit.

## References

- OpenAI embeddings guide: https://platform.openai.com/docs/guides/embeddings
- OpenAI Responses API: https://platform.openai.com/docs/api-reference/responses
- Qdrant hybrid queries: https://qdrant.tech/documentation/concepts/hybrid-queries/

These describe the intended integration; they do not show that it exists.
