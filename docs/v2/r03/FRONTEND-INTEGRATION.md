# AI Teacher services: frontend integration (R-03)

For the Aurora 3.0 AI Teacher workspace (U-02B). Every change is additive: today's client keeps working unchanged.

- **Contract:** `contracts/openapi.yaml`.
- **Examples:** `contracts/examples/` (`conversations.json`, `conversation.json`, `conversation-turns.json`, `turn-cancellation.json`, `feedback.json`, `capabilities.json`).
- **Learning-mode answer format:** [../r02/LEARNING-MODES-CONTRACT.md](../r02/LEARNING-MODES-CONTRACT.md).

## Common rules

- **Authentication:** `Authorization: Bearer <Firebase ID token>`, as for every `/v1` call. Missing or invalid: `401 unauthenticated`.
- **Envelope:** `{status, request_id, contract_version, data}`.
- **Errors:** `{status, request_id, contract_version, error: {code, message, retryable}}`.
- **Another learner's object** (conversation, turn, feedback) is indistinguishable from a missing one: `404 not_found`. Never show "access denied" for IDs.
- **Pagination:** `?limit=` (1–50, default 20) and `?cursor=` (opaque; pass back `next_cursor`). `next_cursor: null` means the last page.
- **Idempotency-Key** (8–128 characters, `[A-Za-z0-9_.:-]`) is required where marked. Reusing a key with the same body replays the original response.

## 1. Learning modes: what to show

`GET /v1/capabilities` → `data.tutor_modes`:

```json
"tutor_modes": [
  {"id": "explain", "available": true},
  {"id": "explain_simply", "available": true},
  {"id": "deep_dive", "available": true},
  {"id": "step_by_step", "available": true},
  {"id": "guide_me", "available": true},
  {"id": "summarize", "available": true},
  {"id": "test_me", "available": true},
  {"id": "correct_understanding", "available": true},
  {"id": "guided_lesson", "available": false},
  {"id": "hint", "available": false}
]
```

- Bind `AuroraLearningModeSelector` to the entries with `available: true`. Hide or disable the others; never send them.
- Labels: Explain, Explain Simply, Deep Learning, Step-by-Step, Guide Me, Summarize, Test Me, Correct My Understanding.
- When the paid live tutor is active, only `explain` is available: the learning modes run on the verified-excerpt path.

**Choosing a mode:**
- **Session default:** `POST /v1/tutor/sessions {"scope": …, "mode": "guide_me"}`.
- **Per turn:** `POST /v1/tutor/sessions/{id}/turns {"question": …, "language": "en", "mode": "summarize"}`. Omit `mode` to use the session's.
- One conversation can mix modes.
- The turn response reports the mode that produced the answer: `data.mode` (the `mode_applied` U-02B asked for). A follow-up can switch mode ("test me on this" → `test_me`), so show `data.mode`, not the selector's value.
- **Unavailable mode:** `503 capability_disabled`. An unknown value: `422 validation_error`.

## 2. Asking, follow-ups and SSE (unchanged, plus modes)

```http
POST /v1/tutor/sessions/{session_id}/turns
Idempotency-Key: turn-7f3a91c2
{"question": "What is global warming?", "language": "en"}
```
```json
{"data": {"id": "<turn id>", "session_id": "<session id>", "state": "completed",
          "events_path": "/v1/tutor/turns/<turn id>/events", "mode": "explain"}}
```

**Then `GET /v1/tutor/turns/{turn id}/events`** (SSE). Event names are unchanged: `start`, `status` (`retrieving` → `verifying` → `answering`), `citation`, `delta`, `complete`. The `complete` event's `data` is the `Answer`, now with optional `study` (learning modes).

**Follow-ups** need `follow_up_to: "<previous turn id>"`. These are answered from the previous answer's own verified pages, without a new search:

| Learner says (English / Bangla / Banglish all work) | What comes back |
|---|---|
| "Explain that more simply" | Explain Simply over the same evidence (`mode: explain_simply`) |
| "Explain the second point" | The second cited passage of the previous answer |
| "Give another example" | Example sentences from the same pages, if the book has them |
| "Compare them" | All passages of a two-part previous answer |
| "Continue" | The next passages of the same pages |
| "Test me on this" | A Test Me question (`mode: test_me`) |
| Guide Me: "another hint" / "show me the answer" | The next hint, or the answer (`study.reveal` becomes `immediate`) |

A follow-up that names a new topic is searched as usual. Earlier messages are never sent to any model; only evidence IDs carry over.

## 3. Conversation history and restoring a session

**List** (newest activity first):

```http
GET /v1/tutor/sessions?limit=20
```
```json
{"data": {"items": [{
  "id": "<session id>", "title": "What is global warming?", "mode": "explain",
  "book_id": "<book id>", "revision_id": "<revision id>", "chapter_ids": ["<chapter id>"],
  "grade": 7, "medium": "english", "created_at": "2026-12-11T10:00:00+00:00",
  "updated_at": "2026-12-11T10:05:00+00:00", "turn_count": 3, "available": true
}], "next_cursor": null}}
```

- `title` is the learner's rename, else their first question (60 characters).
- `available: false` means the book is no longer available to this learner. Show the item greyed with "This book is no longer available". Its turns cannot be opened.

**Open:**
- `GET /v1/tutor/sessions/{id}` returns the same fields plus `scope` (grade, medium, edition, book, revision, chapters). Use it to restore the class, subject and source context in the workspace.

**Turns, oldest first:**

```http
GET /v1/tutor/sessions/{id}/turns?limit=20&cursor=0
```
```json
{"data": {"items": [{
  "id": "<turn id>", "question": "What is global warming?", "language": "en",
  "mode": "explain", "follow_up_to": null, "created_at": "2026-12-11T10:00:00+00:00",
  "answer": { "answer_status": "grounded", "text": "…", "claims": [...], "citations": [...],
              "limitations": [...], "study": null },
  "feedback": null
}], "next_cursor": null}}
```

- Every stored answer is re-verified against the textbook pages now in force, and shown under today's display terms, exactly as SSE replay is.
- A book that is no longer available returns `403 forbidden`.
- Saved evidence that no longer verifies returns `503 dependency_unavailable`.
- **Continue** by posting a turn to the same session, with `follow_up_to` set to the last turn's `id`.

**Rename:** `PATCH /v1/tutor/sessions/{id} {"title": "Water cycle revision"}` (1–120 characters; whitespace collapsed).

**Delete:** `DELETE /v1/tutor/sessions/{id}` → `{"data": {"id": "<id>", "deleted": true}}`.
- The conversation disappears from history at once.
- Its questions, answers and feedback are erased.
- Its turn and SSE paths return 404.
- Deletion cannot be undone; ask for confirmation in the UI.
- The server keeps, without any text, a record of which textbook passages were shown and when (the daily excerpt allowance), so deleting does not reset that allowance.

## 4. Answer feedback

```http
POST /v1/feedback
Idempotency-Key: fb-<turn id>
{"turn_id": "<turn id>", "rating": "too_difficult", "comment": "Too many long words."}
```
```json
{"data": {"id": "<feedback id>", "accepted": true, "turn_id": "<turn id>",
          "rating": "too_difficult", "comment": "Too many long words.",
          "updated_at": "2026-12-11T10:06:00+00:00"}}
```

**`rating`:**
- `helpful`
- `unhelpful` (not helpful)
- `incorrect_explanation`
- `incorrect_citation`
- `too_difficult`
- `too_simple`

**Rules:**
- `comment` is optional, up to 1,000 characters.
- There is one rating per learner per answer: sending again **replaces** it (same `id`).
- `DELETE /v1/feedback/{id}` removes it.
- The current rating is returned in each turn's `feedback` in the history list.

**U-02B's suggested `{helpful, reason}` maps onto this contract:**

| U-02B | Contract |
|---|---|
| `helpful: true` | `rating: "helpful"` |
| `helpful: false` | `rating: "unhelpful"`, or a specific reason |
| `reason` text | `comment` |

Feedback is stored for review only. It never changes the model, the textbook or the verification rules; say so if the UI explains feedback.

## 5. Stopping a question (server-side cancellation)

The Stop button should cancel the work on the server, not only close the stream. The turn's ID only exists after it completes, so cancel by the **Idempotency-Key** the question was sent with:

```http
POST /v1/tutor/sessions/{session_id}/cancel
{"idempotency_key": "turn-7f3a91c2"}
```
```json
{"data": {"state": "cancelled"}}
```

**What the learner's pending `POST …/turns` returns:** `409 cancelled` (`retryable: true`). Nothing is stored, so show "Stopped" and keep the draft. The same key may be sent again to ask again.

**Response states:**
- `cancelled`: it was running and has stopped.
- `not_running`: nothing of this learner's with that key is running: finished, never started, or already cancelled.

**Rules:**
- **Idempotent:** a second cancel returns `not_running`.
- **A client disconnect has the same effect.** Abandoning the POST, for example when the app is closed, stops the work too.
- **What actually stops:**
  - Queued embedding and rerank work is dropped, so an abandoned question no longer holds GPU queue capacity.
  - A model pass already running finishes and its result is discarded.
  - With the paid live provider, the HTTP request is abandoned; the provider may still have done the work. Never show "cancelled before any cost".
- Another learner cannot cancel this learner's question (404).

## 6. Error states to handle

| Status, code | When | UI |
|---|---|---|
| 401 `unauthenticated` | Token missing or expired | Re-authenticate |
| 404 `not_found` | Missing, deleted, or another learner's ID | "Not found" (no detail) |
| 403 `forbidden` | Book no longer available (history, turn) | Explain; offer the library |
| 409 `cancelled` | The learner stopped the question | "Stopped"; keep the draft |
| 409 `conflict` | Same Idempotency-Key, different body | Send with a new key |
| 422 `validation_error` | Bad body (title length, unknown rating or mode) | Fix the input |
| 429 `quota_exceeded` | Turn or session rate limit | Wait, then retry |
| 503 `capability_disabled` | Mode not offered, tutor disabled | Hide the control |
| 503 `dependency_unavailable` | Evidence cannot be verified | "Try again later" |
| 504 `timeout` | Answer took too long | Retry with the same key |

## 7. Privacy and safety for the UI

- **No leaking between accounts:** history, turns, feedback and cancellation are scoped to the signed-in learner, and the shared rerank cache holds no learner data, only (question, passage) scores.
- **Revocation:** restored conversations follow today's book permissions, so a book revoked since is never shown from history.
- **Learner text:** history, rename, feedback and cancel never send it anywhere. Feedback comments are stored only.
  - Questions are answered by the local pipeline.
  - Only when the paid live tutor is switched on (it is off) does a question go to that provider, under its existing grant and budget gates.
