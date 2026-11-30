# Phase D-R2.2: authorization hardening, cache integrity and regression closure

Date: 2026-11-30. Branch `feature/phase-d-r2-2-security-closure`, from `567c6bd` (`feature/phase-d-r2-1-remediation`).

The implementation agent wrote this report. It is not an independent review.

**Scope of testing:**
- self-authored demonstration books and synthetic test grants only;
- no NCTB content was accessed or processed;
- no NCTB permission was created or changed;
- no OpenAI or embedding API, and no other external service, was called;
- nothing was pushed, merged or deployed.

**Repository visibility.** The GitHub repository was private at the start of the phase. At the end, GitHub reported it public (last changed 2026-11-30 12:20 UTC, outside this work; nothing was pushed). The brief requires it to stay private, so this is recorded as the one unmet criterion (§9).

## 1. Summary

Every confirmed defect from the D-R2.1 second-pass review (F1 to F8) is fixed. Each fix has a regression test that runs on the app's real wiring, and a mutation check proves the test fails without the fix. The four probes (A to D) that reproduced the defects now pass.

The suspected risks S1 to S5 were investigated:
- S1, S2, S3 and S4 led to fixes;
- S5 led to a live-backend test;
- the three previously skipped live tests now run.

Verification found five further defects and two test gaps along the way, all fixed (see [regression evidence](REGRESSION-EVIDENCE.md) §4).

| Suite | D-R2.1 | Now |
|---|---|---|
| Backend | 554 passed | **596 passed**, exit 0 |
| Flutter | 398 passed, 3 skipped | **442 passed, 4 skipped** (opt-in live tests), exit 0 |
| Live, opt-in | not run | **4 passed** |
| Backend rights matrix | 56 | **98** |
| App rights matrix | 86 | **130** |

Verdict: **`PHASE_D_R2_2_BLOCKED`**, on the repository's visibility only; every engineering criterion is met (§9).

## 2. Commits

| Commit | Scope |
|---|---|
| `24be0e8` | F1: explicit excerpt terms, migration 0012 |
| `58aa36c` | F2, F5: one withdrawal owner; deletion confirmed on disk; lost-trust record; sign-out |
| `5d4399d` | F3, S1: AI Teacher answers replayed under today's terms |
| `7b2d2ce` | F4: per-revision lock and generation for publication |
| `b2a854d` | F8: practice follows the permission in force now |
| `2edea1b` | F6: revision-lookup test; F7: addendum correction and corrections record |
| `1b9e941` | S2: allowance per file; 0011 downgrade guard |
| `2e760ac` | S3: a credit must contain a visible character |
| `8e7df46` | S4: protected copies excluded from device backups |
| `32218a2` | S5: live test of a real backend refusal |
| `7b67dc0` | Documentation: figures the owner asked to keep private removed (requested during this phase) |
| `8b87013` | Tests closing the two gaps found by mutation testing |
| (docs commit) | This report, regression evidence, authorization matrix, device checklist, ADR 0007 |

## 3. Disposition of F1 to F8

| ID | Root cause | Fix | Files | Evidence |
|---|---|---|---|---|
| F1 | An excerpts-only display grant with no stated limits was served under an engineering default (10 answers' worth) | The per-answer limit, aggregate allowance and allowance period (`excerpt_allowance_hours`, new) are required. Refused in `record()`, by the `excerpt_terms` check constraint on new rows (0012, `NOT VALID`, so legacy rows stay as evidence), and when serving (`display_complete` in `student_visible`, `full_pages`, `display_terms`). No default remains. Downgrading below 0012 is refused while any excerpts-only grant exists. The review CLI records and reports the terms | `rights.py`, `tutor.py`, `0012_explicit_excerpt_terms.py`, `review.py` | `test_explicit_excerpt_terms.py` (22 tests); migration tests |
| F2 | The catalogue repository wrote the tombstone itself. The outer path then could not find the download, and the revision was marked deleted while its files remained. A display re-grant lifted the tombstone | `OfflineLibrary.withdraw` is the only owner. It records first, finds files on disk, deletes them, and records `deleted` only after confirming. Tombstones are lifted only by a download authorized for offline use | `offline_library.dart`, `content_repository.dart`, `rights_ledger.dart` | `withdrawal_integrity_test.dart` (probe A on production wiring) |
| F3 | An answer stayed on screen indefinitely while offline; only catalogue visibility was re-checked | On every access check the answer is replayed by the server and replaced, or taken down. An answer quoting external text is taken down when the server cannot be reached | `teacher_controller.dart`, `tutor_repository.dart`, `access_refresh.dart` | `answer_authorization_test.dart` (14 tests); `open_session_test.dart` (probe D, narrowing, resume) |
| F4 | The withdrawal check ran before the final asynchronous permission request | A per-revision lock (publication versus purge) and a per-revision generation bumped by every withdrawal. A superseded download stops early. `deleted` is never recorded while a download runs. PDFs are kept with the tombstone | `offline_library.dart`, `rights_ledger.dart` | `publication_race_test.dart` (10 tests, deterministic barriers) |
| F5 | A missing rights record was trusted; sign-out swallowed deletion failures | A missing record next to protected files is lost trust (a download writes the record first). Sign-out closes the folder, deletes the record last and reports failures; an unfinished sign-out completes before reuse | `rights_ledger.dart`, `offline_library.dart` | `withdrawal_integrity_test.dart` (probe C, corrupt records, interrupted sign-out, account switching) |
| F6 | The L3 test passed against the original code | The fixture places the authorized revision beyond the first three rows of a scan or index, asserts that precondition, and fails on the original lookup | `test_rights_remediation.py` | mutation check: original lookup → 1 failed |
| F7 | The L4 addendum misattributed a stall to file I/O | Traceable correction appended to the addendum; a corrections record lists each overstated D-R2.1 statement | `PHASE-D-R2-ADDENDUM-L4.md`, `PHASE-D-R2-1-CORRECTIONS.md` | — |
| F8 | Practice replayed quotes and chapter titles regardless of permission | `practice_shown` (visible with whole pages) on every practice route, including cached replays; today's attribution and excerpt limit; history keeps scores, not titles | `practice.py` | `test_practice_authorization.py` (9 tests) |

**Practice deviation.** The contract's `ItemResult` requires a rationale and at least one citation. So a result whose source may no longer be shown is withheld with 404, rather than returned with those fields emptied. This matches how the reader and the AI Teacher treat stored content after revocation.

## 4. Disposition of S1 to S5

| ID | Finding | Disposition |
|---|---|---|
| S1 | Answers were not re-checked against narrowed terms | Fixed with F3: the server's replay applies today's terms (limits, attribution, audience, expiry) |
| S2 | The allowance was counted per revision; a 0011 downgrade discarded issuance records | Fixed. The allowance is counted per file (book and PDF checksum), the scope a grant covers, across every revision of that file; another file keeps its own allowance. 0011's downgrade is refused while issued citations exist. Tests: `test_the_allowance_belongs_to_the_file_not_the_revision`, `test_0011_downgrade_is_refused_while_issued_citations_exist` |
| S3 | Directional marks (U+200E, U+200F, U+061C) | Policy: marks and ZWJ/ZWNJ stay allowed (they cannot reorder words, and Arabic and Bangla need them); embeddings, overrides and isolates stay refused. The evaluation found that a credit made only of invisible characters passed and would display as nothing, so the server and the app now both require one visible character, using the same set |
| S4 | Device backups | Android stores application support in `files/`, confirmed from the installed `path_provider_android` source. `offline/` is now excluded from Auto Backup, cloud backup and device transfer. On iOS it is marked `isExcludedFromBackup` through a native channel. Both builds succeed, and the Simulator shows the exclusion attribute. Physical backup and restore remain pending |
| S5 | Integration fidelity | `test/live/live_rights_test.dart` revokes a grant in a disposable database behind a real local API and checks the app against the backend's own 404s, availability and replay. The 3 previously skipped live-isolation tests ran and passed (port 8010, disposable copy; see the evidence for setup) |

## 5. Exposure windows

| Situation | Maximum exposure |
|---|---|
| Online, content left open without navigation | The 5-minute freshness interval plus the request's timeouts (connect 8 s, receive 15 s): about **5 min 23 s** |
| Navigation, opening a page, resume | Immediate (one request) |
| Answer quoting external text, server unreachable | Taken down at the first check that cannot reach the server: at most the interval plus the timeouts |
| App in the background | Nothing is checked or shown. On resume the check is immediate. The OS app-switcher snapshot may show the last screen (§7) |
| Downloaded book, device offline | Readable under the offline policy until the next online check (unchanged, documented) |

## 6. Migration behaviour

- **New migration.** 0012 adds `excerpt_allowance_hours` and the `excerpt_period` and `excerpt_terms` check constraints. `excerpt_terms` is `NOT VALID`: new rows are checked, legacy rows are kept and never served.
- **Refused downgrades:**
  - 0012 → 0011: refused while any excerpts-only display grant exists;
  - 0011 → 0010: refused while a grant states an aggregate allowance, or while issued citations exist;
  - 0010 → 0009: unchanged from D-R2.1.
- **Tests.** Eight migration tests ran on scratch databases, created and dropped by the tests.
- **Disposable copy.** A copy of the live database was upgraded from 0006 to 0012 for the live tests, then dropped. No production database was used.

## 7. Outstanding limitations

1. **Physical devices.** No physical device was used; every check in the [device checklist](PHYSICAL-DEVICE-TEST-CHECKLIST.md) is pending.
2. **App-switcher snapshot.** The OS app-switcher snapshot is not obscured when the app is hidden.
3. **Old backups.** Copies restored from a backup taken before this change come back with their old rights record. They follow the offline policy until the first online reconciliation.
4. **Allowance scope.** The allowance is per learner account and per file. Several accounts each have their own allowance; this is a rights-holder decision.
5. **Allowance period bound.** Periods longer than 366 days are refused as unsupported until reviewed.
6. **Excerpts-only books** have no practice.
7. **What cannot be recalled:** copies on a device that never reconnects, text already read, and generated wording (not counted towards excerpt limits).
8. **Device-level access.** A rooted or jailbroken device can copy files regardless of the rights record.
9. **Live tests** are opt-in and not part of CI.

## 8. Deviations from the brief

- **Commit grouping.** F2 and F5 share one commit, F3 and S1 share one, and F6 and F7 share one: each pair changes the same code or is one stage.
- **Practice withholding** returns 404 rather than an emptied result (§3).
- **Live-test port.** The live tests used port 8010 and a `pg_dump` copy, because port 8000 and the original database were held by a server started earlier from another checkout, which was left running.
- **Owner request.** At the owner's request, a documentation commit removes figures the owner asked to keep private from the repository's documents, the course report and recorded results. History is not rewritten, and nothing is pushed.
- **Dependency audit.** Network-based dependency audits were not run, to avoid sending project data to an external service. Lockfiles were verified offline.

## 9. Verdict

**`PHASE_D_R2_2_BLOCKED`**

The only unmet acceptance criterion is "the repository remains private". The repository became public during the phase through a change made outside this work. Making it private again, or confirming that public is intended, is the owner's decision; this phase may neither change visibility nor push.

Every engineering criterion is met with evidence:
- F1 to F8 are resolved;
- S1 to S5 are investigated and their dispositions documented;
- probes A to D pass;
- no known bypass or false deletion acknowledgment remains in the reviewed paths;
- all earlier security tests pass, and the new tests fail on the original defects;
- migrations only preserve or restrict permissions;
- the worktree is clean, and no external AI service was called.

Once the owner settles the visibility, the work is ready for independent review as it stands.

This is not an independent review and not approval for production, NCTB processing or Phase E.
