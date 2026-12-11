# QA-01 security and functional findings

**Audit commit:** `f362a8c2cf36aa2f037136608a461a6c28a398cf`

Every confirmed finding below was reproduced by the audit itself: by executing code, querying the dependency database, or reading the running system. Claims the audit could not confirm are listed separately as hypotheses.

**Severity scale (applicability is stated per finding):**
- **Critical:** exploitable now in the delivered configuration.
- **High:** exploitable in a production configuration, or a security control missing on a shipped path.
- **Medium:** a correctness or security weakness with a narrower path, or one that is dormant today.
- **Low:** hardening, operational risk or a test-protection gap.
- **Informational:** context or documentation.

**No Critical finding.** No exploitable defect was found in the instructor demonstration's configuration. The rights, withdrawal, account-isolation, assessment-integrity and lifecycle-privacy controls held under every adversarial probe. Four mutations survived the suite. Three are test-protection gaps on correct code (F11, M12, M26: QA01-L01, L02, L07) and one is near-equivalent (M21: QA01-I04). None is a live defect.

## Summary

| ID | Severity | Component | Title |
|---|---|---|---|
| QA01-H01 | High | Backend dependencies | `certifi` 2026.7.22 trusts CA roots with compromised intermediates (production TLS path) |
| QA01-M01 | Medium | API composition | The whole learning API exists only in demo mode; outside demo, the request-body limit is not applied |
| QA01-M02 | Medium | RAG grounding | Claim-support check accepts claims that negate or reverse their cited excerpt |
| QA01-L01 | Low | Mobile tests | No test protects reloading the reading place when the account changes (mutant F11 survived) |
| QA01-L02 | Low | Backend tests | Per-excerpt limit on `getCitation` under a whole-page grant is unprotected by tests (mutant M12 survived) |
| QA01-L03 | Low | Backend tests | Destructive test fixtures have no database-name guard, on a server shared with the instructor database |
| QA01-L04 | Low | Operations | The instructor session runs from the mutable development checkout, not the pinned package |
| QA01-L05 | Low | CI | CI coverage gaps: no CI run since 28 Nov; silent OCR skips; goldens never in CI; lockfile not enforced; actions not SHA-pinned |
| QA01-L06 | Low | Dev dependencies | `pytest` 8.4.2 local tmpdir advisory |
| QA01-L07 | Low | Backend tests | No test protects the 16 KiB request-body middleware (mutant M26 survived) |
| QA01-L08 | Low | Mobile UI | Dark status-bar icons over dark AI Teacher screens after text input (actual captures, iOS and Android) |
| QA01-L09 | Low | Operations | Instructor launcher cannot recover a session whose API died while the emulator lives (observed; API restored from the pinned package) |
| QA01-I01 | Info | Identity | Emulator authentication is not a security boundary (by design) |
| QA01-I02 | Info | Test inventory | Six test renames in UI-02 not disclosed |
| QA01-I03 | Info | Documentation | `docs/testing.md` reports stale counts |
| QA01-I04 | Info | Backend tests | Bearer-token whitespace check untested (M21; near-equivalent) |
| QA01-I05 | Info | Performance evidence | UI-06-R2 percentage claims rest on n = 5, single cold samples and an exit-1 baseline |

---

### QA01-H01: `certifi` trusts compromised emSign intermediates (High)

**Location:** `uv.lock:124–129` (`certifi` 2026.7.22, transitive). It is pulled in by `requests` 2.34.2 (Firebase Admin's key fetch) and by `httpx` 0.28.1 / `httpcore` 1.0.9 (OpenAI client).

**Severity justification.** Upstream rates GHSA-6q48-6c7w-9gw2 CVSS 4.0 Critical (AV:N/AC:H/AT:P). For this project it is **High** rather than Critical because it needs both an on-path attacker and possession of a compromised key, and because the delivered demo makes no outbound TLS calls. The impact on a production deployment is severe: forged Google signing keys would let an attacker mint ID tokens the API accepts as any learner.

**Preconditions:** `ADHYAY_AUTH_MODE=firebase` (production), or `ADHYAY_TUTOR=openai` / `ADHYAY_EMBEDDER=openai`; plus a network-positioned attacker.

**Reproduction:**
1. Read the lock: `grep -A2 'name = "certifi"' uv.lock` shows version 2026.7.22.
2. Query OSV: `POST https://api.osv.dev/v1/querybatch` with `{"package":{"name":"certifi","ecosystem":"PyPI"},"version":"2026.7.22"}`. The result is GHSA-6q48-6c7w-9gw2, fixed in 2026.10.18.

**Expected:** no trusted root with compromised intermediates. **Actual:** the bundle includes `emSign ECC Root CA - G3`.

**Remediation:** bump `certifi` to ≥ 2026.10.18 in `uv.lock` (`uv lock --upgrade-package certifi`). Add an OSV check of `uv.lock` and `pubspec.lock` to CI.

**Regression test:** a CI step that fails on any OSV advisory for locked versions, and/or `assert certifi.__version__ >= "2026.10.18"` in a dependency test.

---

### QA01-M01: The learning API exists only in demo mode (Medium)

**Location:** `services/api/app.py:33` (`IMPLEMENTED = {"listGrades": …}`), `:284–300` (learning handlers registered only `if settings.demo_enabled`), `:302–305` (PDF route), `:174` (16 KiB body limit only when `demo_enabled`). `services/api/settings.py:85–90` forbids demo mode in production.

**Severity justification.** Today this fails closed: production answers 503 `capability_disabled`. So it is not a confidentiality issue, and it is not High. It is a correctness and release defect with a security edge:
- the reader, tutor, practice and progress handlers, with all their rights checks, cannot be deployed without turning on "demo" mode, which also means demo tutor and retrieval defaults and the `X-Data-Status: mock` labelling;
- any change that registers these routes outside demo mode would also lose the request-body limit, the only server-side bound on request size.

**Preconditions:** `ADHYAY_ENV=production` (or `ADHYAY_DEMO_ENABLED` unset).

**Reproduction:**

```python
from services.api.app import create_app
from services.api.settings import Settings
app = create_app(Settings(env="production", database_url="postgresql+psycopg:///x"))
[r.name for r in app.routes if getattr(r, "endpoint", None) and r.endpoint.__name__ != "disabled"]
```

**Reproduced in the audit:**

| Configuration | Real `/v1` handlers | Disabled operations |
|---|---|---|
| Production | **1** (`listGrades`) | 28 |
| Development with demo | 23 | 6 |

In production, `createTurn`, `submitAttempt`, `getSourcePage` and every other learning route resolve to `disabled`, so every learning call returns 503.

**Expected:** the production configuration serves the authorised learning routes under real authentication, with the same request limits.

**Actual:** production serves no learning feature. The body limit is tied to demo mode.

**Remediation:**
1. Separate *which routes are served* from *which tutor and content are used*: register the reader, tutor, practice and progress handlers whenever authentication is configured.
2. Keep demo content and the deterministic tutor behind the demo flag.
3. Apply the body-size limit unconditionally, in the middleware or at the server (`--limit-max-requests` alone does not bound body size).
4. Document the production posture.

**Regression test:** `create_app(Settings(env="production", auth_mode="firebase", …), verifier=…)` registers each learning operation to its real handler, and a 20 KiB POST returns 422 in production configuration.

---

### QA01-M02: Grounding accepts negated or reversed claims (Medium; dormant)

**Location:** `services/api/grounding.py:108–134` (`supported_by`, `MIN_SUPPORT = 0.5` at `:105`), applied to `support_status == "model_cited"` claims at `:207–212`. Emitted only by `services/api/openai_tutor.py:335`.

**Severity justification.**
- **Integrity impact:** a generated answer could state the opposite of the textbook while showing a "verified" citation to the very passage it contradicts. For a learning product whose promise is "every answer shows the exact page", that matters.
- **Dormant today:** the delivered deterministic tutor emits only `excerpt_only` claims (verbatim quotes), and the OpenAI tutor is disabled. Hence Medium, not High.
- **Prerequisite:** it must be fixed before generative tutoring is enabled.

**Reproduction** (audit worktree, unmodified `grounding.py`):

```python
from services.api.grounding import supported_by
q = ["Evaporation needs heat from the sun, so a puddle dries faster in sunlight."]
supported_by("Evaporation needs heat from the sun.", q)                         # True  (faithful)
supported_by("Evaporation does not need heat from the sun.", q)                 # True  (negated)
supported_by("A puddle dries slower in sunlight because evaporation needs heat.", q)  # True (reversed)
supported_by("Water boils at 50 degrees.", ["Water boils at 100 degrees Celsius at sea level."])  # False
```

The check correctly rejects invented numbers, unrelated claims and an injected instruction (see ADVERSARIAL-TEST-RESULTS, G-probes).

**Expected:** a claim whose polarity or comparison contradicts its excerpt is rejected or downgraded to an abstention.

**Actual:** accepted as supported.

**Remediation:**
- Before enabling the OpenAI tutor, add a polarity and comparative guard: reject when the claim contains a negation or antonym that its excerpt lacks (not/never/no/নয়/না, faster↔slower, more↔less, increases↔decreases).
- Or add an entailment or model-judge step, as the code's own `ponytail:` note says.
- Or render `model_cited` claims visibly as paraphrases, never with the "verified" treatment.

**Regression test:** parameterised `supported_by` cases for negation, comparative reversal and antonyms in English and Bangla must return False.

---

### QA01-L01: Reading place on account change is unprotected by tests (Low)

**Location:** `apps/mobile/lib/core/progress/reader_position.dart:35` (`ref.watch(sessionOwnerProvider)` in `build()`).

**Severity justification.** Production code is correct today. But removing this one line (mutant F11) lets account B's Home resume account A's last section in the same app session, and the full Flutter suite still passes. Mutant F09 (a device-wide key) was caught only incidentally, by journey tests that seed the old key name. This is a regression-protection gap on an account-isolation property.

**Reproduction:** apply F11 from `docs/qa-01/adversarial/mutants_flutter.py`, then run `flutter test --exclude-tags golden`: 0 failures (SURVIVED, 57 s).

**Expected:** a test fails when the reading place is not reloaded for a new owner.

**Remediation:** none in production code.

**Regression test:** sign in as A and save a position; switch to B; Home shows no "Continue reading" for A's section, and `readerPositionProvider` is null; switch back to A and the position returns.

---

### QA01-L02: Citation per-excerpt limit unprotected by tests (Low)

**Location:** `services/api/reader.py:375–376` (`getCitation`: 404 when the quote is longer than the grant's `max_excerpt_chars`).

**Severity justification.** The code is correct today, but mutant M12 (removing the check) left all 615 backend tests passing (SURVIVED, 210 s). The existing citation test exercises only excerpts-only grants. There, issued citations always fit, because `keep_within` never issues an over-limit quote, so the check is never decisive. It *is* decisive for:
- a whole-page grant that also states a per-excerpt limit, where no issuance is required;
- an excerpt limit tightened after citations were issued.

In both cases the endpoint would return quotes longer than the rights holder permits. This is a regression-protection gap on a rights term.

**Reproduction:** apply M12 (`docs/qa-01/adversarial/mutants_backend.py`) and run `pytest`: 615 passed.

**Proposed regression test (written and verified by the audit):** `docs/qa-01/adversarial/test_qa01_gaps.py`.
- On unmodified code: **1 passed**.
- With M12 applied: **1 failed** (`('nctb-2026-testbook0000001-…-p1-c0', 48, 200)`, a 48-character quote served under a 40-character limit, using the suite's synthetic generated fixture).

**Remediation:** add that test (or an equivalent) to `services/api/tests/`. No production change is needed.

---

### QA01-L03: Destructive test fixtures have no database guard (Low)

**Location:** `services/api/tests/test_live.py:24, 45, 77, 104` (`alembic downgrade base` against `ADHYAY_TEST_DATABASE_URL`). `services/api/tests/test_slice.py:38` uses the same variable.

**Severity justification.** On this machine the instructor database `adhyay_instructor_ui06r3` lives on the same PostgreSQL server as `adhyay_test`. A mistyped or reused `ADHYAY_TEST_DATABASE_URL` would downgrade a non-test database to an empty schema with no prompt. This needs an operator error, hence Low.

**Reproduction:** inspection. No fixture checks the database name. The audit avoided the risk by using `adhyay_qa01_test`.

**Remediation:** fail fast unless the database name matches `^adhyay_.*test` (or a `ADHYAY_TEST_DATABASE_DESTRUCTIVE_OK=1` opt-in), and refuse names in a deny-list that includes the demo databases.

**Regression test:** the fixture raises before connecting when given `…/adhyay_instructor_ui06r3`.

---

### QA01-L04: Instructor session runs from the development checkout (Low)

**Evidence:**
- PID 21601 (`uvicorn … --port 8016`) and PID 21482 (Auth Emulator on 9199) both have their working directory in `Adhyay-AI-publish`.
- They use `Adhyay-AI-publish/.venv` and `Adhyay-AI-publish/scripts/demo/instructor-firebase.json`, and started at 12:13 on 2 December.
- `docs/ui-07/INSTRUCTOR-DEMO-GUIDE.md` describes the pinned package as "the version already running".
- Backend code is identical today (no diff in `services`, `contracts`, `uv.lock` or `alembic.ini` between `runtime/` and the checkout).

**Impact:** a branch switch or `uv sync` in `Adhyay-AI-publish` would change the code and packages under a live demonstration, and the package's STOP launcher will not stop it.

**Remediation:** before the assessed demonstration, restart from `START_ADHYAY_DEMO.command`. Correct the guide's wording.

**Regression check:** `lsof -a -p <api pid> -d cwd` resolves inside `Adhyay-AI-Instructor-Demo/runtime`.

---

### QA01-L05: CI coverage gaps (Low)

**Location:** `.github/workflows/ci.yml`.

**Evidence:**
- **Stale CI:** the last CI run was 28 November 2026 on `dev` (`gh run list`). No later branch was pushed, so all D-R2 and UI-01 to UI-07 work has local evidence only.
- **Silent skips:** Ubuntu installs no Tesseract or Poppler, so `test_ocr_quality` (real-Tesseract round trips) and `test_pilot_rehearsal` skip silently there.
- **Goldens:** the 189 goldens never run in CI (documented: macOS renders).
- **Lockfile:** `flutter pub get` without `--enforce-lockfile`.
- **Action pinning:** actions pinned by tag, not SHA.

**Remediation:**
- install `tesseract-ocr` and `poppler-utils` in CI, and fail on unexpected skips (`-rs` plus a skip budget);
- add a macOS golden job;
- use `--enforce-lockfile`;
- pin actions by SHA;
- run CI on the integrated branch before any merge.

---

### QA01-L06: `pytest` 8.4.2 tmpdir advisory (Low)

GHSA-6w46-j5rx-g56g / CVE-2025-71176, fixed in 9.0.3. Affects only development and CI on shared UNIX hosts. **Remediation:** upgrade with the next toolchain refresh.

---

### QA01-L07: Request-body limit unprotected by tests (Low)

**Location:** `services/api/app.py:174–186` (16 KiB streaming limit; active only in demo mode, see QA01-M01).

**Severity justification.** The middleware works. On unmodified code, a schema-valid 20,038-byte JSON body (a short question padded with whitespace) is rejected with 422 "Request body exceeds 16 KiB.". But mutant M26, which removes the check, left all 615 backend tests passing, and the same body then reaches the handler (404). The audit's own probe P18 also missed it: its 20,000-character question was rejected earlier, by the 4,000-character `Text` schema limit. This is the only server-side bound on request size, so a regression would go unnoticed.

**Reproduction:** `docs/qa-01/adversarial/body_limit_probe.py` (run with `PYTHONPATH=.` from a worktree), unmodified and then with M26 applied.

**Remediation:** add the probe as a test.

**Regression test:** a padded body over 16 KiB → 422; the same JSON compact → passes the middleware.

---

### QA01-L08: Dark status-bar icons over dark AI Teacher screens on device (Low)

**Evidence (actual captures, both platforms):** `docs/ui-07/evidence/screens/ios-teacher-answer.png` and `ios-teacher-evidence.png` (iPhone 17 simulator) and `android-teacher-keyboard.png` (Android 16 emulator) all show the clock and status icons in dark grey over the dark Aurora background. In `ios-teacher.png`, before a question is typed, the same screen shows light icons.

**Severity justification.** The system clock, connectivity and battery become hard to read on the screen learners use most. This is an accessibility and legibility issue, not a data issue, and it is cosmetic in the sense that app content stays readable. Hence Low.

**What the audit established:**
- **The Flutter layer requests the correct style.** Two audit harnesses on the real app, under iOS and in-app Dark, show this. `status_bar_test.dart` covers all four tabs; `status_bar_answer_test.dart` covers the Teacher before and after a submitted question with the answer rendered. Every case requests `statusBarBrightness=dark` / `statusBarIconBrightness=light` (light icons).
- **No production code sets an explicit style.** There is no `AnnotatedRegion<SystemUiOverlayStyle>` and no `SystemChrome` call outside the showcase; the style comes from whichever Material `AppBar` last set it.
- **Every faulty capture follows text input** (iOS answer and evidence after typing; Android with the keyboard up). The root cause therefore probably sits below Flutter's requested style: the native or system-bar state after the software keyboard. **It was not identified** without a device session. The demonstration simulators were not used for experiments.

**Expected:** light status content over every dark screen. **Actual:** dark content after text input on the Teacher screen.

**Recommended correction:**
1. Wrap the shell (and pushed full-screen routes) in an `AnnotatedRegion<SystemUiOverlayStyle>` derived from the active theme's brightness.
2. Re-assert the style when the keyboard hides (`didChangeMetrics` when the bottom inset returns to 0).
3. Verify on an audit simulator and emulator.

**Regression test:** a native integration step (iOS and Android): type and send a question in Dark, dismiss the keyboard, screenshot, and assert light status content. The widget harnesses above remain as the Flutter-layer guard.

---

### QA01-L09: The instructor launcher cannot recover a session whose API died (Low)

**Location:** `Adhyay-AI-Instructor-Demo/START_ADHYAY_DEMO.command` → `runtime/scripts/demo/start-demo.sh:45–50`. In `--instructor` mode it exits 1 when any of 9199, 4411 or 4511 is listening.

**What happened (observed during the takeover):**
1. The instructor API (PID 21601, started 12:13 from the development checkout) stopped abruptly some time after its last logged request at 14:58. There was no shutdown or error line in `Adhyay-AI-publish/.demo-run/instructor/api.log`, which is consistent with the owning terminal closing. The audit never signalled that process; the exact cause is unknown.
2. At 16:45 `/ready` returned no reply, while the Auth Emulator (PID 21482) was still serving.
3. Double-clicking `START_ADHYAY_DEMO.command` ran `start-demo.sh --instructor`. It refused because emulator port 9199 was still in use, exited, and its exit trap ran STOP, which owned nothing. The result was no API and no error visible beyond the Terminal window.
4. Restarting the emulator would erase its in-memory learner accounts and sign both demo apps out.

**Severity justification.** This hits demonstration availability, not security. A half-failed session cannot be recovered by the documented launcher without losing the signed-in demo accounts. Hence Low, but worth fixing before the assessed demonstration.

**Recovery applied (owner request: keep the demo showable):**
- only the API was started, with the launcher's exact step-3 settings, from the **pinned package runtime**, reusing the running emulator and the same database (`docs/handover/restore-instructor-api.command`);
- the result: `/ready` → ready at 16:48, with the API working directory now `Adhyay-AI-Instructor-Demo/runtime`;
- both apps reconnected and stayed signed in (screenshots taken);
- no database, PDF, account or device was reset.

**Remediation:** in `start-demo.sh --instructor`, reuse a listening Auth Emulator (as the non-instructor path already does) and start only the missing services. Document the API-only recovery in `DEMO-GUIDE.md`.

**Regression check:** with the emulator up and the API down, START brings the API to `/ready` without touching the emulator.

---

### QA01-I01: Emulator authentication is not a security boundary (Informational)

The Firebase Auth Emulator issues unsigned tokens. The backend compensates by restricting emulator mode:
- explicit development/test only, never production;
- a `demo-` project;
- a loopback emulator host;
- loopback clients only, via the `app.py` middleware;
- a token-lifetime check.

Mutants M22, M23 and M24 each break one of these restrictions, and each fails the suite.

A hand-crafted unsigned token naming an existing emulator user was **rejected** (probe P08: 401). Any local process that obtains a real emulator token can still act as that user. Android `adb reverse` exposes the loopback port to the emulator device. This is acceptable for a local demonstration only, and is one reason public release requires a production Firebase project.

### QA01-I02: Undisclosed test renames (Informational)

Six tests from the `1f13365` baseline are absent by name at `f362a8c`. All six were renamed in `16c2664` with their assertions preserved or strengthened (see TEST-INVENTORY-VERIFICATION). The UI-02 report states "no baseline test missing" without listing them. **Remediation:** record renames in future inventories.

### QA01-I03: Stale test counts in `docs/testing.md` (Informational)

It states "335 passed, 3 skipped"; the reproduced numbers are 669 passed and 4 skipped. **Remediation:** update it with the final course testing summary.

### QA01-I05: UI-06-R2 performance percentages are not statistically supported (Informational)

`docs/ui-06-r2/CONTROLLED-BENCHMARK-RESULTS.md`: the "warm UI p95 improved 5.7 %" figure (12.84 → 12.11 ms median) and "cold 23.7 % slower" figure (18.53 → 22.92 ms) have weak foundations:
- each configuration has **5** warm repetitions, with within-configuration spreads up to about 6 ms (R2 final: 11.41–17.83 ms);
- cold is a **single** sample per configuration;
- the UI-05 baseline run **exited 1** with the catalogue framework error;
- all runs are debug-mode iPhone-simulator runs.

The method is careful (fixed question order, matched sources, isolated backend), and the conclusion that the experimental patches lacked evidence is sound. But the percentage deltas are within noise and should not be quoted as improvements or regressions. **Remediation:** profile-mode device runs with ≥ 10 repetitions and confidence intervals (QA-02).

### QA01-I04: Bearer whitespace check untested (Informational)

`services/api/identity.py`: `any(c.isspace() for c in token)` → 401. Mutant M21 removed it and the suite stayed green. Behaviour is unchanged in practice, because such a token is not a valid JWT and the verifier rejects it (probe P03: 401). Add a unit case when convenient.

---

## Unverified hypotheses (not findings)

| ID | Hypothesis | What was checked | How to confirm |
|---|---|---|---|
| H1 | Startup Retry after a failure *after* Firebase initialization may fail again, because `useAuthEmulator` is called twice | `main.dart` `_initialize` and `auth.dart:94–110`; UI-07 tests use a fake initializer | Inject a throw after `FirebaseAuthGateway.start()` on a simulator and press Retry |
| H2 | On Android below API 33, the app-switcher snapshot relies on the Flutter cover being painted in time | `MainActivity.kt` uses `setRecentsScreenshotEnabled` (API 33+) | Physical Android 12 device |
| H4 | Android Teacher composer hidden by the keyboard (`android-teacher-keyboard.png` shows no question field above the keyboard) | Audit widget harness `composer_keyboard_test.dart` (keyboard inset applied before mounting, navigation via router): the field stays above a 300 dp keyboard at 390×844 (bottom 536 < keyboard top 544) and 360×640 (332 < 340). The UI-07 IME evidence is only `mInputShown=true`. The likely explanation is a capture taken during the keyboard animation. | On an audit emulator, focus the field, wait for the IME animation to finish, then screenshot |

**Known limits (documented design, not defects):**
- Offline revocation is not instantaneous while a device is disconnected.
- Online, revoked content can remain on an open screen for up to `accessFreshness` + `accessDeadline` (130 s by default).
- Rooted or jailbroken devices can read app storage and bypass app-switcher and backup protections.
- The demo tutor is deterministic; generative tutoring is disabled, and no paid calls are made.
