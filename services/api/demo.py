"""Loopback-only development entrypoint with PUBLIC synthetic identities. Not production auth."""

from fastapi import Request
from fastapi.responses import JSONResponse

from services.api.app import create_app as live_app
from services.api.identity import InvalidToken, Principal
from services.api.responses import error_body
from services.api.schemas import ErrorCode
from services.api.settings import Settings


def demo_verifier(token: str) -> Principal:
    if token not in {"demo-student-a", "demo-student-b"}:
        raise InvalidToken
    return Principal(token)


def create_app():
    settings = Settings.from_env()
    if settings.env != "development" or not settings.demo_enabled:
        raise RuntimeError("Local demo entrypoint requires explicit development demo activation")
    app = live_app(settings, demo_verifier)

    @app.middleware("http")
    async def loopback_only(request: Request, call_next):
        if request.client is None or request.client.host not in {"127.0.0.1", "::1"}:
            # Do not trust forwarded headers or permit LAN access with public fixture identities.
            from uuid import uuid4

            body = error_body(str(uuid4()), 403, ErrorCode.forbidden, "Local demo only.")
            body["status"] = "mock"
            return JSONResponse(
                body,
                403,
                headers={
                    "Cache-Control": "no-store",
                    "X-Data-Status": "mock",
                    "X-Content-Type-Options": "nosniff",
                },
            )
        return await call_next(request)

    return app
