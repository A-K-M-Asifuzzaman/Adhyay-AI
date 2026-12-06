# Live generation and vision preflight (F-03)

**Status: awaiting a separate owner approval.** The approved embedding and Jev ceilings do not cover generation or vision. Following the project rule, prices, costs and ceilings are given to the owner directly, not written here. The runtime ledger (`ai_ledger.py`) enforces whatever ceiling is approved.

## 1. Live AI Teacher generation (`gpt-5.4-mini`, hybrid verification unchanged)

What runs:
- the full RC3/F-02 path: multilingual retrieval, then a live grounded answer, then up to 4 semantic claim checks (`gpt-5.4-mini`, prompt `r4-claim-verifier-1`), then exact citations;
- false-premise questions get the misconception correction **without** any generation call;
- out-of-scope questions abstain without any call.

| Bound per answer (ledger reservation) | Value |
|---|---|
| Generation input | ≤ 12,000 tokens (context ≤ 12 KB, 4 passages) |
| Generation output | ≤ 800 tokens |
| Claim checks | ≤ 4 × (≤ 12,000 input, ≤ 200 output) |
| Measured in R5 E3 (30 live answers) | Generation about 650 input / 80 output tokens; checks about 300 / 50 |

| Option | Questions | Answers | Paid requests (max) |
|---|---|---|---|
| **Minimum meaningful** | 30 new teacher-style questions, frozen before the run (English 10, Bangla 10, Banglish 10; 20 answerable, 10 not) | 30 | 150 |
| **Larger** | 90: the same intents in all three languages | 90 | 450 |

**Acceptance (new; to be frozen with the set):**
- no unsupported displayed sentence;
- no fabricated citation;
- useful-answer rate at or above the extractive baseline on the same questions;
- contradicted claims never shown.

**Stopping rules:**
- stop on the ceiling or the request limit;
- no retries;
- stop after the first wrong citation and report it.

Prerequisites: the live gate (`ADHYAY_LIVE_ACTIVATION=approved`, the independent review reference, every limit), a private key file, and the self-authored books only (their grants name `openai`).

## 2. Photo question vision (`gpt-5.4-mini` image input)

Server OCR (Tesseract, Bangla+English) already reads typed and printed questions locally at no per-request cost. Vision would be evaluated only for what OCR cannot do: handwriting, diagrams and mixed layouts.

| Bound per photo | Value |
|---|---|
| Image | Downscaled to ≤ 2048 px (the app already does this); image tokens to be confirmed from the official vision pricing before the run |
| Prompt | ≤ 400 tokens: "transcribe the question exactly; do not answer" |
| Output | ≤ 400 tokens |

| Option | Photos | Paid requests |
|---|---|---|
| **Minimum meaningful** | 20 photographs of self-authored printed and handwritten questions (no student data, no NCTB pages) | 20 |
| **Larger** | 60 | 60 |

**Measure:**
- character error rate against hand-typed references, compared with Tesseract on the same photos;
- latency.

**Decision rule:** adopt vision only for photos where OCR fails, if its error rate is clearly lower.

## Not included

- Any NCTB page or text.
- Learner photos.
- Live concurrency with paid providers.
- Generation for the misconception correction, which stays extractive by design.
