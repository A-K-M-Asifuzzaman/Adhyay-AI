# Dependency security remediation (H01, L06)

## H01: certifi trust bundle

| Item | Verified |
|---|---|
| Advisory | GHSA-6q48-6c7w-9gw2 / PYSEC-2026-4320, published 20 October 2026; CVSS 4.0 Critical upstream (AV:N/AC:H/AT:P) |
| Affected authorities | The `emSign ECC Root CA - G3` root; eight eMudhra intermediates chaining to it have compromised keys |
| Affected versions | certifi 2019.03.09 to before 2026.10.18 |
| Locked and installed before | 2026.7.22 (`uv.lock`); the installed bundle contained emSign ECC G3, ECC C3, Root C1 and Root G1 |
| Release history (PyPI) | 2026.10.18 removed every emSign root. 2026.10.23 re-added only `emSign Root CA - G1` (RSA, not in the advisory); ECC G3, ECC C3 and C1 stay out. 2026.11.20 has the same set. |
| Chosen version | **2026.10.23**: fixed, no OSV advisory, 40 days old; the newest (2026.11.20) is only 12 days old |
| Change | `uv lock --upgrade-package 'certifi==2026.10.23'`. The `uv.lock` diff covers the certifi entry only (version, sdist, wheel); no other package moved. `uv lock --check` passes. |
| Runtime path | `certifi` is used by `requests` 2.34.2 (Firebase Admin's certificate fetch) and by `httpx` 0.28.1 / `httpcore` 1.0.9 (OpenAI client) |
| Installed after | 2026.10.23; `emSign ECC Root CA - G3`, `ECC C3` and `Root C1` **absent**; `requests.utils.DEFAULT_CA_BUNDLE_PATH == certifi.where()`; `ssl.create_default_context(cafile=certifi.where())` loads 118 roots |
| Applicability today | The instructor demo makes no outbound TLS calls (Auth Emulator on loopback; no OpenAI key). It would apply to a production Firebase deployment or an OpenAI-enabled tutor. |
| Regression test | `services/api/tests/test_dependency_security.py`: the three affected roots are absent and the version is ≥ 2026.10.18 |
| Not done | No production Firebase connection and no OpenAI call (neither is authorised). The trust store was verified statically. |

**Instructor package:** its runtime keeps certifi 2026.7.22, as pinned to `0af21ce`. The demo makes no outbound TLS calls, so the advisory does not apply to it. Updating the pinned runtime would mean running unverified remediation code there, which is out of scope. It should be refreshed when the package is next rebuilt from a re-verified release.

## L06: pytest

Handled in Wave 6; see that section of the remediation report.
