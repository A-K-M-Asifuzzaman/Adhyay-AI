# E audit: automated quality checks and a stratified review sample

Generator `local-cloze-v1`. `scripts/practice_audit.py`, one class per heavy lock, READ ONLY, ids/hashes/numbers only. Items here are rules-accepted items scored by the local NLI model; 'accepted' means they also pass the NLI gate (as served).

- Rules-accepted items scored: 9291; passing the NLI gate: 8138

## Automated checks (counts over gate-passing items)

| Check | Count |
|---|---:|
| Answer term occurs in only 1 chapter sentence (possible OCR variant or rare term) | 2723 / 8138 (33.5%) |
| Answer term in 2-3 / 4-10 / >10 chapter sentences | 1790 / 1901 / 1724 |
| Answer term in >10% of the chapter's sentences (generic term) | 350 / 8138 (4.3%) |
| Same answer term in 3+ items of one book | 144 / 8138 (1.8%) |
| Answer term of 1-2 characters | 0 / 8138 (0.0%) |
| Answer term longer than 30 characters | 34 / 8138 (0.4%) |
| MCQ with a distractor sharing a word with the answer | 343 / 2884 (11.9%) |
| MCQ whose distractor is reused in more than half of its chapter's MCQs | 1182 / 2884 (41.0%) |
| Evidence page with a non-numeric printed label | 105 / 8138 (1.3%) |
| Evidence block from a whole-page OCR fallback block (`pdf_fallback`) | 2054 / 8138 (25.2%) |
| Stem longer than 250 characters | 1 / 8138 (0.0%) |

Gate-passing items by pattern: bn:called 2034, bn:subject 716, en:called 3203, en:subject 2185

## Per subject family (class 9 = the joint class 9-10 books)

| Family | Items scored | Passing gate | NLI-rejected share | MCQ share |
|---|---:|---:|---:|---:|
| humanities | 4865 | 4298 | 11.7% | 31.7% |
| science | 1375 | 1235 | 10.2% | 39.4% |
| language | 1080 | 854 | 20.9% | 42.0% |
| biology | 555 | 504 | 9.2% | 45.4% |
| chemistry | 525 | 468 | 10.9% | 46.6% |
| mathematics | 417 | 374 | 10.3% | 27.5% |
| physics | 168 | 157 | 6.5% | 33.1% |
| religious_language | 156 | 105 | 32.7% | 41.0% |
| accounting_finance | 150 | 143 | 4.7% | 22.4% |

## Chapters with no accepted item: 271

First matching cause: front matter (importer's front-matter chapter) > fewer than 40 sentences > >=15% of sentences OCR-garbled or mixed-script > >=50% with numbers or formula symbols > no definitional candidate at all > candidates found but all rejected.

| Cause | Chapters |
|---|---:|
| no_definitional_sentence | 86 |
| front_matter | 62 |
| candidates_all_rejected | 61 |
| ocr_quality | 30 |
| maths_formula_heavy | 26 |
| very_short | 6 |

| Class/version | front_matter | candidates_all_rejected | maths_formula_heavy | no_definitional_sentence | ocr_quality | very_short |
|---|---:|---:|---:|---:|---:|---:|
| 6/bangla | 14 | 12 | 4 | 21 | 5 | 1 |
| 6/english | 0 | 4 | 0 | 1 | 0 | 1 |
| 7/bangla | 12 | 5 | 4 | 9 | 7 | 2 |
| 7/english | 0 | 3 | 0 | 3 | 1 | 1 |
| 8/bangla | 14 | 14 | 4 | 20 | 7 | 0 |
| 8/english | 0 | 4 | 1 | 6 | 1 | 0 |
| 9/bangla | 22 | 16 | 9 | 23 | 9 | 1 |
| 9/english | 0 | 3 | 4 | 3 | 0 | 0 |

| Subject family | front_matter | candidates_all_rejected | maths_formula_heavy | no_definitional_sentence | ocr_quality | very_short |
|---|---:|---:|---:|---:|---:|---:|
| accounting_finance | 2 | 4 | 3 | 5 | 2 | 0 |
| chemistry | 1 | 0 | 0 | 0 | 0 | 0 |
| humanities | 40 | 41 | 5 | 52 | 10 | 4 |
| language | 5 | 6 | 0 | 16 | 2 | 0 |
| mathematics | 5 | 4 | 17 | 3 | 2 | 1 |
| physics | 1 | 2 | 0 | 1 | 0 | 0 |
| religious_language | 7 | 4 | 1 | 7 | 13 | 1 |
| science | 1 | 0 | 0 | 2 | 1 | 0 |

## Review sample (`E-REVIEW-SAMPLE.csv`, guide: `E-REVIEW-GUIDE.md`)

- 120 items: group 100, nli_near_accepted 10, nli_near_rejected 10
- By class and version: 6/bangla 10, 6/english 9, 7/bangla 13, 7/english 9, 8/bangla 15, 8/english 8, 9/bangla 35, 9/english 21
- By family: accounting_finance 4, biology 7, chemistry 6, humanities 37, language 15, mathematics 15, physics 6, religious_language 7, science 23
- By kind: fill_blank 67, mcq 53
