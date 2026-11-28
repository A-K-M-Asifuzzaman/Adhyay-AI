# Teacher review packet: Banglish evaluation and terminology

All questions, expected answers and terminology below were written or derived by the project team from the **self-authored demonstration books**. Nobody independent has validated them yet. This packet asks the instructor to do that.

The packet is blind: it contains **no Adhyay output**, so your labels cannot be influenced by how the system scored.

## 1. `teacher-review-questions.csv` (115 questions)

| Set | Questions |
|---|---:|
| B3-R2 final set | 42 |
| B3 remediation held-out set | 45 |
| B3 remediation development set | 28 |

For each row, read `question`, `scope` and `expected`, then fill in:

- **`reviewer_question_is_realistic`**: Y if a Class 6 student could plausibly ask it this way, in Banglish or mixed Bangla/English.
- **`reviewer_expected_label_correct`**:
  - Y if `expected_passage` really answers the question;
  - or, for "should refuse" rows, Y if the book scope does **not** answer it.
- **`reviewer_notes`**: anything else, such as a better passage, an ambiguous wording or a wrong scope.

**About scopes:**

- `all` is the whole Bangla demo book.
- `science` and `maths` are single chapters.
- `fresh`, `fresh-life` and `fresh-physical` are a separate seven-passage pack. Its passages appear in `expected_passage` for those rows.

## 2. `teacher-review-terminology.csv` (443 rows)

English–Bangla term pairs learned automatically from the parallel English and Bangla demo books:

| Status | Rows | Used by retrieval? |
|---|---:|---|
| `verified` | 115 | Yes |
| `rejected` | 1 | No |
| `review` | 327 | No |

- **`verified` rows.** Each pair is supported by aligned titles, definitions, loanword spelling, or unambiguous co-occurrence statistics. Mark `reviewer_correct_translation` Y or N. The author's own audit suspects a few partial links, for example `machine = সরল`.
- **`review` rows.** The source could not decide between the candidates (for example `stomach`: `অন্ননালি | অম্ল | কাজটি | চালিয়ে | পাকস্থলীতে | পাচক`). Write the correct candidate, or "none". A confirmed review row may be promoted in a later phase. Until then, it is not used.
