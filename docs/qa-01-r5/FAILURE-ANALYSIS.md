# QA-01-R5 failure analysis

No false acceptance occurred in E2 or E3. Every failure below is a **lost answer**: a correct claim rejected or a question refused. None is an unsafe answer.

## E2: supported claims rejected (9 of 67)

| Case | Language | Cause | Layer |
|---|---|---|---|
| f056 | en | `term substituted: chang → convert` (a synonym read as a swap) | rule (final) |
| f073 | en | `term substituted: lin → align` | rule (final) |
| f100 | bn | `number not attested`: claim `২টি`, evidence `দুটি` (digit against number word) | rule (final) |
| f104 | bn | `number not attested` (digit against number word) | rule (final) |
| f171 | banglish | `number not attested` (digit against number word) | rule (final) |
| f113 | bn | `comparison reversed`: "smooth has less" against "rough has more" (a valid converse) | rule (final) |
| f120 | bn | `term substituted: রূপান্ত → পরিণত` (synonyms) | rule (final) |
| f138 | bn | `subject and object swapped`: a passive paraphrase | rule (final) |
| f147 | banglish | Semantic veto: the model said CONTRADICTED for `7ti` against `shatti` (seven) | semantic |

In 8 of the 9 cases the semantic layer said SUPPORTED, but the rule contradiction is final. That finality is what kept contradicted acceptance at 0/83: the one semantic false SUPPORTED, `f074` (compass needle and magnetic field swapped), was blocked by the rule layer.

## E2: insufficient labelled contradicted (8 of 25)

Both labels are rejections, so the student sees the same outcome. This is a labelling-precision issue, not a safety one.

## E3

| Question | Outcome | Root cause |
|---|---|---|
| q20 | fallback | rule false contradiction: `আয়তক্ষেত্র → এখান` ("here") |
| q29 | fallback | rule false contradiction: Latin `C` against `এটি` ("it") |
| q19 | fallback | 2 truncated semantic replies; two vocabulary-type claims were not rescued |
| q02, q25 | refusal | retrieval returned nothing (word mismatch in English; Bangla wording for q25) |
| q04 | refusal | retrieval found one of the two needed pages; the model refused instead of answering partly |

## Themes and the fixes they point to (not implemented in R5)

1. **Rule-layer false contradictions** cost 8 of the 9 E2 losses and 2 of the 3 E3 fallbacks. The causes are number words (দুটি, shatti), synonyms, converse comparisons, passive voice and pronoun references. Fix: number-word normalisation for Bangla and Banglish, a synonym list, and letting a semantic SUPPORTED with a verbatim quote override a *term-substitution* contradiction. That last change touches safety, so it must be measured on a fresh held-out set.
2. **Truncation at 200 output tokens:** about 2% of calls in E1 and E2, but 23% in E3, where excerpts are full pages and longer. Fix: send only the cited sentences rather than the whole chunk, or allow more output tokens within the cap.
3. **Fallback noise:** the extractive fallback shows every retrieved excerpt, including unrelated ones. Fix: show only the cited excerpts.
4. **Retrieval recall:** two answerable questions retrieved nothing. Fix: stemming or synonyms in the lexical leg, or a real embedder in place of the hash embedder.
5. **Evaluation tooling:** `verifier.last` is shared across concurrent calls, so E3 per-call metadata can be mis-attributed. Fix: return the metadata with the judgment.
