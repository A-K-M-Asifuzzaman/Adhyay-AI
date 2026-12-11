# QA-01 dependency and repository security review

**Audit commit:** `f362a8c2cf36aa2f037136608a461a6c28a398cf`

**Method.** Exact versions were read from `uv.lock` (79 PyPI packages) and `apps/mobile/pubspec.lock` (89 hosted Pub packages; the 8 Flutter SDK packages are pinned by Flutter 3.44.6). All 168 were sent to the OSV.dev batch API on 2 December 2026. OSV aggregates the GitHub Advisory Database, PyPA and Pub advisories. Only package names and versions were sent.

**No package was upgraded.**

## Advisories that match a locked version

| ID | Package @ locked version | Advisory | Fixed in | Applicability | QA-01 severity |
|---|---|---|---|---|---|
| QA01-H01 | `certifi` 2026.7.22 (transitive) | GHSA-6q48-6c7w-9gw2 / PYSEC-2026-4320. The bundle contains `emSign ECC Root CA - G3`; eight intermediates chaining to it have compromised private keys. Upstream rates it CVSS 4.0 **Critical** (AV:N/AC:H/AT:P). | 2026.10.18 | **Production path only.** In `auth_mode=firebase`, Firebase Admin fetches Google's token-signing certificates over TLS, and OpenAI calls use TLS. An on-path attacker holding a compromised key could serve forged signing keys and mint accepted ID tokens. **Not reachable in the instructor demo**, which uses only the loopback Auth Emulator and makes no outbound TLS calls. | **High**: blocks any production or networked deployment; not exploitable in the local demo |
| QA01-L06 | `pytest` 8.4.2 (dev group) | GHSA-6w46-j5rx-g56g / CVE-2025-71176. Predictable `/tmp/pytest-of-{user}` directories enable local denial of service or privilege issues on shared UNIX hosts. | 9.0.3 | Development and CI only; never shipped. CI runners are single-tenant. | **Low** |

No hosted Pub package matched an advisory. OSV's Pub coverage is narrower than PyPI's, so **no matches is not proof that the Flutter dependencies are free of vulnerabilities**.

**Remediation:**
- QA01-H01: lock `certifi>=2026.10.18`. The lock is enforced (`uv sync --locked` in CI). Regression check: `uv run python -c "import certifi; print(certifi.__version__)"` must report ≥ 2026.10.18, and an OSV query of the lock must be clean.
- QA01-L06: move to `pytest>=9.0.3` when the test toolchain is next refreshed.

## Pinning and supply chain

| Area | Observation | Assessment |
|---|---|---|
| Python | Direct dependencies pinned exactly in `pyproject.toml`; `uv.lock` enforced with `uv sync --locked` in CI | Good |
| Flutter | `pubspec.lock` committed; Riverpod locked at 3.5.0 (UI-06-R1 root cause verified: lock entries and regression test present) | Good |
| Flutter CI | `flutter pub get` without `--enforce-lockfile` | **Low (QA01-L05)**: CI may resolve differently from the lock if constraints allow |
| GitHub Actions | `actions/checkout@v4`, `astral-sh/setup-uv@v6`, `subosito/flutter-action@v2` pinned by tag, not by commit SHA; workflow `permissions: contents: read` | **Low (QA01-L05)**: a retagged action could run in CI. The token scope is minimal. |

## Secrets and sensitive data

| Check | Result |
|---|---|
| Tracked tree: OpenAI (`sk-`), Google API key (`AIza…`), private-key PEM, GitHub, Slack and AWS token patterns | No matches |
| Entire history, all branches (`git log --all -G`) | **0** commits match those patterns |
| Tracked key stores and configs (`.jks`, `.keystore`, `key.properties`, `google-services.json`, `GoogleService-Info.plist`) | None; only `.env.example`. `.gitignore` covers `.env*`, `*.jks`, `*.keystore` and `key.properties`. |
| Spending figures in tracked Markdown | None at the audit commit. Historical commits are out of scope for rewriting (no history rewrite authorised). The D-R2.3 investigation already recorded that history retains earlier personal and financial data, and the repository is private. |
| Emulator API key in source (`Aemulator-only-not-a-real-key-…`) | Placeholder accepted only by the Auth Emulator; release builds ignore the emulator (`kReleaseMode` check). Not a credential. |
| CI database password `adhyay-ci-only` | Disposable CI service-container credential, documented as non-secret |
| Server logs | JSON formatter with allowlisted fields only (request ID, method, route template, status, duration). Production logs exception type only. Validation errors never echo input. |

## Build configuration

| Platform | Finding |
|---|---|
| Android release | Signing comes only from the git-ignored `key.properties`; without it a release build fails, unless `-PadhyayTestSigning` explicitly produces a debug-signed TEST build. `usesCleartextTraffic` appears only in the **debug** manifest. Backup and data-extraction rules are present. `setRecentsScreenshotEnabled(false)` (API 33+). |
| Mobile API base | Release builds refuse a non-`https://` base URL (`api_client.dart:439`). Redirects are disabled (`followRedirects = false`, `maxRedirects = 0`), and mutant F07 confirms tests catch this. |
| iOS | ATS allows local networking only (`NSAllowsLocalNetworking`). |
| Backend | Emulator authentication refuses production, an implicit environment, non-`demo-` projects and non-loopback hosts. Injected verifiers are restricted to `env=test`. Paid OpenAI use requires a key, a positive monthly cap and a verified price. Mutants M22 and M25 confirm tests catch each guard. |

## Repository state

| Check | Result |
|---|---|
| Visibility | `PRIVATE` (`gh repo view`) |
| Remote branches | Only `dev` (`2150c28`) and `main` (`5740ffa`). No UI or audit branch has been pushed. |
| Local references | 25 recorded before the audit; the audit added only `audit/qa-01-independent-release-review` |
