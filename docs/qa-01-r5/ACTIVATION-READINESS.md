# QA-01-R5 activation readiness (Phase E)

**Scope of this assessment:** live generative RAG for the **private academic demo, on the self-authored books only**. NCTB activation, public deployment, pushes and merges are not authorised and are not assessed here.

## Evidence summary

| Requirement | Status |
|---|---|
| Frozen benchmark, all mandatory gates | **Met.** Contradicted accepted 0/83, insufficient accepted 0/25, supported accepted 58/67 (usability target of 54 also met). |
| Live end-to-end safety gate | **Met.** 0 unsupported displayed claims, 0 fabricated citations, 0 unauthorised transmissions, 0 permission bypasses, 0 budget violations. |
| Live usability | 16/22 answerable questions answered by the AI; 19/22 answered usefully; 8/8 out-of-scope questions refused |
| Spend controls | Worst-case reservation, hard cap and request limits, enforced and tested offline; no cap was approached |
| Data controls | Only granted self-authored books were sent; `store=false`; no key in any file or record |
| Software regression | Backend and Flutter suites pass; see `FINAL-EVALUATION-REPORT.md` |

## Conditions for turning it on in the private demo (owner decisions)

1. **Independent review** of this evaluation and of commits `f452a36`, `4a2e3b1`, `9e785e1` and `15663f3`.
2. **Rotate the OpenAI key** used here. It was shared in plain text in a chat session. It was only ever passed inline to the run commands and was never written to the repository or to any file.
3. **Set a monthly cap** for the demo (`openai_monthly_cap_usd`) and confirm the grants are still active.
4. **Tell the audience** that some correct answers will appear as textbook excerpts or as "not found". These fail-safe outcomes are expected: 3 fallbacks and 3 refusals in 22 answerable questions.

## Known limitations at activation

- Rule-layer false contradictions on number words, synonyms and passive voice reduce usability, especially in Bangla (23/28 supported accepted in E2, against 26/28 in English).
- On full-page excerpts, about 1 in 4 semantic checks is truncated; the system then falls back safely.
- The fallback shows unrelated excerpts next to the relevant one.
- Retrieval with the hash embedder misses some paraphrased questions.

## Not ready (outside this phase)

NCTB books, public deployment and any use without a cap. Each needs its own approval and evaluation.
