# Educational evaluation protocol

## Data and split

Create an authorized pilot spanning Classes 6–10 and several reviewed subject families. Keep source permissions, versioned PDFs, verified reference page spans and reviewer IDs in the evidence manifest with access controls. Tag each question by language, class, subject, difficulty, format, number of required pages, expected reasoning and allowed scope. For unanswerable questions record the rationale and any misleading neighboring pages.

| Axis | Required coverage |
| --- | --- |
| Language | Bangla, English, Banglish, transliteration variants and mixed notation |
| Reasoning | Direct facts, paraphrases, conceptual application, multi-page links, mathematics and scientific equations |
| Source format | Prose, lists, printed vs PDF page labels, tables, diagrams, formula glyphs and partial OCR |
| Negatives | Unanswerable, conflicting evidence, missing prerequisite, out-of-scope similar language, sky-color vs water cycle, rights withdrawal |
| Learner actions | Chapter/page scoped, selected-text prompt, user retry, incomplete network, new session and rights recheck |

Budget by target slice. Start with 60 development and 60 frozen questions for the authorized pilot as a planning minimum, with at least 15 frozen examples per primary language and explicit cross-topic negatives. Seek teacher-reviewed answers and source labels, and have a second reviewer adjudicate correctness, scope, contradictions and ambiguous questions. Use self-authored examples until NCTB permission is recorded. Group near-duplicates, translations from the same stem and same-page variants in the same split. Retain independent versions of later teacher-provided examples and run a separate NCTB holdout when permitted.

Before any comparison, freeze item IDs, approved revision hashes, reference page spans, examiner rubric and predicted metrics. Hash the files and record a dated commit. Keep frozen labels unread during tuning. Record every skip, timeout and provider error in denominators. Once a frozen set is consumed, preserve its results for regression and freeze a fresh set for new quality claims.

## Metrics and acceptance

- Report Recall@5 and Recall@10 over relevant pages, MRR for first relevant page, nDCG with graded evidence, and complete evidence recall for multi-page questions.
- Score correctness and usefulness separately, including partially correct, faithful excerpts and appropriate abstentions. Report refusal precision and recall, especially misleading-candidate negatives, and show counts by source format and language.
- Validate exact revision, page bounds, span text, hashes, claim-to-citation support and authorization. Count fabricated citations and unsupported displayed sentences separately. Do not credit merely retrieving a page when the answer uses an unsupported sentence.
- Record p50/p95 retrieval, reranker and end-to-end latency, cold vs warm, peak memory, request timeouts and token and request cost by component. Review runtime ledger vs provider usage only in a capped authorized run.
- Report denominators, intervals and examples for each material failure. Require zero fabricated citations or rights bypasses, no unresolved critical unsupported claims and an agreed quality/latency improvement over the agreed baseline. Keep numerical thresholds in the preregistered pilot record rather than tuning them after results arrive.
- For assessments and learning experiments use inter-rater agreement, item difficulty by real attempts, concept mastery calibration and pre/post transfer on consented cohorts. Avoid causal learning claims without an appropriate comparative study.

The 920 saved R5 verifier replies and 30 E3 questions are reproducible historical baselines. They are consumed evaluation material and cannot validate the next learned model or a revised retrieval context. This phase produced the protocol and corpus coverage, with no new teacher labels or paid model outputs.
