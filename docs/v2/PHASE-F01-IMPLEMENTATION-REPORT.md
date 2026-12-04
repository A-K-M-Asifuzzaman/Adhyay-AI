# Phase F-01 implementation report

**Status: F01_AUTHORIZED_LIBRARY_READY_FOR_REVIEW.** The v2 library is implemented and exercised with authorized self-authored content. The NCTB corpus remains unavailable in the learner app while rights and technical review are pending.

Implementation commit `6640350f21880ab0cac84beec1bb772e31fabc34`.

## What works

1. The Aurora library picker discovers backend editions, shows academic year, class, language and, where useful, subject filters. It stores the exact book and revision choice per learner. Old subject-only choices continue to resolve using the build's configured edition. The downloaded copy must also match any specifically selected ID and revision.
2. The catalogue uses the forward migration `0014` for edition years. The proposed contract supports revision-pinned page search with page labels and canonical reader anchors. The backend rechecks full-page access and page integrity. Search paginates, treats wildcards literally and returns anchors without excerpts. Withdrawn or excerpt-only books deny search.
3. The native reader keeps chapter navigation, exact original PDF pages, per-account reading position and server-owned reading history and chapter progress. In API mode the reader adds bookmarks and one highlight per paragraph, keyed by immutable revision and section or block IDs. Marks store offsets or anchors only, survive a local restart, and are purged with private learner state on sign-out. The device does not sync marks to other devices.
4. The learner can ask from a chapter, a page or a paragraph selection. A selected passage opens a draft with up to 240 Unicode code points. Retrieval and SSE replay stay within the exact page when one is selected. Opening the teacher sends nothing. Submit remains explicit. The original PDF screen is a viewer and does not support selecting PDF text.
5. Existing PDF download and offline authorization paths are preserved. The learner can continue to read an entitled downloaded copy and use local marks. Search and page-scoped questions require network access. External pages retain their necessary credit. An official book with unverified OCR does not get a self-authored demonstration label.

## Verification

| Check | Result |
| --- | --- |
| Backend suite on a fresh isolated PostgreSQL database | 890 passed, including four new F-01 direct tests. The full suite also covers migration/downgrade safeguards, current contract fixtures, PDF/offline checks, citation verification, paid gates, and existing tutor and progress behavior. |
| Flutter analyzer | No issues. |
| Flutter suite | 706 passed, 4 opt-in live tests skipped. Widget journeys exercised catalogue filtering, exact page search routing, bookmarks, selection text, editable tutor draft and no automatic dispatch. |
| Deliberate UI changes | Seven separate F-01 goldens cover the changed picker, catalogue-empty state and download view. Existing RC3 baselines stayed byte-identical. Includes 390dp light/dark, 320dp at 200% and tablet. |
| Static and evidence | Ruff checks and formatting passed. The OpenAPI document and ER diagram match the code. The coverage registry counts and rights states were reconciled. |
| Native and performance | This F-01 phase used integration tests and widget renders. New iOS/Android native journeys, physical-device performance and spoken assistive-technology testing were not performed. Historical RC3 device evidence remains in the release package. |

The first full passes exposed outdated pre-v2 migration-head assertions, a generated ER diagram change and goldens for intentionally changed screens. The checks were updated for the actual migration and new layouts. The earlier screenshots were kept in place. The 320dp/200% render showed that long introductory copy displaced the controls and truncated the screen title. The v2 picker now starts with the filters and has a shorter title. No release package, live provider or instructor service was changed.

## Bounds before a real NCTB pilot

Authorization and page-level review remain mandatory. Machine OCR flags and catalogue identity are recorded separately from learner access. Multi-grade and shared-medium rows are reconciled in the registry. Production code still needs a durable shared-grades and shared-medium listing mapping for those official editions, including Classes 9–10, before they can be served from one source revision. The serving contract currently targets general secondary. Add other streams only when the curriculum and authorization model can represent them.

The picker and page search have been used with the self-authored fixtures. Full-book performance on a 300-page authorized pilot and target devices remains to be measured. The three-book demo and course deliverables stay pinned to RC3. No deployment, publication or paid experiment took place.

[Corpus reconciliation](NCTB-CORPUS-COVERAGE-REPORT.md) · [Permissions and draft request](NCTB-PERMISSION-MATRIX.md) · [F-02 design](RETRIEVAL-UPGRADE-PLAN.md)
