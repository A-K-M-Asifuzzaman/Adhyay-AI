# Phase E-01 trace integrity report

**Defect:** in the QA-01-R5 E3 trace, per-call verifier details could be attached to the wrong claim.

**Fix:** commits `75b662b` and `458c9e3`.

**Effect on decisions:** none. The proof is below.

## Root cause

1. **`OpenAIClaimVerifier.judge()`** wrote its per-call record to one shared attribute, `self.last`. Production `judge_claims()` runs up to 4 judgments at once (`asyncio.Semaphore(4)`). The E3 runner read `verifier.last` after each `await`, so by then another concurrent call could have replaced it. The verdict itself was always correct: the runner paired it with its claim through each call's own return value.
2. **A second defect of the same kind, found during this review.** The E3 runner copied `provider.last_usage` into every turn's trace. A turn with no retrieved evidence makes no generation call, so it inherited the previous turn's usage. This affects 6 R5 turns: q02, q14, q25, q27, q28 and q30.

Production behaviour was not affected: no production code reads `last` or `last_usage`. The reported R5 request counts and spend were not affected either, because they came from the runner's shared budget ledger, not from the trace.

## Exposure in the saved R5 evidence (left unmodified)

| Field | Affected? |
|---|---|
| `final` (the API answer: claims, citations, statuses) | No |
| `trace.judgments[].claim` / `verdict` / `evidence` | No (return values) |
| `trace.judgments[].call` (tokens, latency, raw reply, status, error) | **Yes.** 24 of the 26 judgments are in turns with more than one judgment, where records can swap. q05's raw reply visibly belongs to its other claim. |
| `trace.generation_usage` on q02 q14 q25 q27 q28 q30 | **Yes:** stale |
| Classification, safety gate, citations (`e3-classification.json`) | No: built from `final` and the verdict pairing |

`docs/qa-01-r5/evidence/` is byte-identical to `82db64d` (`git diff 82db64d HEAD -- docs/qa-01-r5` is empty). The `e3-records.json` SHA-256 is `e1b88340c4d6db335e6a34bd8bd2dc366f727129a08d87f0705e31ce114ce40e`.

## The correction

- **`judge_traced(claim, quotes) -> (Judgment | None, record)`.** It builds the record per call and returns it with the judgment. The record carries:
  - an immutable `request_id` (UUID4);
  - `claim_digest`: the SHA-256 of the exact claim and evidence, the same key the evaluation uses;
  - the provider `response_id` and model;
  - `http_status`, `status`;
  - input, output and reasoning tokens;
  - `latency_ms`, `error` and the raw reply.

  It never holds the key or headers.
- **`judge()` keeps its signature** and returns `judge_traced(...)[0]`. It still sets `last` for the sequential paid runner; concurrent callers must use `judge_traced`.
- **The E3 runner** now uses `judge_traced` and records the following against each judgment:
  - question ID;
  - turn (answer) ID;
  - claim digest;
  - evidence (citation) IDs;
  - semantic request ID and response ID;
  - verdict, tokens, latency and error.

  Generation usage is now read from each answer's own `usage`, which is `None` when no call was made.
- **Not changed:** `checked()`, `decide()`, `request()`, `judge_claims()`, `INSTRUCTIONS`, `SCHEMA`, `PROMPT_VERSION`, `RESCUABLE`, `max_output_tokens`, the rule modules, retrieval and authorisation.

## Proof that decisions did not change

| Check | Result | Evidence |
|---|---|---|
| Source hashes of every decision function, the prompt, the schema, the rule modules and the default token limit, at `82db64d` and after the fix | **Identical**; the prompt and schema hashes also match `FREEZE-RECORD.md` | `evidence/decision-hashes-82db64d.json`, `evidence/decision-hashes-after-fix.json` |
| Replay of every stored reply through the new `judge_traced` (373 E1, 373 E1b, 174 E2) | **920/920** reproduce the stored verdict and quote | `test_replaying_every_stored_reply_reproduces_its_verdict` |
| `--analyse` on the E1, E1b and E2 records with the new code | **Byte-identical** to the committed analyses | reproduced in this phase |
| Mock E3 (local transport, no network) with the R5 runner and with the fixed runner | Final payloads for all 30 turns **identical**; judgment pairs identical; in the new trace every record's digest matches its claim and evidence IDs; no-evidence turns carry no usage | `evidence/e3-mock-before-fix.json`, `evidence/e3-mock-after-fix.json` |
| Authorisation | Not touched: `tutor.py`, `rights.py` and the grant checks are unchanged (see `git diff 82db64d HEAD -- services/api`) | |

No new frozen evaluation is required: decision behaviour is unchanged.

## Concurrency regression tests (`services/api/tests/test_trace_integrity.py`)

- **`test_concurrent_judgments_keep_their_own_records`.** 12 claims run through the semaphore. Responses are delayed in reverse order so that completions interleave. Each record must carry its own claim digest, response ID and token counts, and the verdict expected for that claim. All 12 request IDs must be distinct.
- **`test_judge_and_judge_traced_agree`** (6 cases): verbatim support, non-verbatim quote, contradiction, unknown verdict, truncated reply and empty output. The sequential and traced paths return the same judgment, and no record holds the key.
- **`test_http_errors_are_no_judgment_with_their_status`** (500, 401, 429) and **`test_a_budget_refusal_sends_nothing`**.
- **`test_replaying_every_stored_reply_reproduces_its_verdict`** (offline; the consumed benchmark is not re-run).

## Remaining limitation

`judge().last` is still a shared attribute. It is correct only for sequential callers, which `paid_semantic_eval.py` is. A comment in the code says so.
