# Review packet for ADRs 0009 to 0018

For the independent reviewer. All ten records are **Proposed**. This packet does not accept any of them. It lists what each decision costs, what has been shown to work, what has not, and the questions the author could not settle.

Prepared on 24 December 2026, against `dev` at `5ad28fb`.

## How to review

Record one result per ADR in the table at the end: accept, accept with changes, or reject, with your name and the date. An ADR's status changes only after that. The reviewer should not be the person who wrote the ADRs.

If time is short, review in this order: 0011, 0013, 0012, 0014, then 0010, 0009, 0015, 0017, 0016, 0018. The first four carry most of the risk to learners.

## Problems found while preparing this packet

Reading the records again turned up five points that need a change or an answer before acceptance.

| # | ADR | Problem | Suggested change |
|---|---|---|---|
| P-1 | 0011 | It requires "no third-party scripts on authenticated pages" and also enables Firebase App Check. On the web, App Check attests through reCAPTCHA, which is a third-party script | Load App Check on the sign-in and sign-up pages only, or drop it and rely on rate limits. The API does not check App Check tokens today, so it would also need server work |
| P-2 | 0011 | It allows hardware keys as a second factor for platform administrators. Firebase's built-in second factors are SMS and authenticator apps (TOTP) | Require TOTP. Confirm the current Firebase options and plan requirements before W02 |
| P-3 | 0011 | The API verifies every request with `check_revoked=True` (`firebase_identity.py`), which asks Firebase each time. That network call is inside every latency budget and makes Firebase a dependency of every request. It was not measured: tests and load runs use the emulator or a fake | Measure it from the chosen region. If needed, cache the revocation result for a short, stated time and accept that delay in revocation |
| P-4 | 0012 | A turn that runs as a task can be orphaned by a restart and stay "running" for ever. The record says it "ends with an error event" but not what writes that event | Add a lease or heartbeat to the turn row and a sweep that fails expired turns |
| P-5 | 0013 | Break-glass access needs approval by a second administrator. The project has one owner | Decide who the second person is, or leave break-glass out until there is one |

## Reviews

### ADR 0009: Next.js frontend

- **Trade-off:** a Node process and a second client to maintain, in return for real text selection, screen-reader access and indexable public pages.
- **Feasibility:** not prototyped. The contract side works (see 0015).
- **Risk:** the boundary between server and client components is easy to cross by accident and would put learner data on the Node server.
- **Unresolved:** what result would make the team fall back to a Vite single-page app? Suggested: the authenticated shell misses its JavaScript budget after one round of optimisation.

### ADR 0010: one origin for web and API

- **Trade-off:** the proxy becomes critical for streaming, in return for no CORS surface at all.
- **Feasibility:** confirmed that the API has no CORS middleware and that every operation expects a bearer header. Buffering through a real proxy is untested.
- **Risk:** behind a proxy every request appears to come from the proxy's address. The API trusts no forwarding header today, so per-address limits and the emulator's loopback check must be reviewed. Emulator mode must be impossible in production.
- **Unresolved:** which proxy, and who tests its streaming configuration.

### ADR 0011: browser authentication

- **Trade-off:** a bearer token is readable by a script running in the page. The design accepts that and depends on preventing script injection. An `HttpOnly` cookie would hide the token but needs CSRF defences across the API.
- **Feasibility:** token verification, revocation and time checks exist and are tested. Nothing has been tried in a browser.
- **Risk:** the whole decision rests on the content security policy. Google sign-in opens a popup and needs extra origins, which weakens the policy.
- **Unresolved:** P-1, P-2 and P-3; which sign-in methods to offer; what a student without an email address does.

### ADR 0012: verified streaming, sentence by sentence

- **Trade-off:** faster first feedback, in return for judging each sentence without the rest of the answer.
- **Feasibility:** the event protocol, replay and claim checks exist. Incremental generation and per-sentence checking do not.
- **Risk:** a sentence can be supported on its own and still mislead once the sentence that qualified it has been dropped. If too few sentences pass, the student sees some generated sentences followed by a textbook extract.
- **Risk:** showing candidate pages before the relevance check may point a student to a page the answer later refuses to use.
- **Unresolved:** P-4. The 300 ms first-event budget also conflicts with admission, which can hold a request for up to 6 s today. The `202` must come before the queue, with a "waiting" status.

### ADR 0013: roles and cohorts on the server

- **Trade-off:** an extra query for staff, in return for access that ends at once when a membership ends.
- **Feasibility:** owner checks exist on every learner query. The policy function, memberships and consent records do not.
- **Risk:** one missed call to the policy function exposes a child's data. Row-level security in PostgreSQL would catch that, and is only "considered for W10".
- **Unresolved:** P-5; the minimum group size for aggregates; how a guardian proves who they are; whether row-level security should come with W08 instead.
- **Owner direction, 24 December 2026:** student conversations with the AI Teacher are private by default. Teachers get authorised learning aggregates only.

### ADR 0014: official textbooks in a browser

- **Trade-off:** less convenient than the phone until permission exists, in return for not redistributing books.
- **Feasibility:** confirmed that a page cannot read the file from the official host. Checking a chosen file with Web Crypto and showing it with pdf.js is standard, but untested here on large scanned books.
- **Risk:** asking students to find and select a file may lose many of them. pdf.js would be opening files the project did not choose, so it must run without scripting and stay up to date.
- **Unresolved:** whether the learner-provided copy path is acceptable at all. This needs legal advice, not engineering.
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
- **Unresolved:** account deletion must not wait behind a long ingestion job, so either priorities or a separate worker are needed.

### ADR 0017: model providers and inference service

- **Trade-off:** one more process and a network hop, in return for more than one API worker without loading the models each time.
- **Feasibility:** the local wrappers exist. Upgrading the model library left embedding, reranking and entailment output bit-identical on the checks run for W00-G01, so pinned models and a comparison run are a workable upgrade process.
- **Risk:** the inference service will receive textbook passages and student questions. It needs authentication and the same logging rules as the API, and the record says neither.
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
