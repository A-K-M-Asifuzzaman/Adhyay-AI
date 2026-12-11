"""Conditional source rights: who may do what with which exact book file, when, and how.

A **grant** permits one use of one exact file (book ID plus the PDF's SHA-256), from one rights
holder, on written evidence:

- `local_processing`: OCR, chunking, import, review material, local indexing and retrieval;
- `third_party_ai`: sending text to the named processors (for example `openai`);
- `student_display`: showing excerpts (and, if allowed, whole pages) to the grant's audience;
- `redistribution`: offline packs on learners' devices and full PDF download, each allowed
  separately.

A grant's **basis** is either `holder_grant` (written permission from the rights holder) or
`statutory_exception` (an act the law itself permits, e.g. Copyright Act 2023 s.70(1) *as
specified in its rules*). A statutory basis must cite the exact provision in force (act,
section and the rule that specifies the purpose and conditions) as its evidence, names the
statute as its holder, and is otherwise the same: one book, one use, one file, no wildcard.

Everything not granted is denied. That includes an absent, future, expired or revoked grant,
the wrong audience or processor, and two grants active at once for the same use (ambiguous).
A new edition is a new file with no grants. Grants are recorded one book at a time; there is
no wildcard. They are never edited except to revoke them.
"""

import re
from dataclasses import dataclass
from datetime import UTC, datetime

from sqlalchemy import (
    JSON,
    Boolean,
    CheckConstraint,
    DateTime,
    Integer,
    String,
    Text,
    func,
    select,
)
from sqlalchemy.orm import Mapped, Session, mapped_column, object_session

from services.api.db import Base

BASES = ("holder_grant", "statutory_exception")
USES = ("local_processing", "third_party_ai", "student_display", "redistribution")
# Narrowest first: a grant for an audience also covers every narrower one.
AUDIENCES = ("project_team", "pilot_testers", "all_learners")
DEFAULT_AUDIENCE = "all_learners"  # a deployment that says nothing is treated as public


# Display terms a grant must state, enforced here, in record() and when serving
# (display_complete): whole pages carry no aggregate allowance; excerpts only state the
# per-answer limit, the aggregate allowance and its period, with the allowance at least one
# answer's worth. Nothing is assumed for a term the holder did not state.
MAX_ALLOWANCE_HOURS = 24 * 366
EXCERPT_PERIOD_SQL = f"excerpt_allowance_hours IS NULL OR excerpt_allowance_hours BETWEEN 1 AND {MAX_ALLOWANCE_HOURS}"
EXCERPT_TERMS_SQL = (
    "use <> 'student_display'"
    " OR (full_page_display AND max_total_excerpt_chars IS NULL"
    " AND excerpt_allowance_hours IS NULL)"
    " OR (NOT full_page_display AND max_excerpt_chars IS NOT NULL"
    " AND max_total_excerpt_chars IS NOT NULL AND excerpt_allowance_hours IS NOT NULL"
    " AND max_total_excerpt_chars >= max_excerpt_chars)"
)


# Section 70(1) of the Copyright Act 2023 exempts only acts "as specified in the rules", so a
# statutory basis must name a section and a rule, not just the act.
STATUTORY_CITATION = re.compile(
    r"(?=.*(?:section|sec\.|s\.|ধারা)\s*\d)(?=.*(?:rule|r\.|বিধি|বিধিমালা))", re.I | re.S
)


class GrantRow(Base):
    __tablename__ = "source_grants"
    __table_args__ = (
        CheckConstraint(f"use IN {USES}", name="use"),
        CheckConstraint(f"basis IN {BASES}", name="basis"),
        CheckConstraint(f"audience IN {AUDIENCES}", name="audience"),
        CheckConstraint("expires_at IS NULL OR expires_at > effective_from", name="window"),
        CheckConstraint("max_excerpt_chars IS NULL OR max_excerpt_chars > 0", name="excerpt"),
        CheckConstraint(
            "max_total_excerpt_chars IS NULL OR max_total_excerpt_chars > 0", name="excerpt_total"
        ),
        CheckConstraint(EXCERPT_PERIOD_SQL, name="excerpt_period"),
        CheckConstraint(EXCERPT_TERMS_SQL, name="excerpt_terms"),
        CheckConstraint("use <> 'third_party_ai' OR processors IS NOT NULL", name="processors"),
        CheckConstraint(
            "(revoked_at IS NULL) = (revoked_by IS NULL AND revocation_reason IS NULL)",
            name="revocation",
        ),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    book_id: Mapped[str] = mapped_column(String(128), index=True)
    source_sha256: Mapped[str] = mapped_column(String(64))
    use: Mapped[str] = mapped_column(String(32))
    rights_holder: Mapped[str] = mapped_column(String(200))
    basis: Mapped[str] = mapped_column(
        String(32), default="holder_grant", server_default="holder_grant"
    )
    evidence_reference: Mapped[str] = mapped_column(Text)
    effective_from: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    expires_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    audience: Mapped[str] = mapped_column(String(32))
    max_excerpt_chars: Mapped[int | None] = mapped_column(Integer, nullable=True)
    # Excerpts only: quoted characters one learner may receive from this file per
    # excerpt_allowance_hours, both as stated by the holder (required; see display_complete).
    max_total_excerpt_chars: Mapped[int | None] = mapped_column(Integer, nullable=True)
    excerpt_allowance_hours: Mapped[int | None] = mapped_column(Integer, nullable=True)
    full_page_display: Mapped[bool] = mapped_column(Boolean, default=False)
    attribution: Mapped[str | None] = mapped_column(Text, nullable=True)
    processors: Mapped[list | None] = mapped_column(JSON, nullable=True)
    pdf_download: Mapped[bool] = mapped_column(Boolean, default=False)
    offline_packs: Mapped[bool] = mapped_column(Boolean, default=False)
    restrictions: Mapped[str | None] = mapped_column(Text, nullable=True)
    recorded_by: Mapped[str] = mapped_column(String(200))
    recorded_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    revoked_by: Mapped[str | None] = mapped_column(String(200), nullable=True)
    revocation_reason: Mapped[str | None] = mapped_column(Text, nullable=True)


class RightsError(ValueError):
    pass


def now() -> datetime:
    return datetime.now(UTC)


def covers(granted: str, wanted: str) -> bool:
    return AUDIENCES.index(wanted) <= AUDIENCES.index(granted)


def active_at(g: GrantRow, at: datetime) -> bool:
    return (
        g.effective_from <= at
        and (g.expires_at is None or at < g.expires_at)
        and (g.revoked_at is None or at < g.revoked_at)
    )


def grants(db: Session, book_id: str, sha: str, use: str) -> list[GrantRow]:
    return list(
        db.scalars(
            select(GrantRow)
            .where(GrantRow.book_id == book_id, GrantRow.source_sha256 == sha, GrantRow.use == use)
            .order_by(GrantRow.id)
            # Reload rows this session already holds: a revocation committed meanwhile must
            # be seen by a fresh check.
            .execution_options(populate_existing=True)
        )
    )


def grant_for(
    db: Session,
    book_id: str,
    sha: str,
    use: str,
    *,
    audience: str | None = None,
    processor: str | None = None,
    at: datetime | None = None,
    fresh: bool = False,
) -> GrantRow | None:
    """The single grant that permits this use now, or None (deny). Cached per session unless
    `fresh` (used to re-check after slow work, in case a revocation landed meanwhile)."""
    if use not in USES:
        raise RightsError(f"unknown use {use}")
    cache = db.info.setdefault("grants", {})
    key = (book_id, sha, use)
    if fresh or key not in cache:
        cache[key] = grants(db, book_id, sha, use)
    return pick(cache[key], use, audience=audience, processor=processor, at=at)


def pick(
    rows: list[GrantRow],
    use: str,
    *,
    audience: str | None = None,
    processor: str | None = None,
    at: datetime | None = None,
) -> GrantRow | None:
    at = at or now()
    live = [g for g in rows if g.use == use and active_at(g, at)]
    if len(live) != 1:  # none, or two at once: ambiguous, so deny
        return None
    g = live[0]
    if audience is not None and not covers(g.audience, audience):
        return None
    if use == "third_party_ai" and (processor is None or processor not in (g.processors or [])):
        return None
    return g


def forget_cache(db: Session) -> None:
    db.info.pop("grants", None)


def audience_of(db: Session | None) -> str:
    return (db.info.get("audience") if db is not None else None) or DEFAULT_AUDIENCE


def grant_of(r, use: str, **kw) -> GrantRow | None:
    """What permits this use of this revision now: a recorded grant, or else the basis the
    central content policy gives (services.api.content_policy), such as the learner's own
    copy. The recorded-grant rules below are unchanged; the policy only adds bases."""
    from services.api import content_policy, library

    g = _recorded(r, use, **kw)
    if g is None and content_policy.basis(r.source_kind, use) == content_policy.LEARNER_COPY:
        return content_policy.LearnerCopy(use, r.source_kind) if library.holds(r) else None
    return g


def _recorded(r, use: str, **kw) -> GrantRow | None:
    db = object_session(r)
    if use in ("student_display", "redistribution"):
        kw.setdefault("audience", audience_of(db))
    if db is None:
        # A revision outside any session (built in memory, as unit tests do) has only the
        # grants attached to it explicitly, and otherwise none.
        kw.pop("fresh", None)
        rows = [
            g
            for g in getattr(r, "attached_grants", [])
            if (g.book_id, g.source_sha256) == (r.book_id, r.source_sha256)
        ]
        return pick(rows, use, **kw)
    return grant_for(db, r.book_id, r.source_sha256, use, **kw)


MAX_ATTRIBUTION = 500
# Bidirectional embedding, override and isolate controls: they reorder how text is drawn,
# so wording containing them could display differently from what was recorded.
BIDI_CONTROLS = {*range(0x202A, 0x202F), *range(0x2066, 0x206A)}


# Characters that draw nothing. Directional marks (LRM, RLM, ALM) and joiners (ZWJ, ZWNJ,
# which Bangla conjuncts need) are allowed inside wording: marks only settle the direction
# of neutral characters and cannot reorder words. Wording made of nothing but these would
# display as an empty credit, so at least one visible character is required. The app
# (source_credit.dart) uses the same set.
INVISIBLE = {
    0x00AD, 0x061C, 0x180E, *range(0x200B, 0x2010), *range(0x2060, 0x2065),
    *range(0x2066, 0x2070), 0xFEFF,
}  # fmt: skip


def valid_attribution(text: str | None) -> bool:
    """Wording that can be shown as given: bounded, no control characters, no bidirectional
    embedding, override or isolate controls, and at least one visible character. Bangla,
    English, Arabic and other ordinary text is unaffected."""
    return (
        isinstance(text, str)
        and len(text) <= MAX_ATTRIBUTION
        and not any(ord(ch) < 32 or 127 <= ord(ch) < 160 or ord(ch) in BIDI_CONTROLS for ch in text)
        and any(not ch.isspace() and ord(ch) not in INVISIBLE for ch in text)
    )


def student_visible(r, **kw) -> bool:
    """May this request's learner see this revision's text and pages? A book from an
    external rights holder is shown only with its attribution: a display basis without valid
    attribution wording fails closed."""
    d = grant_of(r, "student_display", **kw)
    return (
        bool(r.approved)
        and r.technical_status == "technically_validated"
        and d is not None
        and display_complete(d)
        and (r.source_kind != "official_pdf" or valid_attribution(d.attribution))
    )


def display_problem(
    full_page_display: bool,
    max_excerpt_chars: int | None,
    max_total_excerpt_chars: int | None,
    excerpt_allowance_hours: int | None,
) -> str | None:
    """Why these display terms cannot be served as stated, or None. Same rule as the
    excerpt_terms constraint; applied when recording and again when serving."""
    for name, value in (
        ("max_excerpt_chars", max_excerpt_chars),
        ("max_total_excerpt_chars", max_total_excerpt_chars),
        ("excerpt_allowance_hours", excerpt_allowance_hours),
    ):
        if value is not None and (isinstance(value, bool) or not isinstance(value, int)):
            return f"{name} must be a whole number"
        if value is not None and value <= 0:
            return f"{name} must be positive"
    if excerpt_allowance_hours is not None and excerpt_allowance_hours > MAX_ALLOWANCE_HOURS:
        return f"excerpt_allowance_hours must be at most {MAX_ALLOWANCE_HOURS}"
    if full_page_display:
        if max_total_excerpt_chars is not None or excerpt_allowance_hours is not None:
            return "a whole-page grant states no excerpt allowance; record what the holder gave"
        return None
    missing = [
        name
        for name, value in (
            ("max_excerpt_chars", max_excerpt_chars),
            ("max_total_excerpt_chars", max_total_excerpt_chars),
            ("excerpt_allowance_hours", excerpt_allowance_hours),
        )
        if value is None
    ]
    if missing:
        return f"an excerpts-only grant states the holder's {', '.join(missing)}"
    if max_total_excerpt_chars < max_excerpt_chars:
        return "the aggregate allowance is smaller than one answer's excerpt limit"
    return None


def display_complete(d) -> bool:
    """A display grant whose terms are complete. Grants recorded before these terms were
    required, without them, are kept as evidence but never served."""
    return (
        display_problem(
            bool(d.full_page_display),
            d.max_excerpt_chars,
            d.max_total_excerpt_chars,
            d.excerpt_allowance_hours,
        )
        is None
    )


def may_retrieve(r, **kw) -> bool:
    """May the server search and quote this revision for a learner (local processing plus
    display)?"""
    return student_visible(r, **kw) and grant_of(r, "local_processing", **kw) is not None


def may_send_to_ai(r, processor: str = "openai", **kw) -> bool:
    return (
        r.technical_status == "technically_validated"
        and grant_of(r, "third_party_ai", processor=processor, **kw) is not None
    )


def _whole_book(r, term: str, **kw) -> bool:
    """Both an offline pack and the PDF put whole pages on the device: they need display with
    whole pages, plus the redistribution term asked for. Neither implies the other."""
    g = grant_of(r, "redistribution", **kw)
    return (
        student_visible(r, **kw)
        and full_pages(r, **kw)
        and g is not None
        and bool(getattr(g, term))
    )


def may_offline(r, **kw) -> bool:
    return _whole_book(r, "offline_packs", **kw)


def may_download_pdf(r, **kw) -> bool:
    return _whole_book(r, "pdf_download", **kw)


def pdf_linked(r, **kw) -> bool:
    """May the device be pointed at the original PDF? An official book: yes, at NCTB's own
    download (the device fetches it there and checks its hash; this API never sends it).
    Anything else: only when this API may send it."""
    return r.source_kind == "official_pdf" or may_download_pdf(r, **kw)


def learner_copy(r) -> bool:
    """Is this revision shown to the learner on the learner-copy basis (content_policy)?"""
    return getattr(grant_of(r, "student_display"), "basis", None) == "learner_copy"


def full_pages(r, **kw) -> bool:
    """May whole pages (page text, sections) be shown, rather than limited excerpts?"""
    d = grant_of(r, "student_display", **kw)
    return d is not None and display_complete(d) and d.full_page_display


@dataclass(frozen=True)
class DisplayTerms:
    max_excerpt_chars: int | None
    attribution: str | None
    full_pages: bool = False
    max_total_excerpt_chars: int | None = None
    allowance_hours: int | None = None


def display_terms(r, **kw) -> DisplayTerms | None:
    """The display terms in force, or None: no grant, or one whose terms are incomplete."""
    d = grant_of(r, "student_display", **kw)
    if d is None or not display_complete(d):
        return None
    return DisplayTerms(
        d.max_excerpt_chars,
        d.attribution,
        d.full_page_display,
        d.max_total_excerpt_chars,
        d.excerpt_allowance_hours,
    )


@dataclass(frozen=True)
class Allowance:
    chars: int
    hours: int


def excerpt_allowance(terms: DisplayTerms) -> Allowance | None:
    """What one learner may gather from this file, exactly as the holder stated it; None
    when whole pages are permitted (the whole text is then the learner's to read). There is
    no default: incomplete excerpts-only terms are never served (display_complete)."""
    if terms.full_pages:
        return None
    if terms.max_total_excerpt_chars is None or terms.allowance_hours is None:
        raise RightsError("excerpts-only terms without the holder's allowance are not served")
    return Allowance(terms.max_total_excerpt_chars, terms.allowance_hours)


def lifecycle(r) -> str:
    """One label for the workflow, derived from validation and the current grants."""
    if student_visible(r):
        return "published"
    if any(grant_of(r, u, processor="openai") for u in USES):
        return "approved_for_specific_use"
    if r.technical_status == "technically_validated":
        return "rights_pending"
    return r.technical_status


def record(
    db: Session,
    *,
    book_id: str,
    source_sha256: str,
    use: str,
    rights_holder: str,
    evidence_reference: str,
    effective_from: datetime,
    recorded_by: str,
    audience: str = "project_team",
    expires_at: datetime | None = None,
    max_excerpt_chars: int | None = None,
    max_total_excerpt_chars: int | None = None,
    excerpt_allowance_hours: int | None = None,
    full_page_display: bool = False,
    attribution: str | None = None,
    processors: list[str] | None = None,
    pdf_download: bool = False,
    offline_packs: bool = False,
    restrictions: str | None = None,
    basis: str = "holder_grant",
) -> GrantRow:
    """Record one grant for one exact file. Refuses incomplete grants and any overlap with a
    grant for the same use that is not revoked (renewals start when the old grant ends)."""
    for name, value in (
        ("rights_holder", rights_holder),
        ("evidence_reference", evidence_reference),
        ("recorded_by", recorded_by),
        ("book_id", book_id),
    ):
        if not (value or "").strip():
            raise RightsError(f"a grant needs {name}")
    if use not in USES:
        raise RightsError(f"use must be one of {USES}")
    if basis not in BASES:
        raise RightsError(f"basis must be one of {BASES}")
    if basis == "statutory_exception" and not STATUTORY_CITATION.search(evidence_reference):
        raise RightsError(
            "a statutory basis cites the provision in force: the act's section and the rule"
            " (বিধি / rule) that specifies the permitted purpose and conditions"
        )
    if audience not in AUDIENCES:
        raise RightsError(f"audience must be one of {AUDIENCES}")
    if len(source_sha256 or "") != 64:
        raise RightsError("a grant names the exact file by its SHA-256")
    if effective_from.tzinfo is None or (expires_at is not None and expires_at.tzinfo is None):
        raise RightsError("dates need a time zone")
    if expires_at is not None and expires_at <= effective_from:
        raise RightsError("a grant must end after it starts")
    if use == "third_party_ai" and not processors:
        raise RightsError("a third-party AI grant names its processors")
    if use != "third_party_ai" and processors:
        raise RightsError("only a third-party AI grant names processors")
    if use != "student_display" and (
        max_excerpt_chars is not None
        or max_total_excerpt_chars is not None
        or excerpt_allowance_hours is not None
        or full_page_display
        or attribution
    ):
        raise RightsError("excerpt, page and attribution terms belong to a display grant")
    if use != "redistribution" and (pdf_download or offline_packs):
        raise RightsError("PDF download and offline packs belong to a redistribution grant")
    if use == "redistribution" and not (pdf_download or offline_packs):
        raise RightsError("a redistribution grant allows offline packs, PDF download or both")
    if attribution is not None and not valid_attribution(attribution):
        raise RightsError(
            f"attribution must be 1-{MAX_ATTRIBUTION} printable characters, as given by the holder"
        )
    if use == "student_display" and (
        problem := display_problem(
            full_page_display, max_excerpt_chars, max_total_excerpt_chars, excerpt_allowance_hours
        )
    ):
        raise RightsError(problem)
    end = expires_at or datetime.max.replace(tzinfo=UTC)
    for g in grants(db, book_id, source_sha256, use):
        if g.revoked_at is not None:
            continue
        g_end = g.expires_at or datetime.max.replace(tzinfo=UTC)
        if g.effective_from < end and effective_from < g_end:
            raise RightsError(f"overlaps grant {g.id}; revoke it or start after it ends")
    row = GrantRow(
        book_id=book_id,
        source_sha256=source_sha256,
        use=use,
        rights_holder=rights_holder,
        evidence_reference=evidence_reference,
        effective_from=effective_from,
        expires_at=expires_at,
        audience=audience,
        max_excerpt_chars=max_excerpt_chars,
        max_total_excerpt_chars=max_total_excerpt_chars,
        excerpt_allowance_hours=excerpt_allowance_hours,
        full_page_display=full_page_display,
        attribution=attribution,
        processors=processors,
        pdf_download=pdf_download,
        offline_packs=offline_packs,
        restrictions=restrictions,
        recorded_by=recorded_by,
        basis=basis,
    )
    db.add(row)
    db.flush()
    forget_cache(db)
    return row


def revoke(db: Session, grant_id: int, revoked_by: str, reason: str, at: datetime | None = None):
    g = db.get(GrantRow, grant_id)
    if g is None:
        raise RightsError(f"no grant {grant_id}")
    if not revoked_by.strip() or not reason.strip():
        raise RightsError("a revocation needs a name and a reason")
    if g.revoked_at is not None:
        raise RightsError(f"grant {grant_id} is already revoked")
    g.revoked_at, g.revoked_by, g.revocation_reason = at or now(), revoked_by, reason
    db.flush()
    forget_cache(db)
    return g


SELF_AUTHORED_HOLDER = "Adhyay project team (self-authored content)"


SELF_AUTHORED_TERMS = {
    "local_processing": {},
    "third_party_ai": {"processors": ["openai"]},
    "student_display": {"audience": "all_learners", "full_page_display": True},
    "redistribution": {"audience": "all_learners", "pdf_download": True, "offline_packs": True},
}


def self_authored(db: Session | None, book_id: str, sha: str, recorded_by: str = "seed"):
    """The team's own demonstration books: every use, for everyone, with no end date. With no
    session, returns the grants unsaved (to attach to an in-memory revision)."""
    common = dict(
        book_id=book_id,
        source_sha256=sha,
        rights_holder=SELF_AUTHORED_HOLDER,
        evidence_reference="Written by the project team; no third-party material",
        effective_from=datetime(2026, 1, 1, tzinfo=UTC),
        recorded_by=recorded_by,
    )
    if db is None:
        base = {
            "audience": "project_team",
            "full_page_display": False,
            "pdf_download": False,
            "offline_packs": False,
        }
        return [
            GrantRow(use=use, **common, **(base | terms))
            for use, terms in SELF_AUTHORED_TERMS.items()
        ]
    return [record(db, use=use, **common, **terms) for use, terms in SELF_AUTHORED_TERMS.items()]


def visible_excerpt_chars(answer) -> int:
    """Textbook characters disclosed by a whole answer: every distinct citation quote. A
    verbatim (excerpt_only) claim is verified to equal its quote, so it is counted once;
    generated wording is the model's own and is not counted."""
    return sum(len(c.quote) for c in answer.citations)


def presented(citation, r):
    """A verified citation as the revision's current grants let it be shown: with the
    required attribution, and with no link to the PDF unless the PDF may be downloaded.
    Applied after verification, so stored citations stay comparable with their source."""
    terms = display_terms(r)
    return citation.model_copy(
        update={
            "attribution": terms.attribution if terms else None,
            "pdf_asset_path": citation.pdf_asset_path if pdf_linked(r) else None,
        }
    )


def _pages(answer) -> str:
    return ", ".join(
        sorted({c.printed_page_label or f"PDF {c.pdf_page_index + 1}" for c in answer.citations})
    )


def keep_within(answer, limit, language, note, *, free=frozenset(), only=None):
    """Whole claims, in order, while the quotes they add fit: a claim's cost is the length
    of its citations not already used in this answer and not in `free` (excerpts the learner
    already holds). With `only`, a claim citing anything outside it is dropped. A quote is
    never cut, which would no longer match its page. Unchanged if everything fits."""
    by_id = {c.id: c for c in answer.citations}
    kept, used, total = [], set(), 0
    for claim in answer.claims:
        if only is not None and not set(claim.citation_ids) <= only:
            continue
        new = [i for i in claim.citation_ids if i not in used]
        size = sum(len(by_id[i].quote) for i in new if i not in free)
        if limit is not None and total + size > limit:
            break
        kept.append(claim)
        used.update(new)
        total += size
    if len(kept) == len(answer.claims):
        return answer
    pages = _pages(answer)
    text = "\n\n".join(c.text for c in kept) or (
        f"পৃষ্ঠা {pages} দেখো।" if language == "bn" else f"See page {pages} of the textbook."
    )
    return answer.model_copy(
        update={
            "answer_status": "partial",
            "claims": kept,
            "citations": [c for c in answer.citations if c.id in used],
            "text": text,
            "limitations": [*answer.limitations, note(pages)],
        }
    )


def limit_note(limit: int, language: str):
    if language == "bn":
        return lambda pages: (
            f"এই বইয়ের অনুমতি অনুযায়ী উদ্ধৃতি সর্বোচ্চ {limit} অক্ষর; বাকিটা বইয়ের পৃষ্ঠা {pages}-এ পড়ো।"
        )
    return lambda pages: (
        f"Textbook quotations are limited to {limit} characters for this book; "
        f"read the rest on page {pages}."
    )


def allowance_note(language: str):
    if language == "bn":
        return lambda pages: (f"এই বই থেকে আজকের উদ্ধৃতির সীমা পূর্ণ হয়েছে; বইয়ের পৃষ্ঠা {pages}-এ পড়ো।")
    return lambda pages: (
        f"Today's quotation allowance for this book has been reached; read page {pages}."
    )


def issued_note(language: str):
    if language == "bn":
        return lambda pages: f"এই উত্তরের সঙ্গে দেওয়া উদ্ধৃতিগুলোই দেখানো হলো; পৃষ্ঠা {pages} দেখো।"
    return lambda pages: (
        f"Only the quotations issued with this answer are shown; see page {pages}."
    )


def apply_display_terms(answer, terms: DisplayTerms, language: str = "en", pdf: bool = True):
    """The answer as this grant lets it be shown: whole claims (with their citations) in order
    while the total excerpt length fits, and the required attribution."""
    if terms.max_excerpt_chars is not None:
        answer = keep_within(
            answer, terms.max_excerpt_chars, language, limit_note(terms.max_excerpt_chars, language)
        )
    notes = list(answer.limitations)
    if terms.attribution or not pdf:
        answer = answer.model_copy(
            update={
                "citations": [
                    c.model_copy(
                        update={
                            "attribution": terms.attribution,
                            "pdf_asset_path": c.pdf_asset_path if pdf else None,
                        }
                    )
                    for c in answer.citations
                ]
            }
        )
    if terms.attribution and terms.attribution not in notes:
        notes.append(terms.attribution)
    return answer.model_copy(update={"limitations": notes})
