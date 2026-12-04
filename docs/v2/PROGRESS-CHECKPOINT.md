# Adhyay AI v2 progress checkpoint

Updated 4 December 2026. Start here when resuming.

- Isolated worktree `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-v2`, branch `feature/adhyay-ai-v2-nctb-learning-platform`. The authoritative Git store is shared with `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish`.
- Started from the academic release tag at `7f1dcaea52e78a1aea96aece5f91e55a3111523f`. The pinned RC3 app code is `077231543a4c2ca6694b64fecd44de0f543a8d83`. Read the [RC3 verdict](RC3-INDEPENDENT-REVIEW.md) before making live-mode decisions. Keep the instructor runtime isolated on ports 8016 and 9199.
- F-01 implementation is `6640350f21880ab0cac84beec1bb772e31fabc34` and uses authorized self-authored content. Database head is `0014` in v2. See the [implementation report](PHASE-F01-IMPLEMENTATION-REPORT.md) for checked behavior and limits. Existing RC3 migrations and binaries retain their own head and must not be upgraded for v2 QA.
- Static [NCTB coverage registry](nctb-coverage-2026.json) contains 162 verified PDF identities and 391 official catalogue rows. Zero NCTB revisions have documented serving or indexing permission here. Do not import, index, display or externally process those files while permissions are pending.
- New model work has not started. Start F-02 with a frozen self-authored corpus, the reproduced sky-color negative and independently reviewed question labels. Run the first local lightweight embedding candidate against hash/BM25 with an in-memory or controlled local index. No paid preflight or large model download without prior review and approval.
- The next real-book gate is a written grant for a small named NCTB pilot and independent page and OCR verification. Fix shared-grade/medium aliases before serving the affected editions. See the [draft permission request](NCTB-PERMISSION-MATRIX.md).

For QA use a fresh local `adhyay_*test*` PostgreSQL database explicitly selected in `ADHYAY_TEST_DATABASE_URL`. Use the same version-locked Flutter/L10n setup and mocked external providers. The backend suite can destroy the supplied database. Keep evaluation fixtures, payment credentials, external provider metering, restricted textbooks and raw user data out of commits. The local `CLAUDE.md` and `AGENTS.md` point here.
