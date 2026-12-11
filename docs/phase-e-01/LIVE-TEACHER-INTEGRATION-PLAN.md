# Phase E-01 live AI Teacher integration plan

**Status:** prepared, **not activated**. Live generation stays off until (1) an independent reviewer approves the QA-01-R5 evaluation and this package, and (2) the owner explicitly authorises activation and approves the runtime budget (`RUNTIME-BUDGET-POLICY.md`).

**Content:** the self-authored books only (`demo-selfauthored-en`, `demo-selfauthored-bn`, `demo-water`). No NCTB material.

## Workflow, mapped to what exists today

| # | Step | Implementation | State |
|---|---|---|---|
| 1 | Student selects class, subject and chapter | Curriculum screens; `TutorScope` (revision, grade, medium, book, chapters) | Built |
| 2 | Student opens AI Teacher | `teacher_screen.dart`, `ApiTutorRepository` | Built |
| 3 | Student asks a new question | `POST /v1/tutor/sessions/{id}/turns` with an idempotency key | Built |
| 4 | Backend retrieves authorised evidence | `tutor.create_turn`: `validate_scope`, rights check (`may_retrieve`, `may_send_to_ai` for every external processor), hybrid retrieval, OCR trust gate | Built |
| 5 | The model produces structured claims with citations | `OpenAITutor` (`gpt-5.4-mini`, strict schema, `store: false`, at most 4 claims, cites excerpt IDs only) | Built, off by default |
| 6 | Deterministic and semantic verification | `verify_answer` (layers A to C) and `judge_claims` / `decide` (layer D, frozen R5 configuration) | Built, off by default |
| 7 | Supported answers are displayed | Streamed only after verification (SSE: `citation` events, then the `complete` event); never streamed before | Built |
| 8 | Uncertain answers fall back to authorised excerpts or abstain | `extractive_answer` / `not_found`; no AI request when there is no evidence | Built |
| 9 | Citations open the source page | `SourcePageScreen.citation` (PDF page with the verified quote) | Built |
| 10 | Follow-ups stay in scope | A session is bound to one scope; every turn re-validates scope and rights; `allow_broader_scope` is refused | Built (each turn is answered on its own; there is no conversation memory) |

The **extractive teacher** (`ADHYAY_TUTOR=demo`) stays the default, and it is also the fallback inside the live path.

## Activation configuration (to apply only after authorisation)

```sh
ADHYAY_TUTOR=openai
ADHYAY_CLAIM_VERIFIER=hybrid
ADHYAY_RETRIEVAL=hybrid ADHYAY_EMBEDDER=hash ADHYAY_RETRIEVAL_K=4   # as evaluated in E3
ADHYAY_OPENAI_MODEL=gpt-5.4-mini ADHYAY_OPENAI_VERIFIER_MODEL=gpt-5.4-mini
ADHYAY_OPENAI_MONTHLY_CAP_USD=<owner-approved>
OPENAI_API_KEY / ADHYAY_OPENAI_API_KEY   # from the environment only; never in a file
```

- Settings validation already refuses a paid configuration without a key, a cap and a verified price. It also refuses the hybrid verifier without the OpenAI tutor.
- `scripts/demo/demo-service.sh` deliberately strips the OpenAI key and runs `ADHYAY_TUTOR=demo` with `RETRIEVAL_K=2`.
- **Recommended:** run the live teacher as a **separate stack** (its own port, database and blob directory), so the permanent instructor demo (API 8016, Auth 9199, database `adhyay_instructor_ui06r3`) is never changed. Switch the app's API base URL for the live segment only.

## Gaps to close before activation (small, listed for approval)

1. **Budget exhaustion falls back.** Today a generation `BudgetExceeded` returns HTTP 429 ("AI Teacher budget reached"), pinned by `test_exhausted_budget_is_a_retryable_quota_error`. The policy asks for the extractive answer instead (`RUNTIME-BUDGET-POLICY.md` §3).
2. **Runtime limits not yet built:** total ceiling, per-session ceiling, per-learner daily AI-turn limit, global concurrency limit (`RUNTIME-BUDGET-POLICY.md`).
3. **The app does not show `support_status`.** `Claim.fromJson` drops it, so the screen cannot label "AI explanation (verified)" separately from "textbook excerpt"; today only the limitation text says so. Add the field and a label; no contract change is needed (the field is already in the OpenAPI schema and in every answer).
4. **Answer note wording.** The note "checked for word overlap" understates the semantic check. Update it in `OpenAITutor.limitations()` when the hybrid verifier is on.
5. **Smoke test after activation:** at most 5 questions on the separate stack under the approved cap, with mobile screenshots. This is a paid step and needs its own authorisation.

None of these changes `decide()`, the prompt, the model, the token limits, retrieval or the acceptance rules. Gap 1 changes what the learner sees when the money runs out (an excerpt instead of an error), so its tests must be updated deliberately.

## Instructor demonstration script (live segment, only if activated)

1. Show the AI Teacher in **extractive mode** first (the default; always available).
2. Switch to the live stack. Ask in English: "How do the lungs take in oxygen?" Expect a verified AI explanation with page 22. Tap the citation to open the page.
3. Ask in Bangla: "জোয়ার-ভাটা কেন হয়?" Expect a verified AI explanation with page 21.
4. Ask an out-of-scope question: "Who was the first President of Bangladesh?" Expect an honest "not found", with no claims.
5. Explain the fallback: some correct answers appear as textbook excerpts, because any sentence that cannot be verified is replaced, not shown.
6. If the network or the budget fails, continue on the extractive stack; nothing in the demo depends on the live path.

These are E3 questions with known outcomes. The model is not deterministic, so wording will differ from the recorded run.
