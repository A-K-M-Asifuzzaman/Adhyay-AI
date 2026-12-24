# ADR 0012: Emit tutor events as work progresses, and show only verified sentences

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Revised on 24 December 2026 after the independent audit. Needs a person's acceptance and the owner's agreement. Implementation in W04.
- Context: `services/api/tutor.py` (`create_turn`, `read_events`), [07 Advanced RAG](../web-v3/07-ADVANCED-RAG-ARCHITECTURE.md), [12 Performance](../web-v3/12-PERFORMANCE-AND-SCALABILITY.md).

## Context

Today `POST /v1/tutor/sessions/{id}/turns` runs retrieval, generation and verification inside the request, stores the events and returns 202. `GET /v1/tutor/turns/{id}/events` then replays the stored events. The protocol already has `start`, `status`, `delta`, `citation`, `complete` and `error` events, `Last-Event-ID` replay, an owner check and a rights re-check on replay.

Because nothing is emitted until the end, a student waits in silence: 5.4 s median and 12.8 s at the 95th percentile on the held-out set, and 20 to 38 s for official books on the phone [R]. Time to first visible feedback equals total time.

A product rule constrains the fix: **an unverified generated sentence is never shown.** Streaming raw model tokens would break it.

## Decision

1. **Run the turn as a task, not inside the POST.** `POST .../turns` validates the request, takes a place in the queue, records the turn and returns 202 at once. If the queue is full it answers 429 at once, instead of holding the request for up to 6 s as today. The work writes each event to the turn's stored event list **before** the event is sent, so a reconnecting client always replays exactly what was shown. A per-process task is enough at pilot scale; the turn survives a client disconnect but not a process restart (decision 7).
2. **Emit progress early, with the stages the contract already has.** `StatusData.stage` allows only `retrieving`, `answering` and `verifying`:

   | Moment | Event |
   |---|---|
   | The task starts, or waits for its turn in the queue | `start` |
   | Retrieval starts | `status: retrieving` |
   | Generation starts | `status: answering` |
   | The first sentence goes to the checks | `status: verifying` |

   Candidate pages are **not** sent before they are checked. They would need a new payload, and could send a student to a page the answer then refuses to use. New stages or payloads are a contract change under [06](../web-v3/06-API-CONTRACTS.md#versioning): the current app shows a stage it does not know as "Starting", which would move its progress label backwards.
3. **Verify sentence by sentence.** Generation is consumed as a token stream on the server. Each completed sentence goes through the existing checks (citation quote, NLI support, numbers, negation). A sentence that passes is emitted as a `delta` with its `citation`. A sentence that fails is dropped and counted. A sentence that refers back to a dropped one ("but", "therefore", "this" and their Bangla equivalents at the start) is held to the same check with the sentences already shown as its context, and dropped if it no longer stands. The reader's right to the book is checked again before each `delta`; if access has ended, the turn ends with an `error` event.
4. **Keep the existing fallback.** If too few sentences pass, the turn ends with the labelled textbook extract, exactly as today. Sentences already shown stay shown, because each was verified on its own.
5. **The events endpoint streams live** from the turn row while the turn runs (polling the row or a notification, chosen in W04 by measurement), and replays as today when it is finished. `Last-Event-ID` works in both cases. While nothing else is sent, the server writes an SSE comment line at least every 10 seconds: the app gives up after 15 seconds without data, and proxies have similar limits.
6. **No contract break.** Event names, stages and payloads stay as they are. The Flutter app receives the same events, earlier.
7. **Recovery after a crash or restart.** Without this, a turn whose process dies stays "running" for ever.
   - The turn row gains `lease_token` and `lease_expires_at`. The task renews its lease every 10 seconds for 30 seconds ahead.
   - Every event write names the lease token and fails if the lease has passed to someone else, so a task that was only slow cannot add events after its turn was closed.
   - Each API process sweeps at start-up and every 15 seconds. It closes turns whose lease has expired by writing an `error` event with a retryable code, in the same transaction that marks the turn failed. `FOR UPDATE SKIP LOCKED` keeps two sweepers from closing one turn twice.
   - The learner sees the sentences already shown, a clear "the answer was interrupted" message and a retry button. Retry is a new turn. Repeating the old `Idempotency-Key` returns the failed turn and never runs it again.
   - On an orderly shutdown the process stops accepting turns, waits up to 20 seconds, then closes what is left the same way.

## Alternatives considered

| Option | Why not |
|---|---|
| Stream raw tokens, verify at the end, retract failures | Students would read claims that are later withdrawn; retraction is confusing and violates the product rule |
| Keep replay, only add a spinner | Does not reduce perceived wait; gives no information about what is happening |
| WebSockets | No bidirectional need; SSE already works through proxies and has replay semantics |
| A queue broker for turn tasks | Not needed at pilot scale; [ADR 0016](0016-postgres-job-queue.md) covers durable jobs if a later measurement shows turns must survive restarts |

## Consequences

- Time to first event drops to validation plus one database write, because the 202 now comes before the queue. That is what the 300 ms budget measures. Time spent waiting in the queue is reported separately and counts toward the full-answer budget. Time to the first verified sentence becomes retrieval plus first-sentence generation plus one verification, measured separately ([12](../web-v3/12-PERFORMANCE-AND-SCALABILITY.md#budgets)).
- Sentence-level verification can reject sentences that would have passed in context. W04 must measure faithfulness and answer completeness against the current whole-answer verification on the frozen set before switching.
- Cancellation must stop generation on the server, not only the stream.

## Verification

- Recovery tests: kill the process during retrieval, during generation and between two sentences; within 45 seconds the turn has exactly one final event, a reconnecting client receives everything shown before, and no event follows the final one.
- A slow-task test: a task that loses its lease and wakes up later cannot write another event.
- A silence test: with a generator that says nothing for 30 seconds, the current Flutter client stays connected.
- Event-order tests: `start` before `status`, every `delta` preceded by a passed verification, `complete` last.
- A property test feeds a generator that interleaves supported and unsupported sentences and asserts that no unsupported sentence is ever emitted.
- The frozen evaluation set shows no loss in verified-citation rate and no rise in unsupported displayed sentences compared with the replay path.
