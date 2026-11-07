"""Durable demo turns, exact verification, bounded provider calls and side-effect-free SSE replay."""

import asyncio
import hashlib
import json
from datetime import datetime, timedelta, timezone
from typing import Annotated
from uuid import uuid4

from fastapi import Header, Request
from fastapi.responses import JSONResponse, StreamingResponse
from starlette.concurrency import run_in_threadpool
from sqlalchemy import func, select, text

from services.api.grounding import verify_answer
from services.api.reader import DB, User, evidence, missing, validate_scope
from services.api.responses import ApiError, envelope
from services.api.schemas import ErrorCode, Id, SessionCreate, StreamEvent, TurnCreate, Usage
from services.api.sources import TutorSessionRow, TutorTurnRow, checked_pdf
from pydantic import TypeAdapter

Key = Annotated[
    str,
    Header(alias="Idempotency-Key", min_length=8, max_length=128, pattern=r"^[A-Za-z0-9_.:-]+$"),
]
MAX_TURNS_PER_MINUTE = 30
MAX_SESSIONS_PER_DAY = 100
PROVIDER_TIMEOUT_SECONDS = 2.0
EVENT = TypeAdapter(StreamEvent)


def fingerprint(body) -> str:
    return hashlib.sha256(body.model_dump_json().encode()).hexdigest()


def owner_lock(db, uid):
    # One bounded lock per owner serializes quota checks and idempotency across workers.
    lock = int.from_bytes(hashlib.sha256(uid.encode()).digest()[:8], "big", signed=True)
    db.execute(text("SELECT pg_advisory_xact_lock(:key)"), {"key": lock})


def replay(row, fp, code):
    if row.fingerprint != fp:
        raise ApiError(409, ErrorCode.conflict, "Idempotency key reused with different input.")
    return JSONResponse(row.response, code, headers={"X-Request-ID": row.response["request_id"]})


def event_data(answer, turn_id):
    """One canonical finite transcript for acceptance and durable replay validation."""
    return [
        ("start", {"turn_id": turn_id}),
        ("status", {"stage": "retrieving"}),
        ("status", {"stage": "verifying"}),
        *[("citation", c.model_dump(mode="json")) for c in answer.citations],
        ("status", {"stage": "answering"}),
        ("delta", {"text": answer.text}),
        ("complete", answer.model_dump(mode="json")),
    ]


def create_session(request: Request, user: User, db: DB, body: SessionCreate, idempotency_key: Key):
    if body.mode != "explain":
        raise ApiError(503, ErrorCode.capability_disabled, "This tutor mode is not available.")
    owner_lock(db, user.uid)
    fp = fingerprint(body)
    previous = db.scalar(
        select(TutorSessionRow).where(
            TutorSessionRow.owner_uid == user.uid,
            TutorSessionRow.idempotency_key == idempotency_key,
        )
    )
    if previous:
        return replay(previous, fp, 201)
    r, scope = validate_scope(db, body.scope)
    checked_pdf(r)
    day = datetime.now(timezone.utc) - timedelta(days=1)
    count = db.scalar(
        select(func.count())
        .select_from(TutorSessionRow)
        .where(TutorSessionRow.owner_uid == user.uid, TutorSessionRow.created_at >= day)
    )
    if count >= MAX_SESSIONS_PER_DAY:
        raise ApiError(429, ErrorCode.quota_exceeded, "Demo session limit reached.")
    sid = str(uuid4())
    result = envelope(request, {"id": sid, "scope": scope.model_dump(), "mode": body.mode})
    db.add(
        TutorSessionRow(
            id=sid,
            owner_uid=user.uid,
            revision_id=r.id,
            scope=scope.model_dump(),
            mode=body.mode,
            idempotency_key=idempotency_key,
            fingerprint=fp,
            response=result,
        )
    )
    db.flush()
    return result


async def create_turn(
    request: Request, user: User, db: DB, session_id: Id, body: TurnCreate, idempotency_key: Key
):
    # Waiting on another request's transaction must not block this worker's event loop.
    await run_in_threadpool(owner_lock, db, user.uid)
    session = db.scalar(
        select(TutorSessionRow).where(
            TutorSessionRow.id == session_id, TutorSessionRow.owner_uid == user.uid
        )
    )
    if session is None:
        missing()
    fp = fingerprint(body)
    previous = db.scalar(
        select(TutorTurnRow).where(
            TutorTurnRow.session_id == session.id, TutorTurnRow.idempotency_key == idempotency_key
        )
    )
    if previous:
        return replay(previous, fp, 202)
    if body.allow_broader_scope:
        raise ApiError(503, ErrorCode.capability_disabled, "Broader-scope tutoring is unavailable.")
    minute = datetime.now(timezone.utc) - timedelta(minutes=1)
    count = db.scalar(
        select(func.count())
        .select_from(TutorTurnRow)
        .join(TutorSessionRow)
        .where(TutorSessionRow.owner_uid == user.uid, TutorTurnRow.created_at >= minute)
    )
    if count >= MAX_TURNS_PER_MINUTE:
        raise ApiError(429, ErrorCode.quota_exceeded, "Demo tutor rate limit reached.")
    from services.api.schemas import Scope

    r, scope = validate_scope(db, Scope.model_validate(session.scope))
    records = evidence(db, r, scope.chapter_ids)
    retrieved = request.app.state.retriever.retrieve(body.question, records)
    # Provider text is never streamed before verification. Cancellation propagates and rolls back.
    try:
        async with asyncio.timeout(PROVIDER_TIMEOUT_SECONDS):
            candidate = await request.app.state.tutor_provider.generate(
                body.question, body.language, retrieved
            )
        answer = verify_answer(candidate, retrieved, scope)
    except TimeoutError:
        raise ApiError(504, ErrorCode.timeout, "Tutor timed out; retry safely.") from None
    except ApiError:
        raise
    except Exception:
        raise ApiError(
            503, ErrorCode.dependency_unavailable, "Tutor evidence could not be verified."
        ) from None
    if await request.is_disconnected():
        raise ApiError(
            503, ErrorCode.dependency_unavailable, "Request disconnected before completion."
        )
    usage = Usage(provider="deterministic_demo")
    answer = answer.model_copy(update={"usage": usage})
    tid = str(uuid4())
    result = envelope(
        request,
        dict(
            id=tid,
            session_id=session.id,
            state="completed",
            events_path=f"/v1/tutor/turns/{tid}/events",
        ),
    )
    events = []

    def event(name, data):
        payload = dict(
            status="mock",
            contract_version=result["contract_version"],
            request_id=request.state.request_id,
            sequence=len(events) + 1,
            turn_id=tid,
            event=name,
            data=data,
        )
        events.append(EVENT.validate_python(payload).model_dump(mode="json"))

    for name, data in event_data(answer, tid):
        event(name, data)
    db.add(
        TutorTurnRow(
            id=tid,
            session_id=session.id,
            idempotency_key=idempotency_key,
            fingerprint=fp,
            response=result,
            events=events,
            usage=usage.model_dump(),
        )
    )
    db.flush()
    return result


def read_events(
    request: Request,
    user: User,
    db: DB,
    turn_id: Id,
    last_event_id: Annotated[int, Header(alias="Last-Event-ID", ge=0)] = 0,
):
    row = db.scalar(
        select(TutorTurnRow)
        .join(TutorSessionRow)
        .where(TutorTurnRow.id == turn_id, TutorSessionRow.owner_uid == user.uid)
    )
    if row is None:
        missing()
    if last_event_id > len(row.events):
        raise ApiError(409, ErrorCode.conflict, "Stream cursor exceeds the final event.")
    # Revalidate approved sources on replay; a revoked revision never emits stale verified evidence.
    session = db.get(TutorSessionRow, row.session_id)
    from services.api.schemas import Answer, Scope

    r, scope = validate_scope(db, Scope.model_validate(session.scope))
    records = evidence(db, r, scope.chapter_ids)
    try:
        values = [EVENT.validate_python(e).model_dump(mode="json") for e in row.events]
        if (
            not values
            or values[0]["event"] != "start"
            or values[-1]["event"] != "complete"
            or any(
                e["sequence"] != i + 1
                or e["status"] != "mock"
                or e["turn_id"] != turn_id
                or e["request_id"] != row.response["request_id"]
                for i, e in enumerate(values)
            )
            or any(e["event"] == "complete" for e in values[:-1])
        ):
            raise ValueError("Invalid persisted event log")
        answer = verify_answer(Answer.model_validate(values[-1]["data"]), records, scope)
        if [(e["event"], e["data"]) for e in values] != event_data(answer, turn_id):
            raise ValueError("Event transcript differs from verified answer")
    except (ValueError, KeyError, IndexError, TypeError):
        raise ApiError(
            503, ErrorCode.dependency_unavailable, "Saved evidence unavailable."
        ) from None
    pending = [e for e in values if e["sequence"] > last_event_id]

    async def stream():
        for e in pending:
            if await request.is_disconnected():
                break
            yield f"id: {e['sequence']}\nevent: {e['event']}\ndata: {json.dumps(e, ensure_ascii=False)}\n\n"

    return StreamingResponse(stream(), media_type="text/event-stream")


HANDLERS = dict(createSession=create_session, createTurn=create_turn, readTurnEvents=read_events)
