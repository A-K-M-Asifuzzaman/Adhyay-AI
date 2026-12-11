# Recovered QA-01-R2 evidence

**Provenance:** produced by Claude on 3 Dec 2026, not by another assistant, and **not independent of the R1 and R3 implementer**. It is labelled "recovered" only because the brief asked for it under that name. Location: `docs/qa-01-r2/` on `audit/qa-01-r2-independent-remediation-verification` (`b5ed27e`).

| Evidence | Result | File |
|---|---|---|
| Repository identity | `e02af87` resolves; descends from `4ee00bf` and `f362a8c`; repository private; no-reply Git identity | R2 report |
| L04 pinned runtime | 516/516 byte-identical; launcher = `6158b79` | `DEMO-RECOVERY-VERIFICATION.md` |
| H01 / L06 | OSV, 168 packages (79 PyPI, 89 Pub hosted), 0 advisories, 3 Dec 2026 09:25 UTC | `DEPENDENCY-SECURITY-VERIFICATION.md`, `evidence/osv-independent.txt` |
| L03 | 16/16 sentinel attacks as expected; **R2-01** query-parameter redirect | `DATABASE-SAFETY-VERIFICATION.md`, `evidence/db_guard_attack.sh` |
| M02, R1 held-out reproduced | 0/27, 0/9, 11/13 (contradicted, unsupported, supported accepted) | `INDEPENDENT-RAG-EVALUATION.md` |
| M02, new 126-case set (frozen in `61515ea` before use) | 13/64, 1/22, 18/40; defects D1–D8 | same; `evidence/independent_adversarial.jsonl` |
| M01 capability matrix (4 configurations) | Default-deny holds; tutor 503 without a provider; **HTTP 500** on a forged token without credentials (pre-existing) | `evidence/r2_capability_probe.py`, `capability-matrix.jsonl` |
| Backend mutants at `e02af87` | 50/55: original 28/28; N 9/10 (N07 equivalent over 216 configurations); R2 13/17 | `MUTATION-VERIFICATION.md`, `evidence/mutation-backend-r2.json` |
| Demo rehearsal | 21/21; progress survives; **launchd STOP undone** | `DEMO-RECOVERY-VERIFICATION.md` |
| Native journey stop | Hybrid BM25 scored function words | `NATIVE-JOURNEY-VERIFICATION.md` |
| Host incident | SIGBUS crashes, not kills; AVD in a temporary AVD home | `HOST-RESOURCE-INCIDENT-REPORT.md` |
| Record corrections | QA-01 ran live tests 4/4; R1's live negative control was refused by the name rule; eval command needs `PYTHONPATH=.` | R2 report |

**How R3 used it:** every R2 finding was either fixed in R3 or carried forward as a remaining item (`FINAL-CLOSURE-REPORT.md`).

**What R3 adds, also by Claude:**
- implementation verification, kept separate from this evidence;
- a **fresh unseen RAG set**, frozen before any R3 validator change (`7d6fa5b`) and evaluated once.
