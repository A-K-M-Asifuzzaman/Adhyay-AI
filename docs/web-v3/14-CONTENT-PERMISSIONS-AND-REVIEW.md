# 14 Content permissions and review

This document is an engineering plan, not legal advice. The evidence gathered so far is in [`docs/rag/PERMISSIONS.md`](../rag/PERMISSIONS.md) and the operation-by-operation status in [`docs/v2/NCTB-PERMISSION-MATRIX.md`](../v2/NCTB-PERMISSION-MATRIX.md). Both stay authoritative.

## Where things stand

- NCTB textbooks state that all rights are reserved by the publisher, and that the books are for free distribution by the government. Free distribution is not a licence to copy, adapt, redistribute or send the text to third parties.
- **No NCTB book holds any grant in Adhyay.** A permission request was drafted and has not been sent.
- The software enforces this: `rights.py` denies every use that no current grant covers, per exact file hash, use, audience and processor.
- Demonstrations use self-authored books that are labelled as such on every page.

## Uses that need a decision

The grant model has four uses. The web adds questions within them that the earlier matrix did not cover.

| Use (`rights.USES`) | Covers | Web-specific question | Who decides |
|---|---|---|---|
| `local_processing` | OCR, chunking, indexing, retrieval on Adhyay's servers | Does processing on a hosted server (not the project laptop) fall within the same permission? | Rights holder; legal review |
| `third_party_ai` | Sending text to a named processor | Per processor, with that processor's retention terms | Rights holder; owner |
| `student_display` | Showing excerpts or whole pages to an audience | Is a public website audience different from an app audience? Are teachers and school administrators within the audience? | Rights holder |
| `redistribution` | Offline copies on devices; whole-PDF download | In a browser, displaying a full PDF transfers the file; does full-page display therefore need `redistribution`? | Rights holder; legal review |
| Derived materials | Not yet a separate use: explanations, generated questions, glossaries, translations | Needed before NCTB-derived practice or a commercial question bank | Rights holder |
| Learner-provided copy | The learner's own downloaded file, used only on their device ([ADR 0014](../adr/0014-official-textbooks-on-the-web.md)) | Is asking the AI Teacher about one's own copy acceptable when the answer is computed on Adhyay's servers from Adhyay's index? | Legal review |

**Recommendation to the owner:** send one written request to NCTB that names each use above, the audiences (pilot schools, then all learners), the processors (if any) and attribution. Until a reply, the platform launches with self-authored and openly licensed content plus official links, and says so.

## Engineering rules

1. Grants stay per book, per exact file (SHA-256), per use, per audience and, for AI, per processor. No wildcards.
2. Evidence of permission (letters, emails) is stored outside Git; the grant row holds a reference and the date.
3. A new edition is a new file with no grants.
4. Revocation removes access everywhere: search results, citations in old answers (replaced by a withdrawn notice), offline copies at the next check, and vectors when processing permission ends. This already works in the app ([ADR 0006](../adr/0006-revocation-and-local-copies.md), [0007](../adr/0007-withdrawal-coordinator-and-answer-freshness.md)); the web must pass the same tests.
5. Attribution is shown wherever content is shown, in the form the grant requires.
6. A new audience (`cohort`, `school`) is narrower than `all_learners` and is added to the audience order.

## Other content sources

| Source | Use | Conditions |
|---|---|---|
| Self-authored books and questions | All uses | Labelled as Adhyay's own; reviewed for accuracy before students see them |
| Openly licensed material (for example Creative Commons) | As the licence allows | Licence recorded per item; attribution displayed; share-alike and non-commercial terms checked against the business model |
| Teacher-contributed questions | Within the teacher's cohorts by default; wider only with the teacher's explicit licence grant | Contributor agreement **[legal review]** |
| AI-generated questions and explanations | Only from content whose grant allows derived materials | Always reviewed by a person before students see them as practice |

## Review workflows

Every item that reaches students has a review record: who, when, decision, reason. Reviews use the existing `source_reviews` and `review_assignments` tables, extended to the new item kinds.

| Item | Checks before approval | Reviewer |
|---|---|---|
| Book edition | File hash and source recorded; page labels mapped and spot-checked; OCR quality gate passed; grants recorded | Content admin |
| Concept and prerequisite | Correct for the class and curriculum; prerequisite edges sensible; Bangla and English names agree | Subject teacher |
| Practice question | Answerable from its cited passage; exactly one correct option; distractors plausible and each tagged with a misconception where applicable; level appropriate; no leakage of the answer in the stem; Bangla and English versions equivalent | Subject teacher; second reviewer for high-stakes (timed test) banks |
| Evaluation item | Gold answer and evidence correct; label (answerable, unanswerable, false premise) right; not a near-duplicate of a development item | Two annotators |
| Misconception | Real, documented by teachers, correctly described | Subject teacher |

Machine checks run first and are recorded with the review: answerability by retrieval and NLI against the cited passage, option uniqueness, duplicate detection against the bank, reading-level estimate.

Rejected items keep their record and reason. Approved items can be withdrawn; withdrawal removes them from new assessments and marks them in past results.

## Takedown

A rights holder or any person can report content through a published contact. The operations runbook ([15](15-DEPLOYMENT-AND-OPERATIONS.md#incident-response)) sets the response: acknowledge within one working day, revoke the grant or withdraw the item if the report is credible, record the decision.
