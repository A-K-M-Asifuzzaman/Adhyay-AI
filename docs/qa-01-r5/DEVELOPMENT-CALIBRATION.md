# QA-01-R5 development calibration (E1)

**Model:** `gpt-5.4-mini` (served snapshot `gpt-5.4-mini-2026-03-17`), prompt `r4-claim-verifier-1`.

**Data:** development sets only, 380 cases:

| Set | Source commit |
|---|---|
| R1 dev | `3a1abcc` |
| R1 held-out | `a77e8f4` |
| R2 independent | `61515ea` |
| R3 consumed | `7d6fa5b` |
| R4 dev | `fec5b33` |

The class split is 129 supported, 189 contradicted and 62 insufficient. The final set was not used.

**Evidence:** `evidence/e1-records.json` (one record per claim: raw reply, verdict, tokens, latency and served model) and `evidence/e1-analysis.json`.

## Run

| | Value |
|---|---|
| Requests | 374, within the limit of 390: a 10-request smoke run, then the main run. No retries were needed. |
| Unique claims sent | 373. Seven are exact whole cited sentences, decided by Layer C without a call. |
| Claims with a verdict | 366 |
| No judgment | 7, all completed replies truncated at the 200-token output limit (`status: incomplete`): `h13`, `x014`, `x064`, `x122`, `u054`, `u093`, `u101`. They were not regenerated, and they stay in every denominator. |
| Latency | median 1,007 ms, p95 1,471 ms |
| Tokens | 116,727 input, 19,886 output, of which 9,093 reasoning |
| Evidence quotes | 121 of 121 SUPPORTED replies quoted the excerpt verbatim |

## Results before calibration (R4 decision rule)

Acceptance counts per gold class:

| Configuration | Contradicted accepted | Insufficient accepted | Supported accepted |
|---|---|---|---|
| Rules only | 5/189 | 0/62 | 93/129 |
| Semantic only | 0/189 | 2/62 | 119/129 |
| Hybrid (R4 rule) | 0/189 | 2/62 | 117/129 |

The two insufficient acceptances were semantic rescues of claims that the rule layer had rejected for **structural** reasons: an added cause, condition or universal statement. The model read these as paraphrases.

## Calibration change (commit `f452a36`)

`decide()` now lets a semantic SUPPORTED override a rule INSUFFICIENT only when the rule reason is about vocabulary: `words not in the evidence` or `too little overlap`. Structural overreach is never rescued. A rule contradiction stays final, and a semantic veto of a rule acceptance is unchanged.

A test pins the change: `test_structural_overreach_is_never_rescued`, parametrised over the cause, condition and universal cases.

## Results after calibration (selected rule)

| Configuration | Contradicted accepted | Insufficient accepted | Supported accepted | Macro F1 | Weighted F1 |
|---|---|---|---|---|---|
| Hybrid (R5 rule) | **0/189** (95% CI 0–2.0%) | **0/62** (0–5.8%) | **116/129** (83.5–94.0%) | 0.907 | 0.922 |

Per language (hybrid, R5 rule):

| Language | Contradicted | Insufficient | Supported |
|---|---|---|---|
| English | 0/113 | 0/42 | 71/80 |
| Bangla | 0/61 | 0/18 | 34/38 |
| Banglish | 0/15 | 0/2 | 11/11 |

Per class (hybrid): supported precision 1.000 and recall 0.899; contradicted precision 0.871 and recall 1.000; insufficient precision 0.979 and recall 0.742. Most of the lost insufficient recall is insufficient claims labelled *contradicted*. Both labels are rejections, so for the student the effect is the same.

## Named weaknesses carried forward

- `u071`: the stemmer reports a false contradiction, which is final by design. One supported claim is lost.
- `u037`: rescued after calibration (vocabulary-type insufficiency).
- `u054`: no judgment because the reply was truncated.
- Raising `max_output_tokens` above 200 was considered and rejected. The worst-case reservation must fit the approved caps, and a truncated reply fails closed.
