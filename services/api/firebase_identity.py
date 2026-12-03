"""Official Firebase Admin verification; unsigned identities are restricted to local emulation."""

import os
import time
from uuid import uuid4

import firebase_admin
from firebase_admin import auth
from firebase_admin.exceptions import FirebaseError
from google.auth.exceptions import GoogleAuthError

from services.api.identity import InvalidToken, Principal
from services.api.responses import ApiError
from services.api.schemas import ErrorCode
from services.api.settings import Settings


class FirebaseVerifier:
    def __init__(self, settings: Settings):
        self.settings = settings
        self._check_environment()
        self.app = firebase_admin.initialize_app(
            options={"projectId": settings.firebase_project_id, "httpTimeout": 5},
            name=f"adhyay-{uuid4()}",
        )

    def _check_environment(self):
        expected = self.settings.auth_emulator_host
        if os.environ.get("FIREBASE_AUTH_EMULATOR_HOST") != expected:
            raise ValueError("Firebase SDK environment differs from explicit auth configuration")

    def close(self):
        firebase_admin.delete_app(self.app)

    def __call__(self, token: str) -> Principal:
        # The SDK reads this process-global variable; fail closed if it changes after startup.
        try:
            self._check_environment()
        except ValueError:
            raise ApiError(503, ErrorCode.dependency_unavailable, "Identity unavailable.") from None
        # A Firebase ID token is a three-part JWT. Anything else is refused here, without the
        # SDK (which needs credentials before it even parses the token).
        if token.count(".") != 2:
            raise InvalidToken
        try:
            claims = auth.verify_id_token(token, app=self.app, check_revoked=True)
            # Firebase Admin skips time validation for unsigned emulator JWTs.
            # Require the same bounded identity lifetime in both environments.
            now = time.time()
            if any(type(claims.get(k)) is not int for k in ("exp", "iat", "auth_time")) or not (
                0 <= claims["auth_time"] <= claims["iat"] <= now < claims["exp"]
            ):
                raise InvalidToken
            return Principal(claims["uid"])
        except auth.CertificateFetchError:
            raise ApiError(503, ErrorCode.dependency_unavailable, "Identity unavailable.") from None
        except (
            auth.InvalidIdTokenError,
            auth.UserDisabledError,
            auth.UserNotFoundError,
            auth.RevokedIdTokenError,
            ValueError,
            KeyError,
            TypeError,
        ):
            raise InvalidToken from None
        except (FirebaseError, GoogleAuthError):
            # GoogleAuthError: no usable service credentials (DefaultCredentialsError) or the
            # identity service unreachable. Fail closed with a controlled error, never a 500.
            raise ApiError(503, ErrorCode.dependency_unavailable, "Identity unavailable.") from None
