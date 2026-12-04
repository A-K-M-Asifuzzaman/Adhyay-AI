# Paid embedding comparison approval request

**Status: awaiting explicit owner approval. No paid requests were made.** This proposal covers embeddings only. It excludes generation, verifier calls, live concurrency testing and NCTB material.

The read-only preflight checked exact local-processing, full-page display and OpenAI processor grants on two authorized self-authored books. It counted 58 passages from those books and 60 developer-authored queries from the calibration split. Each model receives identical whole inputs, with no rewrites, truncated examples or additional vectors. This is a paired embedding ablation on a development resource, not a new independent holdout.

| Model | Dimensions | Document tokens | Query tokens | Cold requests | Standard input per 1M tokens | Expected cold cost |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `text-embedding-3-large` | 3072 | 14,349 | 1,716 | 2 | USD 0.13 | USD 0.00208845 |
| `text-embedding-3-small` | 1536 | 14,349 | 1,716 | 2 | USD 0.02 | USD 0.00032130 |

Pricing read on 4 December 2026 from [OpenAI large](https://developers.openai.com/api/docs/models/text-embedding-3-large), [OpenAI small](https://developers.openai.com/api/docs/models/text-embedding-3-small) and the [embeddings guide](https://developers.openai.com/api/docs/guides/embeddings). The expected cold total is **USD 0.00240975**. With a hard input limit of 16,384 tokens per model, conservative reservation rounding puts the maximum below USD 0.002462 before taxes. The proposed owner spending ceiling is **USD 0.003 across at most four requests**, with no automatic retries. Warm exact cache hits cost zero. Use a fresh, separately tracked cap if prices, approved text, inputs or snapshot change.

Before dispatch, recheck exact source SHA-256 and the named OpenAI grants, freeze the approved input and model manifests, confirm current pricing, reserve the cost and request count, and fail closed on any mismatch. The evaluated serving index remains offline-only. A later approved one-shot runner must enforce both the request limit and cumulative budget and use the backend-owned key. Client timeouts must retain their reservations and must not be retried automatically. Store exact result vectors by model, dimensions, model/config revision, input kind, text SHA-256 and source revision in a separate local evaluation namespace. Never cache learner questions persistently as part of this comparison.

**Approval requested.** Approve a single four-request comparison of the two official embedding models against these 118 authorized inputs, capped at USD 0.003 total. A subsequent generation test needs its own corpus review, fresh unseen questions, quality gate and spending approval.
