# ADR 0011: Browser authentication with Firebase ID tokens in the Authorization header

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Revised on 24 December 2026 after the independent audit. Needs a person's acceptance and the owner's agreement.
- Context: [threat model](../web-v3/11-SECURITY-PRIVACY-THREAT-MODEL.md), `services/api/identity.py`, `services/api/firebase_identity.py`.

## Context

The API verifies a Firebase ID token from the `Authorization: Bearer` header on every operation, checks revocation and rejects tokens with inconsistent times. The web needs sign-in on personal phones and on shared school or family computers, and staff roles need stronger protection than students.

## Decision

1. The web uses the **Firebase Web SDK** for sign-in and sends the current ID token in the `Authorization` header on every API call. The API's verification is unchanged for students.
2. **No authentication cookies** in 3.0. Without ambient credentials there is no CSRF exposure on the API.
3. **Persistence follows the device:** a "Keep me signed in on this device" choice, off by default. Off means session persistence: it lasts for the current tab only, so closing the tab signs the student out and a second tab needs its own sign-in. The interface says so. Students on shared computers are told why.
4. **Staff accounts** (teacher, school admin, reviewer, platform admin) must sign in with a second factor from an authenticator app (TOTP) before a role is usable. The **server** enforces this. The API keeps only the user ID from a token today; it will also read the token's `firebase.sign_in_second_factor` claim, and the role check refuses every staff role when the claim is missing, however the account is set up in the console. SMS is not accepted as the second factor for platform administrators. Hardware keys are not offered: Firebase supports SMS and TOTP. TOTP needs the project to be upgraded to Firebase Authentication with Identity Platform, which is an owner decision before W02.
5. **Firebase App Check is left out of 3.0.** On the web it proves the client through reCAPTCHA, a third-party script, which contradicts the rule below against third-party scripts. It would also need new server work, because the API does not check App Check tokens. Sign-up and sign-in abuse is limited by rate limits at the proxy, Firebase's own limits and email verification. If abuse is measured in the pilot, App Check can return on the sign-in and sign-up pages only, with its own policy and server-side verification.
6. Sign-out revokes nothing on the server by default; "sign out everywhere" calls a new API operation that revokes refresh tokens through the Admin SDK. It takes effect on the next request, because of decision 8.
7. Long-lived tokens never appear in URLs, logs or local storage written by Adhyay's own code. The Firebase SDK's own storage (IndexedDB) is accepted and covered by the XSS controls below.
8. **Revocation is checked on every request, and its cost is measured first.** `firebase_identity.py` calls `verify_id_token(..., check_revoked=True)`. Firebase documents this as an extra network round trip. It therefore sits inside every latency budget and makes Firebase a dependency of every request. All recorded load runs used the emulator or a fake, so the real cost is unknown. W02 measures it from the chosen region before anything else is tuned:
   - if the added p95 is 50 ms or less, nothing changes;
   - if it is more, a positive result may be cached in process memory for at most 60 seconds, per token. A revoked session can then live up to 60 seconds longer. Requests that use a staff role, delete an account or sign out everywhere always check afresh;
   - when Firebase cannot be reached, the API refuses the request (503), as today. It never falls back to skipping the check.

## Why not session cookies

Firebase session cookies (minted by the backend, `HttpOnly`, `Secure`, `SameSite=Lax`) hide the credential from page scripts. That is a real advantage against XSS. They also require CSRF defences on every state-changing call, a cookie-to-token exchange on the server, and changes to every API operation. With the API kept as the single authority and the frontend kept free of server-side learner data, bearer tokens plus strict XSS controls are the smaller and safer change. Revisit if server rendering of private data becomes necessary.

## XSS controls that this decision depends on

- A strict Content-Security-Policy based on **hashes**: `script-src 'self'` plus the SHA-256 of each inline script in the page, no `unsafe-inline`, no `unsafe-eval`, `object-src 'none'`, `base-uri 'none'`, `connect-src 'self'` plus the Firebase endpoints, `frame-ancestors 'none'`. A step after the build reads each generated page and writes its policy; the proxy sends it as a header.
- Trusted Types enforced where the browser supports them.
- Model output, textbook text and student text are rendered as text, never as HTML. Maths is rendered by KaTeX from a validated subset, not from raw model HTML.
- No third-party scripts on any page.

### Why hashes and not nonces

A nonce must be new for every response, so Next.js has to render every page on request: static pages, incremental regeneration and default CDN caching stop working. [ADR 0009](0009-web-frontend-nextjs.md) depends on pre-rendered pages. Every page in this design, including the signed-in shell, is the same for all users, so its inline scripts are known at build time and can be hashed.

This was tried on an empty Next.js 16.5.3 build in Chromium [M]. With `script-src 'self'` alone the browser blocked seven inline scripts and the page never became interactive. With the hashes added it started normally with no violations, and also with Trusted Types required. The try covered one page and one browser. Client-side navigation, language routes and Firefox and Safari are W01's job (AC-W01-6). Next.js also offers build-time integrity attributes, but marks them experimental, and they do not cover inline scripts, so the design does not rely on them.

If a later page has to be rendered per request, that route alone may use a nonce. If hashes cannot be made to work without `unsafe-inline`, the fallback in ADR 0009 applies.

Google sign-in, if the owner chooses it, opens a popup and needs extra origins in the policy. That is a reason to prefer email or phone sign-in first.

## Consequences

- Private pages render on the client. Acceptable: they are behind sign-in and not indexed.
- Token refresh must be handled before long tutor streams; the client refreshes when a token has less than five minutes left.

## Verification

- A W02 test signs in on the Auth Emulator, calls a learner operation and asserts that no `Set-Cookie` with a credential is issued.
- A W02 test signs in a staff account without a second factor and is refused every staff operation; the same token still works for the person's own learner data.
- The added latency of the revocation check is measured and recorded before W02 closes.
- CSP is checked by an automated header test and by a Playwright test that fails on any CSP violation report.
