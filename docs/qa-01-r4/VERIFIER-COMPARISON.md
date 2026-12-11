# Verifier comparison (QA-01-R4)

**Measured where possible, otherwise marked "not measured".** Development sets only. The frozen R4 final set (`evidence/r4_final_eval.jsonl`) has not been evaluated by anything.

## Results on development data

These sets were used for design; the numbers are not unbiased.

| Verifier | R2 set (126): contradicted / unsupported / supported accepted | R3 consumed (102) | R4 dev (41) | Latency | Memory | Cost | Licence |
|---|---|---|---|---|---|---|---|
| R1 rules (`e02af87`) | 13/64, 1/22, 18/40 | 14/46, 1/16, 18/40 | not run | ~0.2 ms | none | none | project |
| R3 rules (`e2f381e`) | 1/64, 0/22, 30/40 | 6/46, 0/16, 21/40 | 5/18, 0/4, 7/19 | ~0.2 ms | none | none | project |
| **R4 rules, Layers B and C** (`c60a9df`) | **1/64, 0/22, 30/40** | **2/46, 0/16, 22/40** | **2/18, 0/4, 13/19** | ~0.3 ms | none | none | project |
| Local LLM Qwen 3.5 2B (Ollama), alone | 6/64, 12/22, 37/40 | not measured | not measured | median ~0.6 s/claim | ~2.7 GB | none | verify on the model card (not checked) |
| R3 rules + 2B, rescue policy (R3 run) | 1/64, **6/22**, 36/40 | not measured | not measured | ~0.6 s | ~2.7 GB | none | as above |
| Local LLM Qwen 3.5 9B | **not measured.** Loading 2.7 GB already exhausted swap and coincided with an instructor-API crash. A 6.6 GB model needs a window with the demo stopped. | — | — | — | ~6.6 GB | none | verify on the model card |
| Multilingual NLI cross-encoder (for example mDeBERTa-v3 trained on multilingual NLI) | **not measured.** No PyTorch or ONNX runtime is installed, and none is cached locally. Bangla coverage of the training data is unverified, so it must be evaluated, not assumed. | — | — | tens of ms (CPU) | ~1–2 GB with runtime | none | check the specific checkpoint (not checked) |
| OpenAI structured verifier (`gpt-5.4-mini`) via the R4 hybrid | **not measured: needs paid approval** (`PAID-EVALUATION-PREFLIGHT.md`) | — | — | ~1–2 s/claim (expected, unmeasured) | none locally | paid per claim | provider terms |

## Failure modes

| Verifier | Strength | Failure modes seen or expected |
|---|---|---|
| Rules (R4) | Numbers, units, negation, order, roles; deterministic; free; instant | Paraphrase rejected (fails safe). Bangla adjacent-noun swaps and the "নয়" homograph accepted. Framing ("it is a myth that X") accepted. Some false contradictions (existential reorderings, a Bangla stemmer defect). |
| Local 2B | Paraphrase | Too lenient on "not enough information" (admits added details). Memory pressure on this host. |
| API verifier | Expected: paraphrase, Bangla word order, framing | Unmeasured. Possible over-acceptance; cost; latency; sends excerpts to a third party (needs per-book `third_party_ai` grants; never NCTB without authorisation). Mitigated by the verbatim-quote check, rule contradictions being final, the budget and fallback. |

## Choice

1. **Default (no approval needed):** R4 rules, Layers B and C, with the verified extractive fallback.
   - The instructor demo is unaffected; it is extractive.
   - Generated answers stay off.
2. **Candidate for live RAG:** the R4 hybrid with the OpenAI verifier, if the approved evaluation passes the frozen criteria (`FRESH-EVALUATION-PROTOCOL.md`).
3. **Free alternative:**
   - local 9B (or an NLI model) evaluated in a demo-stopped window, on the same frozen protocol;
   - this needs owner scheduling and, for NLI, adding a model runtime (a dependency decision).

A multilingual model is **not** assumed to handle Bangla or Banglish. Every candidate is measured per language with confidence intervals before use.
