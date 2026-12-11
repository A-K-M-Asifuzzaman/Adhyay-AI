# ADR 0005: Conditional source rights, attribution and online-first reading

- Date: 2026-11-29 (Asia/Dhaka)
- Status: Accepted. Enforced for every book. No NCTB book holds any grant.
- Builds on: [ADR 0004](0004-rag-pipeline.md).

## Context

A textbook's use is governed by its rights holder. Technical quality says nothing about permission, and one permission (to show excerpts, say) implies no other (to send text to an AI service, or to let learners keep the PDF). A permission can be limited in time, audience and form, and can be withdrawn. The app also keeps downloaded copies and caches PDFs on the device.

## Decision

1. **Rights are grants.** One row in `source_grants` permits one use of one exact file (book ID plus the PDF's SHA-256), with its holder, evidence, dates and terms:
   - audience;
   - excerpt limit;
   - whole pages;
   - attribution wording;
   - third-party processors;
   - offline packs;
   - PDF download.

   No grant, or a future, expired, revoked, mis-scoped or overlapping one, means **deny**. A new edition has no grants. Grants and review records are permanent apart from revocation (database trigger).
2. **The server decides.** Every route and tool asks `services/api/rights.py`, per request, including replays of stored answers and requests already in progress, which are re-checked after generation. The app never grants anything. It only refuses, as defence in depth, to show external text whose required credit did not arrive.
3. **External text always carries its credit.** A book from an external holder is shown only under a display grant with valid attribution wording. The wording travels with every excerpt (sections, pages, citations, offline packs, answers), exactly as recorded. The app shows it as a colophon line beside the text it covers.
4. **Presentation after verification.** Attribution, and removing the PDF link when the PDF is not permitted, are applied after a citation is verified. Stored answers then stay comparable with their source while showing the terms in force now.
5. **Offline packs and PDF download are separate terms.** Both need whole-page display. Page images are drawn from the whole PDF on the device, so they appear only when the PDF may be downloaded. The app keeps a book offline as its records plus its PDF, so it offers downloads only when both are permitted.
6. **Online first.** Online, every record comes from the catalogue, so a revoked or narrowed permission takes effect on the next read. A downloaded copy is used only when the catalogue cannot be reached. A copy the server no longer serves is deleted, together with any cached PDF of that book.

## Consequences

- Each permission condition has a single place where it is enforced and tested.
- A downloaded book needs the network to stay current: reading it online makes one request per record, as for any other book.
- What cannot be recalled is documented, not hidden:
  - copies on a device that never reconnects;
  - text already sent to a third-party AI service;
  - what learners have already read.
- Content already open in a running app session is re-checked when the catalogue is next refreshed. Citations are re-checked every time they are opened.

## Later changes

[ADR 0006](0006-revocation-and-local-copies.md) amends decision 6 and the last consequence above. The audit found that content already open was not re-checked during normal reading, and that a book dropping out of the catalogue kept its download. Open content is now re-checked on navigation, on resume and every five minutes. Downloads are reconciled per revision, withdrawals are recorded persistently, and citations under excerpts-only permissions are issued per learner.
