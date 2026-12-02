# Verified current state

Verified by Claude Code on 2 December 2026. Every row was checked directly, by a command run or a file read during the takeover. Rows that only restate an earlier report are labelled "reported".

## Repository

| Item | Verified value |
|---|---|
| Authoritative checkout | `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish`; remote `github.com/A-K-M-Asifuzzaman/Adhyay-AI` |
| Visibility | `PRIVATE` (`gh repo view`) |
| Development branch / HEAD | `feature/ui-07-final-quality-assurance` @ `f362a8c2cf36aa2f037136608a461a6c28a398cf`; clean worktree, no uncommitted changes |
| Remote branches | Only `dev` (`2150c28`) and `main` (`5740ffa`). No phase branch has been pushed. |
| Local branches | 25 references before the audit (phase branches A to UI-07), all preserved. The audit added only `audit/qa-01-independent-release-review`. |
| Ancestry | `1f13365` (security baseline), `d83ed8d` (UI-01), `7d4656c` (UI-02), `8e65861` (UI-06-R2) and `0af21ce` (UI-06-R3) are ancestors of `f362a8c` |
| Commit identity | Repository-level GitHub no-reply address (global configuration untouched) |
| Older checkout | `Adhyay-AI-claude` predates the rewrite; not used |
| Repository `CLAUDE.md` | None existed; one is added on the audit branch |

## Builds and tests (reproduced on isolated audit services)

| Suite | Result |
|---|---|
| Flutter full | **669 passed, 4 skipped** (the opt-in live tests), exit 0 |
| Flutter goldens | **189**, all passing and counted *within* the 669 (480 non-golden + 189 = 669) |
| Backend pytest | **615 passed, 0 skipped**, 4 warnings, exit 0 (audit database) |
| Opt-in live tests | **4 passed** against an audit-only API (port 8000), Auth Emulator (9099) and database |
| Static checks and locks | **Re-run and clean:** `flutter analyze` (no issues); `dart format` (148 files, 0 changed); `pub get --enforce-lockfile`; `ruff check`; `ruff format --check` (94 files); `uv lock --check` |
| Native builds | Reported by UI-07 (`docs/ui-07/evidence/*-build.log`); not rebuilt in the audit |

## Runtime (instructor demonstration)

| Item | State at audit time |
|---|---|
| API | 127.0.0.1:8016, `/ready` → ready, migrations current |
| Auth Emulator | 127.0.0.1:9199 (project `demo-adhyay-instructor`) |
| Database | `adhyay_instructor_ui06r3` (never used by the audit) |
| Devices | iOS Simulator "Adhyay UI-06 Audit Phone" booted with the app; Android `emulator-5580` with the app, `adb reverse` 8016/9199 in place |
| Source | Originally ran from the development checkout (QA01-L04). That API stopped after 14:58 (cause unknown) and was **restored at 16:48 from the pinned package** (`Instructor-Demo/runtime`) with `docs/handover/restore-instructor-api.command`, reusing the original Auth Emulator (still configured from the development checkout) and database. The START launcher could not do this (QA01-L09). |
| Physical Android phone | **Not connected** (`adb devices`, `system_profiler SPUSBDataType`) |

## Content and rights

| Item | Verified |
|---|---|
| Student-facing content | Self-authored demonstration books only (`demo-water`, `demo-selfauthored-en`/`-bn`), labelled in the UI |
| NCTB inventory (documentation and manifests only; no NCTB file opened) | 162 files; 99 subjects (63 with two editions + 36 shared = 162); 35/35/35/57 files for Classes 6/7/8/9–10; 24,629 pages (per-book sum matches); 90,044 chunk-lineage records; `human_verified_books = 0` |
| NCTB activation | **Not authorised.** No grant exists, and the default-deny rights engine refuses it. |
| Paid AI | Disabled by configuration. The OpenAI tutor needs a key, a cap and a verified price. No paid call was made in the audit. |

## Open release gates

These are tracked in `docs/qa-01/RELEASE-GATE-MATRIX.md`:
- QA-01 findings (H01, M01, M02, Low items);
- physical-device profiling and spoken TalkBack/VoiceOver;
- production Firebase and an HTTPS backend;
- release signing;
- academic deliverables: signed APK, Figma link, report length, real team contributions and reviews.

**Known documentation drift:**
- the README's Download section points to a GitHub Releases page that is empty;
- `docs/testing.md` has stale counts (QA01-I03);
- the instructor demo guide's statement about which source is running (QA01-L04).
