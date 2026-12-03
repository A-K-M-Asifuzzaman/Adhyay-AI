"""Durable demo turns, exact verification, bounded provider calls and side-effect-free SSE replay."""

import asyncio
import inspect
import json
from datetime import datetime, timedelta, timezone
from typing import Annotated
from uuid import uuid4

from fastapi import Header, Request
from fastapi.responses import StreamingResponse
from starlette.concurrency import run_in_threadpool
from sqlalchemy import func, select

from services.api.semantic_verifier import judge_claims
from services.api.grounding import (
    UncertainEvidence,
    extractive_answer,
    uncertain,
    uncertain_answer,
    verify_answer,
)
from services.api.openai_tutor import BudgetExceeded
from services.api.reader import evidence, validate_scope
from services.api.rights import (
    allowance_note,
    apply_display_terms,
    excerpt_allowance,
    display_terms,
    issued_note,
    keep_within,
    may_download_pdf,
    may_retrieve,
    may_send_to_ai,
)
from services.api.requests import DB, Key, User, fingerprint, missing, owner_lock, replay
from services.api.responses import ApiError, envelope
from services.api.schemas import ErrorCode, Id, SessionCreate, StreamEvent, TurnCreate, Usage
from services.api.sources import (
    IssuedCitationRow,
    RevisionRow,
    TutorSessionRow,
    TutorTurnRow,
    checked_pdf,
)
from pydantic import TypeAdapter

MAX_TURNS_PER_MINUTE = 30
MAX_SESSIONS_PER_DAY = 100
PROVIDER_TIMEOUT_SECONDS = 2.0
EVENT = TypeAdapter(StreamEvent)


def live_status(answer) -> str:
    """Only a real provider call is `live`; everything else stays labelled `mock`."""
    usage = answer.usage if hasattr(answer, "usage") else (answer or {}).get("usage")
    provider = usage.provider if hasattr(usage, "provider") else (usage or {}).get("provider")
    return "live" if provider == "openai" else "mock"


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
    # Checked before any replay too: a stored response never outlives the book's rights.
    r, scope = validate_scope(db, body.scope)
    if previous:
        return replay(previous, fp, 201)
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
    if request.app.state.tutor_provider is None:
        raise ApiError(
            503, ErrorCode.capability_disabled, "The AI Teacher is not enabled on this deployment."
        )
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
    from services.api.schemas import Scope

    # Checked before any replay too: a stored response never outlives the book's rights.
    r, scope = validate_scope(db, Scope.model_validate(session.scope))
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
    records = evidence(db, r, scope.chapter_ids)
    provider = request.app.state.tutor_provider
    retriever = request.app.state.retriever
    embedder = getattr(getattr(retriever, "index", None), "embedder", None)
    verifier = getattr(request.app.state, "claim_verifier", None)
    # Both the answering model and the embedder may send the book's text to a third party;
    # each needs a current grant naming it.
    processors = {
        getattr(x, "processor", "openai")
        for x in (provider, embedder, verifier)
        if getattr(x, "external", False)
    }

    def authorised(fresh: bool = False) -> bool:
        return may_retrieve(r, fresh=fresh) and all(
            may_send_to_ai(r, processor=name, fresh=fresh) for name in processors
        )

    if not authorised():
        # Fail closed before any processing: this source is not licensed for it.
        raise ApiError(403, ErrorCode.forbidden, "This book is not authorised for this use.")
    # Provider text is never streamed before verification. Cancellation propagates and rolls back.
    try:
        async with asyncio.timeout(getattr(provider, "timeout_seconds", PROVIDER_TIMEOUT_SECONDS)):
            retrieved = retriever.retrieve(body.question, records)
            if inspect.isawaitable(retrieved):
                retrieved = await retrieved
            # Generate only from evidence the OCR quality gate trusts; if nothing trusted
            # matched, say the page could not be read instead of answering from it.
            trusted = [e for e in retrieved if not uncertain(e)]
            if retrieved and not trusted:
                candidate = uncertain_answer(retrieved, body.language)
            else:
                candidate = await provider.generate(body.question, body.language, trusted)
            judgments = await judge_claims(verifier, candidate) if verifier else {}
        try:
            answer = verify_answer(candidate, retrieved, scope, judgments)
        except UncertainEvidence:
            answer = verify_answer(uncertain_answer(retrieved, body.language), retrieved, scope)
        except ValueError:
            # A generated explanation that cannot be verified is never shown (QA-01-R4): the
            # learner gets the retrieved textbook excerpts, or an abstention if there are none.
            if not any(c.support_status == "model_cited" for c in candidate.claims):
                raise
            answer = verify_answer(extractive_answer(trusted, body.language), retrieved, scope)
        accepted = sorted(
            d for d, j in judgments.items() if j is not None and j.verdict.value == "supported"
        )
    except TimeoutError:
        raise ApiError(504, ErrorCode.timeout, "Tutor timed out; retry safely.") from None
    except ApiError:
        raise
    except BudgetExceeded:
        raise ApiError(429, ErrorCode.quota_exceeded, "AI Teacher budget reached.") from None
    except Exception:
        raise ApiError(
            503, ErrorCode.dependency_unavailable, "Tutor evidence could not be verified."
        ) from None
    if await request.is_disconnected():
        raise ApiError(
            503, ErrorCode.dependency_unavailable, "Request disconnected before completion."
        )
    if not authorised(fresh=True):
        # Revoked or expired while this turn was being answered: nothing is stored or shown.
        raise ApiError(403, ErrorCode.forbidden, "This book is not authorised for this use.")
    usage = answer.usage or Usage(provider="deterministic_demo")
    answer = answer.model_copy(update={"usage": usage})
    shown = issuable(db, user.uid, r, answer)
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
            status=live_status(answer),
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
            # Digests of claims the semantic verifier accepted, for a replay without a new call.
            usage=usage.model_dump() | ({"semantic_verified": accepted} if accepted else {}),
        )
    )
    db.flush()
    # What this learner was given: the only citations they may open where just excerpts are
    # permitted, and the meter for their allowance.
    db.add_all(
        IssuedCitationRow(
            turn_id=tid,
            citation_id=c.id,
            owner_uid=user.uid,
            revision_id=r.id,
            quote_chars=len(c.quote),
        )
        for c in shown.citations
    )
    db.flush()
    return result


def language_of(r) -> str:
    return "bn" if r.medium == "bangla" else "en"


def issuable(db, uid: str, r, answer):
    """The answer as it may be shown to this learner now: the grant's per-answer limit, then,
    where only excerpts are permitted, what is left of their allowance for this file (quotes
    they already hold cost nothing)."""
    terms = display_terms(r)
    language = language_of(r)
    shown = apply_display_terms(answer, terms, language, pdf=may_download_pdf(r))
    allowance = excerpt_allowance(terms)
    if allowance is None:
        return shown
    since = datetime.now(timezone.utc) - timedelta(hours=allowance.hours)
    # Counted at the grant's own scope: one exact file (book and PDF checksum), across every
    # revision imported from it, so a re-imported revision never starts a fresh allowance.
    # Another file (another edition) has its own grant and its own allowance.
    held = dict(
        db.execute(
            select(IssuedCitationRow.citation_id, func.max(IssuedCitationRow.quote_chars))
            .join(RevisionRow, RevisionRow.id == IssuedCitationRow.revision_id)
            .where(
                IssuedCitationRow.owner_uid == uid,
                RevisionRow.book_id == r.book_id,
                RevisionRow.source_sha256 == r.source_sha256,
                IssuedCitationRow.issued_at >= since,
            )
            .group_by(IssuedCitationRow.citation_id)
        ).all()
    )
    remaining = max(0, allowance.chars - sum(held.values()))
    return keep_within(shown, remaining, language, allowance_note(language), free=set(held))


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
                or e["status"] != live_status(values[-1]["data"])
                or e["turn_id"] != turn_id
                or e["request_id"] != row.response["request_id"]
                for i, e in enumerate(values)
            )
            or any(e["event"] == "complete" for e in values[:-1])
        ):
            raise ValueError("Invalid persisted event log")
        accepted = (row.usage or {}).get("semantic_verified", [])
        answer = verify_answer(
            Answer.model_validate(values[-1]["data"]), records, scope, accepted=frozenset(accepted)
        )
        if [(e["event"], e["data"]) for e in values] != event_data(answer, turn_id):
            raise ValueError("Event transcript differs from verified answer")
    except (ValueError, KeyError, IndexError, TypeError):
        raise ApiError(
            503, ErrorCode.dependency_unavailable, "Saved evidence unavailable."
        ) from None
    # The stored answer is the full verified one; what is shown follows the display grant in
    # force now (excerpt limit, attribution), so a stricter grant also governs old answers.
    language = language_of(r)
    terms = display_terms(r)
    shown = apply_display_terms(answer, terms, language, pdf=may_download_pdf(r))
    if not terms.full_pages:
        # Only excerpts are permitted: a replay shows no more than was issued with the turn.
        issued = set(
            db.scalars(
                select(IssuedCitationRow.citation_id).where(IssuedCitationRow.turn_id == turn_id)
            )
        )
        shown = keep_within(shown, None, language, issued_note(language), only=issued)
    if shown != answer:
        head = {k: values[0][k] for k in ("status", "contract_version", "request_id", "turn_id")}
        values = [
            EVENT.validate_python(
                head | {"sequence": i + 1, "event": name, "data": data}
            ).model_dump(mode="json")
            for i, (name, data) in enumerate(event_data(shown, turn_id))
        ]
    pending = [e for e in values if e["sequence"] > last_event_id]

    async def stream():
        for e in pending:
            if await request.is_disconnected():
                break
            yield f"id: {e['sequence']}\nevent: {e['event']}\ndata: {json.dumps(e, ensure_ascii=False)}\n\n"

    return StreamingResponse(stream(), media_type="text/event-stream")


HANDLERS = dict(createSession=create_session, createTurn=create_turn, readTurnEvents=read_events)
