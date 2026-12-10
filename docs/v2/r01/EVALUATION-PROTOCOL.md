# R-01 evaluation protocol (v1)

**Suite:** [questions-v1.tsv](questions-v1.tsv). 112 questions: development 56 (EN 38, BN 10, Banglish 8) and holdout 56 (same mix, different questions). Frozen in Git **before** any R-01 change (SHA-256 `59fbe5fc…843`).

**Source:** Adhyay's two self-authored demonstration books (58 pages, the same 29 topics in English and Bangla). This is **synthetic evaluation**, not NCTB textbook evaluation. The questions were written by the development agent and checked against the page text. **No teacher has validated them.**

**Columns:**
- `parts`: the gold page per required part of the question. `|` separates parts; `-` marks a part the books do not cover.
- `expect`:
  - `answer`: answer every part;
  - `partial`: answer the covered part and say what is not covered;
  - `abstain`: no answer;
  - `correct`: false premise; answer with the page that contradicts it.
- `follow_up_of`: the previous turn in the same conversation.

**Categories:** single, multi_part, comparison, multi_page, partial, false_premise, unanswerable, ambiguous, follow_up, math.

**Rules:**
- Changes are chosen on **development only**.
- Holdout is run once, at the end, on the frozen final configuration, and is never used to choose anything.
- The F-02 holdouts (consumed) are not used.

**Measured on the full AI Teacher pipeline:** retrieval plan, then the extractive answer, then citation and claim verification, as served. Retrieval-only figures are reported separately.

| Metric | Definition (automatic, no human judge) |
|---|---|
| R@1 / R@5 | A gold page of any part is the first / in the first five ranked passages (answerable questions) |
| Part coverage | Share of the covered parts whose gold page is cited in the answer |
| Correct answer | `answer`/`correct` questions: answered, every citation on a gold page, and every covered part cited |
| Correct partial | `partial` questions: answered as `partial`, the covered part cited, nothing cited for the uncovered part |
| Correct abstention | `abstain` questions: no answer (`not_found`/`unsupported`) |
| False answer | An `abstain` question answered |
| Unnecessary refusal | An `answer`/`partial`/`correct` question not answered |
| Unsupported claims | Answer claims whose citation is not on a gold page (answerable) |
| Citation validity | Every citation re-verified against the stored page text (the server's own check) |
| Premise correction | A `correct` question answered with the correction notice and the contradicting page |
| Latency | Retrieval and full answer time per question |

**Models:** local only.
- Qwen3-Embedding-0.6B and BGE-reranker-v2-m3, both on CPU during development, so as not to compete with the library embedding on the GPU.
- The mDeBERTa NLI model for premises.
- No paid calls.
