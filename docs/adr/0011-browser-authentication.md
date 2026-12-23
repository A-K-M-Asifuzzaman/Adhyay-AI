# ADR 0011: Browser authentication with Firebase ID tokens in the Authorization header

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Awaits the independent architecture review.
- Context: [threat model](../web-v3/11-SECURITY-PRIVACY-THREAT-MODEL.md), `services/api/identity.py`, `services/api/firebase_identity.py`.

## Context

The API verifies a Firebase ID token from the `Authorization: Bearer` header on every operation, checks revocation and rejects tokens with inconsistent times. The web needs sign-in on personal phones and on shared school or family computers, and staff roles need stronger protection than students.

## Decision

1. The web uses the **Firebase Web SDK** for sign-in and sends the current ID token in the `Authorization` header on every API call. The API's verification is unchanged.
2. **No authentication cookies** in 3.0. Without ambient credentials there is no CSRF exposure on the API.
3. **Persistence follows the device:** a "Keep me signed in on this device" choice, off by default. Off means session persistence, which ends when the browser closes. Students on shared computers are told why.
4. **Staff accounts** (teacher, school admin, reviewer, platform admin) require multi-factor authentication before a role is usable. Platform administrators use hardware-key or app-based second factors only.
5. **Firebase App Check** is enabled for the web app in production to make scripted abuse of sign-up and sign-in harder. It is not treated as authentication.
6. Sign-out revokes nothing on the server by default; "sign out everywhere" calls a new API operation that revokes refresh tokens through the Admin SDK.
7. Long-lived tokens never appear in URLs, logs or local storage written by Adhyay's own code. The Firebase SDK's own storage (IndexedDB) is accepted and covered by the XSS controls below.

## Why not session cookies

Firebase session cookies (minted by the backend, `HttpOnly`, `Secure`, `SameSite=Lax`) hide the credential from page scripts. That is a real advantage against XSS. They also require CSRF defences on every state-changing call, a cookie-to-token exchange on the server, and changes to every API operation. With the API kept as the single authority and the frontend kept free of server-side learner data, bearer tokens plus strict XSS controls are the smaller and safer change. Revisit if server rendering of private data becomes necessary.

## XSS controls that this decision depends on

- A strict Content-Security-Policy with nonces, no `unsafe-inline` scripts, `connect-src 'self'` plus the Firebase endpoints, `frame-ancestors 'none'`.
- Trusted Types enforced where the browser supports them.
- Model output, textbook text and student text are rendered as text, never as HTML. Maths is rendered by KaTeX from a validated subset, not from raw model HTML.
- No third-party scripts on authenticated pages.

## Consequences

- Private pages render on the client. Acceptable: they are behind sign-in and not indexed.
- Token refresh must be handled before long tutor streams; the client refreshes when a token has less than five minutes left.

## Verification

- A W02 test signs in on the Auth Emulator, calls a learner operation and asserts that no `Set-Cookie` with a credential is issued.
- CSP is checked by an automated header test and by a Playwright test that fails on any CSP violation report.
