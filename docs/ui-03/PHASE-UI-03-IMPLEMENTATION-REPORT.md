# UI-03 implementation report

Repository: `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish`. Local branch: `feature/ui-03-aurora-immersive-library`, based on `7d4656cc877fd91b93b58dcdc05f890be33f7f00`. Both `d83ed8d` and `1f13365` remain ancestors. The starting worktree was clean and the earlier UI branches were preserved. GitHub visibility was checked as PRIVATE before and after implementation.

The production Learn route becomes an immersive Forest library and book overview with a procedural jacket, class/medium metadata and explicit provenance. Its authorized chapter list and bookmark use real data. The production Reader adds paper, text-size and spacing choices and live contents on mobile and tablet. Reading and PDF rendering stay native. The existing Reader, original-page, citation, Teacher, and account route contracts are unchanged.

## Narrow security corrections

- Learn and Reader drop retained data while checking current book/revision identity. Reader text and chapter actions wait for current section authorization and attribution.
- The old full-screen PDF zoom route accepted a page object once and did not subscribe to later catalogue refreshes. UI-03 makes it a current-data consumer and clears all zoom content on a refusal, missing provenance or page identity change. The reader's inline PDF no longer uses gapless reuse during a refresh.
- Protected contents stays inside the privacy-covered root navigator and skips outgoing transitions. Its subscription updates while the sheet is open.
- Backend entitlement logic, exact citation matching, account-scoped storage, reconciliation, atomic download publication, checksum handling, refresh deadlines, backup exclusion and the app-switcher cover were not replaced.

See [library architecture](LIBRARY-ARCHITECTURE.md), [reader design](READER-DESIGN-SPECIFICATION.md), [offline contract](OFFLINE-UX-CONTRACT.md), [visual QA](VISUAL-QA-REPORT.md), and [performance](PERFORMANCE-REPORT.md).

## Verified

- Full Flutter suite with golden comparison: 609 passed, four opt-ins skipped, exit 0. Includes 167 golden comparisons. The four skipped tests are the same opt-ins run separately below.
- Focused mobile security and reader regression: 162 passed, exit 0. The prior 157 checks remain and five new checks cover chapter selection, persistent appearance, withdrawal while contents or zoom is open, and long bilingual mathematics at 200%.
- Full backend: 615 passed, exit 0, on a disposable Unix-socket PostgreSQL cluster (four existing warnings).
- Local opt-ins: all four passed, exit 0. The disposable Firebase/Auth and FastAPI checks covered token isolation, tutor Stop behavior, concurrent PDF rendering and rights withdrawal/replay with self-authored data.
- Android debug APK and iOS debug simulator build passed. The actual iPhone journey passed with native PDFKit and provides screenshots and motion evidence. Android emulator and physical devices were not used for UI-03.
- Flutter dependency lock enforcement, Flutter analyze, Dart format, Ruff lint, backend Ruff format and uv lock verification passed. No runtime dependencies or lockfiles changed.

The earlier inventory is UI-02's 586 Flutter passes, 149 goldens and four opt-ins, and 615 backend passes. UI-03 keeps that test inventory and adds 18 golden and five focused widget checks. Prior UI-02 screenshots remain unchanged.

## Change inventory

Production changes are limited to catalogue/outline presentation, a read-only ledger status, Learn/chooser/offline widgets, the reader and source-page presentation, scoped reader preferences, shared tab/section presentation and Bangla/English localization. No backend sources, API contracts, branch-router definitions, native renderer or authentication implementation changed. The remaining files are regression tests, visual goldens, simulator captures, motion and documentation. The exact inventory is available with `git diff --name-status 7d4656c..HEAD`.

The production and focused regression commit is `e6e8341`. The following commit records the full visual comparisons, native journey and evidence; run `git log --oneline 7d4656c..HEAD` to identify the two commits.

## Review gate

`PHASE_UI_03_READY_FOR_VISUAL_REVIEW` for the owner to review the bundled-demo library and reader. The catalogue still presents one currently authorized book, not a collection-wide grid. The new reader controls and overlays do not grant permissions. Independent security sign-off, Android runtime capture, physical VoiceOver/TalkBack, and large-document profile and memory testing remain open. The final iPhone debug journey measured UI build p95 of 34.94 ms, so this phase makes no production performance claim.

## Boundaries

No NCTB content, production services, permissions, paid APIs, embeddings, push, merge, redeployment, or history rewrite. No UI-04 work. The existing OpenAI provider decision is unchanged; this phase does not activate AI.
