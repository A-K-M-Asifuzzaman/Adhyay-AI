# Misconception correction: integration changes (9 December 2026)

**Problem.** The mDeBERTa premise check improved false-premise handling, but it also "corrected" true questions. Examples:
- 3 Bangla/Banglish items on the consumed holdout2;
- 6 items on the new live-generation set, where its extractive baseline was run on 9 December.

No old item was relabelled. Thresholds were not tuned on any consumed set.

**Method.**
- **New development set:** `dev4.tsv`, 10 new concept groups × 3 languages, used for iteration.
- **New holdout:** `holdout4.tsv`, 10 new concept groups, frozen in `5e5efc0` before any change and run once.
- **Regression set:** the earlier development and calibration splits.

## What was tried

| Change | dev4 | Development + calibration | holdout4 | Kept? |
|---|---|---|---|---|
| A clause that still asks something states no premise ("…কী হয় এবং কেন?", "what happens …, and why?") | false corrections 11.1% → 0 | unchanged | no item affected | **yes** |
| ", and why?" at the end of a clause stays part of it (it used to split off a bare "why" and refuse) | 2 false refusals → 0 | unchanged | no item affected | **yes** |
| Sentence-level NLI with an entailment veto (also tried: veto only when outweighed) | handled 66.7% → 75% | handled 95.2% → 90.5% (relative veto: false corrections 2.6%) | **worse than before**: handled 40% vs 46.7%, false corrections 13.3% vs 6.7% | **no** |
| A premise must contain at least two content words ("how does it help?" → none) | — | unchanged | seen only on the consumed holdout4 (010-en); **not evaluated on unseen data** | yes, labelled |
| Language-specific thresholds | — | — | — | **no**: with 4–6 premise items per language, a per-language threshold would fit noise |

When the rules and the entailment model disagree, the rule-level contradiction still decides first; the entailment model can only add a correction at a contradiction of 0.7 or above. Uncertain cases are not labelled as corrections: the learner gets the normal answer from the page.

## Results of the kept configuration

| Set | Premises handled | Premise corrected | False corrections | Useful (answerable) |
|---|---|---|---|---|
| dev4 (development) | 66.7% (unchanged) | 66.7% | **0** (was 11.1%) | **100%** (was 77.8%) |
| Development + calibration | 95.2% (unchanged) | 91.7% | 1.3% (unchanged) | 94.9% (unchanged) |
| holdout4, frozen, pre-change system (run once) | 46.7% | 33.3% | 6.7% | 93.3% |
| Live-generation set, extractive (already seen; illustration only) | 9/12 | — | 5 (was 6) | 43/69 (was 41) |

holdout4 was used once for the pre-change system and once for the rejected sentence-level variant. It is now **consumed**, so its result is not claimed for the kept configuration.

## Honest reading

- The integration now protects compound and "what … and why?" questions.
- Bangla and Banglish false-premise **detection** remains weak. On holdout4, English handled 80%, Bangla 20% and Banglish 40%.
- The local multilingual NLI model is the limiting factor on these short Bangla premises.
- The next useful step is a teacher-written Bangla premise set large enough to calibrate per language, or a stronger multilingual NLI model.

**Run artefacts:** `runs/dev4-*.json`, `runs/devcal-final.json` and `runs/holdout4-*.json`.
