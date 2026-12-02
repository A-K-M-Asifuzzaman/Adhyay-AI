# Adhyay AI: project knowledge base

The essentials a new engineer (or a new Claude Code session) needs, verified against the source at `f362a8c`. The detailed history lives in `docs/` (phase folders) and `docs/adr/`.

## What it is

Adhyay AI is a Flutter learning app for Bangladeshi secondary students (Classes 6–10) with a FastAPI and PostgreSQL backend. A learner reads a book, asks an AI Teacher that answers **only from that book with exact page citations** (or says it can't), practises with server-graded questions and sees recorded progress (counts, never inferred mastery). The app supports English and Bangla, offline reading and a native PDF viewer.

The demonstration uses **self-authored** books. NCTB textbooks were inventoried and processed locally for evaluation in Phases A–C. They are **not authorised** for display, redistribution or third-party AI, and the rights engine denies them by default.

## Layout

| Path | Contents |
|---|---|
| `apps/mobile/` | Flutter app (`lib/app`, `lib/core`, `lib/features/{home,curriculum,reader,tutor,practice,account}`, `lib/shared`, `lib/design/aurora`, developer-only `lib/showcase`), tests in `test/`, `integration_test/` |
| `services/api/` | FastAPI app factory (`app.py`), identity, settings, rights, reader, tutor, practice, progress, grounding and retrieval, OpenAI tutor, migrations, tests (`services/api/tests`) |
| `services/ingestion/` | Corpus tooling (NCTB inventory, OCR, chunking, indexing, demo books) |
| `contracts/` | OpenAPI built from `contracts/build.py` → `openapi.yaml` (CI checks drift) |
| `scripts/demo/` | `start-demo.sh`, `stop-demo.sh`, instructor settings |
| `docs/` | ADRs, architecture, phase reports (A–D-R2.3, UI-01 to UI-07, QA-01), report, release, design |

## Run and test

```sh
# backend (needs PostgreSQL 16; use a disposable database)
uv sync --frozen
ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///<your_test_db> uv run pytest -q   # 615
uv run ruff check services contracts && uv run ruff format --check services contracts

# mobile
cd apps/mobile && flutter pub get --enforce-lockfile
flutter analyze && dart format --output=none --set-exit-if-changed lib test integration_test
flutter test                      # 669 passed + 4 opt-in skips (includes 189 macOS goldens)
flutter test --exclude-tags golden   # what CI runs (480)

# local demo stack (API :8000, Auth Emulator :9099) on its own database
ADHYAY_DEMO_DB=<disposable_db> scripts/demo/start-demo.sh ; scripts/demo/stop-demo.sh
# opt-in live tests against that stack
flutter test test/live --dart-define=ADHYAY_LIVE=true --dart-define=ADHYAY_LIVE_DB=<disposable_db>
```

`test_live.py` downgrades the database it is given to base. **Never point `ADHYAY_TEST_DATABASE_URL` at a demo or instructor database** (QA01-L03).

## Key mechanisms

| Mechanism | Where | Notes |
|---|---|---|
| Identity | `services/api/identity.py`, `firebase_identity.py`, `settings.py` | Bearer → Firebase Admin with `check_revoked`. Emulator mode only in development/test with a `demo-` project, a loopback host and loopback clients, plus a lifetime check. |
| Rights | `services/api/rights.py` (ADR 0005–0008) | Per exact file (book ID + SHA-256) and per use. Default deny; ambiguity denies; audience; complete display terms; attribution; separate PDF and offline terms. Re-checked on every read and replay. |
| Tutor | `services/api/tutor.py`, `grounding.py` | Authorise → retrieve → generate → verify (server-rebuilt citations) → re-authorise fresh → store. Replay revalidates. Excerpts metered per learner per file under an owner advisory lock. |
| Practice | `services/api/practice.py` | Server-held key. Answers validated against the attempt; owner-scoped; idempotent submit; display re-checked on every read. |
| Progress | `services/api/progress.py` | Counts and recency only, from visible books |
| Mobile lifecycle | `apps/mobile/lib/app/app.dart` | `PrivacyCover` on inactive/hidden. On resume, waits for `refreshAccess` (≤ `accessDeadline` 10 s); periodic check every `accessFreshness` (120 s default). |
| Offline | `core/content/offline_library.dart`, `rights_ledger.dart` | Per-owner directory; ledger bound to the installation ID and account; trust lost on mismatch until reconciled; backup exclusion; sign-out deletes |
| Startup | `lib/app/startup.dart`, `main.dart` | Paints feedback immediately; generic retry on failure |
| Design | `lib/design/aurora` (Forest in production), `lib/app/theme` | ThemeExtension tokens; light, dark and lightweight; reduced motion |
| Riverpod | `pubspec.lock` 3.5.0 | Fixes the overlay assertion (UI-06-R1). **Do not downgrade it or suppress the assertion.** |

## Hard rules (owner instructions)

- **Repository and Git:**
  - The repository stays private.
  - No push, merge, deploy, history rewrite or visibility change unless explicitly asked.
  - Commits use the repository-level no-reply identity and conventional messages, with no AI-tool attribution.
  - Never touch global Git configuration.
- **Content and spending:**
  - No NCTB activation, processing, embedding or redistribution.
  - No paid AI or infrastructure calls; no Meshy use.
  - No spending figures in the repository, documents, commits or GitHub. Report cost only in chat.
  - No personal email addresses or credentials in tracked files or reports.
- **Instructor demonstration:** never stop, reset or reuse it, or its devices (8016/9199, `adhyay_instructor_ui06r3`). Use separate ports, databases and devices.
- **Honesty:** don't claim physical-device performance from simulator runs. Don't fabricate teammate contributions, reviews or approvals.

## Current status

**QA-01 verdict `QA_01_CHANGES_REQUIRED`.** See `docs/qa-01/`.

| Finding | Summary |
|---|---|
| H01 | certifi |
| M01 | Learning API only exists in demo mode |
| M02 | Grounding accepts negated claims (generative path only) |
| L01–L08 | Test gaps, operations, CI, status bar |

The roadmap is QA-01-R1 (approved fixes) → QA-01-R2 (re-verification) → QA-02 (physical devices) → Academic Delivery → Release Candidate. Phase E (NCTB) stays blocked until written rights, human review, spending authorisation and security approval are all in place.
