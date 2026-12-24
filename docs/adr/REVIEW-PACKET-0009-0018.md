# Review packet for ADRs 0009 to 0018

For the independent reviewer. All ten records are **Proposed**. This packet does not accept any of them. It lists what each decision costs, what has been shown to work, what has not, and the questions the author could not settle.

Prepared on 24 December 2026, against `dev` at `5ad28fb`. Revised the same day after an independent audit.

## How to review

Record one result per ADR in the table at the end: accept, accept with changes, or reject, with your name and the date. An ADR's status changes only after that. The reviewer should not be the person who wrote the ADRs.

If time is short, review in this order: 0011, 0013, 0012, 0014, then 0010, 0009, 0015, 0017, 0016, 0018. The first four carry most of the risk to learners.

## What the independent audit changed

An independent audit read these records on 24 December 2026, in a separate session from the one that wrote them. It asked for changes in most of them. The table lists what was wrong and what the record says now. The audit does not count as the human review: its results are advice to the person who accepts the records, and the results table below stays empty until that person fills it in.

| ADR | Audit result | What was wrong | What the record says now |
|---|---|---|---|
| 0009 | Accept with changes | No stated result that would trigger the fallback | Budgets with numbers and methods; three triggers for moving to Vite. The 100 KB public budget was unreachable (an empty page is 120 KB) and is now 150 KB |
| 0010 | Accept with changes | The path rules sent the Flutter app, the health check and the SMS callback to Next.js | `/v1/`, `/health` and `/applink/` go to FastAPI unchanged; the trusted proxy address is explicit |
| 0011 | Accept with changes | Nonces rule out static pages; MFA had no server check; App Check needs a third-party script; revocation cost unstated | Hashes instead of nonces, tried on a real build; the API checks the second-factor claim; App Check left out; revocation has a measured limit and a bounded cache |
| 0012 | Accept with changes | New stages break the contract and the app's labels; a crash leaves a turn running; the app disconnects after 15 s of silence | Uses the three existing stages; leases and a sweep close abandoned turns; a line at least every 10 s; 202 before the queue |
| 0013 | Accept with changes | Consent could open conversations to teachers, against the owner's decision | Aggregates only, no operation for conversations, groups of at least 10, row-level security in W08, no break-glass yet |
| 0014 | Do not accept yet | Described the learner-copy basis as something only the phone does | Says what the server stores and shows without a grant; only the official link may be built now |
| 0015 | Accept | One wrong statement about unions in the schemas | Statement corrected; the design is unchanged |
| 0016 | Accept with changes | Account deletion could wait behind a long job | Deletion has its own queue and worker |
| 0017 | Accept with changes | No authentication or logging rule for the inference service; the code's loopback rule blocks containers | All three specified |
| 0018 | Accept with changes | Pillow would be missing from the image | Named as a condition of the first image |

The first version of this packet also said that the API trusts no forwarding header. That was wrong: Uvicorn trusts `X-Forwarded-For` from `127.0.0.1` by default.

## Reviews

### ADR 0009: Next.js frontend

- **Trade-off:** a Node process and a second client to maintain, in return for real text selection, screen-reader access and indexable public pages.
- **Feasibility:** an empty build was measured and its static pages run under a strict policy. No real screen has been built. The contract side works (see 0015).
- **Risk:** the boundary between server and client components is easy to cross by accident and would put learner data on the Node server.
- **Risk:** framework code takes 120 KB of the 150 KB public budget. The shell has about 80 KB for sign-in, navigation and data fetching.
- **Unresolved:** whether the owner agrees with the three fallback triggers.

### ADR 0010: one origin for web and API

- **Trade-off:** the proxy becomes critical for streaming, in return for no CORS surface at all.
- **Feasibility:** confirmed that the API has no CORS middleware and that every operation expects a bearer header. Buffering through a real proxy is untested.
- **Risk:** the SMS callback allowlist and the emulator's loopback check depend on which forwarding header Uvicorn believes. A wrong `FORWARDED_ALLOW_IPS` value either breaks the callback or lets a caller choose its own address.
- **Unresolved:** which proxy, and who tests its streaming configuration.

### ADR 0011: browser authentication

- **Trade-off:** a bearer token is readable by a script running in the page. The design accepts that and depends on preventing script injection. An `HttpOnly` cookie would hide the token but needs CSRF defences across the API.
- **Feasibility:** token verification, revocation and time checks exist and are tested. Nothing has been tried in a browser.
- **Risk:** the whole decision rests on the content security policy. Google sign-in opens a popup and needs extra origins, which weakens the policy.
- **Unresolved:** the measured cost of the revocation check; whether the owner upgrades to Identity Platform, which TOTP needs; which sign-in methods to offer; what a student without an email address does.

### ADR 0012: verified streaming, sentence by sentence

- **Trade-off:** faster first feedback, in return for judging each sentence without the rest of the answer.
- **Feasibility:** the event protocol, replay and claim checks exist. Incremental generation and per-sentence checking do not.
- **Risk:** a sentence can be supported on its own and still mislead once the sentence that qualified it has been dropped. If too few sentences pass, the student sees some generated sentences followed by a textbook extract.
- **Unresolved:** the lease and sweep times (10, 30 and 15 seconds) are estimates to be checked under load in W04.

### ADR 0013: roles and cohorts on the server

- **Trade-off:** an extra query for staff, in return for access that ends at once when a membership ends.
- **Feasibility:** owner checks exist on every learner query. The policy function, memberships and consent records do not.
- **Risk:** one missed call to the policy function exposes a child's data. Row-level security in PostgreSQL is there to catch that, and now arrives with the first cross-user read.
- **Unresolved:** whether 10 is the right minimum group; how a guardian proves who they are; whether marks on work a teacher assigned may be shown per student; who the second administrator would be.
- **Owner direction, 24 December 2026:** student conversations with the AI Teacher are private by default. Teachers get authorised learning aggregates only.

### ADR 0014: official textbooks in a browser

- **Trade-off:** much less convenient than the phone until permission exists. The phone app itself relies on a basis that nobody has confirmed.
- **Feasibility:** confirmed that a page cannot read the file from the official host. Checking a chosen file with Web Crypto and showing it with pdf.js is standard, but untested here on large scanned books.
- **Risk:** asking students to find and select a file may lose many of them. pdf.js would be opening files the project did not choose, so it must run without scripting and stay up to date.
- **Unresolved:** whether the learner-copy basis is acceptable at all, on the phone as well as the web, and whether offline text under it fits the owner's direction on redistribution. This needs legal advice, not engineering.
- **Owner direction, 24 December 2026:** redistribution and practice derived from official textbooks stay behind documented permission.

### ADR 0015: generated TypeScript types

- **Trade-off:** 364 KB of generated source in the repository, in return for compile errors when the contract changes. Types add nothing to the browser bundle.
- **Feasibility: tested.** `openapi-typescript` 7.13.0 with TypeScript 5.9.3 read the real contract. All 65 operations and all seven tutor event types are present, `tsc --strict` passes, a wrong operation name fails to compile, and two runs give identical output. It takes about 2 seconds.
- **Confirmed gap:** the generator drops the `x-event-schema` extension, as the record predicted. The event types exist, but the union that ties them to the stream has to come from the small script.
- **Unresolved:** nothing that blocks acceptance.

### ADR 0016: PostgreSQL job table

- **Trade-off:** the team writes about a page of lease logic, in return for not running Redis.
- **Feasibility:** a well-known pattern; not prototyped.
- **Risk:** long OCR jobs share the database with learners, and a job that is not idempotent will run twice after a lease expires.
- **Unresolved:** nothing that blocks acceptance.

### ADR 0017: model providers and inference service

- **Trade-off:** one more process and a network hop, in return for more than one API worker without loading the models each time.
- **Feasibility:** the local wrappers exist. Upgrading the model library left embedding, reranking and entailment output bit-identical on the checks run for W00-G01, so pinned models and a comparison run are a workable upgrade process.
- **Risk:** the inference service will receive textbook passages and student questions. Relaxing the loopback rule before its authentication exists would expose both.
- **Unresolved:** whether the owner accepts the amendment to ADR 0003. Results on Apple hardware do not predict a Linux host.

### ADR 0018: containers, one region, no orchestrator

- **Trade-off:** simple to run, but a host failure means downtime until the service is restored.
- **Feasibility:** no container image has been built. Pillow is imported by the page-reading code but listed only as a development dependency, so an image built without development packages would lack it.
- **Risk:** the recovery targets are untested assumptions until a restore drill is done.
- **Unresolved:** provider, region, data-residency advice, and who is on call.

## Dependencies between decisions

- 0010 and 0011 stand or fall together: bearer tokens without CORS assume one origin.
- 0012 needs 0010's proxy settings, or the stream will be buffered.
- 0013 must be accepted before any teacher feature is designed in detail.
- 0017's separate service is needed only when 0018 runs more than one API worker.

## Results

| ADR | Result | Reviewer | Date | Conditions |
|---|---|---|---|---|
| 0009 | | | | |
| 0010 | | | | |
| 0011 | | | | |
| 0012 | | | | |
| 0013 | | | | |
| 0014 | | | | |
| 0015 | | | | |
| 0016 | | | | |
| 0017 | | | | |
| 0018 | | | | |
