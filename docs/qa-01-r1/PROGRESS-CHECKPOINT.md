# QA-01-R1 progress checkpoint

| Field | Value |
|---|---|
| Branch | `feature/qa-01-r1-confirmed-remediation` (worktree `Adhyay-AI-qa01-r1`), based on audit HEAD `4ee00bf` |
| Current wave | 1 (H01 certifi, L03 test database safety) |
| Completed | Wave 0: demo service manager (`6158b79`); rehearsal 21/21 ×2; deployed to the instructor package; instructor stack recovered and supervised |
| Pending | Waves 1–6, final verification, the remaining reports |
| Known blockers | None for Wave 1. The instructor apps need a fresh demo learner (emulator accounts lost before the manager existed). |
| Next exact action | Reproduce the certifi advisory against `uv.lock`, then `uv lock --upgrade-package certifi` |
