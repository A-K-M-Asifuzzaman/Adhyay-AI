# 11 Security, privacy and threat model

Adhyay serves children aged roughly 11 to 16. Privacy and safety are architecture requirements, not features. This document lists the assets, the threats against them, the controls that exist and the controls each phase must add. Items that need qualified legal, institutional or safeguarding review are marked **[review]**; engineering does not decide them.

## Assets

| Asset | Why it matters |
|---|---|
| Learner identity and account | Account takeover exposes a child's data and lets someone act as them |
| Learner free text (questions, notes) | Children write personal things into text boxes |
| Learner performance and estimates | Sensitive in school contexts; can label a child |
| Uploaded images | May contain faces, names, school identifiers, home surroundings |
| Staff roles | A false teacher role exposes a class |
| Licensed textbook content | Rights holder's property; misuse ends permissions |
| Model and provider credentials | Abuse costs money and can leak data |
| Evaluation sets | Leakage invalidates quality claims |
| Audit log | Evidence for incident response |

## Trust boundaries

1. Browser ↔ reverse proxy (internet).
2. Proxy ↔ API and Next.js (private network).
3. API ↔ PostgreSQL, Qdrant, blob store, inference service (private network).
4. API ↔ Firebase Authentication (internet, Google).
5. API ↔ external AI providers, if any are approved (internet).
6. Ingestion ↔ source files (untrusted PDFs).
7. Learner uploads (untrusted images).

## Threats and controls

Status: **E** exists in code today · **P** planned, with the phase.

### Authentication and sessions

| Threat | Control | Status |
|---|---|---|
| Stolen or forged token | Firebase Admin verification with signature, audience, issuer, expiry and revocation check; bounded `auth_time ≤ iat ≤ now < exp` | E |
| Emulator tokens accepted in production | Emulator mode only when explicitly configured and only from loopback clients; start-up refuses an inconsistent environment | E |
| Token theft through XSS | Strict CSP with script hashes and no `unsafe-inline`, Trusted Types, no third-party scripts on authenticated pages, all untrusted text rendered as text ([ADR 0011](../adr/0011-browser-authentication.md)) | P W01, W02 |
| Shared computer left signed in | Session persistence by default (ends when the tab closes); "keep me signed in" is opt-in; idle sign-out for staff | P W02 |
| Credential stuffing, bot sign-ups | Firebase protections, rate limits at the proxy on sign-up per IP range, email verification before staff roles | P W02 |
| Staff account takeover | Authenticator-app MFA for every staff role, enforced by the API from the token's second-factor claim | P W02, W08 |
| Client forges its network address through a forwarding header | The API trusts the header only from the proxy's exact address, and the proxy overwrites it. Uvicorn's default trusts loopback only ([ADR 0010](../adr/0010-same-origin-api-routing.md)) | E (default), P W01, W10 |
| Lost access to all sessions | "Sign out everywhere" revokes refresh tokens | P W02 |

### Cross-user data leakage and broken access control

| Threat | Control | Status |
|---|---|---|
| A learner reads another learner's data (IDOR) | Every learner query filters by verified `owner_uid`; denials return "not found", not "forbidden" | E, tested in load runs [M] |
| A teacher reads a student outside their cohort | One policy function with membership and consent checks, aggregates only; row-level security behind it; default deny; audit on every allowed cross-user read ([ADR 0013](../adr/0013-server-side-roles-and-cohort-authorisation.md)) | P W08 |
| Privilege escalation by editing client state | Roles only from PostgreSQL; client-side role hints are cosmetic | P W02 |
| Small-group re-identification in teacher aggregates | Minimum group of 10 for aggregates, including by subtraction; no per-student view | P W08 |
| Cached private responses | `Cache-Control: no-store` on every API response; learner data never rendered on the Node server | E (API), P W01 (web) |
| Insider access by administrators | No product path to learner content until a second administrator can approve one; database access logged | P W08 |

### Web application attacks

| Threat | Control | Status |
|---|---|---|
| XSS through model output, textbook text, student text, notes | Render as text only; Markdown subset parsed to safe elements; KaTeX with `trust: false` and macro limits; CSP and Trusted Types | P W01 |
| CSRF | No cookie credentials; every API call needs a bearer header ([ADR 0011](../adr/0011-browser-authentication.md)) | P W02 |
| Clickjacking | `frame-ancestors 'none'`, `X-Frame-Options: DENY` | P W01 |
| Malicious PDF in the reader | pdf.js in a worker with scripting disabled; served PDFs carry `Content-Security-Policy: sandbox` (exists on the PDF route) | E (API), P W03 |
| Open redirects after sign-in | Allowlist of internal paths only | P W02 |
| Dependency compromise | Lockfiles, pinned CI actions, OSV checks, review of new dependencies, no install scripts in CI for the web unless allowlisted | E (backend and mobile), P W01 (web) |

### Prompt injection and AI misuse

| Threat | Control | Status |
|---|---|---|
| Instructions hidden in textbook text or OCR | Passages framed as data; schema-constrained output; every displayed sentence verified against a cited passage | E |
| Instructions in student questions or uploads | Same, plus no tools and no code execution from model output | E |
| Earlier conversation steering later answers | Follow-ups carry evidence IDs only, never earlier prose | E |
| Jailbreak to produce harmful content for children | Input and output safety checks; off-book requests refused; general-guidance tier only after safeguarding review | P W04 **[review]** |
| Extraction of the evaluation set or system prompt | Evaluation sets not in the serving database; prompts contain no secrets | E (prompts), P W09 |
| Model cost abuse | Per-learner daily limits, admission control, spend ledger with hard caps | E (ledger, admission) |

### Untrusted files

| Threat | Control | Status |
|---|---|---|
| Malicious textbook PDF at ingestion | Integrity checks, script-bearing PDFs rejected (tested), processing in workers without network access | E (checks), P W02 (isolation) |
| Malicious or oversized image upload | Decode and re-encode server-side; strip metadata; dimension and pixel caps; type checked by decoding, not by extension; 7.1 MB body limit (exists) | Partial E, P W05 |
| Personal data in photos | Consent before upload; warning about faces and names; short retention; never used for training without separate consent | P W05 **[review]** |

### Abuse and denial of service

| Threat | Control | Status |
|---|---|---|
| Request floods | Proxy rate limits per IP and per account; body size and time limits (exist in API) | Partial E, P W10 |
| Expensive AI requests | Admission queue (2 active, 18 queued, 6 s wait per process), turn timeouts, per-learner limits | E |
| Slow-loris on streams | Proxy idle timeouts; server-side cancellation on disconnect | P W04, W10 |
| Account enumeration | Uniform responses on sign-in and reset (Firebase) | Verify in W02 |

### Secrets and infrastructure

| Threat | Control | Status |
|---|---|---|
| Secrets in Git | Keys only in environment or secret files; `.env` ignored; tests use fakes. **GitHub secret scanning and push protection are disabled on this public repository** (owner setting) | Partial; owner action |
| Secrets in the browser | No API or provider key in the web bundle; a CI check scans the built bundle for key patterns | P W01 |
| Secrets in logs | Logs contain allowlisted fields only (request ID, method, route template, status, duration) | E |
| Unprotected branches | `dev` and `main` have no branch protection; no reviews have been required | Owner action |

### Provider data handling

| Threat | Control | Status |
|---|---|---|
| Student text or book text retained or used for training by a provider | Hosted providers off by default; any approval records the provider's retention and training terms; `store: false` on the existing OpenAI path; book text only where a `third_party_ai` grant names the processor | E (off, terms), P per approval **[review]** |
| Transfer of children's data abroad | Hosting region and provider decisions consider data residency **[review]** | Owner decision |

## Child-appropriate interactions

- The AI Teacher talks only about learning. It does not role-play, give personal advice, or ask for personal information.
- Off-topic and unsafe inputs get a short, kind response and, for signs of risk to the child, information about trusted adults and help services in Bangladesh. Whether and how Adhyay escalates a disclosure is a safeguarding policy decision **[review]**.
- No public profiles, leaderboards with names, messaging between students, or advertising.
- No engagement mechanics that punish absence (streak loss alarms, countdowns).
- Feedback reports from students on answers are read by people within a stated time.

## Data minimisation

- Profile: display name (optional), class, version, language. No date of birth unless legal review requires it for consent; if required, store only "under or over the consent age".
- No device fingerprinting, no third-party analytics or advertising trackers. Product analytics, if any, are first-party, aggregate and opt-in for students **[review]**.
- Logs never contain questions, answers, notes, passages or tokens.

## Consent and guardians **[review]**

To be confirmed by qualified legal review for Bangladesh and for any other country where users are served:

- the age below which guardian consent is required, and how it is verified;
- whether schools can consent on behalf of students for school use, and for which data;
- the content of the privacy notice in Bangla and English, written for children;
- the lawful basis for each processing purpose in [05](05-DATA-ARCHITECTURE.md#data-classification).

Engineering provides: consent records with policy version, scope and purpose; withdrawal that takes effect on the next request; guardian links; and a default of no processing beyond the student's own use until consent is recorded.

## Retention, export and deletion

As in [05](05-DATA-ARCHITECTURE.md#deletion-and-export). Retention periods for audit logs, consent records and operational logs are **[review]** items with engineering defaults proposed in W10.

## Content licensing

Rights are enforced per exact file and per use, on a recorded grant or on the learner-copy basis that the code gives official books and learners' own files ([14](14-CONTENT-PERMISSIONS-AND-REVIEW.md#what-the-code-allows-today)). Access to a textbook does not establish permission to redistribute it, to display it on another platform, to send it to an AI provider, or to build a commercial question bank from it.

## Verification

| Control area | Test | Phase |
|---|---|---|
| Learner isolation | Existing cross-account tests plus the load harness denials | E, extended W08 |
| Role and consent matrix | Generated allow and deny tests for every role, action and consent state; conversations denied in all of them | W08 |
| Web headers | Automated header and CSP checks; CSP violation reports fail Playwright runs | W01 |
| XSS | Fuzzed rendering tests with injected HTML, scripts and KaTeX macros in every text channel | W01, W04 |
| Prompt injection | Adversarial evaluation slice, zero unsafe displayed outputs ([13](13-TESTING-AND-AI-EVALUATION.md)) | W04, W09 |
| Dynamic scanning | DAST against staging (the repository already configures StackHawk in `stackhawk.yml`) | W10 |
| Independent review | External security review and penetration test before production | W11 |
