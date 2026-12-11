# Authorization matrix (Phase D-R2.2)

Every content path, under every condition the brief lists, with:
- the single place the server enforces it;
- what the app does;
- the test that proves it.

**Paths:**
- `services/api/tests/` is shortened to `api/`;
- `apps/mobile/test/` is shortened to `app/`.

**Server authority:** every decision is made by `services/api/rights.py`. The app never grants anything. It refuses (defence in depth), withdraws local copies on the server's answer, and asks the server again.

## 1. Where each path is enforced

| Path | Server enforcement (per request) | App behaviour |
|---|---|---|
| Reader (books, chapters, sections, pages) | `reader.revision` / `reader.chapter` → `student_visible` (complete display terms required); sections and pages also need `full_pages` | Fresh section on every open; epoch refresh on resume, every 5 minutes and on any refusal |
| PDF viewer | `source_pdf` → `may_download_pdf`; the page record links the PDF only when permitted | Rendering PDFs per account; refused while a withdrawn revision's deletion is pending |
| Offline library | `getOfflinePack` → `may_offline`; `getRevisionAvailability` | Reconcile per revision; one withdrawal coordinator (`OfflineLibrary.withdraw`); per-revision publication lock |
| AI Teacher | `create_turn` → `may_retrieve` + `issuable` (per-answer limit, holder's allowance per file); replays via `read_events` under today's terms | Answer replayed on every access check; taken down on refusal, error, or (for external text) no connection |
| Citations | `get_citation`: visible; issued to this learner unless whole pages; per-excerpt limit | Citation screens refetch on the epoch |
| Practice | `practice_shown` (visible and whole pages) on every route, including cached replays; today's attribution and excerpt limit | Result screens show the server's answer |
| Progress | `progress_report`: titles only from visible books | — |
| Session replay / cached responses | `read_events` re-checks permission and terms; practice replays re-check; idempotent replays re-check | — |
| Download endpoints | `source_pdf`, `offline_pack` (separate terms) | Downloads check before starting and under the lock before publishing |
| Administrative changes | `rights.record` validation; permanence trigger; check constraints (0012); refused unsafe downgrades (0010, 0011, 0012) | — |

## 2. Conditions

| Condition | Server: outcome and test | App: outcome and test |
|---|---|---|
| Explicit grant | Served within its terms. `api/test_explicit_excerpt_terms.py::test_the_stated_allowance_and_period_govern`; `api/test_practice_authorization.py::test_a_valid_result_stays_available_with_its_citations` | Content shown. `app/features/open_session_test.dart` (before revocation) |
| Missing grant | 404 everywhere. `api/test_rights_conditions.py::test_absent_future_expired_revoked_ambiguous_and_mis_scoped_grants_all_deny` | Refusal withdraws local copies. `app/security/withdrawal_integrity_test.dart` (probe A) |
| Incomplete grant | Refused when recorded; refused by the database for new rows; never served if legacy. `test_an_excerpts_only_grant_must_state_every_term`, `test_invalid_or_contradictory_limits_are_refused`, `test_the_database_refuses_an_incomplete_new_grant`, `test_a_legacy_incomplete_grant_is_kept_but_never_served`, `test_the_allowance_is_never_defaulted_even_if_reached` | As a missing grant (the server's answer is the same 404) |
| Expired grant | 404, stored answers too. `test_expired_and_revoked_excerpt_grants_serve_nothing`; `test_stored_practice_follows_the_permission_in_force_now[expired]`; `test_rights_conditions.py::test_expiry_revocation_and_renewal_on_every_route` | Taken down within the interval. `open_session_test.dart` (expiry), `answer_authorization_test.dart` (404) |
| Revoked grant | 404. Same tests `[revoked]`; `api/test_rights_remediation.py::test_an_issued_citation_is_refused_once_permission_ends` | Navigation, resume, original page and answer. `open_session_test.dart`; live: `app/live/live_rights_test.dart` (real backend) |
| Wrong audience | 404. `test_audiences_nest_from_project_team_to_all_learners`; `test_stored_practice_follows_the_permission_in_force_now[audience narrowed]` | As revoked. `open_session_test.dart` (narrowed) |
| Wrong learner | 404 (owner scoping; issued-only citations). `test_a_citation_opens_only_for_the_learner_it_was_issued_to`; `test_another_learner_never_reaches_a_result` | Per-account folders. `withdrawal_integrity_test.dart` (another account …); `rights_matrix_test.dart` (one learner's withdrawal …) |
| Wrong revision | 404 or 409 (revision-scoped records). `test_the_revision_lookup_checks_every_candidate_in_order`; `test_rights_conditions.py::test_a_new_edition_or_another_file_has_no_rights` | Reconciliation per exact revision. `rights_matrix_test.dart` (a new revision …) |
| Display-only grant | Pages and sections served; no offline pack or PDF. `test_attribution_rights.py::test_offline_packs_and_pdf_download_are_permitted_separately` | No re-download; a display-only re-grant never restores a copy. `withdrawal_integrity_test.dart` (probe A), `publication_race_test.dart` (probe B) |
| PDF-only grant | PDF yes, offline pack no. `test_pdf_download_and_offline_packs_need_their_own_terms`; the 0010 downgrade refusal | Download not offered (needs both) |
| Offline grant | Offline pack only with whole pages. Same tests | Download checked before and at publication. `publication_race_test.dart` |
| Excerpts-only grant | Holder's per-answer limit, allowance and period; issued-only citations; no practice. `test_explicit_excerpt_terms.py` (all); `test_stored_practice_follows_the_permission_in_force_now[excerpts only now]` | Narrowed answer replaces the shown one. `answer_authorization_test.dart` (a narrowed excerpt limit …) |
| Permission narrowing | Applied on replay. `test_rights_remediation.py::test_a_stored_answer_replays_no_more_than_was_issued`; `test_renewal_with_a_smaller_allowance_counts_what_was_already_given` | `open_session_test.dart` (narrows while the book stays listed); attribution change in `answer_authorization_test.dart` |
| Server unreachable | — | Downloaded copy only (offline policy); external answers taken down. `rights_matrix_test.dart` (classification), `answer_authorization_test.dart` (probe D), `open_session_test.dart` (probe D, no download) |
| HTTP denial (401/403/404) | Generic 404 for every hidden state. `test_attribution_rights.py::test_refusals_never_carry_restricted_text` | Never offline; 404 and 403 withdraw. `rights_matrix_test.dart`; `withdrawal_integrity_test.dart` (HTTP 404 and 403) |
| Server failure (500/503/504) | — | Never offline; withdraws nothing; takes answers down. `rights_matrix_test.dart` (classification, reconciliation); `answer_authorization_test.dart` |
| Cache corruption | — | Lost trust: nothing readable until confirmed. `withdrawal_integrity_test.dart` (truncated, corrupt, other format; probe C); `rights_matrix_test.dart` (unreadable record) |
| Concurrent withdrawal | Per-learner lock for allowance. `test_concurrent_turns_of_one_learner_are_serialised`; `test_two_devices_of_one_learner_share_one_allowance` | Per-revision lock and generation. `publication_race_test.dart` (all) |

## 3. Migrations (never broaden)

| Step | Refused when | Test |
|---|---|---|
| 0010 → 0009 | a PDF-only redistribution grant exists | `test_downgrade_is_refused_while_a_pdf_only_grant_exists` |
| 0011 → 0010 | a grant states an aggregate allowance, or issued citations are recorded | `test_0011_downgrade_is_refused_when_an_allowance_is_stated`, `test_0011_downgrade_is_refused_while_issued_citations_exist` |
| 0012 → 0011 | any excerpts-only display grant exists | `test_0012_keeps_legacy_incomplete_grants_as_evidence_and_refuses_new_ones` |
| Upgrade | legacy rows keep their meaning; an interrupted upgrade leaves the previous version intact | `test_legacy_grants_keep_their_meaning_on_upgrade`, `test_an_interrupted_upgrade_leaves_0009_intact`, `test_0012_round_trip_without_excerpt_grants` |
