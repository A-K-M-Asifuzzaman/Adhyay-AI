# Security and motion regression

## Invariants checked

| Boundary | UI-06 behavior and coverage |
| --- | --- |
| Lifecycle privacy | The navigator stays mounted offstage while the cover blocks pixels, semantics, focus and pointer input. A new paint-counter test confirms state still updates behind the cover without painting. Existing lifecycle coverage checks inactive-only interruption, resume and the platform cover hooks. |
| Protected transitions | Reader, original/citation pages, photo, attempt, result and progress use immediate pages. The root signed-in shell, Profile and sign-in also transition immediately, so an account change does not depart on an animated shell. The TOC and full-screen zoom retain the existing provider-backed invalidation and immediate presentation. |
| PDF and edition invalidation | Reader coverage now revokes a source while zoom motion is active. Late PDF tile work remains subject to the existing zoom request and authorization checks. The focused suites cover account/session changes, stale requests, rights and publication behavior. |
| Tutor and assessment | No API, SSE event, authorization, duplicate-submission, citation, account or grading contracts changed. The local API journeys use confirmed response events, exact excerpts and server-graded results. Existing unit and opt-in suites exercise recovery and account isolation. |
| Offline retention | File inventory tolerates the observed race while preserving the current ledger, checksum, installation trust and authority path. See [offline investigation](OFFLINE-RELIABILITY-INVESTIGATION.md). |

The cover deliberately avoids imposing a new global `TickerMode`. In the installed Riverpod version, ticker visibility affects when consumers resume. Lifecycle authorization must run while the app's content is covered.

An initial native audit exposed a Riverpod debug assertion when an overlay was being rebuilt on the UI-05 base. A later old-harness run hit a similar assertion after a Profile Back tap missed the actual control. The matched fixtures recorded an overlay assertion on both iOS builds. On the exact final iOS build, diagnostic collection associates it with the catalogue checkpoint and confirms PDF return subsequently completed. The Android authenticated run also reported the assertion. This is an open native reliability finding. Existing authorization regressions and the new motion checks passed independently.

## Accessibility

Widget suites exercise Bangla and English, 320 logical pixels at 200% scale, portrait and landscape, tablet sizes, semantics-driven activation, labeled targets, 48-pixel target checks, motion preferences, cover focus rules and PDF controls. The result score, answer state and citation meaning have text equivalents. A stopped loading indicator is decorative and covered by its status label.

Simulator screenshots and widget semantics cannot verify native VoiceOver or TalkBack announcements, an external keyboard end to end, or physical-device background snapshots. See [visual QA](VISUAL-QA-REPORT.md) for the tested runtime scope.
