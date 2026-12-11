# Dependency security verification (H01, L06)

| Item | Value |
|---|---|
| Audit date | 2026-12-03, 09:25 UTC |
| Advisory database | OSV.dev (`api.osv.dev/v1/querybatch`, plus `/v1/query` and `/v1/vulns/{id}`) |
| Tool | An independent script written for R2, not R1's `scripts/ci/osv_check.py` |
| Data sent | Ecosystem, package name and version only |
| Scope | Every versioned package in `uv.lock` (79 PyPI) and every hosted package in `apps/mobile/pubspec.lock` (89 Pub) at `e02af87`: **168 queries** |

**Not covered:**
- 8 Flutter SDK packages (`flutter`, `flutter_test`, `sky_engine` and others; source `sdk`), which OSV cannot query by version;
- the Flutter, Dart and Python toolchains;
- system libraries (OpenSSL from Homebrew and others);
- the Android and iOS platform SDKs.

## Results

| Check | Result |
|---|---|
| Advisories against the 168 locked packages | **0**. R1's figure is reproduced. Output: `evidence/osv-independent.txt` |
| certifi 2026.7.22 (before) | Affected: **GHSA-6q48-6c7w-9gw2 / PYSEC-2026-4320**, "certifi bundles emSign root CAs with compromised intermediate CA keys". Introduced 2019.03.09, fixed in **2026.10.18**. The advisory recommends 2026.10.19 or later, which restored the unaffected emSign roots. |
| certifi 2026.10.23 (after) | No advisories. Installed bundle: `emSign ECC Root CA - G3` (the affected root), C3 and C1 are **absent**. `emSign Root CA - G1` is present, as 2026.10.19 intended. |
| pytest 8.4.2 (before) | Affected: **GHSA-6w46-j5rx-g56g / CVE-2025-71176 / PYSEC-2026-1845** (vulnerable tmpdir handling, CVSS 3.1 AV:L). Fixed in **9.0.3**. |
| pytest 9.0.3 (after) | No advisories |
| Other lock changes | None. The `uv.lock` diff `4ee00bf..e02af87` changes only certifi and pytest (8 lines in and 8 out), with no transitive drift. |
| Compatibility | Backend suite under pytest 9.0.3 at `e02af87`: see `FINAL-RELEASE-GATE-MATRIX.md`. |
| Instructor runtime | Its `uv.lock` still pins **certifi 2026.7.22 and pytest 8.4.2** (`Instructor-Demo/runtime/uv.lock`). **Exposure:** the demo API makes no outbound TLS calls in its configuration (no OpenAI key, local emulator, hash embedder), so the affected root is not exercised. pytest is not used at runtime. Refresh both at the next package rebuild. |

## Closure

- **H01: closed for the repository.** The residual risk is in the pinned instructor runtime (low; no outbound TLS).
- **L06: closed.**

A clean dependency scan shows that no **known, published** advisory matches these exact versions on the audit date. It does not show that the application has no vulnerabilities.
