# R-03 fresh suite: errata

The frozen suite ([fresh-questions-v1.tsv](fresh-questions-v1.tsv), `4cba853`) and its results ([holdout-r03.json](holdout-r03.json), [holdout-baseline.json](holdout-baseline.json)) are **not changed**. Corrections are recorded here and applied only when reading the results; nothing is re-run or re-scored.

| Question | Frozen label | Finding | Effect on the holdout figures |
|---|---|---|---|
| `s031` "How many moons does Jupiter have?" | unanswerable (`abstain`) | The Class 8 science page it cites (PDF page 132) says "Jupiter has 67 satellites". The book answers it, and the AI Teacher's answer is correct. Found on 11 Dec 2026 while reading the R-03 holdout. | As frozen: correct abstention 4/5, 1 false answer. With the label corrected: 4/4 unanswerable plus 1/1 ambiguous, 0 false answers. Correct overall would be 51/65 instead of 50/65. |

**Denominators:** the abstention figures are small (5 holdout items), so always read them with their counts. The evaluation summaries now print `correct_abstention_count` (for example `4/5`) next to the rate (I-01A).
