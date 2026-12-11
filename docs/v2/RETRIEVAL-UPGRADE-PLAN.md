# F-02 multilingual retrieval upgrade

**Scope.** Implement a measured pilot after F-01. Use the exact same authorized revision snapshot, chunker and labels in the model comparison. Begin with existing self-authored books and zero external spend. Add NCTB only after rights, technical review and assessment examples are recorded. Keep the instructor stack pinned to RC3.

| Candidate | Pilot use | Measure |
| --- | --- | --- |
| Current `hash-v1` + BM25 + RRF | Freeze existing code, lexicon, thresholds and corpus version | Baseline recalls, failure categories, out-of-scope refusal and memory |
| BM25 only | Lexical control with Bengali Unicode normalization, Bangla digits and reviewed Banglish term expansion | Strong handling of names, formulas and matching tokens |
| `intfloat/multilingual-e5-small` | First lightweight local semantic candidate. Apply the model's distinct passage and query prefixes. | Bangla/Banglish recall, truncation and quality per MB and per second |
| `BAAI/bge-m3` | Local quality candidate. Start with dense vectors. Compare its sparse lane separately. | Runtime memory and throughput on M3 Pro, then retrieval lift |
| `BAAI/bge-reranker-v2-m3` | Optional top-10 rerank ablation. Use only after measuring lift and p95 latency. | Precision, out-of-scope rejection, and confidence calibration |
| OpenAI `text-embedding-3-large` and `text-embedding-3-small` | Official provider. Quality-first large vs smaller model with fixed dimensions per index. Only if approved. | Evidence quality, multilingual delta, latency and measured per-request expenditure |

Primary references are [BGE-M3](https://huggingface.co/BAAI/bge-m3), [multilingual E5 small](https://huggingface.co/intfloat/multilingual-e5-small), [BGE reranker v2 M3](https://huggingface.co/BAAI/bge-reranker-v2-m3) and the [OpenAI embedding guide](https://developers.openai.com/api/docs/guides/embeddings). Model cards establish API shape and intended scope. The project's questions determine suitability. Before downloading any optional local weights for a later phase, pin the model artifact revision, record its license and checksum, prefer safetensors and avoid remote model code. No model was downloaded in F-01.

## Retrieval path

1. Resolve class, edition, medium, exact revision, selected chapter and optional page. Confirm the active access and processing grant and immutable source checksum. Reject any proposed scope broadening unless explicitly selected and validated.
2. Normalize Unicode, digits and spacing. Keep raw question for display only. Detect Banglish, and test deterministic expansion or an additional rewrite only when the original evidence is weak. Preserve negation, quantities and names. Deterministically decompose supported multi-part questions and require evidence for each essential part.
3. Retrieve lexical and dense candidates in the exact allowed scope. Keep model-specific Qdrant namespaces, input hashes, dimensions and revision metadata. Store source pointers rather than new unlicensed excerpts. Combine ranked lists with RRF. Apply an optional small rerank only when measured to help.
4. Calibrate the admission gate on development examples using lexical support, ranking signals, cross-topic negatives and a per-language error audit. Test the known sky-color versus water-cycle confusion with several formulations. A near neighbor is a retrieval candidate. It becomes context only after relevance and evidence-quality checks. Permit at most one bounded reformulation and re-retrieval under the same scope and latency budget. Abstain on weak or contradictory context.
5. Deduplicate overlapping spans, verify original PDF/page lineage and order sufficient independent evidence under a context ceiling. Generate via the OpenAI Responses interface only when the app gate, per-use grant and reservation all allow it. Reuse the verifier and treat evidence text as data. Deliver exact citations or faithful excerpts when generation, validation or budget fails. Re-evaluate retrieval and answer quality end to end when any context, threshold, model, rerank, retry or prompt changes.

Use persistent Qdrant server mode for a corpus-sized experiment. Start with one small local candidate and a representative authorized pilot, separately from native builds and the instructor demo. Capture peak RSS, warm and cold latency, embeddings/second, index build time and bytes on disk before growing the pilot. Avoid rebuilding embeddings when only permissions or payload metadata changed. For a paid preflight, present the current official rate for each exact model, measured input tokens, idle/retry overhead, hard maximum requests and spend, processor grant and development/frozen protocol. Wait for owner approval.

## Reproduced baseline negative

On RC3, `HybridRetriever(VectorIndex(HashEmbedder()))` with an in-memory Qdrant collection admitted pages 1, 12, 18 and 9 for “Why is the sky blue?” in the self-authored English Science chapter. The Bangla “আকাশ কেন নীল?” admitted pages 18, 1, 12 and 24 in the Bangla Science chapter. Both ranked the water-cycle page 1. The two-page Water changes book abstained for the English sky-color wording, so a passing test on that small book would miss the failure. This probe measured retrieved pages rather than displayed answers, and used only self-authored RC3 fixtures.

## Promotion

On private development questions, choose the smallest configuration that improves retrieval where the hash baseline fails. Pin it, then run the frozen assessment once with the same data split and thresholds. Require zero fabricated citations, report unsupported claims separately and check usefulness and abstention in every major language slice. Do not activate live generation from an offline retrieval result alone. [Educational evaluation protocol](EDUCATIONAL-EVALUATION-PROTOCOL.md).
