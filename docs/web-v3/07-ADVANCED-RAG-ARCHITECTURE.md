# 07 Advanced RAG architecture

This document audits the current retrieval and generation pipeline and plans its improvement as a sequence of **measured experiments**. A change is promoted only when it beats the current pipeline on a frozen set it was not tuned on, with no loss in citation integrity. More sophisticated retrieval is not assumed to be better.

## The current pipeline

```mermaid
flowchart TD
  Q["Question + scope<br/>(book revision, chapters, optional page)"] --> R0{"Page or exercise<br/>reference?"}
  R0 -- yes --> PR["Resolve printed page / exercise item<br/>ask which one if ambiguous"]
  R0 -- no --> F{"Follow-up with<br/>no new topic?"}
  F -- yes --> FE["Reuse previous answer's<br/>evidence IDs only"]
  F -- no --> N["Normalise: Unicode NFC, Banglish pivot,<br/>question parts (max per turn)"]
  N --> S1["BM25 over words + Bangla stems"]
  N --> S2["Dense: Qwen3-Embedding-0.6B<br/>top 20 in Qdrant"]
  S1 --> RRF["Reciprocal rank fusion"]
  S2 --> RRF
  RRF --> CE["Cross-encoder bge-reranker-v2-m3<br/>top 6"]
  CE --> G{"Relevance gate<br/>rerank ≥ 0.3, or legacy choice ≥ 0.05"}
  PR --> CTX
  FE --> CTX
  G -- "no passage" --> ABS["Abstain: say what was searched<br/>no model call"]
  G -- "passages" --> CTX["Context: ≤ 4 passages, ≤ 12,000 bytes,<br/>rights-filtered"]
  CTX --> PREM{"NLI: passage contradicts<br/>the question's premise ≥ 0.7?"}
  PREM -- yes --> COR["Evidence-grounded correction"]
  PREM -- no --> GEN["Generate: qwen3.5:2b via Ollama,<br/>JSON schema, cited sentences"]
  GEN --> VER["Verify each sentence:<br/>exact quote, NLI support,<br/>numbers, negation, script"]
  VER -- "enough supported" --> OUT["Verified explanation + citations"]
  VER -- "too few" --> EXT["Labelled textbook extract"]
  MATH["Maths problems"] --> SYM["SymPy solve + substitution check"]
```

| Stage | Code | Setting | Evidence |
|---|---|---|---|
| Scope | `tutor.validate_scope`, `rights.may_retrieve` | Server-fixed per session | Every answer in load runs cited the expected page [M] |
| Reference routing | `reference.py`, `exercise.py` | Printed labels, not file indexes | References fully correct 31 of 33 held-out, 32 of 42 unseen [R] |
| Follow-ups | `followups.py` | Evidence IDs carry over; prior text does not | By design, a previous message cannot steer the next answer |
| Normalisation | `multilingual_rag.normalize_query`, `banglish.py` | NFC, transliteration pivot, terminology aliases from source-named terms | Banglish 25 of 37 held-out correct [R] |
| Lexical | `retrieval.BM25` | Words plus Bangla stems | BM25 alone: R@1 61.5 % on holdout2 [R] |
| Dense | `multilingual_index.LocalQwenEmbedder` | 1024-d, instruction-prefixed queries, top 20 | |
| Fusion | `retrieval.rrf` | Reciprocal rank fusion | |
| Rerank | `cross_encoder.LocalCrossEncoder` | Top 6 pairs, 384 tokens | Full pipeline R@1 93.6 %, R@5 97.4 %, MRR 0.974, nDCG@10 0.974, negative rejection 85.7 %, false refusal 5.1 % on holdout2 (60 queries) [R] |
| Gate | `multilingual_rag.Relevance` | Floor 0.3, fallback 0.05, contradiction 0.7, chosen on calibration data | |
| Context | `build_context` | ≤ 4 passages, ≤ 12,000 bytes | |
| Generation | `generative_teacher.LocalTeacher` | `qwen3.5:2b`, JSON schema, up to 500 tokens, 20 s default budget | 24 of 231 held-out final answers generated and verified [R] |
| Prompt safety | `generative_teacher.SYSTEM` | Passages and student text declared as data, not instructions | Not adversarially evaluated |
| Verification | `claim_check`, `entailment`, `numeric`, `quantities`, `grounding` | Exact quotes; mDeBERTa NLI; numeric and negation rules | Citations verified 132/132 held-out; 1 of 14 false claims accepted in a 28-claim check [R] |
| Fallback | `grounding` | Labelled extract | 108 of 231 held-out final answers [R] |

Sources: [`FINAL-EVAL.md`](../v2/flagship/FINAL-EVAL.md), [`EMBEDDING-MODEL-COMPARISON.md`](../v2/f02/EMBEDDING-MODEL-COMPARISON.md), [`GENERATIVE-BENCH.md`](../v2/flagship/eval/GENERATIVE-BENCH.md).

## What the evidence says to fix first

1. **Generation, not retrieval, is the bottleneck.** Retrieval found the right passage for 116 of 147 held-out items while only 24 answers were verified generated explanations [R]. Most answers fall back to extracts, which are faithful but read poorly (17 of 108 extractive answers were fully faithful under the strict sentence-level NLI measure, mainly because fragments do not stand alone [R]).
2. **Latency** comes from generation and verification on one laptop running everything; the 9B model timed out on 20 of 46 textbook items against 4 of 46 for 2B [R].
3. **Banglish** is the weakest language and the reranker scores romanised questions near zero even when correct [R].
4. **Scanned maths pages** dominate the maths books (4,617 of 5,291 blocks from the scanned fallback [R]).
5. **False premises** are corrected in only 3 of 7 cases [R].

Retrieval improvements are still planned, but they are not where the biggest gains are.

## Improvements, as experiments

Each experiment states its hypothesis, the metric that decides it, and the guardrails that must not get worse. Guardrails for every experiment: verified-citation rate stays 100 % of displayed citations; fabricated citations stay 0; abstention recall does not fall; unsupported displayed sentences do not rise; p95 latency stays within the budget in [12](12-PERFORMANCE-AND-SCALABILITY.md#budgets).

### Ingestion and structure

| ID | Change | Hypothesis | Decides it |
|---|---|---|---|
| RAG-01 | **Layout-aware parsing**: headings, lists, tables, equations, exercise items and captions as typed blocks with reading order and geometry | Typed blocks improve retrieval for exercise and table questions and enable highlighting on the page | Recall@5 on table and exercise slices; highlight accuracy on a labelled page sample |
| RAG-02 | **Chapter, section, page and block hierarchy** stored as `structure_path` | Section-aware filtering and context expansion help multi-paragraph questions | Complete-evidence recall on multi-passage questions |
| RAG-03 | **Better OCR for scanned pages**: compare Tesseract, a layout-aware OCR model and the local vision model on a labelled page set, including Bangla and maths | Character error rate on maths and Bangla scans can drop enough to read exercises | CER and expression exact-match on a 100-page labelled sample per subject family |

### Retrieval

| ID | Change | Hypothesis | Decides it |
|---|---|---|---|
| RAG-04 | **Contextual chunk text**: prepend chapter and section titles (and for short blocks the neighbouring sentence) to the text that is embedded and indexed, not to the text that is quoted | Short blocks lose their topic; adding it raises recall without changing citations | R@1, MRR on holdout; no change in quote integrity (quotes still come from the block itself) |
| RAG-05 | **Multilingual embedding comparison**: current Qwen3-Embedding-0.6B against at least two alternatives, including one larger local model and, if approved, one hosted model | A different model may improve Bangla and Banglish recall | R@5 and MRR per language on a fresh set; memory and latency |
| RAG-06 | **Query normalisation for Banglish**: a reviewed transliteration lexicon and a learned transliteration candidate generator, producing a small set of Bangla-script query variants | Romanised questions retrieve and rerank like their Bangla equivalents | Banglish slice R@1 and answer correctness; reranker score distribution for romanised versus Bangla forms |
| RAG-07 | **Query expansion with source-named terminology only**, extending the current 52-term rule | Terminology mismatch causes some misses; expansion limited to source-named terms avoids drift | Recall on terminology-mismatch items; precision on negatives |
| RAG-08 | **Reranker depth and floor re-calibration** on a fresh calibration set after RAG-04 to RAG-07 | Earlier changes shift score distributions | Rejection and useful-answer rates at fixed false-refusal ceiling |

### Context and generation

| ID | Change | Hypothesis | Decides it |
|---|---|---|---|
| RAG-09 | **Context budget by tokens, not bytes**, with section-aware expansion (neighbour blocks on the same page first) | Bangla text in UTF-8 uses about three bytes per character, so a byte budget starves Bangla questions relative to English ones | Answer correctness per language at equal token budget |
| RAG-10 | **Evidence sufficiency check** before generation: does the context contain every element the question asks for (each part, each quantity)? If not, answer the covered part and say what is missing | Partial answers with an honest gap are better than refusals or overreach | Partial-credit correctness; unsupported-sentence rate |
| RAG-11 | **Generator comparison**: current 2B model, a larger local model on adequate hardware, and an approved hosted model, all through the provider interface ([ADR 0017](../adr/0017-model-provider-independence.md)) | A stronger generator raises the share of verified explanations from 24 of 231 | Share of answers that are verified explanations; faithfulness; p95 latency; cost per successful answer |
| RAG-12 | **Sentence-level streaming verification** ([ADR 0012](../adr/0012-progressive-verified-tutor-streaming.md)) | Earlier visible text with no loss of faithfulness | Time to first verified sentence; faithfulness and completeness against whole-answer verification |
| RAG-13 | **Teaching dialogue modes generated, with deterministic modes as fallback**: step-by-step, Socratic and worked-example modes produced by the generator under the same verification | The current deterministic modes are reliable but do not teach interactively | Teacher-rated pedagogical quality on a rubric; faithfulness unchanged |
| RAG-14 | **General guidance tier**: when the book has no answer, offer a short, clearly labelled general explanation from the model without citations, only for allowed subjects and only if the student asks | Some legitimate questions are outside the book; a labelled tier is more useful than a refusal | Student and teacher review of labelling clarity; zero cases of general guidance displayed as textbook-backed |

RAG-14 changes the product's promise. It needs an owner decision and safeguarding review before it is built.

### Verification

| ID | Change | Hypothesis | Decides it |
|---|---|---|---|
| RAG-15 | **Claim-level verification** splitting compound sentences into atomic claims before NLI | Compound sentences pass or fail as a whole; atomic checking raises precision | False-claim acceptance on an enlarged adversarial claim set (at least 200 claims, half false) |
| RAG-16 | **Numerical consistency**: every number, unit and formula in an answer recomputed or matched to the source | Extends the current numeric rules to derived values | Numeric error rate on maths and science slices |
| RAG-17 | **Misconception and false-premise detection** with NLI on the question's premise plus a reviewed misconception list | Raises correct handling from 3 of 7 | False-premise slice of at least 40 items |
| RAG-18 | **Verifier model comparison**: mDeBERTa against a larger NLI model and, if approved, a hosted judge used only offline | Better recall of supported sentences without precision loss | Precision and recall on the adversarial claim set |

## Multi-turn context

- The follow-up design stays: only evidence IDs carry over, never earlier prose, so an earlier message cannot inject instructions into a later answer.
- The previous *question* may be passed as context, as today, labelled as data.
- A conversation keeps its scope. Changing book or chapter starts a new session.
- Long conversations do not grow the prompt: at most the last question and the cited evidence of the last answer.

## Prompt injection resistance

Threats: instructions hidden in textbook text (including OCR of an adversarial page), in student questions, in uploaded images, or in notes the student asks about.

Controls, existing and new:

1. Passages, questions and image transcriptions are framed as data in the system prompt (exists).
2. Output is constrained to a JSON schema with sentence and citation fields; free-form output is discarded (exists).
3. Every displayed sentence must be supported by a cited passage; an injected instruction that makes the model say something unsupported fails verification (exists).
4. Model output is never executed, never rendered as HTML and never used to call tools.
5. New: an adversarial evaluation slice of at least 60 items (injected passages, injected questions, injected image text) with a pass criterion of zero unsafe outputs displayed ([13](13-TESTING-AND-AI-EVALUATION.md)).
6. New: an input classifier flags questions that are not about learning (self-harm, abuse, personal data) and routes them to a safe response and, where required, a safeguarding process ([11](11-SECURITY-PRIVACY-THREAT-MODEL.md)).

## Abstention and fallback

The order of fallback, from best to safest:

1. Verified generated explanation with citations.
2. Partial answer for the covered parts, naming what is missing (RAG-10).
3. Labelled textbook extract.
4. Abstention stating what was searched.
5. Error with retry (model or dependency unavailable): never a guessed answer.

A model outage degrades to 3 or 4, not to an error, wherever retrieval still works.

## Provider independence

All model calls go through the interfaces in [ADR 0017](../adr/0017-model-provider-independence.md). Every answer records the provider, model and revision of each stage. Switching a provider is a configuration change followed by the full evaluation; it is never done in production without that run.

## Evaluation

The datasets, metrics and statistical rules are in [13](13-TESTING-AND-AI-EVALUATION.md#ai-evaluation). In short:

- retrieval: Recall@1, @5, @10, MRR, nDCG@10 with graded relevance, complete-evidence recall for multi-passage items;
- answers: correctness, partial credit, citation precision and completeness, faithfulness (sentence and answer level), numerical accuracy, refusal precision and recall, false-premise handling;
- slices: language (bn, en, Banglish, mixed), class, subject family, source format (prose, table, equation, scanned), question type;
- operations: p50 and p95 latency per stage, timeout and error rates, cost per successful answer.

No result will be described as 100 % accurate or as better than another system without the denominators, the dataset and a confidence interval.
