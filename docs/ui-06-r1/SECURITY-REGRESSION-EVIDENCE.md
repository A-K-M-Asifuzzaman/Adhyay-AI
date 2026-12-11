# Security and offline regression evidence

The Riverpod fix upgrades the scheduler used by the existing provider graph. It does not change Adhyay's session, catalogue, tutor, billing, citation, offline inventory or assessment authority. The authorized UI still uses the server-selected revision and drops retained data during a new check. Profile account transitions, the privacy cover, native PDF methods and the TOC authorization overlay retain their UI-06 release behavior.

| Boundary | Regression evidence |
| --- | --- |
| Catalogue and account | API-mode overlay regression tests selection and returning to the active Learn branch. Existing account isolation, epoch refresh and session tests stay in the focused inventory. |
| Reader and source | Existing tests verify fresh section, exact revision, source removal during the TOC, and PDF withdrawal while zoom is active. The full native harness tests opening, zooming, panning and returning to the same section. |
| Tutor | Existing source, replay, withdrawal and SSE checks run separately, including the backend fixture Stop semantics. |
| Practice | Existing disclosure, submission, result withdrawal, replay authorization, citation and background tests remain covered. |
| Privacy | Existing app-switcher cover tests include blocked paint, input, focus and semantics as well as resume-time revalidation. Native reports distinguish background lifecycle and physical OS task-switcher screenshot behavior. |
| Offline | The inventory regression runs on real temp files and exercises inventory enumeration after atomic rename. The baseline comparison removes the fix by running the exact UI-05 source in an archive. Existing rights, publication, restart/recovery and installation-trust cases exercise the shared offline code. |

Protected content is still covered before a resume or denied access can be shown. No authorization freshness, request deadline or local installation binding changed. Runtime and performance work uses only self-authored demonstration content and local isolated services. See [catalogue root cause](RIVERPOD-ASSERTION-ROOT-CAUSE.md) and [UI-06 offline investigation](../ui-06/OFFLINE-RELIABILITY-INVESTIGATION.md).

The final regression suites passed 280 focused cases and four isolated local live cases. Both offline renames reproduced the missing-file stat with the exact UI-05 implementation. Restoring the existing UI-06 correction passed the same cases, with broader photo and offline verification at 69 passes. [Negative offline evidence](evidence/offline-negative.log) · [Passing offline and photo evidence](evidence/offline-and-photo.log) · [Isolated live evidence](evidence/local-live.log)
