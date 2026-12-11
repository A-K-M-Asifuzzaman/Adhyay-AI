# QA-01-R4 progress checkpoint

| Field | Value |
|---|---|
| Branch | `feature/qa-01-r4-semantic-verification` (worktree `Adhyay-AI-qa01-r4`), from R3 `9cc6cc1` |
| Final implementation commit | `c60a9df` (backend 763 passed). Later commits are documentation only. |
| Verdict | `QA_01_R4_AWAITING_PAID_EVALUATION_APPROVAL` |
| Frozen final set | `docs/qa-01-r4/evidence/r4_final_eval.jsonl`, SHA-256 `8f3499d6…d8a4`, committed `66147d0`. **Unevaluated.** Do not open its results, or tune against it, before the frozen run. |
| Next (after owner approval) | Step 0 account check → E1 and E1b on development sets → commit the freeze record (code hashes, model, prompt) → E2 once → E3 on a disposable stack → report (spend in chat only) |
| Next (without approval) | Nothing further on RAG. Academic items are with the team (`ACADEMIC-DELIVERY-PREPARATION.md`). |
| Never | Paid calls without approval; NCTB text to external services; pushing; running local models while the instructor demo runs |
| Instructor demo | Unchanged pinned package; API on 8016, Auth on 9199; Android `Adhyay_Demo_Android` |
