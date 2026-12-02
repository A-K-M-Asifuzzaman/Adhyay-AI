# Mutation test results

**Method.** Each mutant weakens one guard. It is applied in a throwaway worktree at `12560d8` (`Adhyay-AI-qa01-r1-mut`, never the remediation worktree), the suite is run, and the file is restored with `git checkout`. The harness asserts a clean tree after every mutant.

- **Backend:** `pytest -x` on a disposable marked database.
- **Client:** `flutter test --exclude-tags golden`.

The harnesses are in `evidence/mutants_*.py` (`python3 evidence/mutants_backend.py <throwaway-worktree> <output.json>`); raw results in `evidence/mutation-*.json`.

## Summary

| Set | QA-01 audit (`f362a8c`) | QA-01-R1 (`12560d8` and later) |
|---|---|---|
| Original backend mutants M01–M28 | 25/28 killed (M12, M21, M26 survived) | **28/28 killed** |
| Original client mutants F01–F11 | 10/11 killed (F11 survived) | **11/11 killed** |
| **Original 39** | **35/39** | **39/39** |
| New R1 guards N01–N10 | — | 9/10 killed; 1 equivalent (N07) |

Denominator: 39 original plus 10 new = 49 mutants, all reported. No mutant was removed.

## Former survivors

| Mutant | QA-01 assessment | Now killed by |
|---|---|---|
| M12: citation excerpt limit ignored | Real missing regression | `test_citation_limits.py::test_getcitation_enforces_the_limit_below_at_and_above` |
| M21: bearer whitespace accepted | Near-equivalent (the verifier rejects malformed JWTs anyway) but untested | `test_request_limit.py::test_bearer_tokens_with_whitespace_are_refused_before_verification` |
| M26: body limit removed | Real missing regression | `test_production_capability.py` and `test_request_limit.py` |
| F11: reading place not reloaded on account change | Real missing regression | `test/security/reading_place_isolation_test.dart` (both tests) |

## Equivalent mutant (N07)

Removing "production learning routes require Firebase" cannot change behaviour. Production with `learning_routes` and disabled authentication is refused by the first learning-routes rule; with emulator authentication it is refused by the pre-existing production identity rule. Only `firebase` can reach the removed check, so it is redundant defence in depth. The check is kept, and the mutant is recorded as **equivalent**, not hidden.

## Backend mutants

| Mutant | Guard weakened | QA-01 | R1 | Detected by (first failure) |
|---|---|---|---|---|
| M01 | ambiguous grants allowed | KILLED | **KILLED** | test_rights_conditions.py::test_absent_future_expired_revoked_ambiguous_and_mis_scoped_grants_all_deny |
| M02 | revocation ignored | KILLED | **KILLED** | test_attribution_rights.py::test_whole_book_routes_close_in_every_unauthorised_state[revoked] |
| M03 | expiry ignored | KILLED | **KILLED** | test_attribution_rights.py::test_whole_book_routes_close_in_every_unauthorised_state[expired] |
| M04 | audience not checked | KILLED | **KILLED** | test_attribution_rights.py::test_whole_book_routes_close_in_every_unauthorised_state[wrong_audience] |
| M05 | incomplete display terms served | KILLED | **KILLED** | test_explicit_excerpt_terms.py::test_a_legacy_incomplete_grant_is_kept_but_never_served |
| M06 | attribution not required | KILLED | **KILLED** | test_attribution_rights.py::test_an_external_book_without_valid_attribution_is_never_shown |
| M07 | PDF download ignores pdf_download term | KILLED | **KILLED** | test_attribution_rights.py::test_offline_packs_and_pdf_download_are_permitted_separately[redistribution1-expect1] |
| M08 | tutor post-generation recheck removed | KILLED | **KILLED** | test_rights_conditions.py::test_a_revocation_during_a_turn_discards_the_answer |
| M09 | tutor replay skips issued-only filter | KILLED | **KILLED** | test_explicit_excerpt_terms.py::test_the_stated_allowance_and_period_govern |
| M10 | excerpt allowance not enforced | KILLED | **KILLED** | test_explicit_excerpt_terms.py::test_the_stated_allowance_and_period_govern |
| M11 | citation walk allowed | KILLED | **KILLED** | test_rights_conditions.py::test_excerpt_limits_cover_the_whole_answer_and_govern_stored_answers |
| M12 | citation excerpt limit ignored | SURVIVED | **KILLED** | test_citation_limits.py::test_getcitation_enforces_the_limit_below_at_and_above |
| M13 | PDF route skips may_download_pdf | KILLED | **KILLED** | test_attribution_rights.py::test_offline_packs_and_pdf_download_are_permitted_separately[None-expect0] |
| M14 | offline pack skips may_offline | KILLED | **KILLED** | test_attribution_rights.py::test_offline_packs_and_pdf_download_are_permitted_separately[None-expect0] |
| M15 | practice ownership not checked | KILLED | **KILLED** | test_practice.py::test_learners_cannot_see_or_touch_each_others_practice |
| M16 | resubmission regrades | KILLED | **KILLED** | test_practice.py::test_attempt_states_are_enforced |
| M17 | foreign option accepted | KILLED | **KILLED** | test_practice.py::test_attempt_states_are_enforced |
| M18 | stored practice not rechecked | KILLED | **KILLED** | test_practice_authorization.py::test_stored_practice_follows_the_permission_in_force_now[revoked] |
| M19 | progress shows withdrawn titles | KILLED | **KILLED** | test_rights_remediation.py::test_progress_shows_no_titles_from_books_no_longer_visible |
| M20 | tutor session owner not checked | KILLED | **KILLED** | test_slice.py::test_learners_cannot_access_each_others_objects |
| M21 | bearer whitespace accepted | SURVIVED | **KILLED** | test_request_limit.py::test_bearer_tokens_with_whitespace_are_refused_before_verification[Bearer ok extra] |
| M22 | emulator allowed in production | KILLED | **KILLED** | test_phase0e.py::test_emulator_settings_cannot_escape_environment[changes0] |
| M23 | emulator non-loopback clients allowed | KILLED | **KILLED** | test_phase0e.py::test_emulator_backend_rejects_nonloopback_even_with_forwarded_headers[192.0.2.4] |
| M24 | emulator token lifetime unchecked | KILLED | **KILLED** | test_phase0e.py::test_emulator_temporal_claims_are_checked[change0] |
| M25 | OpenAI without cap | KILLED | **KILLED** | test_rag.py::test_paid_calls_need_key_cap_and_known_price[values3-False] |
| M26 | demo body limit removed | SURVIVED | **KILLED** | test_production_capability.py::test_production_bounds_request_bodies_before_authentication |
| M27 | practice requires full pages removed | KILLED | **KILLED** | test_practice_authorization.py::test_stored_practice_follows_the_permission_in_force_now[excerpts only now] |
| M28 | learning event visibility removed | KILLED | **KILLED** | test_attribution_rights.py::test_an_external_book_without_valid_attribution_is_never_shown |

## New R1 mutants

| Mutant | Guard weakened | QA-01 | R1 | Detected by |
|---|---|---|---|---|
| N01 | test DB marker not required | new | **KILLED** | test_db_safety.py::test_a_database_with_data_and_no_marker_is_refused_and_untouched |
| N02 | test DB deny-list removed | new | **KILLED** | test_db_safety.py::test_unsafe_names_are_refused_without_connecting[adhyay_instructor_test] |
| N03 | claim negation check removed | new | **KILLED** | test_claim_support.py::test_no_contradicted_or_unsupported_claim_is_accepted[dev.jsonl] |
| N04 | claim opposite terms ignored | new | **KILLED** | test_claim_support.py::test_no_contradicted_or_unsupported_claim_is_accepted[dev.jsonl] |
| N05 | claim subject-object swap ignored | new | **KILLED** | test_claim_support.py::test_no_contradicted_or_unsupported_claim_is_accepted[dev.jsonl] |
| N06 | claim new vocabulary allowed | new | **KILLED** | test_claim_support.py::test_no_contradicted_or_unsupported_claim_is_accepted[dev.jsonl] |
| N07 | production learning routes without Firebase | new | **SURVIVED** | — (suite stayed green) |
| N08 | body limit demo-only again | new | **KILLED** | test_production_capability.py::test_production_bounds_request_bodies_before_authentication |
| N09 | tutor answers without a provider | new | **KILLED** | test_production_capability.py::test_learning_routes_keep_the_tutor_disabled_without_a_provider |
| N10 | capabilities claim a tutor | new | **KILLED** | test_production_capability.py::test_learning_routes_serve_only_rights_visible_content_without_demo |

## Client mutants

| Mutant | Guard weakened | QA-01 | R1 | Detected by |
|---|---|---|---|---|
| F01 | no cover when inactive | KILLED | **KILLED** | test/features/aurora_arena_test.dart: background covers an open excerpt and resume rechecks the result |
| F02 | uncover before access answers | KILLED | **KILLED** | test/security/exposure_and_privacy_test.dart: measured exposure after access ends on resume nothing is shown before acce |
| F03 | refresh does not refetch catalogue | KILLED | **KILLED** | test/features/aurora_arena_test.dart: background covers an open excerpt and resume rechecks the result |
| F04 | ledger trusts another installation | KILLED | **KILLED** | test/security/restore_trust_test.dart: an interrupted reconciliation keeps the restored copy untrusted |
| F05 | ledger trusts another account | KILLED | **KILLED** | test/security/restore_trust_test.dart: restored files of another account are not trusted |
| F06 | sign-out keeps downloads | KILLED | **KILLED** | test/features/offline_reading_test.dart: each learner has their own folder |
| F07 | API client follows redirects | KILLED | **KILLED** | test/security/redirect_test.dart: 301 to another origin: the destination receives nothing |
| F08 | access deadline effectively unbounded | KILLED | **KILLED** | test/security/exposure_and_privacy_test.dart: measured exposure after access ends a hanging server cannot extend it past |
| F09 | reading place shared across accounts | KILLED | **KILLED** | test/features/journey_accessibility_test.dart: F5: reduced motion, checked on separately mounted screens the home map ri |
| F10 | covered content still readable by screen readers | KILLED | **KILLED** | test/design/aurora_motion_policy_test.dart: the privacy cover stops painting while retaining navigator subtree state |
| F11 | reading place not reloaded on account change | SURVIVED | **KILLED** | test/security/reading_place_isolation_test.dart: learner B never sees learner A's reading place |
