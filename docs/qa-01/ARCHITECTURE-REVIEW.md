# QA-01 architecture review

**Audit commit:** `f362a8c`

Source was inspected directly. Earlier reports were treated as claims; the table cites what was checked. "Defect" means behaviour that is wrong or unsafe. "Preference" means an optional refactor, and those are listed separately so they are not mistaken for findings.

## System shape (as built)

| Layer | Implementation | Notes from inspection |
|---|---|---|
| Mobile app | Flutter 3.44.6, Riverpod 3.5.0, GoRouter 18.1 `StatefulShellRoute.indexedStack` with four branches and a pushed profile | The redirect allows only sign-in until a session owner exists. Unknown deep links go to Home. Each tab keeps its own stack. |
| Startup (UI-07) | `AppStartup` paints localized feedback, then awaits `_initialize()`: preferences, Firebase (emulator builds), application-support storage, backup exclusion and the installation identifier | A failure shows a generic retry with no internal detail. A hanging attempt keeps one sequence and shows a "slow" message with no retry (deliberate). See hypothesis H1. |
| Lifecycle privacy | `AdhyayApp` keeps an opaque `PrivacyCover` with Offstage, ExcludeSemantics and ExcludeFocus on `inactive`/`hidden`. On resume it waits for `refreshAccess` (bounded by `accessDeadline` = 10 s), with a periodic check every `accessFreshness` (default 120 s, 30–300). | Mutants F01, F02, F03 and F10 are each detected by tests. |
| API | FastAPI factory `create_app`; operations generated from `contracts/build.py`; JSON logs with allowlisted fields; `no-store` and `nosniff` on every response; RFC-style error envelope that never echoes input | See QA01-M01: every learning handler exists only when `demo_enabled`. |
| Identity | Bearer token → `FirebaseVerifier` (Admin SDK, `check_revoked=True`, plus a lifetime check because emulator tokens are unsigned) | Emulator mode: loopback clients, a `demo-` project and explicit development/test only. Production `firebase` mode has never been exercised (no production project; see Release gates). |
| Data | PostgreSQL 16, SQLAlchemy 2, Alembic, with migration-safety tests | Per-owner `pg_advisory_xact_lock` serializes quotas, idempotency and submissions; probe P13 confirmed one grading under 12 concurrent submits. |
| Rights | `services/api/rights.py`: per-file (book ID + SHA-256), per-use grants; default deny; ambiguity denies; audience coverage; complete display terms; attribution for external books; separate PDF and offline-pack terms | Checked on every read path and again on replay. Mutants M01–M07 are each detected. |
| RAG / tutor | Retrieval (demo or hybrid hash/OpenAI), then generation (deterministic demo or OpenAI), then `verify_answer` (server-rebuilt citations, scope, span and checksum checks, claim support). Authorization is re-checked fresh after generation. Excerpt allowance is metered per learner and file. | QA01-M02: the claim-support check is lexical and accepts negated claims. |
| Assessment | Server-held key; answers validated against the attempt's own options; owner-scoped objects; idempotent submit; display re-checked on every read | Mutants M15–M18 and M27 are each detected; probes P09–P13 pass. |
| Analytics | `progress_report`: counts and recency only, filtered by `student_visible`, with an explicit policy version. The UI labels evidence, not mastery (UI-02/UI-05 contracts). | M19 is detected. |
| Offline | Per-owner hashed directory; rights ledger bound to the installation ID and account; trust lost on mismatch until the server reconciles; backup exclusion; sign-out deletes. | F04–F06 are each detected. |
| Native PDF | Android `PdfRenderer` and iOS PDFKit channels (`adhyay/pdf`) with bounded width and regions | Size limits enforced natively; server PDFs are checked against their hash before serving. |

## Findings (defects)

| ID | Severity | Summary |
|---|---|---|
| QA01-M01 | Medium | The learning API is coupled to demo mode. Production deployment serves only `listGrades`, and the 16 KiB body limit applies only in demo mode. |
| QA01-M02 | Medium | Grounding accepts model claims that negate or reverse their excerpt (dormant: OpenAI tutor only) |
| QA01-L01 | Low | Reading place on account change is not protected by any test (mutant F11 survived; production code is correct) |
| QA01-L02 | Low | Per-excerpt limit on `getCitation` under whole-page grants is not protected by any test (mutant M12 survived; production code is correct) |
| QA01-L03 | Low | Destructive backend test fixtures have no database-name guard on a server shared with the instructor demo |
| QA01-L07 | Low | The 16 KiB body-limit middleware works but no test protects it (mutant M26 survived) |
| QA01-L08 | Low | No explicit system-overlay style; actual captures show dark status icons over the dark Teacher screen after text input |

Details and reproduction steps are in [SECURITY-FINDINGS.md](SECURITY-FINDINGS.md).

## Maintainability observations (preferences, not defects)

- **`demo_enabled` carries three meanings:** demo content and tutor, route registration, and request-body limits. Splitting it into `serve_learning_routes` and `tutor_provider` would make the production posture explicit. This is the remediation direction for M01.
- **Large modules:** `offline_library.dart` (≈1,030 lines), `teacher_screen.dart`, `content_repository.dart` and `rights.py` (653 lines) concentrate a lot of logic. Their behaviour is heavily tested (mutation-verified), so splitting them is a readability choice, not a risk.
- **Documentation counts drift:** `docs/testing.md` still states "335 passed, 3 skipped". The authoritative numbers are in UI-07 and this audit (QA01-I03).
- **Three parallel test fixture styles in the backend:** module-level `client`/`connection` fixtures imported across files with `# noqa: F811`. They work but make test isolation implicit.
- **A good architectural property:** the duplicated rights checks on every route (read, replay, result, PDF, pack, citation) are deliberate defence in depth, not accidental duplication. Do not "simplify" them away.

## Unverified hypotheses (not findings)

- **Status bar (now confirmed as QA01-L08).** Production sets no explicit `AnnotatedRegion<SystemUiOverlayStyle>`. Flutter requests light icons in every audit harness, yet actual iOS and Android captures show dark icons after text input. The root cause is below Flutter and still to be traced.
- **H4. Android composer under the keyboard.** Not reproduced in a corrected widget harness; probably capture timing.

- **H1. Startup retry after partial native initialization.** If `_initialize()` fails after `Firebase.initializeApp` and `useAuthEmulator` have run (for example, `excludeFromBackup` throws), Retry calls both again. FlutterFire normally returns the existing default app, but a second `useAuthEmulator` on an initialized instance may throw on some platforms, which would make Retry fail repeatedly. The UI-07 tests use a fake initializer, so this path is untested. It only affects emulator builds. To verify, inject a failure after Firebase initialization on a simulator.
- **H2. Android API < 33.** `setRecentsScreenshotEnabled(false)` exists only from API 33. On older devices the app-switcher snapshot relies solely on the Flutter cover being painted before the snapshot is taken. This is timing-dependent and needs a physical-device check (already listed as a pending device gate).
