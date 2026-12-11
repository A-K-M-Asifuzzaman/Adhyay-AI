# API reference (generated summary)

Generated from [`contracts/openapi.yaml`](../contracts/openapi.yaml) (OpenAPI 3.1, `1.0.0-draft.1`). The YAML is the full specification: schemas, examples and the error envelope. A test enforces that the committed file, its generator and the served `/openapi.json` are equal. Behaviour notes: [`contracts/INTEGRATION-CONTRACT.md`](../contracts/INTEGRATION-CONTRACT.md).

**Conventions:**

- Every route needs `Authorization: Bearer <Firebase ID token>`. The backend verifies it with Firebase Admin and scopes every row by the verified UID; another learner's resource returns 404.
- Writes take an `Idempotency-Key`: the same key and body replays the result, and the same key with a different body is 409.
- Errors use one envelope, `{status, request_id, contract_version, error: {code, message, retryable}}`.
- Rate limits apply per learner.

| Method | Path | Operation | Note |
|---|---|---|---|
| GET | `/v1/me` | getProfile |  |
| PATCH | `/v1/me` | updateProfile |  |
| GET | `/v1/capabilities` | getCapabilities |  |
| GET | `/v1/catalog/grades` | listGrades |  |
| GET | `/v1/catalog/subjects` | listSubjects |  |
| GET | `/v1/catalog/books` | listBooks |  |
| GET | `/v1/catalog/books/{book_id}/chapters` | listChapters |  |
| GET | `/v1/catalog/chapters/{chapter_id}/sections` | listSections |  |
| GET | `/v1/catalog/pages/{page_id}` | getSourcePage |  |
| GET | `/v1/catalog/books/{book_id}/offline` | getOfflinePack |  |
| GET | `/v1/catalog/citations/{citation_id}` | getCitation | Excerpts-only books: only citations issued to this learner |
| GET | `/v1/catalog/revisions/{revision_id}/availability` | getRevisionAvailability | Same answer for unknown and hidden revisions |
| POST | `/v1/tutor/sessions` | createSession |  |
| POST | `/v1/tutor/sessions/{session_id}/turns` | createTurn |  |
| GET | `/v1/tutor/turns/{turn_id}/events` | readTurnEvents |  |
| POST | `/v1/assessments` | createAssessment |  |
| GET | `/v1/assessments/{assessment_id}` | getAssessment |  |
| POST | `/v1/attempts` | createAttempt |  |
| GET | `/v1/attempts` | listAttempts |  |
| GET | `/v1/attempts/{attempt_id}` | getAttempt |  |
| POST | `/v1/attempts/{attempt_id}/submit` | submitAttempt |  |
| GET | `/v1/attempts/{attempt_id}/result` | getResult |  |
| POST | `/v1/learning/events` | recordLearningEvent |  |
| GET | `/v1/learning/progress` | getProgress |  |
| GET | `/v1/learning/mastery` | getMastery | 503 by design (no mastery claim from 6 demo questions) |
| GET | `/v1/learning/study-plan` | getStudyPlan | 503 by design |
| POST | `/v1/uploads` | requestUpload | 503 (no image upload/understanding yet) |
| POST | `/v1/feedback` | createFeedback | see contract |
| GET | `/v1/catalog/books/{book_id}/source.pdf` | getSourcePdf |  |

**AI Teacher event stream** (`GET /v1/tutor/turns/{id}/events`):

- Server-sent events, each with an `id` sequence: `start`, then `stage` updates (`retrieving`, `verifying`, `answering`), then `delta` text, then a `citation` per source, then a final `complete`.
- The final answer's `answer_status` is one of `grounded`, `partial`, `not_found` or `unsupported`.
- Reconnect with `Last-Event-ID` to resume; the server checks that a stored stream starts with `start` and ends with exactly one `complete`.
