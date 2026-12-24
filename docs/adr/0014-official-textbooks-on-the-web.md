# ADR 0014: How official NCTB textbooks reach a browser

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00), **not ready for acceptance**. Revised on 24 December 2026 after the independent audit. Path 3 is safe to build on. Paths 1 and 2 wait for the conditions listed under each.
- Context: [W00 baseline evidence](../web-v3/evidence/W00-BASELINE.md#web-feasibility-probes), `services/api/rights.py`, `services/api/content_policy.py`, `services/api/nctb_links.py`, [14 Content permissions](../web-v3/14-CONTENT-PERMISSIONS-AND-REVIEW.md).

## Context

No NCTB book holds a grant. That does not mean the server does nothing with them. `content_policy.py` lets a learner who holds the exact official file use it without a grant, on the **learner-copy** basis:

- The phone downloads the PDF from NCTB's own distribution URL, checks its SHA-256 and stores it. The API never sends that PDF.
- The **server** has already processed the same official files. It stores their extracted text and search index, shows page text from its own copy, answers questions from it with local models, and lets the app keep that text offline.

So under this basis Adhyay's servers do hold, process and display text from official books, and only the PDF file itself always comes from NCTB. [14](../web-v3/14-CONTENT-PERMISSIONS-AND-REVIEW.md#what-the-code-allows-today) sets out each use. The project's own rule file says this basis is not a permission from NCTB. Whether it is lawful is unanswered.

A browser cannot repeat this today. On 24 December 2026 the official distribution host answered a CORS preflight with `Access-Control-Allow-Origin: *`, but its `GET` response carried no `Access-Control-Allow-Origin` header and ignored `Range` [M]. A web page cannot read the bytes to verify or render them.

Serving the PDF from Adhyay's own server would be redistribution, which needs a `redistribution` grant that does not exist.

On 24 December the owner directed that redistribution of official textbooks, and practice derived from them, stay behind documented permission.

## Decision

The web supports three delivery paths, chosen per book revision by the existing rights functions:

1. **Granted display.** Where a grant allows student display (excerpts or full pages) for the user's audience, the API serves page text, and page images or the PDF where `pdf_download` is granted. Same rules as the app. **Condition:** a recorded grant for that exact file, use and audience.
2. **Learner-provided copy.** Without a grant, the student may open a PDF they have downloaded themselves from NCTB, using a file picker. The browser computes its SHA-256 with Web Crypto. If it matches the recorded revision, the reader renders it locally with pdf.js and uses the server's page mapping and citations. The file never leaves the device. **Conditions, all needed before any of this is built:**
   - a legal opinion on the learner-copy basis, for local display and separately for questions answered from the server's own copy of the text;
   - the owner's written decision for the web, which may differ from the phone;
   - a closed security review of how the server establishes that a learner holds a book.

   Until then the browser shows a chosen file locally at most, and the server gives nothing about that book beyond public catalogue facts.
3. **Official link.** Otherwise, the book's official NCTB page opens in a new tab. Nothing else. **This is the only path W03 may assume for official books today.**

In every case, AI answers about a book are produced only where `may_retrieve` allows it. That function accepts the learner-copy basis as well as a grant, so it is not enough on its own for the web: paths 1 and 2 are switched on separately per deployment and are off by default.

Offline copies in the browser are stored in the Origin Private File System only under a **grant** with `offline_packs`. On the phone the learner-copy basis also allows offline text; the web does not take that over, bound to the signed-in account, removed at sign-out and on revocation, and never offered on a device the user marked as shared.

## Alternatives considered

| Option | Why not |
|---|---|
| Proxy NCTB downloads through Adhyay's server | Redistribution without a grant |
| Ask users to install an extension or app to fetch the file | Hostile to students; out of scope |
| Wait for NCTB to add CORS headers | Out of our control; path 3 works now, and path 1 is the real goal |

## Consequences

- Without grants, the web reader for official books is less convenient than the phone. That is accurate to the legal position and the product says so plainly.
- The learner-copy path needs careful UX: what to download, where, and why.
- If NCTB grants display or redistribution rights, path 1 takes over without code changes to the reader.

## Verification

- Tests for each path: a revision with no grant shows only the official link, and every content operation refuses it; a granted revision serves only what the grant allows. If path 2 is approved: a matching file renders, a mismatched one is rejected, and an account without the file gets no text from the server.
- The CORS observation is re-checked before W03 starts.
