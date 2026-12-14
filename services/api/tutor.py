"""Durable demo turns, exact verification, bounded provider calls and side-effect-free SSE replay."""

import asyncio
import inspect
import json
import re
import logging
from datetime import datetime, timedelta, timezone
from typing import Annotated
from uuid import uuid4

import httpx
from fastapi import Depends, Header, Request
from fastapi.responses import StreamingResponse
from starlette.concurrency import run_in_threadpool
from sqlalchemy import func, select

from services.api.semantic_verifier import judge_claims
from services.api.grounding import (
    DemoRetriever,
    UncertainEvidence,
    extractive_answer,
    uncertain,
    uncertain_answer,
    verify_answer,
)
from services.api.ai_ledger import CURRENT, LimitReached
from services.api.openai_tutor import BudgetExceeded
from services.api.reader import evidence, validate_scope
from services.api.rights import (
    allowance_note,
    apply_display_terms,
    excerpt_allowance,
    display_terms,
    issued_note,
    keep_within,
    pdf_linked,
    may_retrieve,
    may_send_to_ai,
)
from services.api.requests import DB, Key, User, fingerprint, missing, owner_lock, replay
from services.api.responses import ApiError, envelope
from services.api.schemas import (
    Answer,
    ErrorCode,
    Id,
    SessionCreate,
    StreamEvent,
    TurnCreate,
    Usage,
)
from services.api.sources import (
    IssuedCitationRow,
    RevisionRow,
    TutorSessionRow,
    TutorTurnRow,
    checked_pdf,
)
from services.api.turn_admission import admit_turn
from pydantic import TypeAdapter

MAX_TURNS_PER_MINUTE = 30
MAX_SESSIONS_PER_DAY = 100
PROVIDER_TIMEOUT_SECONDS = 2.0
EVENT = TypeAdapter(StreamEvent)
# Live provider trouble that ends in the textbook's own words, never in an error (Phase E-02).
LIVE_FAILURES = (BudgetExceeded, httpx.HTTPError, ValueError, KeyError, TypeError, TimeoutError)


async def live_answer(request: Request, uid: str, session_id: str, key: str, body, trusted):
    """(candidate, judgments) for an external provider. Every paid call runs inside one answer
    reservation in the persistent ledger; any limit, accounting, provider, timeout or budget
    failure falls back to the authorised excerpts with a notice. Rights were checked before."""
    import logging

    log = logging.getLogger("adhyay.tutor")
    provider = request.app.state.tutor_provider
    verifier = getattr(request.app.state, "claim_verifier", None)
    ledger = getattr(request.app.state, "ai_ledger", None)

    def fallback(reason: str):
        return extractive_answer(trusted, body.language, notice=reason), {}

    if not trusted:  # nothing to explain from: the provider abstains without any call
        return await provider.generate(body.question, body.language, trusted), {}
    if ledger is None:
        return fallback("ai_unavailable")
    try:
        allowance = await run_in_threadpool(ledger.reserve, uid, session_id, key)
    except LimitReached as exc:
        log.info("live answer not attempted: %s", exc)
        return fallback(exc.reason)
    except Exception as exc:  # accounting unavailable: nothing is sent
        log.warning("live answer not attempted: ledger %s", type(exc).__name__)
        return fallback("ai_unavailable")
    token = CURRENT.set(allowance)
    try:
        async with asyncio.timeout(getattr(provider, "timeout_seconds", PROVIDER_TIMEOUT_SECONDS)):
            candidate = await provider.generate(body.question, body.language, trusted)
            judgments = await judge_claims(verifier, candidate) if verifier else {}
        return candidate, judgments
    except LIVE_FAILURES as exc:
        log.warning("live answer fell back: %s", type(exc).__name__)
        return fallback("ai_unavailable")
    finally:
        CURRENT.reset(token)
        try:  # synchronous on purpose: also runs when the request is cancelled
            ledger.settle(allowance.row_id, allowance.committed)
        except Exception as exc:  # the row keeps its whole reservation: never under-counted
            log.warning("ledger settle failed: %s", type(exc).__name__)


async def retrieve(retriever, question, records, prior):
    """The retrieval step of a turn: (plan or None, retrieved evidence, misconception)."""
    from services.api.multilingual_rag import MultilingualRetriever

    if isinstance(retriever, MultilingualRetriever):
        if records and all(e.revision.source_kind == "synthetic_fixture" for e in records):
            # A known demonstration question already has exact, revision-scoped source
            # blocks. The answering model still generates and verifies its explanation.
            exact = DemoRetriever().retrieve(question, records)
            if exact:
                return None, exact, False
        plan = await retriever.plan(question, records, prior)
        logging.getLogger("adhyay.retrieval").info(
            "F02 stages=%s attempts=%s context_bytes=%s elapsed_ms=%.1f",
            ",".join(plan.stages),
            plan.attempts,
            plan.context.bytes_used,
            plan.duration_ms,
        )
        return plan, plan.context.evidence, plan.misconception
    retrieved = retriever.retrieve(question, records)
    if inspect.isawaitable(retrieved):
        retrieved = await retrieved
    return None, retrieved, False


def verified(candidate, retrieved, trusted, scope, judgments, language):
    """Verify a drafted answer; an unverifiable explanation falls back to exact excerpts."""
    try:
        return verify_answer(candidate, retrieved, scope, judgments)
    except UncertainEvidence:
        return verify_answer(uncertain_answer(retrieved, language), retrieved, scope)
    except ValueError:
        # A generated explanation that cannot be verified is never shown (QA-01-R4): the
        # learner gets the retrieved textbook excerpts, or an abstention if there are none.
        if not any(c.support_status == "model_cited" for c in candidate.claims):
            raise
        return verify_answer(extractive_answer(trusted, language), retrieved, scope)


# Modes that teach from a whole page: the retrieved block's neighbours on the same page join it.
WHOLE_PAGE = {"deep_dive": 6, "summarize": 5}
GENERATIVE_MODES = {"explain", "explain_simply", "step_by_step", *WHOLE_PAGE}


def page_neighbours(retrieved, records, limit: int):
    """The retrieved blocks plus the other blocks of their pages, in reading order."""
    pages = {e.page.id for e in retrieved}
    chosen = {e.block.id for e in retrieved}
    extra = [e for e in records if e.page.id in pages and e.block.id not in chosen]
    merged = list(retrieved) + extra[: max(0, limit - len(retrieved))]
    return sorted(merged, key=lambda e: (e.page.pdf_page_index, e.block.span_start))


def grading_turn(mode, prior_answer, question: str = "") -> bool:
    """A Test Me reply: the previous answer asked a question and this is not "test me again"."""
    from services.api.modes import answering

    return mode == "test_me" and answering(question, prior_answer)


def related(plan, records, retrieved, question: str, limit: int = 2):
    """Deep Learning's other side: ranked passages from other pages of the scope that share at
    least two of the question's topic words (a lexical check on top of the ranking)."""
    from services.api.multilingual_rag import term_hits, topical

    if plan is None:
        return []
    words = topical(question)
    pages = {e.page.id for e in retrieved}
    by_block = {e.block.id: e for e in records}
    out = []
    for key in plan.ranked:
        e = by_block.get(key)
        if e is None or e.page.id in pages or len(words) < 2:
            continue
        text = e.page.original_text[e.block.span_start : e.block.span_end]
        if term_hits(words, text) >= 2:
            out.append(e)
            pages.add(e.page.id)
        if len(out) == limit:
            break
    return out


# How the learner wants it said, not what about: left out of the search (R-03), so "explain
# global warming in depth" retrieves like "global warming". The mode decides the "how".
STYLE = re.compile(
    r"\b(?:in\s+(?:depth|detail|details|simple\s+words|short|brief|my\s+own\s+words)"
    r"|step\s+by\s+step|simply|briefly|deeply)\b"
    r"|বিস্তারিতভাবে|বিস্তারিত|সহজভাবে|সংক্ষেপে|ধাপে\s+ধাপে"
    # Banglish "shohoje" also means "easily" (a premise word): only as "shohoje bujhiye bolo".
    r"|\b(?:bistarito(?:vabe|bhabe)?|songkhepe|dhape\s+dhape)\b"
    r"|\b(?:shohoje|sohoje)\s+(?:bujhiye|bojhao|bujhao)(?:\s+(?:bolo|dao|bolun))?\b"
    # ... and a request to be tested is not a topic either (I-01A: "অবস্থান্তর মৌল নিয়ে আমার
    # পরীক্ষা নাও" was refused): "test/quiz me (on)", "(নিয়ে) (আমার) পরীক্ষা নাও", "porikkha nao".
    r"|\b(?:test|quiz)\s+me(?:\s+(?:on|about))?\b"
    r"|(?:(?:নিয়ে|সম্পর্কে)\s+)?(?:আমার\s+)?পরীক্ষা\s+(?:নাও|নিন|করো)"
    r"|\b(?:(?:niye|somporke)\s+)?(?:amar\s+)?porikkha\s+(?:nao|nin|koro)\b",
    re.I,
)


def searchable(question: str) -> str:
    stripped = " ".join(STYLE.sub(" ", question).split())
    return stripped if len(stripped) >= 3 else question


async def statement_contradicted(retriever, statement: str, retrieved) -> bool:
    """Correct My Understanding: does the book contradict the learner's own statement? Rules
    first (negation, opposites, numbers); the entailment model only for a plain, non-negated
    statement, as for question premises."""
    from services.api.claim_check import Verdict, assess
    from services.api.modes import SELF
    from services.api.multilingual_rag import negated

    from services.api.query_parts import QWORD

    if statement.strip().endswith(("?", "?")) or QWORD.search(" " + statement):
        return False  # a question, not a statement: its premise was checked by the retriever
    claim = SELF.sub("", statement).strip(" ?।")
    text = [e.page.original_text[e.block.span_start : e.block.span_end] for e in retrieved]
    if assess(claim, text).verdict == Verdict.CONTRADICTED:
        return True
    entailment = getattr(retriever, "entailment", None)
    if entailment is None or negated(claim) or not text:
        return False
    judged = await entailment.judge(text[0], claim)
    return judged.contradiction >= retriever.gate.contradiction


async def answer_turn(retriever, provider, question, language, records, prior, scope,
                      verifier=None, mode="explain", prior_answer=None):  # fmt: skip
    """One non-live AI Teacher turn: retrieve, draft from trusted evidence only, verify, then
    apply the session's learning mode (services/api/modes.py; verified again).
    Returns (verified answer, retrieval plan or None, claim judgments). The evaluation
    harnesses (scripts/eval/r01_eval.py, r02_eval.py) call this same function."""
    from services.api.modes import study, verify_study
    from services.api.multilingual_rag import topical

    from services.api.followups import bind
    from services.api import reference as refs

    # Flagship B: confirming or correcting a provisional exercise transcription.
    confirmed = None if grading_turn(mode, prior_answer, question) else refs.confirm(
        question, prior_answer, language, mode)  # fmt: skip
    if confirmed is not None:
        confirmed = await explained(provider, confirmed, question, language)
        return (
            finish(confirmed, question, language, records, prior, scope, None, None, mode),
            None,
            {},
        )
    # Flagship B: "explain step 2 more simply" after a maths answer re-explains the same work.
    again = None if grading_turn(mode, prior_answer, question) else refs.maths_follow_up(
        question, prior_answer, language)  # fmt: skip
    if again is not None:
        again = await explained(provider, again, question, language)
        return finish(again, question, language, records, prior, scope, None, None, mode), None, {}
    bound = (
        None
        if grading_turn(mode, prior_answer, question)
        else bind(question, prior, records, prior_answer)
    )
    # Flagship B: a referenced page/exercise or a typed maths problem is routed
    # deterministically before any search; "similar questions", "with an animation" and
    # "prerequisite first" are intents, not topics.
    wanted = None if bound or grading_turn(mode, prior_answer, question) else refs.intent(question)
    routed = (
        None
        if bound or grading_turn(mode, prior_answer, question)
        else refs.route(question, language, records, scope, mode)
    )
    if wanted == "prerequisite" and mode in ("explain", "explain_simply", "deep_dive"):
        mode = "explain_simply"
    if routed is not None and routed.vision is not None:
        routed = await refs.with_vision(routed, language, mode)
    if routed is not None and routed.answer is not None:
        answer = await explained(provider, routed.answer, question, language)
        return finish(answer, question, language, records, prior, scope, wanted, routed,
                      mode), None, {}  # fmt: skip
    if wanted == "practice" and routed is None:
        answer = Answer(answer_status="not_found", text=refs.say("practice", language),
                        claims=[], citations=[], limitations=[])  # fmt: skip
        return (
            finish(answer, question, language, records, prior, scope, wanted, None, mode),
            None,
            {},
        )
    if routed is not None:
        records = routed.records
        question = routed.query or question
    question = refs.without_intent(question) if wanted else question
    if grading_turn(mode, prior_answer, question):
        # The reply is graded against the question's own page: no new retrieval.
        plan, retrieved, correction = None, list(prior), False
    elif bound is not None:
        # R-03: "the second point", "another example", "continue", "test me on this": answered
        # from the previous answer's evidence (or its page neighbours), no search.
        retrieved, override = bound
        plan, correction = None, False
        mode = override or mode
    else:
        plan, retrieved, correction = await retrieve(
            retriever, searchable(question), records, prior
        )
    if mode == "correct_understanding" and retrieved and not correction:
        correction = await statement_contradicted(retriever, question, retrieved)
    if mode in WHOLE_PAGE and retrieved:
        extra = related(plan, records, retrieved, question) if mode == "deep_dive" else []
        retrieved = page_neighbours(retrieved, records, WHOLE_PAGE[mode]) + extra
    # Generate only from evidence the OCR quality gate trusts; if nothing trusted matched,
    # say the page could not be read instead of answering from it.
    trusted = [e for e in retrieved if not uncertain(e)]
    judgments = {}
    if retrieved and not trusted:
        candidate = uncertain_answer(retrieved, language)
    elif correction:
        # Answer from the contradicting page itself, labelled as a correction: never
        # generate an explanation that builds on the false premise.
        candidate = extractive_answer(trusted, language, notice="misconception")
    elif mode not in GENERATIVE_MODES and hasattr(provider, "excerpts"):
        # Guided hints and understanding checks retain exact source text and reveal rules.
        candidate = provider.excerpts(trusted, language)
    else:
        from services.api.generative_teacher import LocalTeacher

        if isinstance(provider, LocalTeacher):
            candidate = (await provider.teach(question, language, trusted, mode=mode)).answer
        else:
            candidate = await provider.generate(question, language, trusted)
        judgments = await judge_claims(verifier, candidate) if verifier else {}
    answer = labelled(verified(candidate, retrieved, trusted, scope, judgments, language),
                      plan, language)  # fmt: skip
    answer = study(mode, answer, question, language, topical(question),
                   misconception=correction, prior=prior_answer)  # fmt: skip
    verify_study(answer)
    return (
        finish(answer, question, language, records, prior, scope, wanted, routed, mode),
        plan,
        judgments,
    )


async def explained(provider, answer, question, language):
    """Workstream H: the local teacher's explanation of the maths engine's verified work. The
    engine's steps and final answer are unchanged; an explanation that fails the SymPy and
    number checks (or no model) leaves the answer as it was."""
    explain = getattr(provider, "explain_math", None)
    if explain is None or answer.math is None or not answer.math.check.passed:
        return answer
    from services.api.generative_teacher import student_answer
    from services.api.schemas import Explanation

    from services.api.generative_teacher import verify_generated

    student = student_answer(question)
    try:
        got = await explain(answer.math.model_dump(), question, language, student)
        if got is None:
            return answer
        note = provider.explanation_note(language)
        out = answer.model_copy(update={
            "explanation": Explanation(sentences=got.sentences, model=provider.client.model,
                                       student_answer=student),
            "limitations": [*answer.limitations, note],
        })  # fmt: skip
        verify_generated(out)
        return out
    except Exception:  # optional: the verified deterministic steps stand on their own
        return answer


def finish(answer, question, language, records, prior, scope, wanted, routed, mode):
    """Attach the flagship additions (reference, intent pointer, visualization) and the
    verification indicators, then re-check them as a replay will."""
    from services.api import reference as refs
    from services.api.schemas import Action

    update = {}
    if routed is not None and routed.reference is not None and answer.reference is None:
        update["reference"] = routed.reference
    reference = update.get("reference") or answer.reference
    chapter = (
        (reference.chapter_id if reference is not None else "")
        or (prior[0].chapter.id if prior else "")
        or (scope.chapter_ids[0] if scope.chapter_ids and len(scope.chapter_ids) == 1 else "")
    )
    if wanted == "practice":
        update["action"] = Action(intent="practice", chapter_id=chapter)
    elif wanted == "prerequisite":
        update["action"] = Action(intent="prerequisite", chapter_id=chapter, mode=mode)
    elif wanted == "visualize":
        update["action"] = Action(intent="visualize", chapter_id=chapter)
    if wanted == "visualize" or answer.math is not None:
        picture = refs.visual(answer, question, language)
        if picture is not None:
            update["visualization"] = picture
    answer = answer.model_copy(update=update)
    from services.api.generative_teacher import answer_kind

    answer = answer.model_copy(update={"verification": refs.indicators(answer)})
    answer = answer.model_copy(update={"answer_kind": answer_kind(answer)})
    refs.verify_extras(answer, records)
    return answer


NOT_COVERED = {"en": "Not covered in this book: {}.", "bn": "এই বইয়ে নেই: {}।"}
# A multi-part answer labelled as a correction says which part the correction is about.
CORRECTS = {"en": "The correction is about: {}.", "bn": "সংশোধনটি এই অংশের: {}।"}
WHICH_TOPIC = {
    "en": "Which topic do you mean? Name it, for example: Explain photosynthesis.",
    "bn": "কোন বিষয়ের কথা বলছ? বিষয়টির নাম লেখো, যেমন: সালোকসংশ্লেষণ ব্যাখ্যা করো।",
}


def labelled(answer, plan, language: str):
    """Say what the evidence does not cover: a partly supported question is `partial` and
    names the missing parts; a question naming no topic asks which one."""
    if plan is None:
        return answer
    if plan.ambiguous:
        return Answer(
            answer_status="not_found", text=WHICH_TOPIC[language], claims=[], citations=[],
            limitations=list(answer.limitations),
        )  # fmt: skip
    corrected = getattr(plan, "corrected_parts", ())
    if corrected and answer.notice == "misconception":
        note = CORRECTS[language].format("; ".join(corrected))
        answer = answer.model_copy(update={"limitations": [*answer.limitations, note]})
    if plan.unsupported and answer.answer_status == "grounded":
        note = NOT_COVERED[language].format("; ".join(plan.unsupported))
        return answer.model_copy(
            update={"answer_status": "partial", "limitations": [*answer.limitations, note]}
        )
    return answer


async def live_turn(request, user, session, key, body, retriever, provider, records, prior,
                    scope, timeout):  # fmt: skip
    """A live (paid, gated) turn: the same retrieval, then the provider's verified answer."""
    async with asyncio.timeout(getattr(provider, "timeout_seconds", timeout)):
        plan, retrieved, correction = await retrieve(retriever, body.question, records, prior)
        if plan is not None:
            request.state.retrieval_ms = plan.duration_ms
        trusted = [e for e in retrieved if not uncertain(e)]
        judgments = {}
        if retrieved and not trusted:
            candidate = uncertain_answer(retrieved, body.language)
        elif correction:
            candidate = extractive_answer(trusted, body.language, notice="misconception")
    if not (correction or (retrieved and not trusted)):
        candidate, judgments = await live_answer(request, user.uid, session.id, key, body, trusted)
    answer = labelled(verified(candidate, retrieved, trusted, scope, judgments, body.language),
                      plan, body.language)  # fmt: skip
    from services.api.reference import indicators

    from services.api.generative_teacher import answer_kind

    answer = answer.model_copy(update={"verification": indicators(answer)})
    return answer.model_copy(update={"answer_kind": answer_kind(answer)}), judgments


def live_status(answer) -> str:
    """Only a real model call (hosted or local) is `live`; everything else stays labelled `mock`."""
    usage = answer.usage if hasattr(answer, "usage") else (answer or {}).get("usage")
    provider = usage.provider if hasattr(usage, "provider") else (usage or {}).get("provider")
    return "live" if provider in ("openai", "local") else "mock"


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


def offered(request: Request, mode: str) -> bool:
    """Is this mode advertised as available by GET /v1/capabilities on this server?"""
    from services.api.reader import tutor_modes

    return any(
        m["id"] == mode and m["available"] for m in tutor_modes(request.app.state.tutor_provider)
    )


def create_session(request: Request, user: User, db: DB, body: SessionCreate, idempotency_key: Key):
    if body.mode != "explain" and not offered(request, body.mode):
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
        if previous.deleted_at is not None:
            missing()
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
            created_at=datetime.now(timezone.utc),
            updated_at=datetime.now(timezone.utc),
        )
    )
    db.flush()
    return result


def prior_turn(db, session, turn_id, records, scope):
    """A follow-up may reference only a verified, replayable answer in this same session.
    Returns (that answer's evidence the learner was shown, the verified answer)."""
    from services.api.schemas import Answer

    prior = db.scalar(
        select(TutorTurnRow).where(
            TutorTurnRow.id == turn_id, TutorTurnRow.session_id == session.id
        )
    )
    if prior is None:
        missing()
    try:
        event = EVENT.validate_python(prior.events[-1])
        if event.event != "complete" or event.turn_id != prior.id:
            missing()
        answer = verify_answer(
            Answer.model_validate(event.data),
            records,
            scope,
            accepted=frozenset((prior.usage or {}).get("semantic_verified", [])),
        )
    except (ValueError, IndexError, KeyError, TypeError):
        missing()
    issued = set(
        db.scalars(
            select(IssuedCitationRow.citation_id).where(
                IssuedCitationRow.turn_id == prior.id,
                IssuedCitationRow.owner_uid == session.owner_uid,
                IssuedCitationRow.revision_id == scope.revision_id,
            )
        )
    )
    shown = issuable(db, session.owner_uid, records[0].revision, answer) if records else None
    cited = {c.source_chunk_id for c in shown.citations if c.id in issued} if shown else set()
    if not cited:
        t = answer.transcription
        if (t is not None and t.status != "confirmed") or answer.math is not None:
            return [], answer  # flagship B: an exercise reading or typed maths cites nothing
        missing()
    return [e for e in records if e.block.id in cited], answer


async def create_turn(
    request: Request,
    user: User,
    admitted: Annotated[None, Depends(admit_turn, scope="function")],
    db: DB,
    session_id: Id,
    body: TurnCreate,
    idempotency_key: Key,
):
    if request.app.state.tutor_provider is None:
        raise ApiError(
            503, ErrorCode.capability_disabled, "The AI Teacher is not enabled on this deployment."
        )
    # Waiting on another request's transaction must not block this worker's event loop.
    await run_in_threadpool(owner_lock, db, user.uid)
    session = db.scalar(
        select(TutorSessionRow).where(
            TutorSessionRow.id == session_id,
            TutorSessionRow.owner_uid == user.uid,
            TutorSessionRow.deleted_at.is_(None),
        )
    )
    if session is None:
        missing()
    fp = fingerprint(body)
    mode = body.mode or session.mode  # R-03: a turn may use another mode than its session
    if body.mode and body.mode != "explain" and not offered(request, body.mode):
        raise ApiError(503, ErrorCode.capability_disabled, "This tutor mode is not available.")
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
    records = evidence(db, r, scope.chapter_ids, scope.page_id)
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
    previous_evidence, previous_answer = (
        prior_turn(db, session, body.follow_up_to, records, scope)
        if body.follow_up_to
        else ((), None)
    )
    # Provider text is never streamed before verification. Cancellation propagates and rolls back.
    live = getattr(provider, "external", False)
    timeout = (
        getattr(request.app.state, "turn_timeout", 15.0)
        if hasattr(retriever, "plan")
        else PROVIDER_TIMEOUT_SECONDS
    )

    async def work():
        if not live:
            async with asyncio.timeout(getattr(provider, "timeout_seconds", timeout)):
                answer, plan, judgments = await answer_turn(
                    retriever, provider, body.question, body.language, records,
                    previous_evidence, scope, verifier, mode, previous_answer,
                )  # fmt: skip
            if plan is not None:
                request.state.retrieval_ms = plan.duration_ms
            return answer, judgments
        return await live_turn(
            request, user, session, idempotency_key, body, retriever, provider, records,
            previous_evidence, scope, timeout,
        )  # fmt: skip

    from services.api.conversations import cancellable

    try:
        # R-03: the learner (or a disconnect) can stop this work; nothing is stored then.
        answer, judgments = await cancellable(request, user.uid, session.id, idempotency_key, work)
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
    # Learners never receive amounts: the ledger and the turn row keep them server-side.
    public = usage.model_copy(update={"cost_usd": None}) if usage.provider == "openai" else usage
    answer = answer.model_copy(update={"usage": public})
    shown = issuable(db, user.uid, r, answer)
    # A follow-up may switch mode ("test me on this"): record the mode actually applied.
    mode = answer.study.mode if answer.study is not None else mode
    tid = str(uuid4())
    result = envelope(
        request,
        dict(
            id=tid,
            session_id=session.id,
            state="completed",
            events_path=f"/v1/tutor/turns/{tid}/events",
            mode=mode,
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
            question=body.question,
            language=body.language,
            mode=mode,
            follow_up_to=body.follow_up_to,
            # The application clock, not the transaction's: turns keep their order in history.
            created_at=datetime.now(timezone.utc),
        )
    )
    session.updated_at = datetime.now(timezone.utc)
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
    shown = apply_display_terms(answer, terms, language, pdf=pdf_linked(r))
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
        .where(
            TutorTurnRow.id == turn_id,
            TutorSessionRow.owner_uid == user.uid,
            TutorSessionRow.deleted_at.is_(None),
        )
    )
    if row is None:
        missing()
    if last_event_id > len(row.events):
        raise ApiError(409, ErrorCode.conflict, "Stream cursor exceeds the final event.")
    # Revalidate approved sources on replay; a revoked revision never emits stale verified evidence.
    session = db.get(TutorSessionRow, row.session_id)
    from services.api.schemas import Scope

    r, scope = validate_scope(db, Scope.model_validate(session.scope))
    records = evidence(db, r, scope.chapter_ids, scope.page_id)
    values, answer, shown = replayable(db, row, r, scope, records)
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


def replayable(db, row, r, scope, records):
    """A stored turn, re-verified against the pages in force now: (its persisted events, the
    verified answer, what may be shown under today's display terms). Raises ApiError 503 if
    the saved evidence no longer verifies. Used by event replay and conversation history."""
    from services.api.schemas import Answer

    turn_id = row.id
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
    shown = apply_display_terms(answer, terms, language, pdf=pdf_linked(r))
    if not terms.full_pages:
        # Only excerpts are permitted: a replay shows no more than was issued with the turn.
        issued = set(
            db.scalars(
                select(IssuedCitationRow.citation_id).where(IssuedCitationRow.turn_id == turn_id)
            )
        )
        shown = keep_within(shown, None, language, issued_note(language), only=issued)
    return values, answer, shown


HANDLERS = dict(createSession=create_session, createTurn=create_turn, readTurnEvents=read_events)
