# ADR 0014: How official NCTB textbooks reach a browser

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Awaits the independent architecture review and owner decisions on content permissions.
- Context: [W00 baseline evidence](../web-v3/evidence/W00-BASELINE.md#web-feasibility-probes), `services/api/rights.py`, `services/api/content_policy.py`, `services/api/nctb_links.py`, [14 Content permissions](../web-v3/14-CONTENT-PERMISSIONS-AND-REVIEW.md).

## Context

No NCTB book holds a grant. On the phone, an official book is used on the *learner-copy* basis: the phone downloads the PDF from NCTB's own distribution URL, checks its SHA-256 against the value the server recorded, and stores it; the API never sends the file.

A browser cannot repeat this today. On 24 December 2026 the official distribution host answered a CORS preflight with `Access-Control-Allow-Origin: *`, but its `GET` response carried no `Access-Control-Allow-Origin` header and ignored `Range` [M]. A web page cannot read the bytes to verify or render them.

Serving the PDF from Adhyay's own server would be redistribution, which needs a `redistribution` grant that does not exist.

## Decision

The web supports three delivery paths, chosen per book revision by the existing rights functions:

1. **Granted display.** Where a grant allows student display (excerpts or full pages) for the user's audience, the API serves page text, and page images or the PDF where `pdf_download` is granted. Same rules as the app.
2. **Learner-provided copy.** Without a grant, the student may open a PDF they have downloaded themselves from NCTB, using a file picker. The browser computes its SHA-256 with Web Crypto. If it matches the recorded revision, the reader renders it locally with pdf.js and uses the server's page mapping and citations. The file never leaves the device. This mirrors the phone's learner-copy basis; whether it is acceptable for each use (local display, AI questions about it) is a permission question recorded in [14](../web-v3/14-CONTENT-PERMISSIONS-AND-REVIEW.md) and needs owner and legal confirmation before W03 ships it.
3. **Official link.** Otherwise, the book's official NCTB page opens in a new tab. Nothing else.

In every case, AI answers about a book are produced only where `may_retrieve` allows it, exactly as today.

Offline copies in the browser are stored in the Origin Private File System only where `may_offline` allows, bound to the signed-in account, removed at sign-out and on revocation, and never offered on a device the user marked as shared.

## Alternatives considered

| Option | Why not |
|---|---|
| Proxy NCTB downloads through Adhyay's server | Redistribution without a grant |
| Ask users to install an extension or app to fetch the file | Hostile to students; out of scope |
| Wait for NCTB to add CORS headers | Out of our control; the learner-provided path works now, and path 1 is the real goal |

## Consequences

- Without grants, the web reader for official books is less convenient than the phone. That is accurate to the legal position and the product says so plainly.
- The learner-copy path needs careful UX: what to download, where, and why.
- If NCTB grants display or redistribution rights, path 1 takes over without code changes to the reader.

## Verification

- Tests for each path: a revision with no grant shows only the official link; a matching learner file renders and a mismatched one is rejected; a granted revision serves only what the grant allows.
- The CORS observation is re-checked before W03 starts.
