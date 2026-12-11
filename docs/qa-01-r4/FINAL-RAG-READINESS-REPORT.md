# QA-01-R4 final RAG readiness report

**Verdict: `QA_01_R4_AWAITING_PAID_EVALUATION_APPROVAL`**

- The deterministic and extractive layers are improved and tested.
- The hybrid semantic architecture is implemented, off by default, and tested end to end without any paid call.
- Whether generated answers can be shown safely can only be measured with the semantic verifier running. That needs the owner-approved, capped OpenAI experiment (`PAID-EVALUATION-PREFLIGHT.md`). The run stops at that checkpoint.

## Who verified what

| Kind | What it means here |
|---|---|
| Implementation verification | Claude ran the tests and evaluations described in R1–R4 on its own code |
| Self-review | QA-01-R2 and R3 were performed by Claude, the same agent. An earlier brief attributed R2 to Codex; that was incorrect. Codex did no QA-01 work on this repository. |
| Independent approval | **None yet.** An independent reviewer, a human or a separate party, has not examined R1–R4. |

## Branch and commits

**Branch:** `feature/qa-01-r4-semantic-verification`, from R3 `9cc6cc1`.

**Final implementation commit:** `c60a9dfb39ffafd1540bd2f61db0ece3d65e2f52`.

| Commit | Change |
|---|---|
| `66147d0` | Fresh final evaluation set frozen (175 cases) **before** any R4 design |
| `fec5b33` | Layers B and C: canonical quantities, clause-bound numbers, single-number binding, "and does not" clauses, English role check, exact-sentence support. R3-C11 is now killed. |
| `19115d9` | Layer D (optional hybrid OpenAI verifier, rights-checked and budgeted); verified extractive fallback instead of a 503; replay digests |
| `6f38e40` | Approval-gated paid evaluation runner (not run) |
| `c60a9df` | E2E tests isolated in rolled-back transactions |

## Which checks ran against which commit

| Check | Commit | Result |
|---|---|---|
| Backend: `make check`, `uv lock --check`, OpenAPI drift, full pytest | `c60a9df` | **763 passed, 0 skipped, 0 failed.** R3 had 707; 0 removed and 56 added (quantities 20, claim support 13, E2E verification 12, semantic verifier 11). The first full run at `6f38e40` failed (9 failures, 47 errors) because the new E2E tests leaked rows into the shared test database; fixed in `c60a9df`. |
| Development scoreboard | `c60a9df` | `R3-FAILURE-ANALYSIS.md`. Development data only, not evidence. |
| Flutter suite, goldens, live tests, iOS and Android journeys, demo rehearsal | **not re-run in R4** | No file under `apps/`, `contracts/` or `scripts/demo/` changed since R3's tested `e2f381e`; OpenAPI is unchanged. R3's results stand: Flutter 674 + 4 skipped (189 goldens), live 4/4, iOS 15/15, Android 15/15, rehearsal 21/21. The extractive demo path is covered by the backend suite. |
| Paid semantic evaluation (E1, E1b, E2, E3) | — | **Not run**: awaiting approval |
| Frozen final set | — | **Not evaluated** (only token-counted; see the protocol's disclosures) |
| R3 surviving mutant R3-C11 | `fec5b33` | Now killed by `test_r4_deterministic_layer` (subject-less coordinated clause) |

## Readiness by area

| Area | Status |
|---|---|
| Private instructor demonstration (extractive AI Teacher) | **Ready and unchanged.** Pinned package untouched; API on 8016 ready throughout R4. |
| Rule-based verification of generated claims (B and C) | Improved on development data: R3-consumed contradictions accepted 6 → 2 of 46, supported 21 → 22 of 40. **Not yet measured on unseen data:** the final set is reserved for the frozen hybrid run. |
| Generated answers shown to learners | **Not enabled.** Blocked on the paid evaluation (E2 must meet ≤ 5% / ≤ 10% / ≥ 60%) and on the live E3 check (0 unsupported generated claims shown). |
| Semantic verifier, local alternative | Qwen 3.5 2B too lenient; 9B and NLI not measured (memory and runtime) |
| Live RAG on NCTB books | **Blocked:** no NCTB authorisation (Phase E checklist, `docs/qa-01-r3/PHASE-E-READINESS.md`). Self-authored books are the permitted alternative. |
| Production deployment | Out of scope (deferred) |
| Academic delivery | Not ready. Preparation in `ACADEMIC-DELIVERY-PREPARATION.md`. |

## Remaining blockers, and only these

**Live RAG:**
1. Owner approval of the capped paid evaluation (E1, E1b, E2, E3).
2. E2 passing the frozen criteria, and E3 showing no unsupported generated claim.
3. NCTB authorisation for any NCTB book (otherwise self-authored books only).

**Academic:**
1. Team-signed APK.
2. Figma View link built from the Aurora screens.
3. Report ≤ 15 pages, with §5 corrected to Aurora.
4. Genuine teammate contributions.
5. Genuine reviewed PRs.
6. Viva rehearsal.
7. A physical-device check.

**Demo hardening (optional, owner decisions):**
- moving the venv to the internal disk (`DEMO-ENVIRONMENT-MIGRATION-PLAN.md`);
- the LaunchAgent.
