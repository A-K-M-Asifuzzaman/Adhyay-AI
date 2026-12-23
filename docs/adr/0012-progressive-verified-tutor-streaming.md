# ADR 0012: Emit tutor events as work progresses, and show only verified sentences

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Awaits the independent architecture review. Implementation in W04.
- Context: `services/api/tutor.py` (`create_turn`, `read_events`), [07 Advanced RAG](../web-v3/07-ADVANCED-RAG-ARCHITECTURE.md), [12 Performance](../web-v3/12-PERFORMANCE-AND-SCALABILITY.md).

## Context

Today `POST /v1/tutor/sessions/{id}/turns` runs retrieval, generation and verification inside the request, stores the events and returns 202. `GET /v1/tutor/turns/{id}/events` then replays the stored events. The protocol already has `start`, `status`, `delta`, `citation`, `complete` and `error` events, `Last-Event-ID` replay, an owner check and a rights re-check on replay.

Because nothing is emitted until the end, a student waits in silence: 5.4 s median and 12.8 s at the 95th percentile on the held-out set, and 20 to 38 s for official books on the phone [R]. Time to first visible feedback equals total time.

A product rule constrains the fix: **an unverified generated sentence is never shown.** Streaming raw model tokens would break it.

## Decision

1. **Run the turn as a task, not inside the POST.** `POST .../turns` validates, admits and records the turn, starts the work and returns 202 immediately. The work writes events to the turn row as it goes. A per-process task is enough at pilot scale; the turn survives a client disconnect but not a process restart, in which case it ends with an `error` event that the client can retry idempotently.
2. **Emit progress early:**
   - `status: searching` when retrieval starts;
   - `status: found` with the candidate pages (labelled "checking", not yet citations) when retrieval ends;
   - `status: writing` when generation starts;
   - `status: checking` while sentences are verified.
3. **Verify sentence by sentence.** Generation is consumed as a token stream on the server. Each completed sentence goes through the existing checks (citation quote, NLI support, numbers, negation). A sentence that passes is emitted as a `delta` with its `citation`. A sentence that fails is dropped and counted.
4. **Keep the existing fallback.** If too few sentences pass, the turn ends with the labelled textbook extract, exactly as today. Sentences already shown stay shown, because each was verified on its own.
5. **The events endpoint streams live** from the turn row while the turn runs (polling the row or a notification, chosen in W04 by measurement), and replays as today when it is finished. `Last-Event-ID` works in both cases.
6. **No contract break.** Event names and payloads stay. New `status` values are additive. The Flutter app keeps working; it simply receives events earlier.

## Alternatives considered

| Option | Why not |
|---|---|
| Stream raw tokens, verify at the end, retract failures | Students would read claims that are later withdrawn; retraction is confusing and violates the product rule |
| Keep replay, only add a spinner | Does not reduce perceived wait; gives no information about what is happening |
| WebSockets | No bidirectional need; SSE already works through proxies and has replay semantics |
| A queue broker for turn tasks | Not needed at pilot scale; [ADR 0016](0016-postgres-job-queue.md) covers durable jobs if a later measurement shows turns must survive restarts |

## Consequences

- Time to first event drops to the admission and validation time (tens of milliseconds [M] in the model-free load run). Time to the first verified sentence becomes retrieval plus first-sentence generation plus one verification, measured separately ([12](../web-v3/12-PERFORMANCE-AND-SCALABILITY.md#budgets)).
- Sentence-level verification can reject sentences that would have passed in context. W04 must measure faithfulness and answer completeness against the current whole-answer verification on the frozen set before switching.
- Cancellation must stop generation on the server, not only the stream.

## Verification

- Event-order tests: `start` before `status`, every `delta` preceded by a passed verification, `complete` last.
- A property test feeds a generator that interleaves supported and unsupported sentences and asserts that no unsupported sentence is ever emitted.
- The frozen evaluation set shows no loss in verified-citation rate and no rise in unsupported displayed sentences compared with the replay path.
