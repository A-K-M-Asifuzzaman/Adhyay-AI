# NCTB permission: sending, recording and enforcing the answer

For the project owner. It covers what to check before the letter goes out, how to record NCTB's answer, how each condition becomes a database grant, what to do with a partial answer or a refusal, and what cannot be undone once text has been sent to a third party.

The letter itself is `NCTB-PERMISSION-LETTER.md`, the version for supervisor review and signature. It asks about the four uses separately:

| | Use | Grant `use` |
|---|---|---|
| A | Local processing (OCR, review, local index, retrieval) | `local_processing` |
| B | Processing by OpenAI | `third_party_ai` |
| C | Showing excerpts (and possibly whole pages) to students | `student_display` |
| D | Offline copies and PDF download | `redistribution` |

**Nothing is sent automatically.** The letter goes out only when the owner decides to send it.

## 1. Before sending

### Owner and signature checklist

- [ ] The owner has read the letter and approves sending it.
- [ ] Placeholders filled in: date; student name, ID, department, university, phone and email; supervisor's name, designation and email; team members (optional).
- [ ] The supervisor has read it and signed the endorsement.
- [ ] The description still matches the app: private test builds only, no store release, `store: false` on OpenAI requests, no page images sent.
- [ ] OpenAI's current API terms on training and data retention have been re-read, and the letter describes them correctly.
- [ ] A copy of the signed letter is kept in the project records, outside Git if it carries personal data.

### Contact verification checklist

Check these on https://nctb.gov.bd/pages/officers on the day of sending. They were last read on 2026-11-28.

- [ ] Chairman: Professor Mohammad Fakhrul Mawla, chairman@nctb.gov.bd, 2233-85432 (room 501).
- [ ] Member (Textbook): Professor Mohammad Abu Naser Tuku, membertext@nctb.gov.bd, 2233-80805 (room 301).
- [ ] Chief Editor (acting), optional Cc: Professor Md. Riazul Islam, chiefeditor@nctb.gov.bd, 2233-81874 (room 401).
- [ ] The postal address, if posting, from an official NCTB source. The directory page does not show one.
- [ ] If any name or address differs, use the one on the official page that day and note the change.

## 2. What counts as permission

Record a grant only from a **written, signed or official answer from NCTB** (a letter, or an email from an official nctb.gov.bd address) that names the use.

None of the following is permission, and none may be recorded as a grant:

- an unsigned draft, or our own letter;
- a verbal or telephone approval, until it is confirmed in writing;
- the books being free to download, or "for free distribution";
- educational purpose, fair dealing or any other assumed exception;
- the instructor's or supervisor's approval;
- passing technical checks.

## 3. Recording the answer

### Response record

Keep one record per reply, outside Git, and quote its reference in every grant made from it.

```
Reply reference:      NCTB letter no. ____ / email from ____@nctb.gov.bd
Date of reply:        ____
Signed by (name, post): ____
Where the original is kept: ____
Books covered:        all 162 / pilot (Class 8 Science, Class 6 Mathematics, Class 9–10 Chemistry) / list: ____
Valid from / until:   ____ / ____

Use A, local processing:  permitted / not permitted / not answered
Use B, OpenAI:            permitted / not permitted / not answered   processors: ____
Use C, display:           permitted / not permitted / not answered
   audience:              project team / team and up to 20 testers / any student
   longest excerpt:       ____ characters (or words: convert, see below)
   whole pages:           yes / no
   attribution wording:   "____"
Use D, redistribution:    permitted / not permitted / not answered
   PDF download:          yes / no (offline reading only)
Other conditions:         ____
Recorded by / on:         ____ / ____
```

### Conditions-to-database mapping

Each permitted use becomes **one grant per book file**:

```
python -m services.ingestion.review grant --database-url URL --revision REVISION ...
```

There is no command that grants many books at once. Record each covered book separately.

| In the reply | Grant field | Command option |
|---|---|---|
| Which use | `use` | `--use local_processing \| third_party_ai \| student_display \| redistribution` |
| Which book | `book_id` + `source_sha256` (the exact file) | `--revision` (the imported revision of that file) |
| Who granted it | `rights_holder` | `--rights-holder "National Curriculum and Textbook Board"` |
| The reply itself | `evidence_reference` | `--evidence "NCTB letter no. …, dated …, signed by …; original kept at …"` |
| From | `effective_from` | `--effective-from 2027-01-10T00:00:00+06:00` |
| Until | `expires_at` | `--expires-at 2027-06-30T23:59:59+06:00` (omit only if the reply sets no end) |
| Who may see it (C, D) | `audience` | `--audience project_team \| pilot_testers \| all_learners` |
| Longest excerpt (C) | `max_excerpt_chars` | `--max-excerpt-chars N` (if the limit is in words, use about 6 characters per word for English and 5 for Bangla, rounded down) |
| Whole pages (C) | `full_page_display` | `--full-page-display` only if the reply allows whole pages |
| Attribution (C) | `attribution` | `--attribution "exact wording"` |
| AI services (B) | `processors` | `--processors openai` |
| PDF download (D) | `pdf_download` | `--pdf-download` only if the reply allows full download |
| Anything else | `restrictions` | `--restrictions "…"` (recorded, and listed under section 5 if it needs code) |
| Who recorded it | `recorded_by` | `--recorded-by "owner's full name"` |

What the system then does:

| Grant | Effect |
|---|---|
| A | Import, OCR, chunking, review material, local index and the AI Teacher's search may run for that file. |
| B with `openai` | Embeddings and AI Teacher answers may use OpenAI for that file. Each AI Teacher turn is checked before it starts and again before its answer is kept; the indexer re-checks before every paid batch. |
| C | Learners in the deployment's audience see the book. Answers are cut to whole excerpts within the limit; attribution goes with every excerpt. Pages and sections are shown only with whole-page permission. |
| D | Offline packs, which also need whole-page permission; PDF download only with `pdf_download`. |
| None | Denied. So is an expired, revoked or future grant, a different audience or processor, another edition of the book, or two overlapping grants for one use. |

Set the deployment's audience with `ADHYAY_AUDIENCE` (`project_team`, `pilot_testers` or `all_learners`; unset counts as `all_learners`). A grant covers its own audience and every narrower one.

A grant is never edited. To change it, revoke it (`review revoke --grant ID --by NAME --reason …`, adding `--qdrant-path DIR` for a processing grant so its vectors are deleted too) and record a new one starting when the change takes effect. Grants for the same use cannot overlap, and the tool refuses an overlapping one.

## 4. Partial approvals and refusals

| NCTB's answer | What to do |
|---|---|
| All four uses, all books | Record each use for each book as it is imported, starting with the pilot books. Keep the pilot before any wider use. |
| Pilot only | Record grants only for the three pilot books, audience `pilot_testers`, with the reply's end date. Other books stay pending. |
| A only | Record A: import and review may start. Use the local search and the deterministic AI Teacher, with the free hash embedder and no OpenAI. Show nothing to learners until C. |
| A and C, not B | As above, plus C with its terms. Learners may read and get excerpt answers. Do not set `ADHYAY_EMBEDDER=openai` or `ADHYAY_TUTOR=openai`: the API refuses them for these books anyway. |
| A and B, not C | Indexing and answering may be tested by the team only. No learner sees the book. |
| C without whole pages | Record C without `--full-page-display`: learners get limited excerpts, not page views or offline packs. |
| D refused | Do not record D. Offline packs and downloads stay refused. Excerpts and page views (if C allows) still work online. |
| Conditions we cannot meet yet | Do not record that use until the condition is implemented and tested (section 5). |
| Refusal of everything | Record nothing. Delete local NCTB material if NCTB asks: `review purge` for each imported book, then remove `nctb-data` copies. Keep the demo on self-authored books. |
| No answer | Nothing changes: every use stays denied. A reminder may be sent; silence is never permission. |
| A request to delete | `review purge --revision … --reviewer … --evidence "<the request>" --qdrant-path …` for each book. Then delete `nctb-data` PDFs, OCR, chunks and review packages, and confirm in writing. |

## 5. Conditions that need code before they can be honoured

The grant fields above are enforced today. A condition outside them is recorded in `restrictions` but **not enforced**, and its use must not be recorded until it is implemented and tested. Likely examples:

- a cap on the number of users, or on questions per day (as opposed to an audience);
- a limit on how much of a book may be read in total, rather than per excerpt;
- a required notice or logo on screen beyond the attribution text;
- reporting obligations, for example usage figures sent to NCTB.

## 6. What cannot be recalled

Revoking a grant stops new processing and display at once. It also stops replays of stored answers and catalogue access. Some copies made earlier, while a grant was valid, cannot be recalled:

| Copy | Can it be recalled? |
|---|---|
| Our database, blob store, local Qdrant and review material | **Yes.** `review purge` removes them; vectors are deleted from every collection. |
| Text already sent to OpenAI for embeddings or answers | **No.** It was processed under OpenAI's API data terms. Requests are sent with `store: false`, but any retention by OpenAI, for example for abuse monitoring, follows OpenAI's policy and cannot be deleted by the project. Confirm the current retention terms before using B, and tell NCTB in the request. |
| Embedding vectors returned by OpenAI | **Yes**, they are stored only by us and are removed by `purge`. |
| Offline packs and PDFs already on students' phones | **No**, not from the server. The app keeps no server-side copy, and a revoked book disappears from the catalogue and downloads, but files already saved on a device stay until the app or the student removes them. Grant D only to a small pilot audience until the app can withdraw packs. |
| Screenshots or notes students made | **No.** |
| Answers shown to students before revocation | Their stored copies stop being served (replays re-check the grant), but what a student already read cannot be withdrawn. |
