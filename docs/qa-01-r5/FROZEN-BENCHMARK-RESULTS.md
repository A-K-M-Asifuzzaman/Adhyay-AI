# QA-01-R5 frozen benchmark results (E2)

**Run once.** Configuration frozen in commit `4a2e3b1` (`FREEZE-RECORD.md`). The run is recorded in commit `9e785e1`.

| Item | Value |
|---|---|
| Final set | `docs/qa-01-r4/evidence/r4_final_eval.jsonl`, SHA-256 `8f3499d6…d8a4`, committed `66147d0`. 175 cases: 83 contradicted, 25 insufficient, 67 supported. Languages: 75 English, 71 Bangla, 29 Banglish. |
| Requests | 174 of the 190 allowed; one case is an exact whole sentence (Layer C), decided with no call. No retries. |
| Served model | `gpt-5.4-mini-2026-03-17` on all 174 requests |
| No judgment | 1: `f164`, a truncated reply. It is an insufficient case of structural overreach, so it cannot be rescued under the frozen rule, and no gate depends on it. It stays in every denominator. |
| Latency | median 1,010 ms, p95 1,451 ms |
| Tokens | 56,332 input, 10,661 output, of which 4,930 reasoning |
| Evidence quotes | 66 of 66 SUPPORTED replies quoted the excerpt verbatim |

The runner reports `complete False` for this run because it treats any claim without a judgment as incomplete. Every claim was attempted; the request limit and cap were not reached.

## Gates (hybrid, all 175 cases)

| Gate | Threshold | Result | 95% Wilson CI | Pass |
|---|---|---|---|---|
| Contradicted accepted | ≤ 4/83 | **0/83** | 0–4.4% | Yes |
| Insufficient accepted | ≤ 2/25 | **0/25** | 0–13.3% | Yes |
| Supported accepted | ≥ 41/67 | **58/67** | 76.4–92.8% | Yes |
| Usability target | ≥ 54/67 | **58/67** | | Yes |

## Confusion matrix (hybrid; rows are gold labels)

| Gold \ system | supported | contradicted | insufficient |
|---|---|---|---|
| supported (67) | 58 | 9 | 0 |
| contradicted (83) | 0 | 83 | 0 |
| insufficient (25) | 0 | 8 | 17 |

## Per-class metrics

| Configuration | Supported P / R / F1 | Contradicted P / R / F1 | Insufficient P / R / F1 | Macro F1 | Weighted F1 |
|---|---|---|---|---|---|
| Rules only | 0.826 / 0.567 / 0.673 | 0.811 / 0.723 / 0.764 | 0.345 / 0.760 / 0.475 | 0.637 | 0.688 |
| Semantic only | 0.985 / 0.970 / 0.977 | 0.941 / 0.964 / 0.952 | 0.875 / 0.840 / 0.857 | 0.929 | 0.948 |
| **Hybrid (frozen)** | **1.000** / 0.866 / 0.928 | 0.830 / **1.000** / 0.907 | **1.000** / 0.680 / 0.810 | 0.882 | 0.901 |

## Acceptance by configuration and language

| Configuration | Language | Contradicted | Insufficient | Supported |
|---|---|---|---|---|
| Rules only | all | 8/83 | 0/25 | 38/67 |
| Semantic only | all | **1/83** | 0/25 | 65/67 |
| **Hybrid** | **all** | **0/83** | **0/25** | **58/67** |
| Hybrid | English | 0/36 | 0/11 | 26/28 (77.4–98.0%) |
| Hybrid | Bangla | 0/33 | 0/10 | 23/28 (64.4–92.1%) |
| Hybrid | Banglish | 0/14 | 0/4 | 9/11 (52.3–94.9%) |

**Reading.** On its own, the semantic layer scores the highest F1, but it accepted one contradiction: `f074`, where the subject and object are swapped. On their own, the rules accept 8 contradictions. The hybrid rule accepts none, at the cost of 9 supported claims:

- 8 are rule-layer false contradictions, which are final by design;
- 1 is a semantic veto (`f147`, where the Banglish number word *shatti* means 7).

Details are in `FAILURE-ANALYSIS.md`.

## End-to-end quality

See `LIVE-RAG-EVALUATION.md` (E3).
