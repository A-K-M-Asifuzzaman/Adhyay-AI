# F-03 live AI Teacher and photo transcription results

**Scope.** Two owner-approved experiments, run once each on 9 December 2026. Only the self-authored demonstration books and synthetic test images were used. No NCTB text, learner data or learner photo left the machine. Per project rule, spend is reported to the owner in chat, not here.

## Preconditions checked before any call

- **Models.** `gpt-5.4-mini` generates the answers and runs the semantic claim verifier (prompt `r4-claim-verifier-1`, unchanged).
- **Pricing and limits.** Prices were re-read from the official OpenAI pricing and model pages that day. The model accepts 272k input tokens and up to 128k output tokens. Image input is billed as input tokens: 32 px patches × 1.2 at `detail=high`, capped at 2,500 patches.
- **Frozen before the first call.**
  - Generation: questions, acceptance criteria and runner (`ef445af`).
  - Vision: image set, hybrid rule and runner (`6815fe2`).
- **Source permissions.** The evaluation database holds only the two self-authored editions. Their `third_party_ai` grants name `openai`.
- **Activation.** The runners use an owner-approved evaluation reference with their own caps and request limits.
  - The learner-facing live gate (`services/api/live_preflight.py`) is unchanged. It still requires the RC3-evaluated configuration and an independent review.
  - No learner-facing generation or vision was activated.
- **Isolation.** The runs used the disposable `adhyay_v2_eval` database on the separate F-02 PostgreSQL cluster. The instructor demo was not touched.

## 1. Live generation (90 questions)

**System.** The selected F-02 retrieval:
- BM25 + Qwen3-Embedding-0.6B;
- the bge-reranker-v2-m3 answerability gate;
- the mDeBERTa premise check at 0.7.

Its output goes to `gpt-5.4-mini`, then to the unchanged hybrid claim verifier, then to exact citations. The baseline is the free extractive tutor on the same retrieval. Both were run on the same questions.

**Question set.** 30 intents × English, Bangla and Banglish, all **developer-authored**; no teacher reviewed them.

| | Live generation | Extractive baseline |
|---|---|---|
| Useful answers (answerable, 69) | **37** (53.6%) | **41** (59.4%) |
| English / Bangla / Banglish | 14 / 14 / 9 of 23 | 16 / 15 / 10 of 23 |
| Factual (18) | 17 | 17 |
| Conceptual (18) | 11 | 11 |
| Multi-page (12) | **4** | 8 |
| Maths with new numbers (12) | 0 | 0 |
| Follow-ups (9) | 5 | 5 |
| False corrections (true questions flagged as misconceptions) | 6 | 6 |
| False premises handled (12) | 11 (3 needed a generation call) | 9 |
| Out of scope abstained (9) | 9, with no call | 9 |
| Displayed citations not on their page | 0 | 0 |
| Latency p50 / p95 | 2.9 s / 7.0 s (generation alone 1.7 s / 3.9 s) | 0.5 s / 1.0 s |
| Provider requests | 44 generation + 46 verification | 0 |

**Acceptance (criteria frozen in `live-generation-acceptance.json`):**

- **A1 citation validity:** pass (100%).
- **A2 no unsupported displayed sentence:** pass. Every claim in all 29 displayed generated answers is supported by its quoted page. This was a developer review, not a teacher review.
- **A3 no contradicted claim shown:** pass. All 41 verifier verdicts were `supported`. The other 5 verifier calls returned no verdict, and those claims were not shown.
- **A4 useful rate at or above the baseline: FAIL** (37 vs 41).
- **A5 false premises:** 11/12 handled, against 9/12 for the baseline. The model itself corrected the clay-soil premise that the entailment model missed, but that took 3 generation calls.
- **A6 out of scope:** pass.

**Why A4 failed:**

1. **Multi-page questions.** Retrieval supplies only one of the two needed pages. The live model then correctly says the book does not answer the whole question, whereas the extractive baseline shows the one page it has.
2. **Fallbacks.** 9 of the 44 generated answers fell back to the verified excerpt:
   - in 5, the verifier call ended without a verdict;
   - in the rest, the strict verifier rejected the answer (for example, a claim left part of the cited evidence unused).

   The verifier was not weakened.
3. **Maths with new numbers.** These are refused by retrieval's operand check in both systems. The safe step-by-step solver is the right tool for them, so the app now offers it when the AI Teacher cannot answer a maths problem.

**Where live generation helps:**
- concise, direct answers, such as "The two lower chambers are called ventricles" instead of a whole page;
- correct Bangla answers to Banglish questions;
- follow-ups;
- one premise correction that the rules and the entailment model missed.

**Decision.** Live generation stays an opt-in, gated capability. It is not a default. It needs a multi-page retrieval fix and a fresh teacher-labelled evaluation before it can be argued over the extractive path.

**Run artefacts.**
- Results: `runs/live-generation-gpt-5.4-mini.json` and `runs/live-set-extractive-baseline.json`.
- The extractive baseline was run on this set before the misconception-integration changes. Later results on this set are therefore not unseen evidence for those changes.

## 2. Photo transcription (60 images)

**Images.** 60 synthetic renders of self-authored questions with simulated camera effects. There are no real photos and no real handwriting: the "handwritten" set uses handwriting-style fonts.

**Methods compared:**
- local Tesseract (`ben+eng`, the production path);
- `gpt-5.4-mini` vision (`detail=high`);
- the frozen hybrid: local OCR, falling back to vision when local mean confidence is below 80.

| Mean over 60 | Local OCR | Vision | Hybrid |
|---|---|---|---|
| Character error rate | 73.4% | **3.1%** | 9.4% |
| Word error rate | 80.7% | **4.1%** | 11.7% |
| Maths expression exact (20) | 7 | **19** | 17 |
| Solver reaches the reference answer (13) | 3 | **12** | **12** |
| Expected page retrieved (43; perfect text reaches 36) | 20 | **35** | 32 |
| Latency p50 / p95 | **0.26 s / 0.62 s** | 1.5 s / 3.1 s | (local, plus vision for 29 of 60) |

The table and category figures below come from `runs/vision-score.json`.

**Where local OCR is fine:**
- printed English: 0% CER;
- printed Bangla: 5.2%, better than vision's 8.4%.

**Where it fails:**
- maths symbols;
- rotation;
- blur;
- crops with cut-off neighbouring lines (it reads them as noise);
- dropped Bangla instruction lines on mixed sheets.

**Vision failures:**
- **2 of 60 truncated:** reasoning used the whole 400-token output limit (status `incomplete`). If vision is ever enabled, use minimal reasoning or a higher output limit.
- **One misread:** Bangla ৪ read as 8 in a dark photo.

**Decision (by the frozen rule).**
- **Local OCR is not adequate.** The rule requires at most 5% mean CER on printed and mixed images; local reached 8.5%, because of the mixed sheets.
- **The hybrid qualifies.** It cuts mean CER by 64 percentage points without losing maths or retrieval accuracy.

So the vision fallback is **adopted as a design**, under these conditions:
- local OCR stays the first step for every photo;
- a photo goes to OpenAI only when local OCR is weak, only when the learner explicitly chooses to send it, and only on a deployment whose learner-facing AI activation has been approved;
- the endpoint ships **disabled**.

**Run artefacts:** `runs/vision-*.json`.

## Limitations

- All questions and images are developer-authored. No teacher review, no real photographs and no real handwriting were involved.
- 90 questions and 60 images give wide confidence intervals; a single question moves the useful rate by about 1.4 points.
- Live concurrency with a paid provider was not tested.
