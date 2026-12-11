"""Callback-only edge for Adhyay Connect: the full API in process, but ONLY the three AppLink
callback paths are reachable. Everything else (app API, docs, health) answers 404 before it
reaches the application. Use this behind a public tunnel; never expose the plain API.

    ADHYAY_...=... uvicorn scripts.applink_edge:app --host 127.0.0.1 --port 8200
"""

import re

from services.api.app import create_app

ALLOWED = re.compile(
    r"^/applink/[A-Za-z0-9_-]{24,128}/(?:sms/receive|sms/report|ussd/receive|subscription/notify)$"
)
inner = create_app()


async def app(scope, receive, send):
    if scope["type"] == "lifespan":
        return await inner(scope, receive, send)
    if scope["type"] == "http" and scope["method"] == "POST" and ALLOWED.match(scope["path"]):
        return await inner(scope, receive, send)
    await send({"type": "http.response.start", "status": 404,
                "headers": [(b"content-type", b"text/plain")]})  # fmt: skip
    await send({"type": "http.response.body", "body": b"Not found"})
