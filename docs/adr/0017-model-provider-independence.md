# ADR 0017: Model providers behind one interface, and a separate inference service

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Revised on 24 December 2026 after the independent audit. Needs a person's acceptance. **Amends [ADR 0003](0003-openai-provider.md) only if the product owner accepts it**; until then ADR 0003 stands.
- Context: [07 Advanced RAG](../web-v3/07-ADVANCED-RAG-ARCHITECTURE.md), [12 Performance](../web-v3/12-PERFORMANCE-AND-SCALABILITY.md).

## Context

ADR 0003 made the OpenAI API the primary embedding and generation provider, with the key on the backend only, mocked tests and no paid call without an approved cap. Since then the project has built and evaluated a local stack: Qwen3-Embedding-0.6B, bge-reranker-v2-m3, an mDeBERTa NLI model and `qwen3.5:2b` through Ollama. That stack produced the recorded evaluation [R]. No paid call has been made. Several providers now exist in the code with different interfaces.

Loading the embedding and reranking models in the API process cost about 2.1 to 2.3 GB of resident memory per process in the F-02 load runs [R]. Running several API workers would multiply that.

## Decision

1. Define four provider interfaces in the backend: `Embedder`, `Reranker`, `Entailment` and `Generator` (with streaming), plus `Ocr` and `Vision` for W05. The API depends on the interfaces only. Each implementation declares its model identifier and revision, which are recorded with every answer.
2. Implementations: local (current models), OpenAI (existing code, off by default), and a deterministic test double. Others can be added behind the same interface after the same evaluation.
3. **Provider choice per capability is an evaluation outcome**, decided by the frozen evaluation set, latency budgets and data-protection terms, and approved by the owner. A paid provider stays off until the owner approves a capped run, as ADR 0003 requires.
4. **Inference service.** When the API runs more than one worker, the local embedding, reranking, NLI and OCR models move into one internal service process, called over HTTP on a private network. In development they may stay in-process. Prompts, scopes, citation checks and policy stay in the API. The service receives textbook passages and students' questions, so:
   - **Authentication:** every call carries a secret shared by the API, the worker and the service, read from a secret file. The service refuses to start without one and compares it in constant time. Its port is not published on the host.
   - **Logging:** the same allowlist as the API (route, status, duration, model, sizes). Never a passage, question, prompt or output, including in error reports.
   - **Address rule:** `generative_teacher.py` and `vision_exercise.py` accept a model address only on loopback today. That is the right default and stays for development, but it cannot reach another container. Production replaces it with an exact allowlist: loopback, or the one configured internal service name. Anything else, including a public address, stops start-up. The check is replaced in the same change that adds the authentication, not before.
5. Textbook passages are sent to an external provider only for revisions whose grant allows `third_party_ai` for that named processor ([14](../web-v3/14-CONTENT-PERMISSIONS-AND-REVIEW.md)). Student text is sent only under the data-processing terms recorded in [11](../web-v3/11-SECURITY-PRIVACY-THREAT-MODEL.md).

## Alternatives considered

| Option | Why not |
|---|---|
| Keep OpenAI as the fixed primary | No NCTB book allows third-party AI processing, and the local stack is the only one evaluated; fixing the provider before evaluation is backwards |
| Local only, forever | Generation quality and latency on the current machine are the main product weaknesses; a hosted option must stay available for evaluation |
| A third-party orchestration framework | Adds abstractions over a small, already-tested pipeline |

## Consequences

- Model swaps become configuration plus an evaluation run, not code changes.
- One more internal process to deploy and monitor.

## Verification

- Calls without the secret, or with a wrong one, are refused; a public model address fails start-up; a log-capture test finds no passage or question text.
- Contract tests for each interface run against the test double and, in a scheduled job, against each configured implementation.
- Every stored answer records provider, model and revision; a test asserts this.
