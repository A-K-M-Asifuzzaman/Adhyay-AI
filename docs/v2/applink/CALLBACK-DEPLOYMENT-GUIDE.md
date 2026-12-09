# Callback deployment guide (prepared, **not deployed**)

AppLink must reach three callbacks over HTTPS with a valid certificate chain:
- `/applink/<token>/sms/receive`
- `/applink/<token>/sms/report`
- `/applink/<token>/ussd/receive`

The same server makes the outbound `/sms/send` and `/ussd/send` calls, from the static IP registered in the portal. **No public deployment has been made. That needs the owner's approval.**

## What is exposed and what is not

| Exposed (edge → API on 127.0.0.1:8100) | Never exposed |
|---|---|
| The three callback paths, only with the 24–128-character token segment | PostgreSQL (local socket only) |
| | Firebase Auth Emulator (not used in this deployment) |
| | The RC3 instructor demo (`~/Adhyay-AI-Instructor-Demo`, ports 8016/9199) |
| | `/v1/*` app API and `/docs` (keep them private unless the owner decides to publish the app API separately) |
| | Any secret or `.env` file |

The edge configurations in `deploy/applink/` return **404 for every other path**:
- `Caddyfile`: automatic certificates; for a server with a public IP;
- `cloudflared.yml`: a named tunnel, with no open inbound port.

## Defences

These follow AppLink's contract, because AppLink signs nothing:
1. **Path token**, compared in constant time. Without a configured token the routes do not exist (404).
2. **`applicationId` check** on MO SMS and USSD payloads. Other applications' payloads are acknowledged and dropped.
3. **Source-IP restriction** at the edge (Caddy `remote_ip`, or a Cloudflare rule) once support gives the egress ranges. The app also checks `ADHYAY_APPLINK_ALLOWED_IPS` when directly exposed. Behind a tunnel every request looks local, so enforce the restriction at the edge.
4. **Request-body limit of 16 KB**, plus schema validation. Malformed payloads are acknowledged and discarded (the contract asks for S1000, not an error).
5. **Duplicates:** deduplicated on `requestId` (MO, USSD). Delivery reports only update messages Adhyay actually sent.
6. **Abuse limits:** 30 MO per number per hour; outbound SMS capped per 24 hours (`ADHYAY_APPLINK_DAILY_MT_LIMIT`); 5 wrong `LINK` attempts per number per hour.
7. **Logs:** status codes and request ids only. No message bodies, no passwords. Phone numbers appear masked (last 3 digits).

## Steps (once approved)

1. **Server:** a small Linux VPS with a static IP, Python 3.12, PostgreSQL 16, and Caddy or cloudflared.
2. **Code and database:**
   - check out this branch to `/opt/adhyay`;
   - create the virtualenv and `uv sync`;
   - `alembic upgrade head`;
   - `python -m services.api.seed_demo`;
   - `python -m services.ingestion.demo_books --database-url … --blob-dir /var/lib/adhyay/blobs` (self-authored books and the question bank).
3. **Environment:** copy `deploy/applink/applink.env.example` to `/etc/adhyay/applink.env`, set mode 600 and fill in the values. Keep `ADHYAY_APPLINK_SEND=off` at first.
4. **Service:** install `deploy/applink/adhyay-connect.service`, then `systemctl enable --now adhyay-connect`.
5. **Edge:** put the real hostname into the Caddyfile or `cloudflared.yml` and start the edge.
6. **Check from outside:**
   - `curl -X POST https://<host>/applink/<token>/sms/receive -d '{}' -H 'Content-Type: application/json'` should return `{"statusCode":"S1000",...}`;
   - any other path should return 404.
7. **Portal:** register the three URLs and the server IP (see the [provisioning guide](PROVISIONING-GUIDE.md)).

## Local development

Callbacks cannot reach `localhost`. Do **not** use a quick `cloudflared tunnel --url …`: it forwards every path, so the whole API would be public. Even for a short test, use a named tunnel with `deploy/applink/cloudflared.yml`, which routes only the callback paths. Remove the test URL from the portal afterwards.
