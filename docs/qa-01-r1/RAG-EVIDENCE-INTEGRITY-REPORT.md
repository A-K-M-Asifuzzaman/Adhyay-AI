# RAG evidence integrity (M02)

## Reproduction (before)

On the audited code, `grounding.supported_by` accepted model claims that negate or reverse their own cited excerpt. QA-01's grounding probes showed this ("does not need heat" → True; "dries slower" → True).

Measured on the new frozen held-out set with the legacy check:
- 20 of 27 contradicted claims accepted (74 %);
- 5 of 9 unsupported claims accepted;
- 12 of 13 supported claims accepted.

## What the pipeline checks

The structural protections are all unchanged and still run first:

| Check | Where | Before | After |
|---|---|---|---|
| Citation ownership, scope, revision, span and page checksum | `verify_citation` (server rebuilds every citation) | ✓ | ✓ unchanged |
| Source authorisation, post-generation re-check, replay revalidation, excerpt allowances | `tutor.py`, `rights.py` | ✓ | ✓ unchanged |
| Numeric and formula consistency, units | `numeric.check` | ✓ | ✓ (now the first step of the claim check) |
| Lexical overlap (≥ 50 % content words) | `supported_by` | ✓ (the only semantic proxy) | ✓ retained as a floor |
| Negation polarity (English, Bangla না/নয়/নেই/নাই/নি, Banglish na/noy/nai/nei) | `claim_check.assess` | ✗ | ✓ |
| Opposite terms and reversed comparisons (with converse handling) | `claim_check.assess` | ✗ | ✓ |
| Subject–object swap around a shared verb | `claim_check.assess` | ✗ | ✓ |
| Added universal quantifiers (all, always, only, সব, সবসময়, কেবল …) | `claim_check.assess` | ✗ | ✓ → insufficient |
| Added cause or condition not stated in the evidence | `claim_check.assess` | ✗ | ✓ → insufficient |
| Entity or term substitution; words absent from the evidence | `claim_check.assess` | partial (50 % overlap) | ✓ strict: any unlisted new content word → insufficient (single swap → contradicted) |
| Semantic entailment in general | — | ✗ | **✗ not claimed** |

**Verdicts:** `supported`, `contradicted`, `insufficient` and `out_of_scope`. Only `supported` passes `verify_answer`; any other verdict rejects the whole answer, so the tutor returns 503 "evidence could not be verified" and nothing is stored or shown.

**Design choice:** a deterministic, rule-based local check.
- No natural-language-inference model was added: none was approved, and English models cannot be assumed to read Bangla.
- No paid judge was used.
- No dependency or model artifact was added.
- Latency is about 0.2 ms per claim.

**Scope of the guarantee.** The check catches the listed contradiction classes and rejects anything with vocabulary outside the evidence plus a small synonym list (taken from the development set and the existing test suite, never from held-out). It does **not** understand meaning. A contradiction that uses only the evidence's own words, in a form outside those classes, could still pass. Examples are an unhandled antonym, or a reorder that changes meaning without a block swap around a shared verb.

## Operational gate (unchanged, and still required)

- **Production generation stays off:** the generative (OpenAI) tutor remains disabled in every delivered configuration. It needs a key, a monthly cap, a verified price and, in production, an explicit decision (see the production capability matrix).
- **Demo is unaffected:** the delivered deterministic tutor emits only verbatim `excerpt_only` claims, which this check never sees.
- **Before generative tutoring:** enable it only after human review of a larger, independently written evaluation set, preferably with an entailment model evaluated separately on English and Bangla.

## Changes to existing tests (disclosed)

| Test | Change | Why |
|---|---|---|
| `test_rag.py::test_generated_answer_cites_real_excerpts_and_verifies` | Generated claim changed to a supported restatement. **New assertion:** the old claim ("… so the water slowly disappears") is now rejected. | That inference is not stated by the excerpt |
| `test_rag.py::test_live_turn_is_verified_labelled_live_metered_and_replayable` | Generated text changed from "<excerpt> It happens at the surface." to a supported restatement | The appended sentence is not in the excerpt |
| `test_rag.py::test_support_check` | **Added** two rejections (negated and substituted claims) | Regression coverage |

No assertion was removed or weakened.

## Results

See [RAG-ADVERSARIAL-EVALUATION.md](RAG-ADVERSARIAL-EVALUATION.md). The full backend suite results are in the final regression verification.

**Closure:** *partially remediated*.
- The audited defect (negated and reversed claims accepted) is fixed and verified on frozen held-out data, with 0 false acceptances.
- General semantic verification is not achieved, so the generative route remains gated.
