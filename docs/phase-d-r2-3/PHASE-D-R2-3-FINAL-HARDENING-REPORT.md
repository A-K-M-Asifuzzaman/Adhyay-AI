# Phase D-R2.3: final security hardening and privacy recovery

Date: 2026-11-30. Branch `feature/phase-d-r2-3-final-hardening`, from `5688a3f` (`feature/phase-d-r2-2-security-closure`).

The implementation agent wrote this report. It is not an independent review.

**Scope of testing:**
- self-authored demonstration content, synthetic grants, emulator test accounts and disposable databases only;
- no NCTB content was accessed or processed, and no permission was changed;
- no OpenAI or embedding API, and no other paid service, was called;
- nothing was pushed, merged, deployed or rewritten.

## 1. Repository privacy status

| Check | Result |
|---|---|
| GitHub visibility before implementation | **private** (`private=true`; changed 2026-11-30 17:23:41 UTC by the owner) |
| Anonymous request to the repository | HTTP 404 (not publicly visible) |
| Visibility at the end of the phase | private, unchanged since 17:23:41 UTC |
| Commit identity for this phase | GitHub no-reply address of the owner's account, set in this repository's configuration only (global configuration unchanged) |

Earlier this day the phase was blocked twice, while the repository was still public.

## 2. Visibility investigation

All checks were read-only. No sensitive value is reproduced here.

**Confirmed:**

| Item | Finding |
|---|---|
| Who | GitHub's event feed records the repository being made public by the owner's account (two events) |
| When | Private at the start of Phase D-R2.2 and public at its end. The repository's `updated_at` was 2026-11-30 12:20:29 UTC, the most likely time of the change. It was made private again at 17:23:41 UTC |
| What was exposed | Branches `dev` (103 commits, the default) and `main` (1 commit), and pull request #1. Local feature branches were never pushed |
| Credentials | **None found.** Searched the full public history for API keys (OpenAI, Google, GitHub, AWS, Slack, Stripe), private-key blocks, service-account keys and stored passwords. The one password-like match is an invented value in a redaction test. `.env.example` has no passwords; no `.env`, keystore or Firebase configuration file was committed. **No credential rotation is needed** |
| Personal information | A personal email address appears as author and committer on 61 public commits (2026-11-26 to 28); the other commits use the GitHub no-reply address. No phone numbers. Three `nctb.gov.bd` addresses come from NCTB's public directory |
| Financial information on `dev` | Spending figures in evaluation results, the corpus cost report, the course report (Markdown and DOCX) and five other documents; amounts in five commit messages; hard-coded spending limits in two scripts |
| Cleanup `7b67dc0` | Preserved on the local branches; no amount remains in the local documentation. It was never pushed |

**Unknown:**
- The exact moment of the change: the event feed's timestamps are inconsistent and carry the repository's creation date.
- Who viewed or cloned it while public. GitHub's 14-day totals are 20 views (1 unique) and 21 clones (8 unique), but they cannot be attributed to the public window, and automated clones count too.

**Still true on GitHub** (now private): the personal address in commit metadata, and the financial figures in `dev`'s history and commit messages. Removing them would need a history rewrite and a force-push. The owner decided not to do that in this phase.

**Old server on port 8000.** A server started on 2026-11-28 from the pre-rewrite checkout `Adhyay-AI-claude` had run for about three days with no OpenAI key in its environment. During this phase's read-only inspection it stopped accepting connections, and its process exited. No signal was sent to it; the cause is unknown. All live tests used port 8010.

## 3. Financial privacy in the experiment scripts

`services/ingestion/phase_a.py` and `phase_b2.py` contained a default cap, an approval ceiling and a module-level cap.

**Change** (`services/ingestion/spending.py`):
- A paid run needs a per-run `--cap-usd` (no default) and the owner's approved ceiling in the environment (`ADHYAY_PHASE_A_APPROVED_CAP_USD`, `ADHYAY_PHASE_B2_APPROVED_CAP_USD`).
- Missing, invalid, non-positive or above-ceiling values refuse the run before anything starts. There is no unlimited mode, and a free B2 run has a zero cap.
- The ledger still reserves each call's worst case before sending and stops the run at the cap.
- Committed results are written without money fields. Per-call metering goes to the ignored `.private-metering/` folder and the ledger database.
- No amount remains in either script.

**Tests:** `test_spending_authorization.py` (19 tests), alongside the existing metering tests.

## 4. Restored-backup security (P0)

**Finding.** Backups taken before downloads were excluded (D-R2.2) contain `offline/` with its rights record. After a restore that record looked trusted until the first online check, so a revoked copy could be read offline in the meantime.

**Evaluated options:**

| Option | Assessment |
|---|---|
| Secure storage (Keychain / Keystore) | Strong, but needs a new plugin, and Keychain items can survive app reinstalls |
| Cache generation identifiers | What this phase uses, as an installation identifier stored where no backup reaches |
| Authorization leases (offline use expires after N days without contact) | Bounds offline revocation, but the lease length is a rights-holder term. Not imposed; recommended once holders state one |
| Platform restore signals | Inconsistent across platforms and versions; not relied on |

**Decision** ([ADR 0008](../adr/0008-installation-bound-trust-and-access-deadlines.md)):
- A random installation identifier is kept in Android's no-backup directory, or on iOS in a folder excluded from backup.
- The rights record carries the identifier and the learner's folder name.
- A different identifier or folder, or a record without a binding, is lost trust: nothing is readable, offline included, until the server confirms each copy for offline use.
- A display-only grant withdraws the copy, and tombstones are kept.
- An identifier that cannot be stored is replaced each run, which fails closed.

**Tests** (`test/security/restore_trust_test.dart`, 14):
- an old backup with a stale record (offline launch included);
- a pre-binding record;
- a backup without a record;
- another account's files;
- fresh online authorization;
- a display-only grant;
- previously withdrawn content;
- interrupted reconciliation, then restart, then completion;
- the identifier's persistence and fail-closed replacement;
- Android's no-backup path;
- the app's wiring.

**On the iOS Simulator:**
- `install/install-id` was written in the expected format;
- `install/` and `offline/` both carry `com.apple.metadata:com_apple_backup_excludeItem`;
- the identifier was present after a relaunch.

## 5. Authorization freshness

| Component | Before | Now |
|---|---|---|
| Refresh interval | 5 min | 2 min by default; `ADHYAY_ACCESS_FRESHNESS_SECONDS`, 30–300 s |
| Network | Dio connect 8 s and receive 15 s **per chunk**, so a trickling response could last indefinitely | Plus a hard 10 s end-to-end `accessDeadline` on every authorization request |
| Lifecycle | Timer stops when hidden; check on resume | Same, and the screen stays covered on resume until checked |
| Stale responses | Ignored by identity | Same; late replies after the deadline are ignored |
| Server refusal | Clears content | Same |

**Traffic estimate.** One check refetches the book, the open chapter and section, any open page or citation, the answer's replay and one availability request per download. At the default that is a few small requests every 2 minutes in the foreground, and none in the background.

**Measured** with a controlled clock and one-second steps (`test/security/exposure_and_privacy_test.dart`), with revocation right after a periodic check, the worst case:

| Scenario | Measured | Bound |
|---|---|---|
| Section left open, server answers | 120 s | interval |
| Section left open, server hangs | 120 s (the reader hides content as soon as a check starts) | interval + deadline |
| External AI answer, replay hangs | 129 s | interval + deadline |
| Resume, server hangs | covered 10 s, then the unconfirmed content is not shown | deadline |

**Defect found by this work.** The AI Teacher's replay awaited the stream's cancellation after its final event. Where cancellation was slow (as under the test clock), a **permitted** answer missed the new deadline and left the screen. The replay now completes on its final event. Two regression tests cover it: "a permitted external answer survives every refresh", and the live test, which checks the success path against the real backend.

This is not instantaneous revocation. Any shorter window a rights holder requires must be set from their stated conditions.

## 6. App-switcher protection

| Layer | Mechanism | Covers |
|---|---|---|
| Flutter (all screens) | An opaque cover with only the app's name when the app is inactive, hidden or paused. It hides content from screen readers and blocks touches. On resume it stays until the access check answers or the deadline passes | Reader, PDF viewer (original page), AI Teacher and citations, practice results, source previews: it sits above the navigator |
| Android 13+ | `setRecentsScreenshotEnabled(false)` in `MainActivity` | The Recents thumbnail |
| iOS | `SceneDelegate` adds a cover view on `sceneWillResignActive` and removes it on `sceneDidBecomeActive` | The app-switcher snapshot |

Snapshot protection is not screenshot prevention. `FLAG_SECURE` is not used; screenshots and screen recording stay possible.

**Tests:**
- lifecycle tests: the cover in every inactive state for the reader, the original page and the AI Teacher;
- the screen-reader traversal while covered contains only the app's name;
- a transient interruption;
- native configuration checks.

## 7. Architecture decisions

[ADR 0008](../adr/0008-installation-bound-trust-and-access-deadlines.md) records:
- installation-bound trust;
- the shorter, bounded freshness policy;
- the three-layer privacy cover;
- their limits.

## 8. Regression evidence

| Command | Result | Exit |
|---|---|---|
| `uv run ruff check`, `ruff format --check`, `uv lock --check` | clean | 0, 0, 0 |
| `uv run pytest -q` | **615 passed** (596 before) | 0 |
| Backend rights matrix (6 files) | 98 passed | 0 |
| Migration tests | 8 passed | 0 |
| Spending authorization and metering (`test_spending_authorization`, `test_rag`, `test_phase_b2`) | 82 passed | 0 |
| `dart format --set-exit-if-changed`, `flutter analyze`, `flutter pub get --enforce-lockfile --offline` | clean | 0, 0, 0 |
| `flutter test` | **469 passed, 4 skipped** (442 before; the skipped are the opt-in live tests) | 0 |
| App rights matrix (`test/security`, `open_session_test`, `answer_authorization_test`) | **157 passed** (130 before) | 0 |
| Live, opt-in (local API on port 8010, auth emulator, disposable copy of the live database upgraded to 0012, dropped afterwards) | **4 passed** | 0 |
| `flutter build apk --debug` | built; backup rules in the merged manifest | 0 |
| `flutter build ios --simulator --debug` | built | 0 |

**Mutation checks** (disposable copy of HEAD and a scratch database): **18 of 18 new protections detected.**

| Area | Mutation | Tests failing |
|---|---|---|
| P0 | installation binding ignored | 2 |
| P0 | account binding ignored | 1 |
| P0 | the provider passes no identifier | 1 |
| P0 | identifier not persisted | 1 |
| P0 | Android identifier kept in backed-up storage | 1 |
| P1 | no hard deadline | 3 |
| P1 | interval back to 5 minutes | 1 |
| P1 | the old replay code restored | 2 |
| P1 | no cover when inactive | 4 |
| P1 | cover lifted before the check | 1 |
| P1 | cover readable by screen readers | 3 |
| P1 | Android Recents protection removed | 1 |
| P1 | iOS native cover removed | 1 |
| Spending | approval ceiling not required | 5 |
| Spending | cap may exceed the ceiling | 3 |
| Spending | default cap restored | 4 |
| Spending | amounts written to results | 2 |
| Spending | paid B2 run without a cap | 2 |

The 27 D-R2.2 mutations were not re-run individually. The tests that detected them are unchanged and pass in the suites above.

## 9. Remaining platform limitations

1. **Android before 13.** The Recents thumbnail relies on the in-app cover being drawn before the system captures it, which Android does not guarantee.
2. **Restore detection limits.** Restoring the identifier together with the record (a full data-directory copy) is not detected. A rooted or jailbroken device can copy files.
3. **Screenshots** are not prevented, by design.
4. **Offline copies.** A copy whose permission ends while the device stays offline remains readable until the next online check (the documented offline policy). An authorization lease would bound this, once a rights holder states its length.
5. **Exposure window.** Content left open online can be visible for up to one interval (2 minutes by default), plus the deadline if a request hangs.
6. **Upgrades.** Existing installations re-confirm their downloads once, online, after updating.
7. **GitHub history** still holds the personal address and the financial figures listed in §2 (repository private).
8. **Self-review.** This is the implementation agent's own review; an independent review is still needed.

## 10. Physical-device checklist (pending; no physical device was used)

Record each result with the device, OS version, build and date. The D-R2.2 [checklist](../phase-d-r2-2/PHYSICAL-DEVICE-TEST-CHECKLIST.md) still applies; with the new interval, its window figure becomes about 2 min 10 s. These checks are added:

| # | Check | Expected | Android | iOS |
|---|---|---|---|---|
| 17 | Open a section; open the app switcher | Snapshot shows only the app name (Android 13+ shows no snapshot) | pending | pending |
| 18 | Android 12 or earlier, same as 17 | Note whether the cover is captured | pending | n/a |
| 19 | Pull down the notification shade or Control Centre over a section | Covered while shown; content back afterwards | pending | pending |
| 20 | Resume with no connection | Briefly covered (≤ 10 s), then only offline-permitted content | pending | pending |
| 21 | Screen reader on, app switcher | Nothing of the content is read out | pending | pending |
| 22 | Download, back up, restore to a device (or reinstall from a backup made by a version before D-R2.2) | Restored copies unreadable offline; readable only after an online confirmation | pending | pending |
| 23 | Revoke while a section is open; time it | Gone within about 2 min (no navigation) | pending | pending |

## 11. Commits (`5688a3f..HEAD`)

| Commit | Change |
|---|---|
| `e472c02` | Spending limits are runtime configuration, denied by default |
| `52055ae` | Restored or transferred downloads do not inherit trust |
| `48a0c11` | Bounded access deadlines and app-switcher privacy (includes the replay fix) |
| `f9aacd3` | The live rights test confirms a permitted answer survives the server's replay |
| (docs) | ADR 0008, this report, architecture notes |

All commits in this phase use the GitHub no-reply address.

## 12. Verdict

**`PHASE_D_R2_3_READY_FOR_INDEPENDENT_REVIEW`**

**Met:**
- the repository is private;
- the visibility change is investigated, with no credential exposure;
- restored backups fail closed;
- freshness is shorter and strictly bounded, with measured figures;
- app-switcher snapshots are protected on both platforms;
- spending limits are runtime configuration, denied by default;
- every earlier protection's tests pass;
- 18 of 18 new mutations are detected;
- both native builds and the live tests pass.

This is not an independent review, and not approval for production, NCTB processing or Phase E.
