"""Human review of an imported revision: assignments, review material, page decisions, grants
and validation.

    python -m services.ingestion.review assign    --database-url URL --revision ID --stage NAME \
        --assigned-by NAME --first A,B [--second C,D] [--chapter ID | --pages 0,5,9]
    python -m services.ingestion.review adjudicator --database-url URL --revision ID --page N \
        --reviewer NAME --assigned-by NAME
    python -m services.ingestion.review package   --database-url URL --blob-dir DIR \
        --revision ID --out DIR [--pages 0,5,9] [--no-images]
    python -m services.ingestion.review sheet     --database-url URL --revision ID --out FILE.csv
    python -m services.ingestion.review import    --database-url URL --package DIR|FILE.csv \
        --reviewer NAME
    python -m services.ingestion.review progress  --database-url URL --revision ID
    python -m services.ingestion.review grant     --database-url URL --revision ID --use USE \
        --rights-holder TEXT --evidence TEXT --effective-from DATE --recorded-by NAME [terms]
    python -m services.ingestion.review revoke    --database-url URL --grant ID --by NAME --reason TEXT
    python -m services.ingestion.review authorize --database-url URL --revision ID \
        --reviewer NAME --evidence TEXT [--technical-status S] [--approved true|false]
    python -m services.ingestion.review status    --database-url URL --revision ID
    python -m services.ingestion.review purge     --database-url URL --blob-dir DIR \
        --revision ID --reviewer NAME --evidence TEXT [--qdrant-path DIR] [--receipt FILE]

Packages and sheets hold textbook content (or its identity), so they are written outside the
repository (for NCTB books, under nctb-data/review/packages/), and for an official book they
need a current local-processing grant.

**Decisions.** Each reviewer's latest decision on a page is their vote. A page is accepted when
the votes agree on accept; a page the quality gate flagged (numbers, formulas, tables, labels)
needs accepts from two different people. Votes that disagree make the page *disputed*: a third
person, assigned as adjudicator and with no earlier vote on that page, settles it. An
adjudicator's vote settles only a real dispute; otherwise it is an ordinary vote, so it can
never replace the second reviewer. With assignments, only an assigned person may vote, in their
role. Every decision, grant, revocation and status change is kept; nothing edits the PDF or the
stored text, and a decision applies only to the exact text the reviewer saw. Nothing is
approved automatically: an OCR confidence score never stands in for a person. Corrections are
applied by importing a new revision.

**Validation is per book.** A revision becomes `technically_validated` only when every page is
accepted. Chapter progress is reported for planning, but a chapter is never approved alone.

`purge` carries out a deletion request: the revision, its pages, blocks, assignments, review
trail, tutor and practice records quoting it, its vectors and (if no other revision uses it) its
PDF. Its grants are revoked, not deleted, and a receipt is returned.
"""

import argparse
import json
import subprocess
from collections import Counter
from datetime import datetime
from pathlib import Path

from sqlalchemy import select, text
from sqlalchemy.orm import Session

from services.api import catalog, rights, sources  # noqa: F401  (catalog registers grades)
from services.api.sources import (
    AssignmentRow,
    BlockRow,
    ChapterRow,
    PageRow,
    ReviewRow,
    RevisionRow,
)
from services.ingestion.quality import MATH_OPERATOR, risks

DECISIONS = {"accept": "page_accept", "correct": "page_correct", "exclude": "page_exclude"}
STATUSES = ("discovered", "downloaded", "extracted", "needs_review", "technically_validated")
STATES = ("accepted", "unreviewed", "second_check", "disputed", "corrected_or_excluded")


class ReviewError(ValueError):
    pass


def _revision(db: Session, revision_id: str) -> RevisionRow:
    r = db.get(RevisionRow, revision_id)
    if r is None:
        raise ReviewError(f"no revision {revision_id}")
    return r


def require_local(r: RevisionRow) -> None:
    if r.source_kind == "official_pdf" and rights.grant_of(r, "local_processing") is None:
        raise ReviewError("local processing of this book is not authorised: no current grant")


def flagged_pages(db: Session, revision_id: str) -> set[int]:
    """Pages with a block the quality gate did not trust (numbers, formulas, tables, labels)."""
    rows = db.execute(
        select(PageRow.pdf_page_index)
        .join(BlockRow, BlockRow.page_id == PageRow.id)
        .where(PageRow.revision_id == revision_id, BlockRow.kind == "pdf_fallback")
        .distinct()
    )
    return {i for (i,) in rows}


def assignments(db: Session, revision_id: str) -> dict[int, dict[str, str]]:
    """page -> {reviewer: role}"""
    out: dict[int, dict[str, str]] = {}
    for a in db.scalars(select(AssignmentRow).where(AssignmentRow.revision_id == revision_id)):
        out.setdefault(a.pdf_page_index, {})[a.reviewer] = a.role
    return out


def assign(
    db: Session,
    revision_id: str,
    stage: str,
    assigned_by: str,
    first: list[str],
    second: list[str] | None = None,
    pages: list[int] | None = None,
) -> dict:
    """Give each page a first reviewer, and each flagged page a different second reviewer,
    round robin. Pages already assigned in a role keep their reviewer."""
    r = _revision(db, revision_id)
    if not first or not assigned_by.strip() or not stage.strip():
        raise ReviewError("an assignment needs a stage, first reviewers and who assigned them")
    second = second or []
    flagged = flagged_pages(db, revision_id)
    if flagged and not second:
        raise ReviewError("flagged pages need second reviewers")
    if set(first) & set(second):
        raise ReviewError("first and second reviewers must be different people")
    have = assignments(db, revision_id)
    made = Counter()
    targets = sorted(pages) if pages is not None else list(range(r.pdf_page_count))
    for n, i in enumerate(targets):
        roles = set(have.get(i, {}).values())
        for role, people in (("first", first), ("second", second if i in flagged else [])):
            if not people or role in roles:
                continue
            who = people[n % len(people)]
            db.add(
                AssignmentRow(
                    revision_id=r.id, pdf_page_index=i, reviewer=who, role=role, stage=stage,
                    assigned_by=assigned_by,
                )
            )  # fmt: skip
            made[role] += 1
    db.flush()
    return {"stage": stage, "pages": len(targets), "assigned": dict(made)}


def assign_adjudicator(
    db: Session, revision_id: str, page: int, reviewer: str, assigned_by: str
) -> AssignmentRow:
    if page_states(db, revision_id).get(page) != "disputed":
        raise ReviewError(f"page {page} is not disputed")
    voted = {row.reviewer for row in decisions(db, revision_id) if row.pdf_page_index == page}
    if reviewer in voted or reviewer in assignments(db, revision_id).get(page, {}):
        raise ReviewError("an adjudicator must be a third person with no part in the page yet")
    row = AssignmentRow(
        revision_id=revision_id, pdf_page_index=page, reviewer=reviewer, role="adjudicator",
        stage="adjudication", assigned_by=assigned_by,
    )  # fmt: skip
    db.add(row)
    db.flush()
    return row


def record_page(
    db: Session,
    revision_id: str,
    pdf_page_index: int,
    page_text_sha256: str,
    reviewer: str,
    decision: str,
    correction: str | None = None,
    note: str | None = None,
) -> ReviewRow:
    if not reviewer.strip():
        raise ReviewError("a review needs a named reviewer")
    if decision not in DECISIONS:
        raise ReviewError(f"decision must be one of {sorted(DECISIONS)}")
    if (decision == "correct") != bool(correction and correction.strip()):
        raise ReviewError("a correction is required for 'correct' and only for it")
    page = db.scalar(
        select(PageRow).where(
            PageRow.revision_id == revision_id, PageRow.pdf_page_index == pdf_page_index
        )
    )
    if page is None:
        raise ReviewError(f"no page {pdf_page_index} in {revision_id}")
    if page.text_sha256 != page_text_sha256:
        raise ReviewError(f"page {pdf_page_index} text changed since the package was made")
    assigned = assignments(db, revision_id).get(pdf_page_index)
    if assigned is not None and reviewer not in assigned:
        raise ReviewError(f"page {pdf_page_index} is assigned to others, not {reviewer}")
    row = ReviewRow(
        revision_id=revision_id,
        pdf_page_index=pdf_page_index,
        page_text_sha256=page_text_sha256,
        reviewer=reviewer,
        role=assigned.get(reviewer) if assigned else None,
        action=DECISIONS[decision],
        correction=correction if decision == "correct" else None,
        note=note,
    )
    db.add(row)
    db.flush()
    return row


def decisions(db: Session, revision_id: str) -> list[ReviewRow]:
    return list(
        db.scalars(
            select(ReviewRow)
            .where(ReviewRow.revision_id == revision_id, ReviewRow.action != "authorize")
            .order_by(ReviewRow.id)
        )
    )


def page_decisions(db: Session, revision_id: str) -> dict[int, str]:
    """Latest decision per page (later reviews supersede earlier ones; none are deleted)."""
    return {r.pdf_page_index: r.action for r in decisions(db, revision_id)}


def page_state(votes: dict[str, tuple[str, str | None]], flagged: bool) -> str:
    """votes: reviewer -> (their latest action, role)."""
    if not votes:
        return "unreviewed"
    ordinary = {who: a for who, (a, role) in votes.items() if role != "adjudicator"}
    judges = [a for who, (a, role) in votes.items() if role == "adjudicator"]
    disputed = len(set(ordinary.values())) > 1
    if disputed and judges:
        return "accepted" if judges[-1] == "page_accept" else "corrected_or_excluded"
    actions = set(ordinary.values()) | (set(judges) if not disputed else set())
    if len(actions) > 1:
        return "disputed"
    if actions != {"page_accept"}:
        return "corrected_or_excluded"
    accepters = len(ordinary) + (len(judges) if not disputed else 0)
    return "accepted" if accepters >= (2 if flagged else 1) else "second_check"


def page_states(db: Session, revision_id: str) -> dict[int, str]:
    r = _revision(db, revision_id)
    votes: dict[int, dict[str, tuple[str, str | None]]] = {}
    for row in decisions(db, revision_id):
        votes.setdefault(row.pdf_page_index, {})[row.reviewer] = (row.action, row.role)
    flagged = flagged_pages(db, revision_id)
    return {i: page_state(votes.get(i, {}), i in flagged) for i in range(r.pdf_page_count)}


def unaccepted(db: Session, revision_id: str) -> dict[str, list[int]]:
    """Pages that keep a revision from validation, by reason."""
    out: dict[str, list[int]] = {s: [] for s in STATES if s != "accepted"}
    for i, state in page_states(db, revision_id).items():
        if state != "accepted":
            out[state].append(i)
    return out


def progress(db: Session, revision_id: str) -> dict:
    """Review progress per chapter and for the book. Planning only: a chapter is never
    approved on its own; the book is validated when every page is accepted."""
    r = _revision(db, revision_id)
    states = page_states(db, revision_id)
    chapters = []
    for c in db.scalars(
        select(ChapterRow).where(ChapterRow.revision_id == r.id).order_by(ChapterRow.ordinal)
    ):
        idx = list(db.scalars(select(PageRow.pdf_page_index).where(PageRow.chapter_id == c.id)))
        counts = Counter(states[i] for i in idx)
        chapters.append({"chapter_id": c.id, "title": c.title, "pages": len(idx)} | {
            s: counts.get(s, 0) for s in STATES
        })  # fmt: skip
    book = Counter(states.values())
    return {
        "revision_id": r.id,
        "pages": r.pdf_page_count,
        "flagged_pages": len(flagged_pages(db, revision_id)),
        "book": {s: book.get(s, 0) for s in STATES},
        "can_validate": book.get("accepted", 0) == r.pdf_page_count,
        "chapters": chapters,
    }


def grant_summary(r: RevisionRow) -> dict:
    out = {}
    for use in rights.USES:
        g = rights.grant_of(r, use, processor="openai")
        out[use] = None if g is None else {
            "grant_id": g.id, "rights_holder": g.rights_holder, "basis": g.basis, "audience": g.audience,
            "expires_at": g.expires_at.isoformat() if g.expires_at else None,
            "max_excerpt_chars": g.max_excerpt_chars,
            "max_total_excerpt_chars": g.max_total_excerpt_chars,
            "excerpt_allowance_hours": g.excerpt_allowance_hours,
            "terms_complete": rights.display_complete(g) if use == "student_display" else None,
            "attribution": g.attribution,
            "processors": g.processors, "full_page_display": g.full_page_display,
            "pdf_download": g.pdf_download, "offline_packs": g.offline_packs,
        }  # fmt: skip
    return out


def status(db: Session, revision_id: str) -> dict:
    r = _revision(db, revision_id)
    left = unaccepted(db, revision_id)
    return {
        "revision_id": r.id,
        "source_kind": r.source_kind,
        "approved": r.approved,
        "technical_status": r.technical_status,
        "current_grants": grant_summary(r),
        "lifecycle": rights.lifecycle(r),
        "pages": r.pdf_page_count,
        "pages_reviewed": r.pdf_page_count - len(left["unreviewed"]),
        "blocking_validation": {k: len(v) for k, v in left.items()},
    }


def authorize(
    db: Session,
    revision_id: str,
    reviewer: str,
    evidence: str,
    technical_status: str | None = None,
    approved: bool | None = None,
) -> ReviewRow:
    """Change technical status or the publication switch, with a named person and written
    evidence, and append the change to the audit trail. Rights are grants (`grant`)."""
    r = _revision(db, revision_id)
    if not reviewer.strip() or not evidence.strip():
        raise ReviewError("an authorisation change needs a named reviewer and written evidence")
    if technical_status is not None and technical_status not in STATUSES:
        raise ReviewError(f"technical status must be one of {STATUSES}")
    if technical_status == "technically_validated" and r.source_kind == "official_pdf":
        left = unaccepted(db, revision_id)
        if any(left.values()):
            raise ReviewError(
                f"{len(left['unreviewed'])} pages unreviewed, "
                f"{len(left['second_check'])} flagged pages without a second reviewer, "
                f"{len(left['disputed'])} disputed and "
                f"{len(left['corrected_or_excluded'])} corrected or excluded: every page must be "
                "accepted, flagged pages by two people (import corrections as a new revision)"
            )
    changes = {}
    for key, value in (("technical_status", technical_status), ("approved", approved)):
        if value is not None and getattr(r, key) != value:
            changes[key] = [getattr(r, key), value]
            setattr(r, key, value)
    if not changes:
        raise ReviewError("nothing changes")
    row = ReviewRow(
        revision_id=revision_id, reviewer=reviewer, action="authorize", changes=changes,
        note=evidence,
    )  # fmt: skip
    db.add(row)
    db.flush()
    rights.forget_cache(db)
    return row


def grant(db: Session, revision_id: str, use: str, **terms) -> rights.GrantRow:
    """Record a grant for this revision's exact file (one book, one use)."""
    r = _revision(db, revision_id)
    if (
        use == "student_display"
        and r.source_kind == "official_pdf"
        and not terms.get("attribution")
    ):
        raise ReviewError("an external book is shown only with the holder's attribution wording")
    return rights.record(db, book_id=r.book_id, source_sha256=r.source_sha256, use=use, **terms)


def formula_lines(text: str) -> list[str]:
    return [
        line.strip()
        for line in text.splitlines()
        if line.strip() and (MATH_OPERATOR.search(line) or risks(line))
    ]


def source_pdf(r: RevisionRow) -> bytes:
    """The revision's PDF, read for review only and held to its SHA-256 (unapproved books are
    reviewed before they can be served, so the serving check does not apply)."""
    data = r.pdf_bytes if r.pdf_store != "blob" else sources.blob_path(r.source_sha256).read_bytes()
    if sources.digest(data) != r.source_sha256:
        raise ReviewError("the PDF does not match its recorded SHA-256")
    return data


def package(
    db: Session, revision_id: str, out: Path, pages: list[int] | None = None, images: bool = True
) -> int:
    """Write one JSON (and PNG) per page for a reviewer. Returns the number of pages written."""
    r = _revision(db, revision_id)
    require_local(r)
    query = select(PageRow).where(PageRow.revision_id == revision_id)
    if pages is not None:
        query = query.where(PageRow.pdf_page_index.in_(pages))
    chapters = {
        c.id: c.title for c in db.scalars(select(ChapterRow).where(ChapterRow.revision_id == r.id))
    }
    pdf = source_pdf(r) if images else None
    out.mkdir(parents=True, exist_ok=True)
    n = 0
    for page in db.scalars(query.order_by(PageRow.pdf_page_index)):
        kinds = {b.kind for b in db.scalars(select(BlockRow).where(BlockRow.page_id == page.id))}
        name = f"page-{page.pdf_page_index:04d}"
        if pdf is not None:
            subprocess.run(
                ["pdftoppm", "-r", "150", "-png", "-singlefile", "-f", str(page.pdf_page_index + 1),
                 "-l", str(page.pdf_page_index + 1), "-", str(out / name)],
                input=pdf, check=True, capture_output=True, timeout=120,
            )  # fmt: skip
        item = {
            "revision_id": r.id,
            "book_id": r.book_id,
            "title": r.title,
            "medium": r.medium,
            "source_sha256": r.source_sha256,
            "pdf_page_index": page.pdf_page_index,
            "printed_page_label": page.printed_page_label,
            "chapter": chapters.get(page.chapter_id),
            "extraction_method": page.extraction_method,
            "page_text_sha256": page.text_sha256,
            "image": f"{name}.png" if pdf is not None else None,
            "quality_flags": risks(page.original_text),
            "has_unverified_blocks": "pdf_fallback" in kinds,
            "formula_lines": formula_lines(page.original_text),
            "ocr_text": page.original_text,
            "decision": "",  # accept | correct | exclude
            "correction": "",  # the full corrected page text, for 'correct'
            "note": "",
        }
        (out / f"{name}.json").write_text(json.dumps(item, ensure_ascii=False, indent=1) + "\n")
        n += 1
    return n


SHEET = (
    "revision_id",
    "pdf_page_index",
    "printed_page_label",
    "chapter",
    "page_text_sha256",
    "quality_flags",
    "needs_second_reviewer",
    "decision",
    "correction_file",
    "note",
)


def sheet(db: Session, revision_id: str, out: Path) -> int:
    """A spreadsheet of a revision's pages (identity, flags; no textbook text) for reviewers to
    fill in beside the page images. A correction goes in a text file named in correction_file,
    relative to the sheet."""
    import csv

    r = _revision(db, revision_id)
    require_local(r)
    chapters = {
        c.id: c.title for c in db.scalars(select(ChapterRow).where(ChapterRow.revision_id == r.id))
    }
    flagged = flagged_pages(db, revision_id)
    pages = db.scalars(
        select(PageRow).where(PageRow.revision_id == r.id).order_by(PageRow.pdf_page_index)
    )
    with out.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, SHEET)
        w.writeheader()
        n = 0
        for page in pages:
            w.writerow(
                {
                    "revision_id": r.id,
                    "pdf_page_index": page.pdf_page_index,
                    "printed_page_label": page.printed_page_label,
                    "chapter": chapters.get(page.chapter_id, ""),
                    "page_text_sha256": page.text_sha256,
                    "quality_flags": " ".join(risks(page.original_text)),
                    "needs_second_reviewer": "yes" if page.pdf_page_index in flagged else "",
                    "decision": "",
                    "correction_file": "",
                    "note": "",
                }
            )
            n += 1
    return n


def sheet_items(path: Path) -> list[dict]:
    import csv

    with path.open(newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    out = []
    for row in rows:
        correction = None
        if row.get("correction_file"):
            correction = (path.parent / row["correction_file"]).read_text(encoding="utf-8")
        out.append(
            row
            | {
                "pdf_page_index": int(row["pdf_page_index"]),
                "decision": row.get("decision", "").strip().lower(),
                "correction": correction,
            }
        )
    return out


def import_package(db: Session, path: Path, reviewer: str) -> dict:
    """Record every filled-in decision in a package folder or a review sheet (.csv); blank ones
    are left unreviewed."""
    done = skipped = 0
    if path.suffix == ".csv":
        items = sheet_items(path)
    else:
        items = [json.loads(f.read_text()) for f in sorted(path.glob("page-*.json"))]
    for item in items:
        if not item.get("decision"):
            skipped += 1
            continue
        record_page(
            db,
            item["revision_id"],
            item["pdf_page_index"],
            item["page_text_sha256"],
            reviewer,
            item["decision"],
            item.get("correction") or None,
            item.get("note") or None,
        )
        done += 1
    return {"recorded": done, "left_unreviewed": skipped}


def forget_vectors(client, revision_id: str, token: str | None) -> int:
    """Delete the revision's vectors from every collection (app collections store the revision,
    ingestion collections the book's token). Returns how many remain (0 when done)."""
    from qdrant_client import models

    keys = [("revision_id", revision_id)] + ([("token", token)] if token else [])
    flt = models.Filter(
        should=[models.FieldCondition(key=k, match=models.MatchValue(value=v)) for k, v in keys]
    )
    remaining = 0
    for c in client.get_collections().collections:
        client.delete(c.name, points_selector=flt)
        remaining += client.count(c.name, count_filter=flt, exact=True).count
    return remaining


def withdraw_vectors(db: Session, g, qdrant_path: Path) -> int:
    """Delete the vectors of every revision of the grant's file (searches never use them once
    the grant is revoked; this removes the data too)."""
    from qdrant_client import QdrantClient

    client = QdrantClient(path=str(qdrant_path))
    try:
        revisions = db.scalars(
            select(RevisionRow).where(
                RevisionRow.book_id == g.book_id, RevisionRow.source_sha256 == g.source_sha256
            )
        ).all()
        token = g.book_id.rsplit("-", 1)[-1] if g.book_id.startswith("nctb-") else None
        ids = [r.id for r in revisions] or [""]
        return sum(forget_vectors(client, rid, token) for rid in ids)
    finally:
        client.close()


def purge(db: Session, revision_id: str, reviewer: str, evidence: str, qdrant=None) -> dict:
    """Delete a revision and everything derived from it, and revoke its grants. Returns a
    receipt to keep (the review trail is deleted with the revision)."""
    from datetime import UTC

    from sqlalchemy import delete

    from services.api.practice import AnswerRow, AssessmentRow, AttemptRow, QuestionRow
    from services.api.progress import LearningEventRow
    from services.api.sources import IssuedCitationRow, TutorSessionRow, TutorTurnRow

    r = _revision(db, revision_id)
    if not reviewer.strip() or not evidence.strip():
        raise ReviewError("a deletion needs a named reviewer and written evidence")
    assessments = select(AssessmentRow.id).where(AssessmentRow.revision_id == r.id)
    attempts = select(AttemptRow.id).where(AttemptRow.assessment_id.in_(assessments))
    questions = select(QuestionRow.id).where(QuestionRow.revision_id == r.id)
    sessions = select(TutorSessionRow.id).where(TutorSessionRow.revision_id == r.id)
    pages = select(PageRow.id).where(PageRow.revision_id == r.id)
    revoked = []
    for use in rights.USES:
        for g in rights.grants(db, r.book_id, r.source_sha256, use):
            if g.revoked_at is None:
                rights.revoke(db, g.id, reviewer, f"deletion request: {evidence}")
                revoked.append(g.id)
    # Review rows are permanent except for a deletion request carried out here.
    db.execute(text("SET LOCAL adhyay.purge = 'on'"))
    counts = {}
    for name, stmt in [
        ("practice_answers", delete(AnswerRow).where(
            AnswerRow.attempt_id.in_(attempts) | AnswerRow.question_id.in_(questions))),
        ("practice_attempts", delete(AttemptRow).where(AttemptRow.id.in_(attempts))),
        ("practice_assessments", delete(AssessmentRow).where(AssessmentRow.revision_id == r.id)),
        ("practice_questions", delete(QuestionRow).where(QuestionRow.revision_id == r.id)),
        ("learning_events", delete(LearningEventRow).where(LearningEventRow.revision_id == r.id)),
        ("issued_citations", delete(IssuedCitationRow).where(
            IssuedCitationRow.turn_id.in_(
                select(TutorTurnRow.id).where(TutorTurnRow.session_id.in_(sessions))))),
        ("tutor_turns", delete(TutorTurnRow).where(TutorTurnRow.session_id.in_(sessions))),
        ("tutor_sessions", delete(TutorSessionRow).where(TutorSessionRow.revision_id == r.id)),
        ("source_blocks", delete(BlockRow).where(BlockRow.page_id.in_(pages))),
        ("source_pages", delete(PageRow).where(PageRow.revision_id == r.id)),
        ("source_chapters", delete(ChapterRow).where(ChapterRow.revision_id == r.id)),
        ("source_reviews", delete(ReviewRow).where(ReviewRow.revision_id == r.id)),
        ("review_assignments", delete(AssignmentRow).where(AssignmentRow.revision_id == r.id)),
    ]:  # fmt: skip
        counts[name] = db.execute(stmt.execution_options(synchronize_session=False)).rowcount
    sha, store = r.source_sha256, r.pdf_store
    token = r.book_id.rsplit("-", 1)[-1] if r.source_kind == "official_pdf" else None
    db.delete(r)
    db.flush()
    db.execute(text("SET LOCAL adhyay.purge = 'off'"))
    shared = db.scalar(select(RevisionRow.id).where(RevisionRow.source_sha256 == sha).limit(1))
    pdf_deleted = False
    if store == "blob" and shared is None:
        path = sources.blob_path(sha)
        if path.exists():
            path.unlink()
            pdf_deleted = True
    remaining = forget_vectors(qdrant, revision_id, token) if qdrant is not None else None
    return {
        "revision_id": revision_id,
        "source_sha256": sha,
        "deleted_at": datetime.now(UTC).isoformat(timespec="seconds"),
        "reviewer": reviewer,
        "evidence": evidence,
        "rows_deleted": counts,
        "grants_revoked": revoked,
        "pdf_deleted": pdf_deleted,
        "vectors_remaining": remaining,
    }


def main(argv=None) -> None:
    from services.api.db import make_sessions

    p = argparse.ArgumentParser(prog="services.ingestion.review")
    sub = p.add_subparsers(dest="command", required=True)
    names = ("assign", "adjudicator", "package", "sheet", "import", "progress", "grant", "revoke",
             "authorize", "status", "purge")  # fmt: skip
    for name in names:
        s = sub.add_parser(name)
        s.add_argument("--database-url", required=True)
        if name not in ("import", "revoke"):
            s.add_argument("--revision", required=True)
    asg = sub.choices["assign"]
    asg.add_argument("--stage", required=True, help="e.g. science8-stage1-chapter2")
    asg.add_argument("--assigned-by", required=True)
    asg.add_argument("--first", required=True, help="comma-separated full names")
    asg.add_argument("--second", help="comma-separated full names, different people")
    asg.add_argument("--chapter", help="assign only this chapter's pages")
    asg.add_argument("--pages", help="comma-separated PDF page indexes")
    adj = sub.choices["adjudicator"]
    adj.add_argument("--page", type=int, required=True)
    adj.add_argument("--reviewer", required=True)
    adj.add_argument("--assigned-by", required=True)
    gr = sub.choices["grant"]
    gr.add_argument("--use", required=True, choices=rights.USES)
    gr.add_argument("--rights-holder", required=True)
    gr.add_argument(
        "--evidence", required=True, help="the signed reply: reference, date, where kept"
    )
    gr.add_argument("--effective-from", required=True, help="ISO date-time with time zone")
    gr.add_argument("--expires-at", help="ISO date-time with time zone")
    gr.add_argument("--recorded-by", required=True)
    gr.add_argument("--audience", choices=rights.AUDIENCES, default="project_team")
    gr.add_argument("--max-excerpt-chars", type=int, help="per answer, as the holder states")
    gr.add_argument(
        "--max-total-excerpt-chars", type=int, help="per learner per period, as the holder states"
    )
    gr.add_argument("--excerpt-allowance-hours", type=int, help="the holder's allowance period")
    gr.add_argument("--full-page-display", action="store_true")
    gr.add_argument("--attribution")
    gr.add_argument("--processors", help="comma-separated, e.g. openai")
    gr.add_argument("--pdf-download", action="store_true")
    gr.add_argument("--offline-packs", action="store_true")
    gr.add_argument("--restrictions")
    gr.add_argument(
        "--basis", choices=rights.BASES, default="holder_grant",
        help="statutory_exception: --evidence must cite the section and the rule in force",
    )  # fmt: skip
    rv = sub.choices["revoke"]
    rv.add_argument("--grant", type=int, required=True)
    rv.add_argument("--by", required=True)
    rv.add_argument("--reason", required=True)
    rv.add_argument(
        "--qdrant-path", type=Path, help="also delete vectors made under a processing grant"
    )
    pk = sub.choices["package"]
    pk.add_argument("--blob-dir", type=Path, required=True)
    pk.add_argument("--out", type=Path, required=True)
    pk.add_argument("--pages", help="comma-separated PDF page indexes (default: all)")
    pk.add_argument("--no-images", action="store_true")
    sub.choices["sheet"].add_argument("--out", type=Path, required=True)
    im = sub.choices["import"]
    im.add_argument("--package", type=Path, required=True)
    im.add_argument("--reviewer", required=True)
    au = sub.choices["authorize"]
    au.add_argument("--reviewer", required=True)
    au.add_argument(
        "--evidence", required=True, help="who granted what, when, and where it is kept"
    )
    au.add_argument("--technical-status", choices=STATUSES)
    au.add_argument("--approved", choices=("true", "false"))
    pu = sub.choices["purge"]
    pu.add_argument("--blob-dir", type=Path, required=True)
    pu.add_argument("--reviewer", required=True)
    pu.add_argument("--evidence", required=True, help="the deletion request and who made it")
    pu.add_argument("--qdrant-path", type=Path, help="local Qdrant whose vectors to remove")
    pu.add_argument("--receipt", type=Path, help="write the receipt here as well")
    a = p.parse_args(argv)
    with make_sessions(a.database_url)() as db, db.begin():
        if a.command == "assign":
            pages = [int(x) for x in a.pages.split(",")] if a.pages else None
            if a.chapter:
                pages = list(
                    db.scalars(
                        select(PageRow.pdf_page_index).where(PageRow.chapter_id == a.chapter)
                    )
                )
            second = a.second.split(",") if a.second else None
            result = assign(
                db, a.revision, a.stage, a.assigned_by, a.first.split(","), second, pages
            )
        elif a.command == "adjudicator":
            assign_adjudicator(db, a.revision, a.page, a.reviewer, a.assigned_by)
            result = {"page": a.page, "adjudicator": a.reviewer}
        elif a.command == "progress":
            result = progress(db, a.revision)
        elif a.command == "grant":
            g = grant(
                db, a.revision, a.use, rights_holder=a.rights_holder,
                evidence_reference=a.evidence,
                effective_from=datetime.fromisoformat(a.effective_from),
                expires_at=datetime.fromisoformat(a.expires_at) if a.expires_at else None,
                recorded_by=a.recorded_by, audience=a.audience,
                max_excerpt_chars=a.max_excerpt_chars,
                max_total_excerpt_chars=a.max_total_excerpt_chars,
                excerpt_allowance_hours=a.excerpt_allowance_hours,
                full_page_display=a.full_page_display,
                attribution=a.attribution,
                processors=a.processors.split(",") if a.processors else None,
                pdf_download=a.pdf_download, offline_packs=a.offline_packs,
                restrictions=a.restrictions, basis=a.basis,
            )  # fmt: skip
            result = {"grant_id": g.id} | status(db, a.revision)
        elif a.command == "revoke":
            g = rights.revoke(db, a.grant, a.by, a.reason)
            result = {"grant_id": g.id, "revoked_at": g.revoked_at.isoformat()}
            if a.qdrant_path and g.use in ("local_processing", "third_party_ai"):
                result["vectors_remaining"] = withdraw_vectors(db, g, a.qdrant_path)
        elif a.command == "package":
            sources.BLOB_DIR = a.blob_dir
            pages = [int(x) for x in a.pages.split(",")] if a.pages else None
            result = {"pages": package(db, a.revision, a.out, pages, not a.no_images)}
        elif a.command == "sheet":
            result = {"pages": sheet(db, a.revision, a.out)}
        elif a.command == "import":
            result = import_package(db, a.package, a.reviewer)
        elif a.command == "authorize":
            approved = None if a.approved is None else a.approved == "true"
            authorize(db, a.revision, a.reviewer, a.evidence, a.technical_status, approved)
            result = status(db, a.revision)
        elif a.command == "purge":
            sources.BLOB_DIR = a.blob_dir
            qdrant = None
            if a.qdrant_path:
                from qdrant_client import QdrantClient

                qdrant = QdrantClient(path=str(a.qdrant_path))
            result = purge(db, a.revision, a.reviewer, a.evidence, qdrant)
            if a.receipt:
                a.receipt.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n")
        else:
            result = status(db, a.revision)
    print(json.dumps(result, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
