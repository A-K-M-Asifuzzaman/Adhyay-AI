"""Callback-only edge for Adhyay Connect: the full API in process, but ONLY the three AppLink
callback paths are reachable. Everything else (app API, docs, health) answers 404 before it
reaches the application. Use this behind a public tunnel; never expose the plain API.

    ADHYAY_...=... uvicorn scripts.applink_edge:app --host 127.0.0.1 --port 8200
"""

import json
import logging
import re

from services.api.app import create_app

ALLOWED = re.compile(
    r"^/applink/[A-Za-z0-9_-]{24,128}/(?:sms/receive|sms/report|ussd/receive|subscription/notify)$"
)
inner = create_app()
log = logging.getLogger("adhyay.edge")
# Path segments that could be a callback token: logged as <token>, never as written.
SECRETISH = re.compile(r"[A-Za-z0-9_-]{16,}")


def shown(path: str) -> str:
    """A rejected request's path, safe to log: token-like segments redacted, length capped."""
    return SECRETISH.sub("<token>", path)[:200]


async def app(scope, receive, send):
    if scope["type"] == "lifespan":
        return await inner(scope, receive, send)
    if scope["type"] == "http" and scope["method"] == "POST" and ALLOWED.match(scope["path"]):
        return await inner(scope, receive, send)
    if scope["type"] == "http":
        # Rejected before the application, so the API's request log never sees it: record it
        # here, or a provider calling a wrong path or method is indistinguishable from silence.
        log.warning(json.dumps({"event": "edge_rejected", "method": scope["method"],
                                "path": shown(scope["path"]), "status": 404}))  # fmt: skip
    await send({"type": "http.response.start", "status": 404,
                "headers": [(b"content-type", b"text/plain")]})  # fmt: skip
    await send({"type": "http.response.body", "body": b"Not found"})
