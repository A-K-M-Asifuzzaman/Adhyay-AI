# Phase D-R2.1: rights enforcement remediation and revocation hardening

Date: 2026-11-29. Branch `feature/phase-d-r2-1-remediation`, from `a21a901`.

Everything here was built and tested on the self-authored demonstration books and deterministic fixtures:
- no NCTB content was accessed, processed or sent;
- no NCTB permission record was created or changed;
- no paid API was called.

This report was written by the implementation agent and is not an independent review.

## 1. Executive summary

All six confirmed High and Medium findings of the Phase D-R2 audit are fixed and tested. L1, L2, L3 and L5 are fixed, and L4 is corrected in an [addendum](PHASE-D-R2-ADDENDUM-L4.md). The suspected download race is closed by a check before publication and covered by deterministic tests.

| Finding | Fix |
|---|---|
| H1 | Content already on screen is re-checked on navigation, on resume, every five minutes and on any refusal. |
| H2 | Every downloaded revision is reconciled with the server per revision. |
| M1 | Only a missing response counts as offline. |
| M2 | Downgrades that would broaden a grant are refused. |
| M3 | Citations open only for the learner they were issued to, within an aggregate excerpt allowance. |
| M4 | Cached PDFs live per account and are indexed in a persistent rights ledger that records withdrawals before deleting. |

| Suite | Baseline (`a21a901`) | Now |
|---|---|---|
| Backend | 530 passed | **554 passed**, exit 0 |
| Flutter | 359 passed, 3 skipped | **398 passed, 3 skipped**, exit 0 |

Verdict: **`PHASE_D_R2_1_READY_FOR_INDEPENDENT_REVIEW`** (§20).

## 2. Original audit findings

From the Phase D-R2 audit (verdict `PHASE_D_R2_CHANGES_REQUIRED`):

| ID | Severity | Finding |
|---|---|---|
| H1 | High | Revoked, expired or narrowed content stays readable online for the whole session: the catalogue providers are never refreshed during normal reading. |
| H2 | High | A book that leaves the catalogue keeps its download, which is served again offline. |
| M1 | Medium | A server-sent 504 with code `timeout` is treated as being offline, so the downloaded copy is served. |
| M2 | Medium | A downgrade of 0010 followed by a re-upgrade permanently broadens PDF-only grants. |
| M3 | Medium | Predictable citation IDs plus per-excerpt limits let a modified client rebuild a book under an excerpts-only permission. |
| M4 | Medium | The index of cached PDFs lives in memory, the cache is shared across accounts and is not cleared at sign-out. |
| L1 | Low | Deletion failures are ignored, and the withdrawn list is per instance. |
| L2 | Low | The progress report returns chapter and section titles of revoked books. |
| L3 | Low | The revision lookup reads at most three unordered candidates. |
| L4 | Low | The D-R2 report describes a production hang that does not exist. |
| L5 | Low | Attribution accepts bidirectional control characters. |
| Suspected | — | A download in progress during a withdrawal could republish the copy. |

## 3. Starting branch and commit

| Check | Result |
|---|---|
| Repository | `Adhyay-AI-publish`; GitHub repository is **PRIVATE** |
| Base | `feature/phase-d-r2-attribution` at `a21a901` (left unchanged; it still points to `a21a901`) |
| Work branch | `feature/phase-d-r2-1-remediation`, created from `a21a901` with a clean worktree |
| Baseline | backend 530 passed (exit 0); Flutter 359 passed, 3 skipped (exit 0) |

## 4. Exact changes made

| Commit | Scope |
|---|---|
| `a3d18b6` fix(mobile): only a missing response may fall back to a downloaded copy | M1 |
| `0dd965c` feat(api): citations bound to the learner they were issued to, with an excerpt allowance | M3; the availability endpoint used by H2; L2, L3, and L5 on the server |
| `fac7dbf` fix(api): refuse migration downgrades that would broaden a recorded grant | M2 |
| `4b72208` fix(mobile): withdraw downloads and cached PDFs the server no longer allows | H2, M4, the download race, L1 |
| `828cf3c` fix(mobile): check access again for content already on screen | H1 |
| `28fb15c` fix(mobile): reject bidirectional controls in attribution, as the server does | L5 in the app |
| `b4f5bb9` test(mobile): withdraw a download inside the running app | L4 widget-level coverage |
| (docs commit) | this report, the L4 addendum, ADR 0006, architecture and contract notes |

The brief asked for download reconciliation (2) and the persistent cache and race (6) as separate commits. They are one commit, `4b72208`, because reconciliation's withdrawal *is* the persistent ledger write. Splitting them would have meant an intermediate commit that withdraws into a store that does not survive a restart, which is the M4 defect itself. Every commit on the branch was built, analysed and tested on its own before it was made.

**Backend files:**
- `rights.py`: aggregate allowance, `keep_within`, bidi rejection, `max_total_excerpt_chars`;
- `tutor.py`: issuance and allowance, replay limited to issued citations;
- `reader.py`: issued-only citations, the availability route, ordered revision lookup;
- `progress.py`: titles filtered by visibility;
- `sources.py`, `schemas.py`, `review.py`;
- migrations `0010` (downgrade guard) and `0011` (`issued_citations`, `max_total_excerpt_chars`);
- `contracts/` (operation, example, OpenAPI).

**App files:**
- `api_client.dart`: `serverUnreachable`;
- `rights_ledger.dart` (new);
- `offline_library.dart`: reconciliation, withdrawal, recovery, download checks;
- `pdf_page_renderer.dart`: per-account cache that refuses withdrawn PDFs;
- `content_repository.dart`: epoch, refused revisions, fresh section, ledger wiring;
- `access_refresh.dart` (new);
- `app.dart`: lifecycle and timer;
- `reader_screen.dart`, `source_page_screen.dart`, `teacher_controller.dart`;
- `source_credit.dart`.

## 5. H1 remediation and tests

**Behaviour:**
- Every catalogue provider watches `catalogueEpochProvider`: active book, chapters, sections, pages, fresh section, outline and source screen.
- The epoch is bumped by `refreshAccess`:
  - on resume (`AppLifecycleListener.onResume`);
  - every `accessFreshness` (5 minutes) while the app is in the foreground (the timer stops on hide);
  - whenever the server refuses a revision (`onRefused`).
- Bumping refetches the whole chain together.
- `refreshAccess` also re-checks the revisions cited by the answer on screen. Any answer from the server other than "unreachable" adds them to `refusedRevisionsProvider`.
- The AI Teacher clears an answer that touches a refused revision.
- The reader shows the section from `freshSectionProvider`, which is fetched from the catalogue on every open. The cached outline is used only to navigate.
- Source pages are `autoDispose`, so each opening fetches again.
- Only a newly refused revision bumps the epoch, so a refusal that repeats on the refetch cannot loop.
- A failed refresh is never read as permission. With no connection and no download, open content is taken down; with a download, the documented offline policy applies.

**Exposure window:** an online learner who only stares at an open page sees it for at most one freshness interval after a revocation, plus the request time. Any navigation, any refusal and every resume end it sooner.

**Tests** (`test/features/open_session_test.dart`, 9 tests):

| Brief scenario | Test |
|---|---|
| Revoke, navigate to another section | navigating to another section after revocation shows nothing of it |
| Stale provider cannot repopulate | a stale provider cannot bring the text back after a refusal |
| Revoke, open an original page | the original page opened after revocation is refused |
| Background, revoke, resume | resuming the app after revocation takes the open section away |
| Expiry while the reader stays open | a permission that expires … is enforced within the freshness interval |
| Audience narrowed while open | a permission that is narrowed to another audience … |
| Revoke with an answer open, refresh | an answer on screen is taken down once a refresh confirms access ended |
| Genuine outage | with no connection and no download, open content is not kept on trust |
| (L4) | a download the server no longer allows is withdrawn in the running app |

**How the server's answer is modelled:** the app tests revoke by having the fake server answer 404, which is exactly how the backend answers a revoked, expired or narrowed permission. The backend tests prove that each of those states yields that answer (`test_absent_future_expired_revoked_ambiguous_and_mis_scoped_grants_all_deny`, `test_expiry_revocation_and_renewal_on_every_route`, `test_audiences_nest_from_project_team_to_all_learners`).

**Proof the tests detect H1:**
- With `refreshAccess` made a no-op, the resume, expiry, narrowed-audience, answer and outage tests fail (5 failures).
- With both the fresh section fetch and the refusal epoch bump removed, the two navigation tests fail.
- Each of those two mechanisms alone is enough to pass them, so they are independent layers.

## 6. H2 remediation and tests

**Behaviour:**
- New backend route `GET /v1/catalog/revisions/{revision_id}/availability` returns `{revision_id, available, offline_copy}` for this learner now.
- An unknown revision and a hidden revision give the same answer (`false, false`), so the route is not an existence oracle.
- Once per online session, `OfflineAwareRepository.reconcile()` asks about every downloaded revision, exactly. It runs after any server answer to `activeBook`, including a refusal, which is the case of a book that left the catalogue.
- A copy is withdrawn only on that explicit answer for that revision. A filtered catalogue listing, a missing response or a server error withdraws nothing ("absence is not revocation").
- Withdrawal removes the records, the downloaded PDF and the rendering PDF, recorded first in the ledger (§10).
- Reconciliation works inside the learner's own folder only.
- A new revision of the same book withdraws only the old revision. The server answers per revision, so changed editions and revision IDs are handled exactly.

**Tests:**
- Backend: `test_revision_availability_is_authoritative_per_revision` (both permitted, display only, revoked; unknown matches hidden).
- `rights_matrix_test.dart`, "download reconciliation" group:
  - a book withdrawn from the catalogue is withdrawn from the device;
  - a filtered listing proves nothing: an unrelated download stays;
  - a network failure, a 500 and a 503 during reconciliation withdraw nothing;
  - display still allowed but offline copies no longer: withdrawn;
  - a new revision: the old downloaded one is withdrawn;
  - one learner's withdrawal never touches another's folder.
- "Reopening offline shows nothing" is asserted in those tests through `entries()` and an offline read after withdrawal.
- The widget-level withdrawal test (§5) fails when `reconcile` is disabled.

## 7. M1 remediation and tests

**Behaviour:** `ApiException.serverUnreachable` is `statusCode == null && code ∈ {network, timeout}`. The downloaded copy is used only when it is true. Every HTTP response (401, 403, 404, 500, 503, 504, with or without an envelope) is the server's answer.

**Tests** (`rights_matrix_test.dart`, "classification and the downloaded copy"):

| Case | Expected | Result |
|---|---|---|
| 401, 403, 500, 503 | copy never read | ✓ |
| 504 with code `timeout` sent by the server | copy never read | ✓ |
| 504 from a proxy, no envelope | copy never read | ✓ |
| 404 | copy never read, and withdrawn | ✓ |
| connection refused, DNS failure, client receive timeout, client connect timeout | copy may be read (offline policy) | ✓ |

The 504 case was checked against the old predicate, which was temporarily restored: the test failed, then passed with the fix.

## 8. M2 migration behaviour and tests

**Behaviour:**
- **0010 downgrade:** refused, before anything changes, if any redistribution grant has `NOT offline_packs`. 0009 cannot express a PDF-only grant, so dropping the column would broaden it.
- **0011 downgrade:** refused if any grant states `max_total_excerpt_chars`.
- Each migration runs in one transaction. After a refusal the database is exactly as it was, at version 0011.
- When nothing would broaden, the downgrade and re-upgrade preserve meaning: before 0010, a redistribution grant always allowed offline packs.

**Tests** (`test_migration_safety.py`, 5 tests, each on its own scratch database created and dropped by the test):

| Case | Result |
|---|---|
| Downgrade with PDF-only, offline-only and both grants | refused; version still 0011; rows unchanged |
| Re-upgrade after the refusal | nothing broader |
| Downgrade and re-upgrade with no PDF-only grant | round trip keeps meaning |
| Legacy (0009) grant upgraded | keeps its meaning (`offline_packs = true`) |
| Interrupted upgrade (an injected failing trigger) | 0009 intact; no column added; the paused permanence trigger is enabled again |
| 0011 downgrade with a stated allowance | refused |

The "neither" case (no grant in either term) is the local-book copy below. Disposable copies are covered in §15.

## 9. M3 citation protections and tests

**Behaviour:**
- **Issuance.** Each citation shown in a stored answer is recorded in `issued_citations`: turn, citation, learner, revision, quoted characters and time. The row cascades with its turn.
- **Retrieval.** Under an excerpts-only permission, `GET /v1/catalog/citations/{id}` returns 404 unless that citation was issued to *this* learner. Another learner's citation, an arbitrary one, a neighbouring block and a guessed ID all return the same 404. Retrieval re-checks the current permission and the per-excerpt limit every time.
- **Allowance.** Quoted characters per learner, per file, per rolling 24 hours:
  - the grant's `max_total_excerpt_chars` when it states one;
  - otherwise 10 × the per-answer limit (10 × 2,000 when none is stated).

  Whole claims are dropped, never cut, with a note in the answer's language. Quotes the learner already holds cost nothing, so repeats and asking again are free and disclose nothing new.
- **Replay.** A stored answer replays only what was issued, even if the per-answer limit is widened later.
- **Unmetered case.** Whole-page permissions are not metered, since the whole text is then the learner's to read.

**Tests** (`test_rights_remediation.py`):

| Brief case | Test |
|---|---|
| Enumeration | `test_predictable_citation_ids_cannot_be_walked` (90 guesses, all 404) |
| Another user's turn; arbitrary citation; repeats | `test_a_citation_opens_only_for_the_learner_it_was_issued_to` |
| Citations across answers; reconstruction | `test_answers_cannot_gather_more_than_the_allowance` (18 answers stay within 6,000 characters; the last is empty and partial) |
| Cached-answer bypass | `test_a_stored_answer_replays_no_more_than_was_issued` |
| Revocation after an answer | `test_an_issued_citation_is_refused_once_permission_ends` (citation and cached answer both 404) |
| Default allowance | `test_the_conservative_default_allowance_applies_when_none_is_stated` |

`test_excerpt_limits_cover_the_whole_answer_and_govern_stored_answers` was strengthened, not weakened: a citation is now served only if it was issued **and** is within the limit.

## 10. M4 cache protections and tests

**Behaviour:**
- **The ledger.** `RightsLedger` is one file per account, `<account folder>/rights.json`, written synchronously and atomically (write, then rename). It records:
  - withdrawn revisions, before any deletion;
  - the revision each cached PDF belongs to.
- **Per-account rendering PDFs.** They live in `<account folder>/render/`, so they never leak across accounts and sign-out deletes them with the folder. `PdfCache.shared` in the temp directory is used only by builds without storage.
- **Refusal and restart.**
  - Both caches refuse a withdrawn PDF (`rightsRestricted`).
  - After a restart, cached PDFs are known from the ledger; withdrawn ones are evicted and orphans removed (`recover()`, once per library).
- **Failed deletion.**
  - `PdfCache.evict` returns whether the file is gone. A failed deletion leaves the revision withdrawn, with its deletion pending, and it is retried on start.
  - The tombstone is lifted only when the server serves the revision again and its old files are confirmed deleted.
- **Damaged or missing ledger.** An unreadable ledger is lost trust: no downloaded copy is read offline until the server confirms each again. A missing ledger means a new account.
- **Legacy files.** Temp PDFs from earlier builds are swept at library creation and sign-out.

**Tests** (`rights_matrix_test.dart`, "the rights ledger and cached PDFs"):
- a failed deletion keeps the copy unreadable, and is finished on restart;
- cached PDFs are known after a restart; orphans are removed;
- a recorded PDF whose file is missing is handled;
- an unreadable rights record: no copy is read until the server confirms;
- sign-out deletes the learner's ledger and cached PDFs;
- the ledger survives a restart byte for byte.

## 11. Download race investigation

**Race:** a download whose records are still arriving when the server withdraws the revision could finish and publish the copy afterwards.

**Reproduction:** the test holds a download after its records are fetched, then makes the server stop allowing copies and records the withdrawal, then releases the download. The race was reproducible this way: before the fix, nothing re-checked at publication.

**Fix:**
- `OfflineLibrary.download` checks `allowed()` (the availability endpoint) before starting. A refusal there means nothing is fetched.
- It checks again immediately before the atomic rename that publishes the copy, refusing if the revision is withdrawn in the ledger **or** the server no longer allows it.
- In both cases the partial files are discarded.
- Downloads are keyed by book and revision, and coalesced, inside the account's own library.
- The withdrawal marker is persistent, so a failed cancellation still cannot serve the file.

**Tests** ("a download in progress", deterministic with completers):
- withdrawn while downloading: nothing usable is published;
- permission ended before publication: the copy is discarded;
- never started without permission (zero offline requests).

## 12. Low-priority fixes

| ID | Fix | Test |
|---|---|---|
| L1 | Deletions are checked and reported; the withdrawal is persistent; a failed deletion never restores access (§10) | failure-injection tests in §10 |
| L2 | `progress_report` filters titles with `student_visible` | `test_progress_shows_no_titles_from_books_no_longer_visible` |
| L3 | `reader.revision` orders candidates by ID and checks every one (no limit) | `test_the_revision_lookup_checks_every_candidate_in_order` |
| L4 | Correction in [PHASE-D-R2-ADDENDUM-L4.md](PHASE-D-R2-ADDENDUM-L4.md); widget-level withdrawal test | `open_session_test.dart` (§5) |
| L5 | U+202A–202E and U+2066–2069 rejected by `valid_attribution` (Python) and `validAttribution` (Dart); Bangla and English accepted | `test_attribution_rejects_bidirectional_controls`; the Dart bidi test |

### Consolidated rights-enforcement matrix (brief §12)

Run with:
- backend: `uv run pytest services/api/tests/test_rights_remediation.py services/api/tests/test_migration_safety.py services/api/tests/test_attribution_rights.py services/api/tests/test_rights_conditions.py` (56 passed, exit 0);
- app: `flutter test test/security test/features/open_session_test.dart` (86 passed, exit 0).

| Scenario | Expected | Covered by |
|---|---|---|
| Active permission | available within scope | `test_expiry_revocation_and_renewal_on_every_route`; availability "both"; open-session tests before revocation |
| Permission revoked | unavailable | `test_expiry_revocation_and_renewal_on_every_route`; `test_an_issued_citation_is_refused_once_permission_ends`; open-session navigation tests |
| Permission expired | unavailable | `test_absent_future_expired_revoked_…_all_deny`; open-session "expires" |
| Audience narrowed | learner blocked | `test_audiences_nest_from_project_team_to_all_learners`; open-session "narrowed" |
| Book removed from catalogue | download withdrawn | "a book withdrawn from the catalogue is withdrawn from the device"; widget withdrawal test |
| Filtered catalogue | unrelated download kept | "a filtered listing proves nothing" |
| HTTP 403, 404, 500, 503, 504 | no offline fallback (404 also withdraws) | classification group; "404 is the server's answer" |
| Genuine outage | documented offline policy | classification group (connection, DNS, client timeouts); open-session outage test |
| Resume after revocation | refreshed | open-session resume test |
| Navigation after revocation | refreshed | open-session navigation, stale provider, original page |
| Cached citation after revocation | blocked | `test_an_issued_citation_is_refused_once_permission_ends`; answer taken down (open-session) |
| Cached PDF after revocation | evicted and inaccessible | ledger group; PDF caches refuse withdrawn PDFs |
| Restart after revocation | withdrawal respected | "a failed deletion … finished on restart"; "ledger survives a restart" |
| Sign-out | account cache cleared | "sign-out deletes the learner's …" |
| Download in progress | cannot publish | "a download in progress" group |
| PDF-only permission | no offline pack | `test_offline_packs_and_pdf_download_are_permitted_separately`; `test_pdf_download_and_offline_packs_need_their_own_terms`; migration tests |
| Offline-only permission | no PDF download | same tests |
| Missing attribution | external content withheld | `test_an_external_book_without_valid_attribution_is_never_shown`; the D-R2 source-credit tests |
| Invalid bidi controls | attribution rejected | L5 tests |

## 13. Backend test results

| Command | Result | Exit |
|---|---|---|
| `uv run ruff check services contracts` | all checks passed | 0 |
| `uv run ruff format --check services contracts` | 89 files formatted | 0 |
| `uv run pytest -q` (local test database `adhyay_test`) | **554 passed**, 3 warnings | 0 |

There are 24 new backend tests:
- 17 in `test_rights_remediation.py` (with parametrised cases);
- 5 in `test_migration_safety.py`;
- 2 generated for the new `getRevisionAvailability` operation by the contract and mock-server parametrisations.

No existing test was deleted or weakened.

## 14. Flutter test results

| Command | Result | Exit |
|---|---|---|
| `dart format --set-exit-if-changed lib test` | 0 changed | 0 |
| `flutter analyze` | no issues | 0 |
| `flutter test` | **398 passed, 3 skipped** (the opt-in live tests) | 0 |

There are 39 new app tests:
- `rights_matrix_test.dart` now has 30;
- `open_session_test.dart` has 9;
- the existing withdrawal test in `offline_reading_test.dart` now also expects the ledger to remain.

No golden image changed.

## 15. Migration test results

- `test_migration_safety.py`: 5 passed, each on a fresh scratch database that was dropped afterwards.
- Disposable copies (`createdb -T`, dropped afterwards; the originals were not touched):

| Copy of | Before | Upgrade | Downgrade to 0009 | Re-upgrade |
|---|---|---|---|---|
| `adhyay_demo` | 0006 | 0011; 12 demo grants, redistribution `pdf_download = offline_packs = true` | allowed (no PDF-only grant) | 0011, grants identical to after the first upgrade |
| `adhyay_books_local` | 0005 | 0011, no grants | allowed | 0011, no grants |

No production database was used.

## 16. Known limitations

- **Freshness window.** While online, passive viewing of already-open content can last up to one freshness interval (5 minutes) after a revocation.
- **Offline is offline.** A device that never reconnects keeps its downloaded copies (ADR 0005). Text already sent to an AI service, and what learners have already read, cannot be recalled.
- **The default allowance is a project choice, not a rights term.** 10 answers' worth per learner, per file, per 24 hours bounds reconstruction but does not prevent it over many days or many accounts. Before any excerpts-only grant is used, the rights holder's aggregate limit must be recorded in `max_total_excerpt_chars`. **This needs a rights decision.**
- Generated wording is not counted towards excerpt limits; only quotes are.
- `issued_citations` binds a citation to learner, revision and turn, but not to the grant row. The permission is re-checked at retrieval instead, which is stricter for revocation.
- Turns stored before 0011 have no issued rows. Under an excerpts-only permission their replays show no citations. Demonstration books are full-page, so they are unaffected.
- A file the operating system refuses to delete stays on disk, unreadable by the app, until a later start or sign-out removes it.
- Widget tests that touch real files must give that work real time (see the addendum).

## 17. Cost and API usage

| Item | Usage |
|---|---|
| OpenAI API calls | 0 |
| Embedding calls | 0 |
| Paid API usage | $0.00 |

The suites use the deterministic tutor and mocked providers. No key was read or printed.

## 18. NCTB access confirmation

- No NCTB file was opened, processed, OCR'd, chunked, embedded, indexed or transmitted.
- No NCTB permission was created or modified.
- No changed file is NCTB data. The 30 changed files are app and server code, tests, migrations, contracts and docs.
- All fixtures are the self-authored demonstration books and labelled test grants.

## 19. Remaining risks

- **Self-review.** The fixes were written and verified by the implementation agent. An independent reviewer should repeat the audit, especially the open-session paths and the ledger's recovery logic.
- **Interval choice.** Five minutes is a judgement between request load and exposure. A rights holder may require a shorter interval or a server push.
- **Real-device check.** Lifecycle behaviour (resume, timers in the background) is tested through the Flutter binding, not on physical devices in this phase.
- **Allowance.** The excerpt allowance needs a rights decision (§16) before any excerpts-only grant is used.
- **Ledger integrity.** The ledger protects against the app's own failures, not against a user with file access to the device. Copies on a rooted device are outside the app's control.

## 20. Final verdict

**`PHASE_D_R2_1_READY_FOR_INDEPENDENT_REVIEW`**

Every acceptance criterion in the brief is met by code and a reproducible test:
- H1, H2 and M1 to M4 are fixed and tested, and the race is addressed;
- no known path serves restricted cached content after a confirmed online denial;
- the backend remains the authority;
- all suites pass;
- no NCTB data was touched and no paid API was called.

This is not production approval and not an independent review.
