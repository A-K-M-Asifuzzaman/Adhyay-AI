# QA-01-R3 progress checkpoint

| Field | Value |
|---|---|
| Branch | `feature/qa-01-r3-targeted-closure` (worktree `Adhyay-AI-qa01-r3`), from QA-01-R2 `64085bd` |
| Code freeze | `e2f381e` (all suites run here; later commits are documentation and evidence only) |
| Verdict | `QA_01_R3_CHANGES_REQUIRED`: only M02's validator, which failed 2/3 pre-registered unseen criteria. It does not affect the extractive demo; it blocks live generation. See `FINAL-CLOSURE-REPORT.md`. |
| R2 audit | `audit/qa-01-r2-independent-remediation-verification` at `b5ed27e`, by Claude (not another assistant) |
| Unseen set | `evidence/final_unseen.jsonl` is **spent**: evaluated once on 3 Dec. Any future validator claim needs a new unseen set. |
| Next (owner) | Academic items (signed APK, Figma link, report ≤ 15 pages, genuine collaboration and reviews); Phase E decisions (NCTB authorisation, provider); optional: LaunchAgent (copy R3's `demo-service.sh` into the runtime first), moving the runtime venv to the internal disk |
| Next (engineering, when approved) | Validator: verbatim-sentence rule, number-as-entity and role handling, a stronger local judge evaluated on a **new** unseen set with the demo stopped |
| Resource rule | Do not load local models while the instructor demo runs (crash on 3 Dec at 16:15 under swap exhaustion) |
| Instructor demo | API on 8016 (pinned runtime) and supervisor; Auth on 9199; Android AVD stable copy `Adhyay_Demo_Android` |
