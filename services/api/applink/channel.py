"""Adhyay Connect (H-01): learning over SMS and USSD through AppLink.

Inbound callbacks are acknowledged at once with S1000 (the provider contract) and processed in
a background task; replies go out through /sms/send or /ussd/send. Every quiz question is a
real self-authored bank question, graded by the same server code as the app (practice.grade)
and recorded in the same learner model (learning.observe), so SMS/USSD practice shows up in
mastery, recommendations and analytics. Only revisions whose practice may be shown AND that are
either self-authored fixtures or carry a third-party grant naming "applink" are ever sent to the
telecom network - no NCTB text leaves the server without such a grant.

A phone number is a pseudonymous learner until its owner proves it belongs to them: the signed-
in app issues a one-time code and the learner texts "LINK <code>" from that phone. Only then
does SMS/USSD activity join the account, and only then can the app show it.
"""

import hashlib
import hmac
import ipaddress
import logging
import re
import secrets
import unicodedata
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
from uuid import uuid4

from fastapi import BackgroundTasks, Request
from fastapi.responses import JSONResponse
from sqlalchemy import (
    JSON,
    Boolean,
    DateTime,
    Integer,
    String,
    UniqueConstraint,
    func,
    select,
)
from sqlalchemy.orm import Mapped, mapped_column

from services.api.applink.provider import (
    ACK,
    AppLinkClient,
    DeliveryReport,
    MoSms,
    SendResult,
    SubscriptionNotice,
    UssdReceive,
)
from services.api.db import Base
from services.api.requests import DB, User, owner_lock
from services.api.responses import ApiError, envelope
from services.api.schemas import ConnectPreferences, ErrorCode

log = logging.getLogger("adhyay.applink")
SESSION_TTL = timedelta(minutes=2)
LINK_TTL = timedelta(minutes=10)
MO_PER_HOUR = 30
LINK_TRIES_PER_HOUR = 5
GSM_SEGMENTS, GSM_PART, UCS2_PART = 3, 153, 67  # concatenated-SMS part sizes
USSD_SCREEN = 160  # characters a handset reliably shows (AppLink skill guidance)


def now() -> datetime:
    return datetime.now(timezone.utc)


class SubscriberRow(Base):
    __tablename__ = "channel_subscribers"
    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    address: Mapped[str] = mapped_column(String(64))  # as AppLink gives it (may be masked)
    opted_in: Mapped[bool] = mapped_column(Boolean)
    opted_out_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    language: Mapped[str] = mapped_column(String(2))
    grade: Mapped[int | None] = mapped_column(Integer)
    revision_id: Mapped[str | None] = mapped_column(String(128))
    chapter_id: Mapped[str | None] = mapped_column(String(128))
    pending_question_id: Mapped[str | None] = mapped_column(String(128))
    pending_attempt_id: Mapped[str | None] = mapped_column(String(128))
    linked_uid: Mapped[str | None] = mapped_column(String(128), index=True)
    linked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    daily_quiz: Mapped[bool] = mapped_column(Boolean)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    last_seen_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class ChannelEventRow(Base):
    """One provider interaction. Message bodies are not stored: only what happened."""

    __tablename__ = "channel_events"
    __table_args__ = (UniqueConstraint("kind", "provider_request_id"),)
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    kind: Mapped[str] = mapped_column(String(16))  # sms_mo, sms_mt, ussd_in, ussd_out
    provider_request_id: Mapped[str | None] = mapped_column(String(64))
    provider_message_id: Mapped[str | None] = mapped_column(String(64), index=True)
    subscriber_id: Mapped[str | None] = mapped_column(String(64), index=True)
    command: Mapped[str | None] = mapped_column(String(16))
    outcome: Mapped[str] = mapped_column(String(24))
    status_code: Mapped[str | None] = mapped_column(String(16))
    delivery_status: Mapped[str | None] = mapped_column(String(16))
    segments: Mapped[int | None] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class UssdSessionRow(Base):
    __tablename__ = "ussd_sessions"
    session_id: Mapped[str] = mapped_column(String(64), primary_key=True)
    subscriber_id: Mapped[str] = mapped_column(String(64))
    state: Mapped[dict] = mapped_column(JSON)
    closed: Mapped[bool] = mapped_column(Boolean)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class LinkCodeRow(Base):
    __tablename__ = "channel_link_codes"
    code_hash: Mapped[str] = mapped_column(String(64), primary_key=True)
    uid: Mapped[str] = mapped_column(String(128), index=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    used_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


def subscriber_id(address: str) -> str:
    return hashlib.sha256(address.strip().lower().encode()).hexdigest()[:40]


def masked(address: str) -> str:
    digits = re.sub(r"\D", "", address)
    return "…" + digits[-3:] if len(digits) >= 3 else "…"


def learner_uid(s: SubscriberRow) -> str:
    """Practice rows belong to the linked account, or to a pseudonymous phone learner."""
    return s.linked_uid or f"phone:{s.id}"


# --- Texts --------------------------------------------------------------------------------

T = {
    "help": ("Adhyay: free textbook practice. LANG EN/BN, SUBJECT, QUIZ, NEXT, ASK <question>, "
             "SCORE, DAILY ON/OFF, LINK <code>, STOP. Questions are from Adhyay's own "
             "demonstration books, not NCTB.",
             "অধ্যায়: পাঠ্যবই অনুশীলন। LANG BN/EN, SUBJECT, QUIZ, NEXT, ASK <প্রশ্ন>, SCORE, "
             "DAILY ON/OFF, LINK <কোড>, STOP। প্রশ্নগুলো অধ্যায়ের নিজস্ব প্রদর্শনী বইয়ের, NCTB নয়।"),
    "welcome": ("Welcome to Adhyay. Reply SUBJECT to choose a subject, then QUIZ. Reply STOP to "
                "stop, HELP for commands.",
                "অধ্যায়ে স্বাগতম। বিষয় বাছতে SUBJECT, তারপর QUIZ লেখো। বন্ধ করতে STOP, সাহায্যে HELP।"),
    "stopped": ("You will get no more Adhyay messages. Reply START to come back.",
                "অধ্যায়ের আর কোনো বার্তা পাবে না। ফিরতে START লেখো।"),
    "subjects": ("Choose a subject: {list}. Reply e.g. SUBJECT 1.",
                 "বিষয় বেছে নাও: {list}। যেমন লেখো SUBJECT 1।"),
    "subject_set": ("Subject: {name}. Reply QUIZ for a question.",
                    "বিষয়: {name}। প্রশ্নের জন্য QUIZ লেখো।"),
    "no_subject": ("No subject chosen. Reply SUBJECT first.", "আগে SUBJECT লিখে বিষয় বাছো।"),
    "no_class": ("Only Class 6 has practice books now. Reply CLASS 6.",
                 "এখন শুধু ষষ্ঠ শ্রেণির অনুশীলন বই আছে। লেখো CLASS 6।"),
    "class_set": ("Class {n}. Reply SUBJECT to choose a subject.",
                  "শ্রেণি {n}। বিষয় বাছতে SUBJECT লেখো।"),
    "no_questions": ("No questions are ready for this subject yet.", "এই বিষয়ের প্রশ্ন এখনো তৈরি নয়।"),
    "correct": ("Correct!", "সঠিক!"),
    "wrong": ("Not quite. Answer: {answer}.", "হয়নি। উত্তর: {answer}।"),
    "after": (" (Book p.{page}) Reply NEXT for another, SCORE for progress.",
              " (বই পৃ. {page}) আরেকটির জন্য NEXT, অগ্রগতির জন্য SCORE।"),
    "score": ("{correct} of {answered} right. {detail}", "{answered}টির মধ্যে {correct}টি সঠিক। {detail}"),
    "score_none": ("No answers yet. Reply QUIZ to start.", "এখনো কোনো উত্তর নেই। শুরু করতে QUIZ লেখো।"),
    "weakest": ("Practise next: {concept}.", "এরপর অনুশীলন করো: {concept}।"),
    "ask_empty": ("Write your question after ASK, e.g. ASK What is evaporation?",
                  "ASK এর পরে প্রশ্ন লেখো, যেমন ASK বাষ্পীভবন কী?"),
    "ask_none": ("The book doesn't answer that. Try another question.",
                 "বইয়ে এর উত্তর নেই। অন্য প্রশ্ন করো।"),
    "ask_correction": ("Your book says otherwise: ", "তোমার বই অন্য কথা বলে: "),
    "linked": ("This phone is now linked to your Adhyay account.", "এই ফোন তোমার অধ্যায় অ্যাকাউন্টে যুক্ত হয়েছে।"),
    "link_bad": ("That code is not valid. Get a new one in the app.", "কোডটি সঠিক নয়। অ্যাপ থেকে নতুন কোড নাও।"),
    "daily_on": ("Daily quiz on: one question a day. DAILY OFF to stop.",
                 "দৈনিক কুইজ চালু: দিনে একটি প্রশ্ন। বন্ধ করতে DAILY OFF।"),
    "daily_off": ("Daily quiz off.", "দৈনিক কুইজ বন্ধ।"),
    "lang": ("Language: English.", "ভাষা: বাংলা।"),
    "unknown": ("Sorry, I didn't understand. Reply HELP for commands.",
                "বুঝতে পারিনি। নির্দেশনার জন্য HELP লেখো।"),
    "limit": ("Too many messages. Try again in an hour.", "অনেক বার্তা। এক ঘণ্টা পরে চেষ্টা করো।"),
}  # fmt: skip


def say(s: SubscriberRow, key: str, **kw) -> str:
    return T[key][1 if s.language == "bn" else 0].format(**kw)


def fit_sms(text: str) -> tuple[str, int]:
    """At most 3 concatenated parts: 459 GSM-7 characters, or 201 UCS-2 (Bangla)."""
    text = unicodedata.normalize("NFC", " ".join(text.split()))
    ucs2 = any(ord(ch) > 0x7F for ch in text)
    part = UCS2_PART if ucs2 else GSM_PART
    limit = part * GSM_SEGMENTS
    if len(text) > limit:
        text = text[: limit - 1].rstrip() + "…"
    single = 70 if ucs2 else 160
    return text, 1 if len(text) <= single else -(-len(text) // part)


def ascii_screen(text: str) -> str:
    """USSD is plain ASCII (encoding 440) and about 160 characters a screen."""
    out = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode()
    out = "\n".join(" ".join(line.split()) for line in out.splitlines())
    return out if len(out) <= USSD_SCREEN else out[: USSD_SCREEN - 3].rstrip() + "..."


# --- Content ------------------------------------------------------------------------------


def eligible_revisions(db, language: str, grade: int | None = None):
    """Revisions whose practice may be shown AND may be sent over the telecom network."""
    from services.api.practice import practice_shown
    from services.api.rights import grant_of
    from services.api.sources import RevisionRow

    medium = "bangla" if language == "bn" else "english"
    out = []
    for r in db.scalars(select(RevisionRow).where(RevisionRow.medium == medium)):
        if grade is not None and r.grade_id != f"grade-{grade}":
            continue
        telecom_ok = r.source_kind == "synthetic_fixture" or (
            grant_of(r, "third_party_ai", processor="applink") is not None
        )
        if practice_shown(r) and telecom_ok:
            out.append(r)
    return out


def subjects(db, s: SubscriberRow) -> list[tuple[object, object]]:
    """(revision, chapter) pairs with checked questions, in a stable order."""
    from services.api.practice import LEARNER_READY, QuestionRow
    from services.api.sources import ChapterRow

    out = []
    for r in sorted(eligible_revisions(db, s.language, s.grade), key=lambda r: r.id):
        for c in db.scalars(
            select(ChapterRow).where(ChapterRow.revision_id == r.id).order_by(ChapterRow.ordinal)
        ):
            has = db.scalar(
                select(func.count())
                .select_from(QuestionRow)
                .where(QuestionRow.chapter_id == c.id, QuestionRow.review_status.in_(LEARNER_READY))
            )
            if has:
                out.append((r, c))
    return out


def concept_name(concept_id: str) -> str:
    slug = re.sub(r"^(bank|demo)-", "", concept_id).replace("-", " ")
    return slug[:1].upper() + slug[1:]


def short_title(title: str) -> str:
    return re.sub(r"^DEMONSTRATION CONTENT\s*-\s*", "", title).strip()


def format_question(q, s: SubscriberRow) -> str:
    bn = s.language == "bn"
    if q.kind in ("mcq", "true_false"):
        letters = "ABCD"
        opts = " ".join(f"{letters[i]}) {o['text']}" for i, o in enumerate(q.options))
        tail = (
            (" উত্তর লেখো: A-D" if bn else " Reply A-D")
            if q.kind == "mcq"
            else (" উত্তর লেখো: A বা B" if bn else " Reply A or B")
        )
        return f"{q.prompt} {opts}.{tail}"
    if q.kind == "numeric":
        unit = q.answer.get("unit")
        hint = (" সংখ্যায় উত্তর লেখো" if bn else " Reply with a number") + (
            f" ({unit})" if unit else ""
        )
        return f"{q.prompt}{hint}"
    return f"{q.prompt} " + ("উত্তরটি লেখো।" if bn else "Reply with your answer.")


def pick_question(db, s: SubscriberRow, kinds=None):
    from services.api.learning import choose
    from services.api.practice import LEARNER_READY, QuestionRow

    query = select(QuestionRow).where(
        QuestionRow.revision_id == s.revision_id,
        QuestionRow.chapter_id == s.chapter_id,
        QuestionRow.review_status.in_(LEARNER_READY),
    )
    if kinds:
        query = query.where(QuestionRow.kind.in_(kinds))
    bank = db.scalars(query.order_by(QuestionRow.id)).all()
    picked = choose(db, learner_uid(s), bank, 1, "adaptive")
    return picked[0][0] if picked else None


def open_question(db, s: SubscriberRow, q) -> None:
    """A one-question assessment and attempt, owned by this learner: the same records the app
    makes, so grading, history and mastery are shared."""
    from services.api.practice import AssessmentRow, AttemptRow
    from services.api.reader import scope_for
    from services.api.sources import RevisionRow

    r = db.get(RevisionRow, q.revision_id)
    uid = learner_uid(s)
    scope = scope_for(r, [q.chapter_id]).model_dump(mode="json")
    aid, tid = str(uuid4()), str(uuid4())
    db.add(AssessmentRow(
        id=aid, owner_uid=uid, revision_id=r.id, scope=scope, question_ids=[q.id],
        idempotency_key=f"channel-{aid}", fingerprint="channel", response={"data": {"id": aid}},
        created_at=now(), mode="practice", time_limit_seconds=None, selection="adaptive"))  # fmt: skip
    db.flush()
    db.add(AttemptRow(
        id=tid, owner_uid=uid, assessment_id=aid, state="in_progress",
        idempotency_key=f"channel-{tid}", fingerprint="channel", response={}, total_count=1,
        created_at=now()))  # fmt: skip
    db.flush()
    s.pending_question_id, s.pending_attempt_id = q.id, tid


def answer_selection(q, text: str) -> dict | None:
    t = unicodedata.normalize("NFC", text).strip()
    if q.kind in ("mcq", "true_false"):
        m = re.fullmatch(r"(?i)(?:ans(?:wer)?\s+)?([A-Da-d1-4১-৪])[).]?", t)
        if not m and q.kind == "true_false":
            word = t.casefold()
            if word in ("t", "true", "সত্য"):
                return {"question_id": q.id, "option_id": "true"}
            if word in ("f", "false", "মিথ্যা"):
                return {"question_id": q.id, "option_id": "false"}
        if not m:
            return None
        ch = m.group(1).upper().translate(str.maketrans("১২৩৪", "1234"))
        index = "ABCD".index(ch) if ch in "ABCD" else int(ch) - 1
        if index >= len(q.options):
            return None
        return {"question_id": q.id, "option_id": q.options[index]["id"]}
    body = re.sub(r"(?i)^ans(?:wer)?\s+", "", t)
    if not body:
        return None
    return (
        {"question_id": q.id, "value": body[:40]}
        if q.kind == "numeric"
        else {"question_id": q.id, "text": body[:200]}
    )


def grade_pending(db, s: SubscriberRow, text: str) -> str | None:
    """Grade a reply to the pending question with the app's grader; None if it isn't one."""
    from services.api.learning import observe
    from services.api.practice import AssessmentRow, AttemptRow, QuestionRow, expected_text, grade
    from services.api.schemas import Submission

    q = db.get(QuestionRow, s.pending_question_id) if s.pending_question_id else None
    attempt = db.get(AttemptRow, s.pending_attempt_id) if s.pending_attempt_id else None
    if q is None or attempt is None or attempt.state != "in_progress":
        return None
    selection = answer_selection(q, text)
    if selection is None:
        return None
    result = grade(db, attempt, Submission.model_validate({"answers": [selection]}))
    assessment = db.get(AssessmentRow, attempt.assessment_id)
    observe(db, attempt.owner_uid, attempt, assessment, result["items"])
    attempt.state, attempt.result = "submitted", {"data": result, "request_id": "channel"}
    attempt.correct_count, attempt.submit_key = result["correct_count"], f"channel-{uuid4()}"
    attempt.submit_fingerprint, attempt.submitted_at = "channel", now()
    s.pending_question_id = s.pending_attempt_id = None
    item = result["items"][0]
    page = item["citations"][0].get("printed_page_label") or "?"
    if item["correct"]:
        head = say(s, "correct")
    else:
        answer = expected_text(q) or next(
            (o["text"] for o in q.options if o["id"] == q.correct_option_id), ""
        )
        head = say(s, "wrong", answer=answer)
    return f"{head} {q.rationale}{say(s, 'after', page=page)}"


def score_text(db, s: SubscriberRow) -> str:
    from services.api.learning import KnowledgeEventRow, label, states

    uid = learner_uid(s)
    answered, correct = db.execute(
        select(func.count(), func.count().filter(KnowledgeEventRow.correct.is_(True))).where(
            KnowledgeEventRow.owner_uid == uid
        )
    ).one()
    if not answered:
        return say(s, "score_none")
    weak = sorted(
        (st for st in states(db, uid).values() if label(st.p_mastery, st.answers) != "secure"),
        key=lambda st: st.p_mastery,
    )
    detail = say(s, "weakest", concept=concept_name(weak[0].concept_id)) if weak else ""
    return say(s, "score", correct=correct, answered=answered, detail=detail)


async def ask(request: Request, db, s: SubscriberRow, question: str) -> str:
    """Maths first (the safe solver), otherwise the book's own words from local retrieval.
    Extractive only: no generation, no paid call."""
    from services.api.math_solver import MathInputError, solve
    from services.api.reader import evidence
    from services.api.sources import RevisionRow

    try:
        sol = solve(question, s.language)
        return f"{sol.answer}. " + "; ".join(sol.steps[:3])
    except (MathInputError, Exception):  # not a maths problem: ask the book
        pass
    if not s.revision_id:
        return say(s, "no_subject")
    r = db.get(RevisionRow, s.revision_id)
    from services.api.sources import ChapterRow

    chapters = [c.id for c in db.scalars(select(ChapterRow).where(ChapterRow.revision_id == r.id))]
    records = evidence(db, r, chapters)
    retriever = getattr(request.app.state, "retriever", None)
    if retriever is None or not records:
        return say(s, "ask_none")
    correction = False
    if hasattr(retriever, "plan"):
        plan = await retriever.plan(question, records)
        found, correction = plan.context.evidence, plan.misconception
    else:
        found = retriever.retrieve(question, records)
        if hasattr(found, "__await__"):
            found = await found
    if not found:
        return say(s, "ask_none")
    from services.api.grounding import make_citation

    top = found[0]
    quote = make_citation(top).quote  # the page's exact words, integrity-checked
    sentences = [x for x in re.split(r"(?<=[.!?।])\s+", " ".join(quote.split())) if x]
    words = {w for w in re.findall(r"[\w\u0980-\u09ff]+", question.casefold()) if len(w) > 3}

    def overlap(i: int) -> tuple[int, int]:
        mine = set(re.findall(r"[\w\u0980-\u09ff]+", sentences[i].casefold()))
        return (len(words & mine), -i)

    # The book's sentence that best matches the question, with the one before it for context
    # (extractive: the page's own words, in reading order).
    top_i = max(range(len(sentences)), key=overlap)
    best = [i for i in (top_i - 1, top_i) if i >= 0]
    text = " ".join(sentences[i] for i in best)
    prefix = say(s, "ask_correction") if correction else ""
    return f"{prefix}{text} (p.{top.page.printed_page_label})"


# --- SMS command engine -------------------------------------------------------------------

COMMAND = re.compile(r"^\s*([A-Za-z]+)\b\s*(.*)$", re.S)


def subscriber(db, address: str) -> SubscriberRow:
    sid = subscriber_id(address)
    s = db.get(SubscriberRow, sid)
    if s is None:
        s = SubscriberRow(id=sid, address=address, opted_in=True, opted_out_at=None, language="en",
                          grade=None, revision_id=None, chapter_id=None, pending_question_id=None,
                          pending_attempt_id=None, linked_uid=None, linked_at=None,
                          daily_quiz=False, created_at=now(), last_seen_at=now())  # fmt: skip
        db.add(s)
        db.flush()
    return s


async def handle_sms(
    request: Request, db, s: SubscriberRow, text: str, keyword: str | None
) -> tuple[str | None, str]:
    """(reply or None, command). STOP is honoured; after STOP nothing is sent except to START."""
    body = text.strip()
    if keyword and body.upper().startswith(keyword.upper()):
        body = body[len(keyword) :].strip()  # the routing keyword arrives with the message
    m = COMMAND.match(body)
    word, arg = (m.group(1).upper(), m.group(2).strip()) if m else ("", body)
    if word in ("STOP", "UNSUB", "OFF"):
        s.opted_in, s.opted_out_at, s.daily_quiz = False, now(), False
        return say(s, "stopped"), "STOP"
    if not s.opted_in:
        if word in ("START", "JOIN"):
            s.opted_in, s.opted_out_at = True, None
            return say(s, "welcome"), "START"
        return None, "IGNORED"  # opted out: silence
    if word in ("START", "JOIN", "HI", "HELLO"):
        return say(s, "welcome"), "START"
    if word == "HELP":
        return say(s, "help"), "HELP"
    if word == "LANG":
        s.language = "bn" if arg.upper().startswith(("BN", "BAN")) or "বাংলা" in arg else "en"
        s.revision_id = s.chapter_id = s.pending_question_id = s.pending_attempt_id = None
        return say(s, "lang"), "LANG"
    if word == "CLASS":
        digits = re.sub(r"\D", "", arg.translate(str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")))
        grade = int(digits) if digits else None
        if grade is None or not eligible_revisions(db, s.language, grade):
            return say(s, "no_class"), "CLASS"
        s.grade, s.revision_id, s.chapter_id = grade, None, None
        return say(s, "class_set", n=grade), "CLASS"
    if word in ("SUBJECT", "LEARN") or (word == "QUIZ" and not s.chapter_id):
        options = subjects(db, s)
        if not options:
            return say(s, "no_class"), word
        n = re.sub(r"\D", "", arg.translate(str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")))
        if word == "SUBJECT" and n and 1 <= int(n) <= len(options):
            r, c = options[int(n) - 1]
            s.revision_id, s.chapter_id, s.grade = r.id, c.id, int(r.grade_id.split("-")[1])
            return say(s, "subject_set", name=short_title(c.title)), "SUBJECT"
        listing = ", ".join(f"{i + 1} {short_title(c.title)}" for i, (_, c) in enumerate(options))
        return say(s, "subjects", list=listing), word
    if word in ("QUIZ", "NEXT"):
        q = pick_question(db, s)
        if q is None:
            return say(s, "no_questions"), word
        open_question(db, s, q)
        return format_question(q, s), word
    if word == "SCORE":
        return score_text(db, s), "SCORE"
    if word == "ASK":
        return (await ask(request, db, s, arg) if arg else say(s, "ask_empty")), "ASK"
    if word == "DAILY":
        s.daily_quiz = arg.upper().startswith("ON")
        return say(s, "daily_on" if s.daily_quiz else "daily_off"), "DAILY"
    if word == "LINK":
        return link(db, s, arg), "LINK"
    graded = grade_pending(db, s, body)  # a bare reply answers the pending question
    if graded is not None:
        return graded, "ANSWER"
    return say(s, "unknown"), "UNKNOWN"


def link(db, s: SubscriberRow, code: str) -> str:
    """Verified ownership: the code was issued to a signed-in account and arrives by SMS from
    this number. Wrong codes are rate-limited per number."""
    tries = db.scalar(
        select(func.count()).select_from(ChannelEventRow).where(
            ChannelEventRow.subscriber_id == s.id, ChannelEventRow.command == "LINK",
            ChannelEventRow.outcome == "link_failed",
            ChannelEventRow.created_at >= now() - timedelta(hours=1)))  # fmt: skip
    digits = re.sub(r"\D", "", code)
    row = db.get(LinkCodeRow, hashlib.sha256(digits.encode()).hexdigest()) if digits else None
    if tries >= LINK_TRIES_PER_HOUR or row is None or row.used_at or row.expires_at < now():
        db.add(event("sms_mo", None, s.id, "LINK", "link_failed"))
        return say(s, "link_bad")
    row.used_at = now()
    s.linked_uid, s.linked_at = row.uid, now()
    return say(s, "linked")


def event(kind, request_id, sid, command, outcome, **kw) -> ChannelEventRow:
    at = now()
    return ChannelEventRow(kind=kind, provider_request_id=request_id, subscriber_id=sid,
                           command=command, outcome=outcome, created_at=at, updated_at=at, **kw)  # fmt: skip


# --- USSD menus (plain ASCII, English edition) ----------------------------------------------

MAIN = "Adhyay learning\n1 Daily quiz\n2 Choose subject\n3 My score\n0 Exit"


def ussd_step(db, s: SubscriberRow, state: dict, key: str) -> tuple[str, bool, dict]:
    """(screen, final, new state). Database-only work: no retrieval or AI inside a session."""
    s.language = "en"  # USSD is ASCII only (encoding 440): the English edition
    node = state.get("node", "main")
    key = key.strip()
    if node == "main" or key == "":
        if key in ("", "*") or node != "main":
            return MAIN, False, {"node": "main"}
        if key == "0":
            return "Thank you for learning with Adhyay.", True, state
        if key == "3":
            return ascii_screen(score_text(db, s)) + "\n9 Back", False, {"node": "info"}
        if key == "2" or (key == "1" and not s.chapter_id):
            options = subjects(db, s)
            menu = "\n".join(
                f"{i + 1} {short_title(c.title)}" for i, (_, c) in enumerate(options[:8])
            )
            return ascii_screen(f"Choose subject\n{menu}\n9 Back"), False, {"node": "subject", "then": "quiz" if key == "1" else "main"}  # fmt: skip
        if key == "1":
            return ussd_question(db, s)
        return "Invalid option\n" + MAIN, False, {"node": "main"}
    if key == "9":
        return MAIN, False, {"node": "main"}
    if node == "subject":
        options = subjects(db, s)
        if key.isdigit() and 1 <= int(key) <= min(8, len(options)):
            r, c = options[int(key) - 1]
            s.revision_id, s.chapter_id, s.grade = r.id, c.id, int(r.grade_id.split("-")[1])
            if state.get("then") == "quiz":
                return ussd_question(db, s)
            return ascii_screen(f"Subject: {short_title(c.title)}\n1 Start quiz\n9 Back"), False, {"node": "subject_set"}  # fmt: skip
        return "Invalid option. Enter a number or 9 Back", False, state
    if node == "subject_set" and key == "1":
        return ussd_question(db, s)
    if node == "question":
        graded = grade_pending(db, s, key)
        if graded is None:
            return "Enter the option number, or 9 Back", False, state
        return ascii_screen(graded.split(" Reply NEXT")[0]) [:140] + "\n1 Next\n0 Exit", False, {"node": "feedback"}  # fmt: skip
    if node == "feedback":
        if key == "1":
            return ussd_question(db, s)
        if key == "0":
            return "Thank you for learning with Adhyay.", True, state
    if node == "info":
        return MAIN, False, {"node": "main"}
    return "Invalid option\n" + MAIN, False, {"node": "main"}


def ussd_question(db, s: SubscriberRow) -> tuple[str, bool, dict]:
    q = pick_question(db, s, kinds=("mcq", "true_false", "numeric"))
    if q is None:
        return "No questions ready here.\n9 Back", False, {"node": "info"}
    open_question(db, s, q)
    if q.options:
        opts = "\n".join(f"{i + 1} {o['text']}" for i, o in enumerate(q.options))
        screen = f"{q.prompt}\n{opts}"
    else:
        screen = f"{q.prompt}\nType a number"
    return ascii_screen(screen), False, {"node": "question"}


# --- Callbacks ----------------------------------------------------------------------------


@dataclass
class AppLinkConfig:
    application_id: str | None = None
    callback_token: str | None = None
    password: str | None = None  # only to check subscription notices; never logged
    allowed_networks: list = field(default_factory=list)
    client: AppLinkClient | None = None  # None: replies are recorded as not sent
    short_code: str | None = None
    keyword: str | None = None
    ussd_code: str | None = None
    daily_mt_limit: int = 300

    @classmethod
    def from_settings(cls, settings) -> "AppLinkConfig":
        token = settings.applink_callback_token
        nets = [ipaddress.ip_network(x.strip(), strict=False)
                for x in (settings.applink_allowed_ips or "").split(",") if x.strip()]  # fmt: skip
        client = None
        if settings.applink_send == "on":
            client = AppLinkClient(settings.applink_application_id, settings.applink_password,
                                   settings.applink_api_base)  # fmt: skip
        secret = settings.applink_password
        return cls(settings.applink_application_id, token.get_secret_value() if token else None,
                   secret.get_secret_value() if secret else None, nets, client,
                   settings.applink_short_code, settings.applink_sms_keyword,
                   settings.applink_ussd_code, settings.applink_daily_mt_limit)  # fmt: skip


def settings_of(request: Request) -> AppLinkConfig:
    return request.app.state.applink


def authorised_callback(request: Request, token: str) -> bool:
    cfg = settings_of(request)
    expected = cfg.callback_token
    if expected is None or not hmac.compare_digest(token.encode(), expected.encode()):
        return False
    if cfg.allowed_networks:
        host = request.client.host if request.client else ""
        try:
            ip = ipaddress.ip_address(host)
        except ValueError:
            return False
        return any(ip in net for net in cfg.allowed_networks)
    return True


def ack() -> JSONResponse:
    return JSONResponse(ACK)


async def sms_receive(request: Request, token: str, background: BackgroundTasks):
    if not authorised_callback(request, token):
        return JSONResponse({"statusCode": "E1313", "statusDetail": "Unknown callback."}, 404)
    try:
        mo = MoSms.model_validate(await request.json())
    except Exception:
        return ack()  # malformed: acknowledge and discard (contract)
    if mo.applicationId != settings_of(request).application_id:
        return ack()  # someone else's payload
    background.add_task(process_sms, request, mo)
    return ack()


async def _process_sms(request: Request, mo: MoSms) -> None:
    from sqlalchemy.exc import IntegrityError

    cfg = settings_of(request)
    with request.app.state.sessions() as db, db.begin():
        s = subscriber(db, mo.sourceAddress)
        try:
            with db.begin_nested():
                db.add(event("sms_mo", mo.requestId, s.id, None, "received"))
        except IntegrityError:
            log.info("applink duplicate MO %s ignored", mo.requestId)
            return
        recent = db.scalar(
            select(func.count()).select_from(ChannelEventRow).where(
                ChannelEventRow.subscriber_id == s.id, ChannelEventRow.kind == "sms_mo",
                ChannelEventRow.created_at >= now() - timedelta(hours=1)))  # fmt: skip
        s.last_seen_at = now()
        if recent > MO_PER_HOUR:
            reply, command = (say(s, "limit") if recent == MO_PER_HOUR + 1 else None), "LIMIT"
        else:
            reply, command = await handle_sms(request, db, s, mo.message, cfg.keyword)
        row = db.scalar(select(ChannelEventRow).where(
            ChannelEventRow.kind == "sms_mo", ChannelEventRow.provider_request_id == mo.requestId))  # fmt: skip
        row.command, row.outcome = command, "processed"
        if reply:
            await send_sms(request, db, s, reply, command)


async def send_sms(request: Request, db, s: SubscriberRow, text: str, command: str) -> SendResult:
    cfg = settings_of(request)
    message, segments = fit_sms(text)
    sent_today = db.scalar(
        select(func.count()).select_from(ChannelEventRow).where(
            ChannelEventRow.kind == "sms_mt", ChannelEventRow.outcome == "accepted",
            ChannelEventRow.created_at >= now() - timedelta(days=1)))  # fmt: skip
    if cfg.client is None:
        result = SendResult(outcome="not_sent", status_detail="sending disabled")
    elif sent_today >= cfg.daily_mt_limit:
        result = SendResult(outcome="not_sent", status_detail="daily limit")
    else:
        result = await cfg.client.send_sms(s.address, message)
    db.add(event("sms_mt", result.request_id, s.id, command, result.outcome,
                 status_code=result.status_code, provider_message_id=result.message_id,
                 segments=segments))  # fmt: skip
    return result


async def sms_report(request: Request, token: str):
    if not authorised_callback(request, token):
        return JSONResponse({"statusCode": "E1313", "statusDetail": "Unknown callback."}, 404)
    try:
        report = DeliveryReport.parse(await request.json())
    except Exception:
        return ack()
    with request.app.state.sessions() as db, db.begin():
        row = db.scalar(select(ChannelEventRow).where(
            ChannelEventRow.kind == "sms_mt",
            (ChannelEventRow.provider_request_id == report.requestId)
            | (ChannelEventRow.provider_message_id == report.requestId)))  # fmt: skip
        if row is not None and row.delivery_status != report.deliveryStatus:
            row.delivery_status, row.updated_at = report.deliveryStatus, now()
    return ack()  # an unknown requestId is acknowledged and ignored (not ours)


async def subscription_notify(request: Request, token: str):
    """Subscription is mandatory with SMS on AppLink; its notice is the network's word on
    whether the subscriber is registered. Mirrors it into opted_in, idempotently."""
    if not authorised_callback(request, token):
        return JSONResponse({"statusCode": "E1313", "statusDetail": "Unknown callback."}, 404)
    try:
        raw = await request.json()
        password = str(raw.pop("password", ""))  # never kept, never logged
        notice = SubscriptionNotice.model_validate(raw)
    except Exception:
        return ack()
    cfg = settings_of(request)
    if notice.applicationId != cfg.application_id:
        return ack()
    if cfg.password and not hmac.compare_digest(password.encode(), cfg.password.encode()):
        return ack()  # not from AppLink (or a wrong key): acknowledged, ignored
    key = hashlib.sha256(
        f"{notice.subscriberId}|{notice.status}|{notice.timeStamp}".encode()
    ).hexdigest()[:40]
    from sqlalchemy.exc import IntegrityError

    with request.app.state.sessions() as db, db.begin():
        s = subscriber(db, notice.subscriberId)
        try:
            with db.begin_nested():
                db.add(event("sub_notify", key, s.id, notice.status[:16], "received"))
        except IntegrityError:
            return ack()
        status = notice.status.upper()
        if status in ("REGISTERED", "TRIAL"):
            s.opted_in, s.opted_out_at = True, None
        elif status in ("UNREGISTERED", "BLOCKED", "PENDING CHARGE"):
            s.opted_in, s.opted_out_at, s.daily_quiz = False, now(), False
    return ack()


async def ussd_receive(request: Request, token: str, background: BackgroundTasks):
    if not authorised_callback(request, token):
        return JSONResponse({"statusCode": "E1313", "statusDetail": "Unknown callback."}, 404)
    try:
        msg = UssdReceive.model_validate(await request.json())
    except Exception:
        return ack()
    if msg.applicationId != settings_of(request).application_id or msg.ussdOperation not in (
        "mo-init", "mo-cont"):  # fmt: skip
        return ack()
    background.add_task(process_ussd, request, msg)
    return ack()


async def _process_ussd(request: Request, msg: UssdReceive) -> None:
    from sqlalchemy.exc import IntegrityError

    cfg = settings_of(request)
    with request.app.state.sessions() as db, db.begin():
        s = subscriber(db, msg.sourceAddress)
        try:
            with db.begin_nested():
                db.add(event("ussd_in", msg.requestId, s.id, msg.ussdOperation, "received"))
        except IntegrityError:
            return  # redelivered keypress
        if not s.opted_in:
            screen, final, state = "You have stopped Adhyay. Text START to come back.", True, {}
        else:
            row = db.get(UssdSessionRow, msg.sessionId)
            fresh = row is None or row.closed or row.updated_at < now() - SESSION_TTL
            if row is not None and row.subscriber_id != s.id:
                return  # a session id reused by another number: never cross accounts
            state = {"node": "main"} if fresh or msg.ussdOperation == "mo-init" else row.state
            key = "" if msg.ussdOperation == "mo-init" else msg.message
            # USSD keeps its own subject and pending question (English edition, ASCII): the
            # learner's SMS conversation is saved and restored around it, never mixed.
            fields = ("language", "revision_id", "chapter_id", "pending_question_id",
                      "pending_attempt_id")  # fmt: skip
            sms_state = {f: getattr(s, f) for f in fields}
            for f in fields[1:]:
                setattr(s, f, state.get(f))
            if s.revision_id and not any(
                r.id == s.revision_id for r in eligible_revisions(db, "en")
            ):
                s.revision_id = s.chapter_id = None
            screen, final, state = ussd_step(db, s, state, key)
            state = dict(state) | {f: getattr(s, f) for f in fields[1:]}
            for f, value in sms_state.items():
                setattr(s, f, value)
            if row is None:
                row = UssdSessionRow(session_id=msg.sessionId, subscriber_id=s.id, state={},
                                     closed=False, updated_at=now())  # fmt: skip
                db.add(row)
            row.state, row.closed, row.updated_at = state, final, now()
        result = (
            await cfg.client.send_ussd(msg.sessionId, s.address, ascii_screen(screen), final)
            if cfg.client
            else SendResult(outcome="not_sent", status_detail="sending disabled")
        )
        db.add(event("ussd_out", result.request_id, s.id, "FIN" if final else "CONT",
                     result.outcome, status_code=result.status_code))  # fmt: skip


SORRY = "Adhyay is having a problem right now. Please try again later."


async def process_sms(request: Request, mo: MoSms) -> None:
    """Never leave the learner in silence: a failure is rolled back, recorded and answered
    with one short apology (the original request is not retried)."""
    try:
        await _process_sms(request, mo)
    except Exception as exc:
        log.warning("applink MO %s failed: %s", mo.requestId, type(exc).__name__)
        await apologise(request, mo.sourceAddress, mo.requestId, "sms")


async def process_ussd(request: Request, msg: UssdReceive) -> None:
    try:
        await _process_ussd(request, msg)
    except Exception as exc:
        log.warning("applink USSD %s failed: %s", msg.requestId, type(exc).__name__)
        await apologise(request, msg.sourceAddress, msg.requestId, "ussd", msg.sessionId)


async def apologise(request: Request, address: str, request_id: str, channel: str, session=None):
    cfg = settings_of(request)
    try:
        with request.app.state.sessions() as db, db.begin():
            sid = subscriber_id(address)
            known = db.get(SubscriberRow, sid)
            if known is not None and not known.opted_in:
                return  # opted out: silence, even for errors
            if channel == "sms":
                result = (await cfg.client.send_sms(address, SORRY) if cfg.client
                          else SendResult(outcome="not_sent"))  # fmt: skip
                db.add(event("sms_mt", result.request_id, sid, "ERROR", result.outcome,
                             status_code=result.status_code))  # fmt: skip
            else:
                result = (await cfg.client.send_ussd(session, address, SORRY, True) if cfg.client
                          else SendResult(outcome="not_sent"))  # fmt: skip
                db.add(event("ussd_out", result.request_id, sid, "ERROR", result.outcome,
                             status_code=result.status_code))  # fmt: skip
    except Exception as exc:  # the apology is best effort
        log.warning("applink apology for %s failed: %s", request_id, type(exc).__name__)


# --- App API: Adhyay Connect ----------------------------------------------------------------


def connect_status(request: Request, user: User, db: DB):
    """Real integration state: configuration present on this server, and the latest provider
    acceptance / inbound message actually recorded - never a fabricated "connected"."""
    cfg = settings_of(request)
    subs = db.scalars(select(SubscriberRow).where(SubscriberRow.linked_uid == user.uid)).all()
    last_ok = db.scalar(select(func.max(ChannelEventRow.created_at)).where(
        ChannelEventRow.kind.in_(("sms_mt", "ussd_out")), ChannelEventRow.outcome == "accepted"))  # fmt: skip
    inbound = db.scalar(select(func.max(ChannelEventRow.created_at)).where(
        ChannelEventRow.kind.in_(("sms_mo", "ussd_in"))))  # fmt: skip
    receiving = cfg.callback_token is not None and cfg.application_id is not None
    return envelope(request, {
        "receiving_configured": receiving,
        "sending_enabled": cfg.client is not None,
        "short_code": cfg.short_code, "keyword": cfg.keyword, "ussd_code": cfg.ussd_code,
        "last_provider_acceptance": last_ok.isoformat() if last_ok else None,
        "last_inbound_message": inbound.isoformat() if inbound else None,
        "commands": list(COMMANDS),
        "phones": [{"phone": masked(s.address), "linked_at": s.linked_at.isoformat(),
                    "opted_in": s.opted_in, "daily_quiz": s.daily_quiz} for s in subs],
    })  # fmt: skip


def connect_link_code(request: Request, user: User, db: DB):
    owner_lock(db, user.uid)
    live = db.scalar(select(func.count()).select_from(LinkCodeRow).where(
        LinkCodeRow.uid == user.uid, LinkCodeRow.expires_at >= now(), LinkCodeRow.used_at.is_(None)))  # fmt: skip
    if live >= 3:
        raise ApiError(429, ErrorCode.quota_exceeded, "Use one of your current codes.")
    code = f"{secrets.randbelow(10**6):06d}"
    while db.get(LinkCodeRow, hashlib.sha256(code.encode()).hexdigest()) is not None:
        code = f"{secrets.randbelow(10**6):06d}"
    db.add(LinkCodeRow(code_hash=hashlib.sha256(code.encode()).hexdigest(), uid=user.uid,
                       expires_at=now() + LINK_TTL, used_at=None))  # fmt: skip
    db.flush()
    cfg = settings_of(request)
    return JSONResponse(envelope(request, {
        "code": code, "expires_in_seconds": int(LINK_TTL.total_seconds()),
        "sms_text": f"{cfg.keyword + ' ' if cfg.keyword else ''}LINK {code}",
        "short_code": cfg.short_code}), 201)  # fmt: skip


def connect_history(request: Request, user: User, db: DB):
    ids = [
        s.id for s in db.scalars(select(SubscriberRow).where(SubscriberRow.linked_uid == user.uid))
    ]
    rows = db.scalars(
        select(ChannelEventRow).where(ChannelEventRow.subscriber_id.in_(ids))
        .order_by(ChannelEventRow.created_at.desc(), ChannelEventRow.id.desc()).limit(50)
    ).all() if ids else []  # fmt: skip
    items = [{"channel": "ussd" if e.kind.startswith("ussd") else "sms",
              "direction": "in" if e.kind in ("sms_mo", "ussd_in") else "out",
              "command": e.command, "outcome": e.outcome, "delivery_status": e.delivery_status,
              "at": e.created_at.isoformat()} for e in rows]  # fmt: skip
    return envelope(request, {"items": items, "next_cursor": None})


def connect_preferences(request: Request, user: User, db: DB, body: ConnectPreferences):
    owner_lock(db, user.uid)
    subs = db.scalars(select(SubscriberRow).where(SubscriberRow.linked_uid == user.uid)).all()
    if not subs:
        raise ApiError(404, ErrorCode.not_found, "No phone is linked to this account.")
    for s in subs:
        if body.opted_in is False:  # opting back in happens from the phone itself (START)
            s.opted_in, s.opted_out_at, s.daily_quiz = False, now(), False
        if body.daily_quiz is not None:
            s.daily_quiz = body.daily_quiz and s.opted_in
        if body.unlink:
            s.linked_uid = s.linked_at = None
    db.flush()
    return connect_status(request, user, db)


COMMANDS = ("HELP", "LANG EN", "LANG BN", "CLASS 6", "SUBJECT", "QUIZ", "NEXT", "ASK", "SCORE",
            "DAILY ON", "DAILY OFF", "LINK", "STOP", "START")  # fmt: skip

HANDLERS = dict(
    getConnectStatus=connect_status,
    createConnectLinkCode=connect_link_code,
    listConnectHistory=connect_history,
    updateConnectPreferences=connect_preferences,
)
