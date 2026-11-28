"""Human review of an imported revision: review packages, page decisions and authorisation.

    python -m services.ingestion.review package   --database-url URL --blob-dir DIR \
        --revision ID --out DIR [--pages 0,5,9] [--no-images]
    python -m services.ingestion.review sheet     --database-url URL --revision ID --out FILE.csv
    python -m services.ingestion.review import    --database-url URL --package DIR|FILE.csv \
        --reviewer NAME
    python -m services.ingestion.review authorize --database-url URL --revision ID \
        --reviewer NAME --evidence TEXT [--technical-status S] [--student-display granted] ...
    python -m services.ingestion.review status    --database-url URL --revision ID
    python -m services.ingestion.review purge     --database-url URL --blob-dir DIR \
        --revision ID --reviewer NAME --evidence TEXT [--qdrant-path DIR] [--receipt FILE]

A package holds, per page, the page image, its OCR text, quality flags, formula-like lines,
book identity, chapter and printed page, and blank `decision` / `correction` fields for a
person to fill in. Packages hold textbook content, so they are written outside the repository
(for NCTB books, under nctb-data/review/packages/).

Every decision and every authorisation change is appended to `source_reviews`; nothing edits
the PDF or the stored OCR text. A decision is applied only to the exact page text the reviewer
saw. Nothing is approved automatically: an OCR confidence score never stands in for a person.
A corrected or excluded page keeps its revision out of `technically_validated`; the correction
is applied by importing a new revision.

Making a review package processes the book's content, so for an official book it needs the
local-processing right. `purge` carries out a deletion request: it removes the revision, its
pages, blocks, review trail, tutor and practice records that quote it, its vectors and (if no
other revision uses it) its PDF, and writes a receipt, since the audit rows go with it.
"""

import argparse
import json
import subprocess
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from services.api import catalog, sources  # noqa: F401  (catalog registers grades)
from services.api.sources import (
    RIGHTS_COLUMNS,
    BlockRow,
    ChapterRow,
    PageRow,
    ReviewRow,
    RevisionRow,
    lifecycle,
)
from services.ingestion.quality import MATH_OPERATOR, risks

DECISIONS = {"accept": "page_accept", "correct": "page_correct", "exclude": "page_exclude"}
RIGHTS = {c.removeprefix("rights_"): c for c in RIGHTS_COLUMNS}
STATUSES = ("discovered", "downloaded", "extracted", "needs_review", "technically_validated")


class ReviewError(ValueError):
    pass


def _revision(db: Session, revision_id: str) -> RevisionRow:
    r = db.get(RevisionRow, revision_id)
    if r is None:
        raise ReviewError(f"no revision {revision_id}")
    return r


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
    row = ReviewRow(
        revision_id=revision_id,
        pdf_page_index=pdf_page_index,
        page_text_sha256=page_text_sha256,
        reviewer=reviewer,
        action=DECISIONS[decision],
        correction=correction if decision == "correct" else None,
        note=note,
    )
    db.add(row)
    db.flush()
    return row


def page_decisions(db: Session, revision_id: str) -> dict[int, str]:
    """Latest decision per page (later reviews supersede earlier ones; none are deleted)."""
    rows = db.scalars(
        select(ReviewRow)
        .where(ReviewRow.revision_id == revision_id, ReviewRow.action != "authorize")
        .order_by(ReviewRow.id)
    )
    return {r.pdf_page_index: r.action for r in rows}


def flagged_pages(db: Session, revision_id: str) -> set[int]:
    """Pages with a block the quality gate did not trust (numbers, formulas, tables, labels)."""
    rows = db.execute(
        select(PageRow.pdf_page_index)
        .join(BlockRow, BlockRow.page_id == PageRow.id)
        .where(PageRow.revision_id == revision_id, BlockRow.kind == "pdf_fallback")
        .distinct()
    )
    return {i for (i,) in rows}


def unaccepted(db: Session, revision_id: str) -> dict[str, list[int]]:
    """Pages that keep a revision from validation. A page is accepted when its latest decision is
    an accept; a flagged page needs accepts from two different people since its last
    non-accept (the second check is independent; a correct or exclude starts it over)."""
    r = _revision(db, revision_id)
    since: dict[int, set[str]] = {}
    latest: dict[int, str] = {}
    for row in db.scalars(
        select(ReviewRow)
        .where(ReviewRow.revision_id == revision_id, ReviewRow.action != "authorize")
        .order_by(ReviewRow.id)
    ):
        latest[row.pdf_page_index] = row.action
        if row.action == "page_accept":
            since.setdefault(row.pdf_page_index, set()).add(row.reviewer)
        else:
            since[row.pdf_page_index] = set()
    flagged = flagged_pages(db, revision_id)
    out: dict[str, list[int]] = {"unreviewed": [], "corrected_or_excluded": [], "second_check": []}
    for i in range(r.pdf_page_count):
        if i not in latest:
            out["unreviewed"].append(i)
        elif latest[i] != "page_accept":
            out["corrected_or_excluded"].append(i)
        elif i in flagged and len(since[i]) < 2:
            out["second_check"].append(i)
    return out


def status(db: Session, revision_id: str) -> dict:
    r = _revision(db, revision_id)
    decisions = page_decisions(db, revision_id)
    return {
        "revision_id": r.id,
        "source_kind": r.source_kind,
        "approved": r.approved,
        "technical_status": r.technical_status,
        "rights": {k: getattr(r, c) for k, c in RIGHTS.items()},
        "rights_evidence": r.rights_evidence,
        "lifecycle": lifecycle(r),
        "pages": r.pdf_page_count,
        "pages_reviewed": len(decisions),
        "decisions": {a: list(decisions.values()).count(a) for a in DECISIONS.values()},
        "blocking_validation": {k: len(v) for k, v in unaccepted(db, revision_id).items()},
    }


def authorize(
    db: Session,
    revision_id: str,
    reviewer: str,
    evidence: str,
    technical_status: str | None = None,
    approved: bool | None = None,
    **rights: str,
) -> ReviewRow:
    """Change technical status, rights or the publication switch, with a named reviewer and
    written evidence, and append the change to the audit trail."""
    r = _revision(db, revision_id)
    if not reviewer.strip() or not evidence.strip():
        raise ReviewError("an authorisation change needs a named reviewer and written evidence")
    unknown = set(rights) - set(RIGHTS)
    if unknown:
        raise ReviewError(f"unknown rights {sorted(unknown)}; known: {sorted(RIGHTS)}")
    if any(v not in ("pending", "granted", "denied") for v in rights.values()):
        raise ReviewError("a right is pending, granted or denied")
    if technical_status is not None and technical_status not in STATUSES:
        raise ReviewError(f"technical status must be one of {STATUSES}")
    if technical_status == "technically_validated" and r.source_kind == "official_pdf":
        left = unaccepted(db, revision_id)
        if any(left.values()):
            raise ReviewError(
                f"{len(left['unreviewed'])} pages unreviewed, "
                f"{len(left['corrected_or_excluded'])} corrected or excluded and "
                f"{len(left['second_check'])} flagged pages without a second reviewer: every page "
                "must be accepted by a person, flagged pages by two (import corrections as a new "
                "revision)"
            )
    changes = {}
    for key, value in [("technical_status", technical_status), ("approved", approved)] + [
        (RIGHTS[k], v) for k, v in rights.items()
    ]:
        if value is not None and getattr(r, key) != value:
            changes[key] = [getattr(r, key), value]
            setattr(r, key, value)
    if not changes:
        raise ReviewError("nothing changes")
    r.rights_evidence = evidence
    row = ReviewRow(
        revision_id=revision_id,
        reviewer=reviewer,
        action="authorize",
        changes=changes,
        note=evidence,
    )
    db.add(row)
    db.flush()
    return row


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
    if r.source_kind == "official_pdf" and r.rights_local_processing != "granted":
        raise ReviewError("local processing of this book is not authorised; record the right first")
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
    if r.source_kind == "official_pdf" and r.rights_local_processing != "granted":
        raise ReviewError("local processing of this book is not authorised; record the right first")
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


def purge(db: Session, revision_id: str, reviewer: str, evidence: str, qdrant=None) -> dict:
    """Delete a revision and everything derived from it. Returns a receipt to keep."""
    from datetime import UTC, datetime

    from sqlalchemy import delete

    from services.api.practice import AnswerRow, AssessmentRow, AttemptRow, QuestionRow
    from services.api.progress import LearningEventRow
    from services.api.sources import TutorSessionRow, TutorTurnRow

    r = _revision(db, revision_id)
    if not reviewer.strip() or not evidence.strip():
        raise ReviewError("a deletion needs a named reviewer and written evidence")
    assessments = select(AssessmentRow.id).where(AssessmentRow.revision_id == r.id)
    attempts = select(AttemptRow.id).where(AttemptRow.assessment_id.in_(assessments))
    questions = select(QuestionRow.id).where(QuestionRow.revision_id == r.id)
    sessions = select(TutorSessionRow.id).where(TutorSessionRow.revision_id == r.id)
    pages = select(PageRow.id).where(PageRow.revision_id == r.id)
    counts = {}
    for name, stmt in [
        ("practice_answers", delete(AnswerRow).where(
            AnswerRow.attempt_id.in_(attempts) | AnswerRow.question_id.in_(questions))),
        ("practice_attempts", delete(AttemptRow).where(AttemptRow.id.in_(attempts))),
        ("practice_assessments", delete(AssessmentRow).where(AssessmentRow.revision_id == r.id)),
        ("practice_questions", delete(QuestionRow).where(QuestionRow.revision_id == r.id)),
        ("learning_events", delete(LearningEventRow).where(LearningEventRow.revision_id == r.id)),
        ("tutor_turns", delete(TutorTurnRow).where(TutorTurnRow.session_id.in_(sessions))),
        ("tutor_sessions", delete(TutorSessionRow).where(TutorSessionRow.revision_id == r.id)),
        ("source_blocks", delete(BlockRow).where(BlockRow.page_id.in_(pages))),
        ("source_pages", delete(PageRow).where(PageRow.revision_id == r.id)),
        ("source_chapters", delete(ChapterRow).where(ChapterRow.revision_id == r.id)),
        ("source_reviews", delete(ReviewRow).where(ReviewRow.revision_id == r.id)),
    ]:  # fmt: skip
        counts[name] = db.execute(stmt.execution_options(synchronize_session=False)).rowcount
    sha, store = r.source_sha256, r.pdf_store
    token = r.book_id.rsplit("-", 1)[-1] if r.source_kind == "official_pdf" else None
    db.delete(r)
    db.flush()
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
        "pdf_deleted": pdf_deleted,
        "vectors_remaining": remaining,
    }


def main(argv=None) -> None:
    from services.api.db import make_sessions

    p = argparse.ArgumentParser(prog="services.ingestion.review")
    sub = p.add_subparsers(dest="command", required=True)
    for name in ("package", "sheet", "import", "authorize", "status", "purge"):
        s = sub.add_parser(name)
        s.add_argument("--database-url", required=True)
        if name != "import":
            s.add_argument("--revision", required=True)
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
    for k in RIGHTS:
        au.add_argument(f"--{k.replace('_', '-')}", choices=("pending", "granted", "denied"))
    pu = sub.choices["purge"]
    pu.add_argument("--blob-dir", type=Path, required=True)
    pu.add_argument("--reviewer", required=True)
    pu.add_argument("--evidence", required=True, help="the deletion request and who made it")
    pu.add_argument("--qdrant-path", type=Path, help="local Qdrant whose vectors to remove")
    pu.add_argument("--receipt", type=Path, help="write the receipt here as well")
    a = p.parse_args(argv)
    with make_sessions(a.database_url)() as db, db.begin():
        if a.command == "package":
            sources.BLOB_DIR = a.blob_dir
            pages = [int(x) for x in a.pages.split(",")] if a.pages else None
            result = {"pages": package(db, a.revision, a.out, pages, not a.no_images)}
        elif a.command == "sheet":
            result = {"pages": sheet(db, a.revision, a.out)}
        elif a.command == "import":
            result = import_package(db, a.package, a.reviewer)
        elif a.command == "authorize":
            rights = {k: getattr(a, k) for k in RIGHTS if getattr(a, k)}
            approved = None if a.approved is None else a.approved == "true"
            authorize(
                db, a.revision, a.reviewer, a.evidence, a.technical_status, approved, **rights
            )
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
