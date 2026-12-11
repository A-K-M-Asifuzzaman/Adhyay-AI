# Phase E-02 progress checkpoint

| Step | State | Commit |
|---|---|---|
| Branch `feature/phase-e-02-runtime-integration` from `a59ec9a` (worktree `Adhyay-AI-phase-e02`) | Done | |
| Runtime ledger, limits, activation gate, extractive fallback, amounts withheld from learners | Done (46 tests) | `c828381` |
| Mobile response states A–E, English and Bangla labels | Done (15 tests, 8 goldens) | `f184c90`, `8f19443` |
| Operator live preflight | Done (4 tests) | `2343e26` |
| Private evidence copy and sanitised R5 E3 records; tree scan; history proposal | Done | `f471909` |
| Report (16 pages: title plus 15), Figma package for Aurora Forest, build guide, team tasks, viva and demo script | Done | `eafac25`, `8f19443`, `4227902`, `2ece518`, `d91fb2a` |
| Seven reports; full suites on the final implementation commit `4227902` | Done: backend 840, Flutter 698 (+4 skipped), evidence 61/61 | this commit |
| Independent review, activation, team items | **Pending: not Claude's to complete** | |

Never: paid calls, live activation, NCTB processing, pushes, merges, history rewrite, money values in the repository.

## Instructor demo incident (4 Dec 2026)

- **What happened.** At the end of the phase, the instructor API on 8016 was found stopped, together with its supervisor. The last log entry was a healthy `/ready` at about 02:50; no shutdown message or memory-pressure event was found, so the cause is unknown. The Auth Emulator on 9199 was still running.
- **Recovery.** At 09:55 the demo's own `START_ADHYAY_DEMO.command` was run. It reused the running emulator (accounts kept) and started only the API and its supervisor, from the pinned source `0af21ce`.
- **Checks.** `/ready` reports ready (database ok, migrations current). The instructor database stays at its own head `0012`; this phase's migration was never applied to it. The pinned APK checksum is unchanged.
