# Mobile app architecture

Layering, learner data locations and the practice and progress API of the Flutter app. **Implemented** means built and tested; **Future** means designed but not built.

## System at a glance

```mermaid
flowchart LR
  subgraph Device["Flutter app (iOS / Android)"]
    UI["Screens<br/>(features/*/presentation)"] --> P["Riverpod providers"]
    P --> Repo["Repositories<br/>Content · Tutor · Practice"]
    Repo --> Api["ApiClient (Dio)<br/>AuthInterceptor"]
    Repo --> Off["OfflineLibrary<br/>records + PdfCache"]
    P --> Photo["PhotoStore<br/>(device only)"]
    Off --> Native["Platform channel adhyay/pdf<br/>PDFKit / PdfRenderer"]
  end
  Api -- "HTTPS (release) / loopback (dev)<br/>Bearer Firebase ID token" --> API
  subgraph Server["FastAPI service"]
    API["/v1 routes"] --> Auth["Firebase Admin<br/>token verification"]
    API --> PG[("PostgreSQL 16")]
    API --> Tutor["Deterministic extractive tutor<br/>(no model call)"]
  end
  Device -- "email / password" --> FA["Firebase Auth<br/>(local Auth Emulator today)"]
```

## Layering (enforced by tests)

| App (`apps/mobile/lib`) | May import |
|---|---|
| `app/`: composition root (router, shell, theme) | anything |
| `features/<name>/`: screens, controllers, feature data | `core/`, `shared/`, `app/theme/`, `l10n/`, its own feature, **never another feature** |
| `shared/`: widgets used by several features | `core/`, `app/theme/`, `l10n/` |
| `core/`: API, auth, content, offline, progress, navigation, photo storage | `core/` only |

The rule is enforced by `test/architecture/layering_test.dart`, which also checks its own detector. What several features need lives in `core`:

- curriculum scope, the "ask about" request, idempotency keys;
- the cited-sources registry the tutor publishes to;
- reader position and the reading-event recorder;
- route paths.

| Backend (`services/api`) | Role |
|---|---|
| `requests.py` | HTTP plumbing: DB/User/Key dependencies, request fingerprint, per-owner advisory lock, idempotent replay |
| `reader.py` | Catalogue domain, including the offline pack |
| `tutor.py`, `practice.py`, `progress.py` | Domains; `grade()` and `progress_report()` are plain service functions under thin handlers |
| `sources.py`, `grounding.py`, `schemas.py`, `db.py` | Shared models, evidence verification, wire types |

`services/api/tests/test_architecture.py` enforces that domains depend only on the catalogue, plus progress on practice.

## Implemented

| Area | What exists | Where |
|---|---|---|
| Sign-in | Email/password sign up, sign in, sign out, password reset, persisted session; against the **local Firebase Auth Emulator** (`demo-adhyay-local`) | `lib/core/auth/auth.dart`, `services/api/firebase_identity.py` |
| API client | One Dio client per signed-in UID; token only on `/v1/` of the exact API origin; redirects never followed; responses for a previous account dropped | `lib/core/api/api_client.dart` |
| Catalogue and reader | Class/medium/subject choice; book, chapter, section reader pinned to an immutable revision; original PDF page with zoom and native rendering from a SHA-256-verified cache | `lib/core/content/`, `lib/features/reader/` |
| AI Teacher | Sessions and turns with idempotency keys, SSE replay with `Last-Event-ID`, Stop/Retry, citations verified against the stored page; **deterministic extractive demo tutor, not a language model** | `services/api/tutor.py`, `grounding.py`, `lib/features/tutor/` |
| **B2.1 Offline reading** | Download a rights-permitted revision in **one request** (`GET /v1/catalog/books/{id}/offline?revision_id=`; record-for-record equal to the per-record endpoints, tested): every catalogue record, checksummed, with each citation re-verified against its page text; the PDF through the same `PdfCache` (verified, atomic, coalesced). Pinned-revision reads go to the catalogue first, so the book's permission as it stands now applies; the downloaded copy is shown, and labelled, only when the catalogue cannot be reached, and a copy the server no longer serves is withdrawn. Only a missing response counts as offline: any HTTP status, 504 included, is the server's answer. Once per online session every downloaded revision is checked with `GET /v1/catalog/revisions/{id}/availability` and withdrawn only on that explicit answer. `OfflineLibrary.withdraw` is the only way a copy stops being usable. It records the withdrawal first in a per-account rights ledger (`rights.json`), finds the revision's files on disk, deletes them, and records the deletion only once they are confirmed gone; pending deletions are retried on start. Only a new download authorized for offline use lifts a withdrawal. Publication and withdrawal of a revision are serialised (per-revision lock and generation). A missing or unreadable ledger next to downloads is lost trust (ADR 0006, ADR 0007). A book is offered for download only when its permission allows both offline copies and the PDF (ADR 0005). Per-learner folder in application-support storage, deleted at sign-out | `lib/core/content/offline_library.dart`, `features/curriculum/presentation/offline_card.dart` |
| **Open-session access** | Catalogue providers share an epoch bumped on resume, every 2 minutes in the foreground (`ADHYAY_ACCESS_FRESHNESS_SECONDS`, 30–300) and on any refusal; every authorization request has a hard 10-second deadline; the reader fetches the shown section anew on every open. On every bump the AI Teacher asks the server to replay the answer on screen under today's terms and shows that, or takes it down (refusal, server error, or no connection for an answer quoting external text) (ADR 0007) | `lib/core/content/access_refresh.dart`, `lib/app/app.dart`, `content_repository.dart` |
| **Source credit** | Sections, pages and citations carry the rights holder's attribution and their source kind. The reader shows the credit under each section's title, citation plates under each quote, the cited page under its header; external text without a valid credit is not shown ("can't be shown" state), and an answer built on it is withheld. Where the PDF is not permitted, the page image is replaced by a short explanation | `lib/core/content/source_credit.dart`, `lib/shared/widgets/source_credit.dart` |
| **B2.2 Practice Arena** | Self-authored demonstration MCQ bank (6 questions about the demo book, each cited to one source block). Assessments carry no answer key; the server grades, stores answers once (idempotent submit, enforced states, per-owner lock) and returns explanations with verified citations; history and retry | `services/api/practice.py`, `lib/features/practice/` |
| **B2.3 Learning progress** | Server-recorded `chapter_opened` (once per session) and `chapter_completed` (learner marks it) events, deduplicated by client event id, **queued on the device while offline** and sent in order later; progress report: continue reading, completed chapters, recent scores, chapters whose latest practice was below 60 %, sections to re-read. Labelled as counts, not mastery | `practice.py` (`get_progress`), `progress_screen.dart` |
| **B2.4 Photo questions** | Native camera or library via `image_picker` (downscaled, orientation applied), preview, retake, remove, note, save. **Kept on the device only, labelled "Awaiting AI image support"; never uploaded; no image understanding** | `lib/core/photo/photo_questions.dart`, `photo_question_screen.dart` |
| Persistence | PostgreSQL 16 via SQLAlchemy 2 and Alembic (`0001`–`0003`); one transaction per request; statement and lock timeouts in demo mode | `services/api/db.py`, `migrations/` |
| Contract | OpenAPI 3.1 generated from the Pydantic wire types; the committed file, the generator and the served `/openapi.json` are test-enforced equal | `contracts/` |

### Practice and progress API

| Operation | Behaviour |
|---|---|
| `POST /v1/assessments` | `Idempotency-Key`; validates the scope against an approved revision; samples the learner's questions; response has prompts and options only |
| `GET /v1/assessments/{id}` | Owner only (others: 404) |
| `POST /v1/attempts`, `GET /v1/attempts/{id}` | Owner only; `in_progress` until submitted |
| `POST /v1/attempts/{id}/submit` | Owner lock; answers must belong to the attempt (422 otherwise); same key and body replays the saved grading; another key after submission is 409 |
| `GET /v1/attempts/{id}/result` | 409 until submitted |
| `GET /v1/attempts` | The learner's attempts, newest first, paginated |
| `POST /v1/learning/events` | Client event id deduplicates; same id with different content is 409; chapter must exist in the revision |
| `GET /v1/learning/progress` | Bounded recent windows (200 events, 50 attempts) |
| `GET /v1/learning/mastery`, `/study-plan` | **Still 503**: a mastery estimate from six demonstration questions would overclaim |

Rate limits per learner per day: 50 assessments, 100 attempts, 500 events.

### Where learner data lives

| Data | Location | Removed when |
|---|---|---|
| Class/medium/subject choice | `shared_preferences` key `private.<uid>.catalogue` | Sign-out |
| Downloaded books | `<application support>/offline/<sha256(uid)[:32]>/` | Sign-out, Remove download; another account's folder on next launch |
| Photo questions | `<application support>/photos/<sha256(uid)[:32]>/` | Sign-out, Delete; another account's folder on next launch |
| Reading events not yet delivered | `shared_preferences` key `private.<uid>.events` (≤ 200) | Delivery, sign-out |
| Practice answers before submit, teacher draft | Memory only | Account change |
| Sessions, turns, attempts, answers, events | PostgreSQL, keyed by `owner_uid` | Not yet (see Future: account deletion) |
| Pages viewed online | `<application support>/offline/<sha256(uid)[:32]>/render/`, indexed in that folder's `rights.json` (`PdfCache.shared` in the OS temporary directory only when no storage is available) | Sign-out; permission withdrawn; orphans on start |
| Withdrawn revisions | `rights.json` in the same folder | Sign-out (deleted last); lifted only by a new download authorized for offline use, after its old files are confirmed deleted |
| Backups | `offline/` is excluded from Android Auto Backup, cloud backup and device transfer, and marked `isExcludedFromBackup` on iOS | — |
| Installation identifier | Android `no_backup/adhyay/install-id`; iOS `install/install-id` (excluded from backup). The rights record carries it; a record from another installation or account is not trusted until reconciled (ADR 0008) | Never backed up |
| App-switcher privacy | In-app cover while inactive/hidden/paused (kept on resume until access is checked); Android 13+ `setRecentsScreenshotEnabled(false)`; iOS scene-delegate cover (ADR 0008) | — |

## Future (not built)

| Item | Blocker / note |
|---|---|
| Real NCTB textbooks | Rights and provenance check of the proposed source (eproshnobank.com secondary books) against nctb.gov.bd releases and the site's terms; then ingestion. Not started |
| Language-model tutor (OpenAI RAG) | Needs a usage cap approved by the owner; key stays server-side |
| AI image understanding | Needs a provider decision, consent design and the `/v1/uploads` flow (currently 503) |
| Production Firebase project and HTTPS deployment | Owner decision; no deployment authorised |
| Mastery estimate, study plan, spaced revision | Needs a real question bank and an evidence policy |
| Account deletion / data export on the server | Not designed |
| Streaming or paged offline pack | One response per revision, capped at 400 pages; full textbooks may need streaming |
| Signed release APK | Needs a signing key from the owner (see `RELEASE-BUILD.md`) |
