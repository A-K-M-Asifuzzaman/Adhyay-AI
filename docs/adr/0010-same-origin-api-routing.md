# ADR 0010: Serve the web app and the API from one origin

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Revised on 24 December 2026 after the independent audit. Needs a person's acceptance and the owner's agreement.
- Context: [W00 baseline evidence](../web-v3/evidence/W00-BASELINE.md#web-feasibility-probes).

## Context

The API has no CORS middleware (`services/api/app.py`). A browser page on another origin cannot call it. The API also streams tutor events, which must not be buffered by anything in between.

Other clients already use the API at its own paths, and they must keep working. The Flutter app calls `/v1/...` and `/health`, and attaches the learner's token only to paths that start with `/v1/`. The SMS and USSD provider calls `/applink/{token}/...`. An earlier draft of this record sent everything except `/api/` to Next.js, which would have broken all of them.

## Decision

1. The browser reaches everything through **one origin**. A reverse proxy routes by path:

   | Path | Goes to | Used by |
   |---|---|---|
   | `/api/` | FastAPI, with the prefix stripped | The web app |
   | `/v1/`, `/health` | FastAPI, unchanged | The Flutter app and monitoring |
   | `/applink/` | FastAPI, unchanged; only when the SMS channel is switched on | The SMS and USSD provider |
   | Everything else | Next.js | Browsers |

   The web app may not define pages at `/v1`, `/health` or `/applink`. Its routes start with a language (`/bn`, `/en`), so nothing collides today, and a W01 test keeps it so.

2. The proxy disables response buffering for `text/event-stream`, sets read timeouts longer than the longest tutor turn (45 s plus margin) and enforces the same body limits as the API.
3. In development, Next.js `rewrites` forward `/api/` to the local API. This is a development convenience only; production does not route API traffic through Node.
4. CORS stays disabled on the API. The Flutter app is not a browser and does not need it.
5. **Client addresses.** The API believes a forwarding header only from the proxy. See below.

## Which client address the API trusts

Uvicorn reads `X-Forwarded-For` by default, and by default accepts it only from `127.0.0.1` (its `proxy_headers` and `forwarded_allow_ips` settings). The address it settles on is what the SMS callback allowlist and the Firebase emulator's loopback check compare. Three set-ups follow from that:

| Set-up | Default behaviour | Required setting |
|---|---|---|
| Proxy on the same host, over loopback | The header is trusted. If the proxy passes on a header sent by the client, the client chooses its own address | The proxy replaces the header with the address it saw |
| Proxy in another container | The header is ignored, so every request seems to come from the proxy and the SMS allowlist rejects its provider | `FORWARDED_ALLOW_IPS` set to the proxy's exact address |
| Any | `FORWARDED_ALLOW_IPS=*` lets any client that reaches the API forge its address | Never used; production start-up refuses it |

The API port is reachable only from the proxy. The Firebase emulator setting is refused in production, so the loopback check is never the only defence there.

## Alternatives considered

| Option | Why not |
|---|---|
| Enable CORS on FastAPI for the web origin | Works, but adds a preflight round trip to most requests (bearer header), and a misconfigured allowlist is a common vulnerability. Same-origin needs no allowlist at all |
| Proxy the API through Next.js route handlers | An extra hop through Node for every request and every stream, plus the risk of buffering SSE. Gives the Node server access to learner tokens and data, which [ADR 0009](0009-web-frontend-nextjs.md) avoids |
| API on a subdomain with cookies | Requires CORS or cookie scoping and CSRF defences; no gain |

## Consequences

- One TLS certificate and one Content-Security-Policy `connect-src 'self'` covers the API.
- The proxy becomes part of the request path for streams and must be tested for buffering ([13](../web-v3/13-TESTING-AND-AI-EVALUATION.md)).
- The Flutter app needs no change. Moving the API to a host of its own later is still possible, because its paths are not rewritten for the app.

## Verification

- An end-to-end test reads the first tutor event before the turn completes once [ADR 0012](0012-progressive-verified-tutor-streaming.md) lands, through the production proxy configuration.
- A test confirms that a cross-origin request to the API receives no CORS headers.
- Through the production proxy configuration: `GET /health`, one signed-in `/v1/` request made the way the app makes it, and an SMS callback from an allowed address all reach FastAPI.
- A request that brings its own `X-Forwarded-For` does not change the address the API records, and start-up fails in production when `FORWARDED_ALLOW_IPS` is `*`.
