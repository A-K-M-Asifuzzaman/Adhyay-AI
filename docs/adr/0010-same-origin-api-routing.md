# ADR 0010: Serve the web app and the API from one origin

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Awaits the independent architecture review.
- Context: [W00 baseline evidence](../web-v3/evidence/W00-BASELINE.md#web-feasibility-probes).

## Context

The API has no CORS middleware (`services/api/app.py`). A browser page on another origin cannot call it. The API also streams tutor events, which must not be buffered by anything in between.

## Decision

1. The browser reaches everything through **one origin**. A reverse proxy routes by path:
   - `/api/` to FastAPI, with the prefix stripped, so the API keeps its `/v1/...` paths;
   - everything else to the Next.js server.
2. The proxy disables response buffering for `text/event-stream`, sets read timeouts longer than the longest tutor turn (45 s plus margin) and enforces the same body limits as the API.
3. In development, Next.js `rewrites` forward `/api/` to the local API. This is a development convenience only; production does not route API traffic through Node.
4. CORS stays disabled on the API. The Flutter app is not a browser and is unaffected.

## Alternatives considered

| Option | Why not |
|---|---|
| Enable CORS on FastAPI for the web origin | Works, but adds a preflight round trip to most requests (bearer header), and a misconfigured allowlist is a common vulnerability. Same-origin needs no allowlist at all |
| Proxy the API through Next.js route handlers | An extra hop through Node for every request and every stream, plus the risk of buffering SSE. Gives the Node server access to learner tokens and data, which [ADR 0009](0009-web-frontend-nextjs.md) avoids |
| API on a subdomain with cookies | Requires CORS or cookie scoping and CSRF defences; no gain |

## Consequences

- One TLS certificate and one Content-Security-Policy `connect-src 'self'` covers the API.
- The proxy becomes part of the request path for streams and must be tested for buffering ([13](../web-v3/13-TESTING-AND-AI-EVALUATION.md)).
- The API sees the proxy as the client address. The API must trust the proxy's forwarding header only from the proxy, and the Firebase emulator mode (loopback clients only) stays a development-only setting.

## Verification

- An end-to-end test reads the first tutor event before the turn completes once [ADR 0012](0012-progressive-verified-tutor-streaming.md) lands, through the production proxy configuration.
- A test confirms that a cross-origin request to the API receives no CORS headers.
