# R3 unseen-evaluation failure analysis

**Source:** QA-01-R3's single unseen run (`docs/qa-01-r3/evidence/final-unseen-result.txt`), at validator blob `4f3d6390`.

**The set is now consumed.** It is development and regression data (`services/api/tests/fixtures/claim_support/r3_consumed.jsonl`) and is never again described as unseen.

**R3 result:** contradicted accepted 6/46, unsupported accepted 0/16, supported accepted 21/40. Criteria: ≤ 5%, ≤ 10%, ≥ 60%, so two of the three failed.

## The six accepted contradictions

| ID | Evidence (abridged) | Claim | Root cause | Family | R4 layer | Status at R4 |
|---|---|---|---|---|---|---|
| u016 | Language Movement in 1952, **and** independence in 1971 | "…took place in 1971" | Numbers were attested anywhere in the evidence, not in the matched clause; digits were not matching content | Clause association / numbers | B (numbers as content; sibling-clause words cannot support) | **Rejected** |
| u024 | …deer are herbivores, and tigers are carnivores **that eat deer** | "Deer are carnivores." | The claim's subject is only the object of the matched clause | Entity role | B (English role check) | **Rejected** (insufficient) |
| u055 | Seven is a prime number …, but nine is not prime | "Nine is a prime number." | R3 turned number words into digits, and digits did not count when matching clauses, so the claim matched the "seven" clause | Number words | B | **Rejected** |
| u058 | same | "Seven is not a prime number." | same | Number words | B | **Rejected** |
| u082 | সাত একটি মৌলিক সংখ্যা, কিন্তু নয় মৌলিক সংখ্যা নয়। | নয় একটি মৌলিক সংখ্যা। | "নয়" is both "nine" and "not"; it cannot be mapped safely by rule | Bangla homograph | D (semantic) | Still accepted by rules: needs Layer D |
| u088 | বাঘ হরিণ খায়, আর হরিণ ঘাস খায়। | হরিণ বাঘ খায়। | A Bangla subject–object swap of two adjacent nouns (verb-final word order) | Bangla word order | D | Still accepted by rules: needs Layer D |

## The 19 rejected supported claims

| Family | Cases | R3 cause | R4 |
|---|---|---|---|
| Unit abbreviations and formats | u034 (8849 m), u037 (120 km), u049 (cm²) | The unit after the number did not match ("km" ≠ "kilometres") | **Fixed (B):** canonical SI quantities. u034 and u049 are accepted at R4. u037's units now match, but "roughly" and "stretches" are paraphrase (Layer D). |
| Compound number words | u004 ("two hundred and six") | Not parsed | **Number fixed** (B); the claim is still rejected because "contains" is new vocabulary (D) |
| Paraphrase and synonyms | u009, u019, u025, u033, u042, u046, u060, u077 | Unknown vocabulary fails safe as "insufficient" | **Layer D** (semantic rescue of a rule "insufficient") |
| Existential or reordered restatement | u001 ("There are 206 bones in …"), u086 (Bangla reordering) | Read as a subject–object swap | Layer D cannot rescue it: a rule contradiction is final (see the architecture document). Accepted as a usability cost. |
| Bangla comparative converse | u071 | The marker window took two words, including the subject | Window **fixed (B)**. Still rejected, by a separate stemmer defect: the plural suffix "দের" strips "শব্দের" to "শব্". The result is a rule contradiction, so it stays rejected: an open rule defect. |
| Pronoun reference | u010 ("its" = Bangladesh) | No coreference | Layer D |
| "roughly" as a universal | u009 | — | Layer D |
| Multi-clause restatement | u054 | Read as a term substitution (bring → fall) | Rule contradiction: stays rejected |
| Causal restatement | u028 ("If …, the bulb stops glowing because no current flows") | Negation parity across a causal clause | Rule contradiction: stays rejected |

## What this showed

- **Numbers and roles are tractable deterministically.** The R4 rules fix four of the six contradictions and two of the unit cases, generally rather than case by case. The same changes fix analogous cases in the new R4 development set ("freezes at 100" against "freezes at 0 … boils at 100").
- **Paraphrase is not tractable by rules.** Adding synonym lists would be endless and brittle; it is the reason for Layer D.
- **Some false rule contradictions remain.** These are existential reordering (u001, u086), a causal restatement (u028), a cross-clause restatement (u054) and a Bangla stemmer defect (u071). R4 keeps rule contradictions final, so the semantic layer cannot be talked into accepting a negation or reversal. The cost is a few safe false rejections.

**Development scoreboard at R4** (`scripts/eval/dev_suite.py`; these sets were used for design, so this is not evaluation evidence):

| Set | Contradicted accepted | Unsupported accepted | Supported accepted |
|---|---|---|---|
| R1 dev | 0/34 | 0/11 | 17/17 |
| R1 held-out | 0/27 | 0/9 | 11/13 |
| R2 | 1/64 | 0/22 | 30/40 |
| **R3 consumed** | **2/46** (R3: 6) | 0/16 | **22/40** (R3: 21) |
| R4 dev | 2/18 | 0/4 | 13/19 |
