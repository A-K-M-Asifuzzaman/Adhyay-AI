"""Bearer-token seam. Firebase Admin verifies identity; unconfigured requests fail closed."""

from collections.abc import Callable
from dataclasses import dataclass

from fastapi import Request

from services.api.responses import ApiError
from services.api.schemas import ErrorCode


@dataclass(frozen=True)
class Principal:
    uid: str


class InvalidToken(Exception):
    """Raised by a verifier for any rejected token. Never carries the token itself."""


TokenVerifier = Callable[[str], Principal]


def current_principal(request: Request) -> Principal:
    scheme, _, token = request.headers.get("authorization", "").partition(" ")
    if (
        scheme.lower() != "bearer"
        or not token
        or len(token) > 16384
        or any(c.isspace() for c in token)
    ):
        raise ApiError(401, ErrorCode.unauthenticated, "Sign in to continue.")
    verifier: TokenVerifier | None = request.app.state.verifier
    if verifier is None:
        raise ApiError(
            503, ErrorCode.dependency_unavailable, "Identity verification is not configured."
        )
    try:
        principal = verifier(token)
        request.state.uid = principal.uid  # content_policy: whose library this request uses
        return principal
    except InvalidToken:
        raise ApiError(401, ErrorCode.unauthenticated, "Sign in to continue.") from None
