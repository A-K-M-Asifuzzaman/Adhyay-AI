# 14 Content permissions and review

This document is an engineering plan, not legal advice. The evidence gathered so far is in [`docs/rag/PERMISSIONS.md`](../rag/PERMISSIONS.md) and the operation-by-operation status in [`docs/v2/NCTB-PERMISSION-MATRIX.md`](../v2/NCTB-PERMISSION-MATRIX.md). Both stay authoritative.

## Where things stand

- NCTB textbooks state that all rights are reserved by the publisher, and that the books are for free distribution by the government. Free distribution is not a licence to copy, adapt, redistribute or send the text to third parties.
- **No NCTB book holds any grant in Adhyay.** A permission request was drafted and has not been sent.
- **The software does not limit itself to grants.** For official books and learners' own files it also accepts a second basis, the *learner copy*. The next section says exactly what that allows.
- Demonstrations use self-authored books that are labelled as such on every page.

## What the code allows today

`services/api/rights.py` answers every rights question. It looks for a recorded grant first. If there is none, `services/api/content_policy.py` decides whether the learner-copy basis covers the use. Everything else is denied.

The learner-copy basis applies when the signed-in learner's library holds that exact file (by SHA-256). The policy describes it as processing a copy on behalf of the learner who has it. The same file states that it is not a grant from NCTB and is never recorded as one.

| Use of an official NCTB book | Without any grant, for a learner whose library holds the file | For anyone else |
|---|---|---|
| Link to the official page | Allowed | Allowed |
| Server-side processing, search and AI Teacher answers with local models | **Allowed** | Denied |
| Showing whole pages of text from the server's copy | **Allowed** | Denied |
| Keeping the page text on the device for offline use | **Allowed** (text only) | Denied |
| The PDF file from Adhyay | Denied. The app opens NCTB's own download | Denied |
| Practice questions made from the book | Denied by default. A deployment setting (`generated_practice`) can switch it on for the learner's own use | Denied |
| Sending text to an outside AI provider | Denied; needs a grant naming the processor | Denied |
| SMS and USSD answers | Denied; needs a grant | Denied |

A learner's own imported PDF has the same basis, for that learner only, and can also be downloaded again by its owner.

What this means in practice:

- Before any learner asks, the server has already processed the official books. The project's records show 160 of 162 official files imported, with 65,116 passages in the search index [R]. Extracted text and embeddings are stored on the project's server without a grant.
- Offline text is a copy of the book's text on a device. The owner directed on 24 December 2026 that redistribution stays behind documented permission. Whether offline text on the learner-copy basis is redistribution in that sense is an owner decision, and until it is made the two do not agree.
- How the server establishes that a learner holds a file is under security review. Nothing for the web may rely on this basis until that review is closed ([ADR 0014](../adr/0014-official-textbooks-on-the-web.md)).
- Whether the basis is lawful has not been answered by a lawyer. Until it is, treat it as an engineering default with legal risk and not as permission.

## Uses that need a decision

The grant model has four uses. The web adds questions within them that the earlier matrix did not cover.

| Use (`rights.USES`) | Covers | Web-specific question | Who decides |
|---|---|---|---|
| `local_processing` | OCR, chunking, indexing, retrieval on Adhyay's servers | Does processing on a hosted server (not the project laptop) fall within the same permission? | Rights holder; legal review |
| `third_party_ai` | Sending text to a named processor | Per processor, with that processor's retention terms | Rights holder; owner |
| `student_display` | Showing excerpts or whole pages to an audience | Is a public website audience different from an app audience? Are teachers and school administrators within the audience? | Rights holder |
| `redistribution` | Offline copies on devices; whole-PDF download | In a browser, displaying a full PDF transfers the file; does full-page display therefore need `redistribution`? | Rights holder; legal review |
| Derived materials | Not yet a separate use: explanations, generated questions, glossaries, translations | Needed before NCTB-derived practice or a commercial question bank | Rights holder |
| Learner copy | On the phone today: the uses in the table above. On the web: the learner's own downloaded file, shown on their device ([ADR 0014](../adr/0014-official-textbooks-on-the-web.md)) | May Adhyay store, index and display its own processed copy of a book to a learner who has the same file? May that text be kept offline? Is asking the AI Teacher about it acceptable when the answer comes from Adhyay's index? | Legal review; owner |

**Recommendation to the owner:** get the legal opinion on the learner-copy basis first, because the phone app already relies on it, and send one written request to NCTB that names each use above, the audiences (pilot schools, then all learners), the processors (if any) and attribution. Until a reply, the web platform launches with self-authored and openly licensed content plus official links, and says so.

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
