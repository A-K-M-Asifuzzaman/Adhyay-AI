"""HTTP plumbing shared by every route module: dependencies, idempotent writes, per-owner
serialization. Domain modules import these; none imports another domain for them."""

import hashlib
from typing import Annotated

from fastapi import Depends, Header
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.orm import Session

from services.api.db import get_db
from services.api.identity import Principal, current_principal
from services.api.responses import ApiError
from services.api.schemas import ErrorCode

DB = Annotated[Session, Depends(get_db, scope="function")]
User = Annotated[Principal, Depends(current_principal)]
Key = Annotated[
    str,
    Header(alias="Idempotency-Key", min_length=8, max_length=128, pattern=r"^[A-Za-z0-9_.:-]+$"),
]


def missing():
    """Not found, and also another learner's object: the two are indistinguishable."""
    raise ApiError(404, ErrorCode.not_found, "Source not found in this scope.")


def fingerprint(body) -> str:
    return hashlib.sha256(body.model_dump_json().encode()).hexdigest()


def owner_lock(db, uid):
    # One bounded lock per owner serializes quota checks and idempotency across workers.
    lock = int.from_bytes(hashlib.sha256(uid.encode()).digest()[:8], "big", signed=True)
    db.execute(text("SELECT pg_advisory_xact_lock(:key)"), {"key": lock})


def replay(row, fp, code):
    """The saved response for a repeated idempotency key; 409 if the body changed."""
    if row.fingerprint != fp:
        raise ApiError(409, ErrorCode.conflict, "Idempotency key reused with different input.")
    return JSONResponse(row.response, code, headers={"X-Request-ID": row.response["request_id"]})
