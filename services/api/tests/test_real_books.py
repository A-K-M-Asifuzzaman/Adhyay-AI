"""Real books: a scanned PDF larger than the old 10-page / 256 KB limits, stored by hash, with
OCR text provenance. Uses a self-made image-only PDF shaped like an NCTB scan (no NCTB text)."""

import functools
import io
import json
import random

import pytest
from fastapi import Request
from fastapi.testclient import TestClient
from sqlalchemy import select, text, update
from sqlalchemy.orm import Session

from datetime import UTC, datetime

from services.api import rights, sources
from services.api.app import create_app
from services.api.db import get_db
from services.api.grounding import DeterministicTutor
from services.api.retrieval import HashEmbedder, HybridRetriever, VectorIndex
from services.api.settings import Settings
from services.api.sources import PageRow, RevisionRow, check_book_pdf, digest
from services.ingestion import review
from services.ingestion.importer import detect_chapters, import_book

from test_slice import URL, connection, engine, events, headers, verifier  # noqa: F401

PAGES = 30
OCR = {"engine": "tesseract 5.5.4", "lang": "eng", "dpi": 300}


@functools.lru_cache(maxsize=2)
def scanned_pdf(pages: int = PAGES) -> bytes:
    """Image-only pages with noise, like a scan: no text layer, well over 256 KB. Built once
    (Pillow stamps the creation time, so every build differs)."""
    from PIL import Image

    rng = random.Random(7)
    images = [Image.frombytes("L", (420, 560), rng.randbytes(420 * 560)) for _ in range(pages)]
    out = io.BytesIO()
    images[0].save(out, "PDF", save_all=True, append_images=images[1:])
    return out.getvalue()


def ocr_pages() -> list[dict]:
    """Front matter, a contents page, then printed pages 1..28 (printed = PDF index - 1)."""
    out = [{"pdf_page_index": 0, "text": "Science\n\nClass Six", "mean_confidence": 91.0}]
    out.append(
        {
            "pdf_page_index": 1,
            "text": "Contents\n\nChapter 1 Matter 1\nChapter 2 Energy 21",
            "mean_confidence": 90.0,
        }
    )
    for i in range(2, PAGES):
        n = i - 1
        header = f"{n} Science" if n % 2 == 0 else f"Science {n}"
        title = {2: "Chapter 1 Matter", 22: "Chapter 2 Energy"}.get(i, "")
        body = "\n\n".join(
            f"Paragraph {k} of page {n}. "
            + "Water changes state when it is heated or cooled. " * 40
            for k in range(6)
        )
        out.append(
            {"pdf_page_index": i, "text": f"{header}\n\n{title}\n\n{body}", "mean_confidence": 92.0}
        )
    return out


META = {
    "token": "testbook0000001",
    "grade": "6",
    "title": "Science (test scan)",
    "versions": ["english"],
    "egov_url": "https://drive.egovcloud.gov.bd/index.php/s/testbook0000001",
}


@pytest.fixture
def blob_dir(tmp_path, monkeypatch):
    monkeypatch.setattr(sources, "BLOB_DIR", tmp_path / "blobs")
    return tmp_path / "blobs"


def session(connection):  # noqa: F811
    return Session(connection, join_transaction_mode="create_savepoint")


def client_for(connection, blob_dir):  # noqa: F811
    app = create_app(
        Settings(env="test", database_url=URL, demo_enabled=True, blob_dir=str(blob_dir)), verifier
    )

    def db(request: Request):
        with session(connection) as s, s.begin():
            s.info["audience"] = app.state.audience  # as get_db does
            s.info["request"] = request
            yield s

    app.dependency_overrides[get_db] = db
    app.state.retriever = HybridRetriever(VectorIndex(HashEmbedder()))
    app.state.tutor_provider = DeterministicTutor()
    return TestClient(app, raise_server_exceptions=False)


# The test book stands in for an external book, which is shown only with an attribution.
TEST_CREDIT = "Test book text, made for these tests (no real permission)."
# The display and redistribution terms a fully published test book gets (use -> terms).
PUBLISHED = {
    "student_display": dict(
        audience="all_learners", full_page_display=True, attribution=TEST_CREDIT
    ),
    "redistribution": dict(audience="all_learners", pdf_download=True, offline_packs=True),
    "local_processing": {},
}
START = datetime(2026, 1, 1, tzinfo=UTC)


def grant(db, use, *, book_id=None, sha=None, **terms):
    """A grant for the test book (or another file), with labelled test evidence."""
    return rights.record(
        db,
        book_id=book_id or f"nctb-2026-{META['token']}",
        source_sha256=sha or digest(scanned_pdf()),
        use=use,
        rights_holder=terms.pop("rights_holder", "test rights holder"),
        evidence_reference=terms.pop("evidence_reference", "test fixture (no real permission)"),
        effective_from=terms.pop("effective_from", START),
        recorded_by="test",
        **terms,
    )


def import_test_book(db, pages=None, approved=False):
    """Importing needs a local-processing grant first, as for a real book."""
    if (
        rights.grant_for(
            db, f"nctb-2026-{META['token']}", digest(scanned_pdf()), "local_processing"
        )
        is None
    ):
        grant(db, "local_processing")
    return import_book(
        db, meta=META, pdf=scanned_pdf(), pages=pages or ocr_pages(), ocr=OCR, approved=approved
    )


def publish(db, revision_id, uses=PUBLISHED):
    """Review complete, validated, and the given grants (other than local, already there)."""
    accept_every_page(db, revision_id)
    review.authorize(
        db, revision_id, "test reviewer", "test fixture", technical_status="technically_validated"
    )
    for use, terms in uses.items():
        if use != "local_processing":
            grant(db, use, **dict(terms))


def accept_every_page(db, revision_id):
    """One reviewer accepts every page; a second checks the flagged ones (the two-person rule)."""
    flagged = review.flagged_pages(db, revision_id)
    for p in db.scalars(select(PageRow).where(PageRow.revision_id == revision_id)):
        people = ("test reviewer", "second test reviewer")[
            : 2 if p.pdf_page_index in flagged else 1
        ]
        for who in people:
            review.record_page(db, revision_id, p.pdf_page_index, p.text_sha256, who, "accept")


def imported(connection, blob_dir, approved=True, uses=PUBLISHED):  # noqa: F811
    """approved=True also stands for a completed review and the given grants (test only)."""
    with session(connection) as db, db.begin():
        result = import_test_book(db, approved=approved)
        if approved:
            publish(db, result["revision_id"], uses)
        return result


def test_chapters_skip_the_contents_page():
    starts = detect_chapters([p["text"] for p in ocr_pages()])
    assert [i for i, _ in starts] == [0, 2, 22]
    assert starts[1][1] == "Chapter 1 Matter" and starts[0][1] == "Front matter"


def test_a_scanned_book_beyond_the_old_limits_is_stored_by_hash(connection, blob_dir):  # noqa: F811
    pdf = scanned_pdf()
    assert len(pdf) > sources.MAX_PDF_BYTES and PAGES > 10
    result = imported(connection, blob_dir, approved=False)
    assert result["pages"] == PAGES and result["chapters"] == 3 and result["blocks"] > 120
    path = sources.blob_path(result["source_sha256"])
    assert path.read_bytes() == pdf
    with session(connection) as db:
        r = db.get(RevisionRow, result["revision_id"])
        assert (r.pdf_store, r.pdf_bytes, r.source_kind, r.text_source) == (
            "blob",
            None,
            "official_pdf",
            "ocr",
        )
        labels = {
            p.pdf_page_index: p.printed_page_label
            for p in db.scalars(select(PageRow).where(PageRow.revision_id == r.id))
        }
    assert labels[13] == "12" and labels[0] == ""


def test_an_unapproved_book_is_invisible(connection, blob_dir):  # noqa: F811
    result = imported(connection, blob_dir, approved=False)
    with client_for(connection, blob_dir) as c:
        books = c.get(
            "/v1/catalog/books?grade=6&medium=english&edition_id=nctb-2026", headers=headers()
        )
        assert books.status_code == 200 and books.json()["data"]["items"] == []
        pdf = c.get(
            f"/v1/catalog/books/{result['book_id']}/source.pdf?revision_id={result['revision_id']}",
            headers=headers(),
        )
        assert pdf.status_code == 404


def test_an_approved_real_book_is_served_honestly(connection, blob_dir):  # noqa: F811
    result = imported(connection, blob_dir)
    book, rev = result["book_id"], result["revision_id"]
    with client_for(connection, blob_dir) as c:
        [item] = c.get(
            "/v1/catalog/books?grade=6&medium=english&edition_id=nctb-2026", headers=headers()
        ).json()["data"]["items"]
        assert item["origin_url"] == META["egov_url"] and item["provenance_status"] == "unverified"
        assert item["rights_status"] == "rehosting_authorized"
        assert item["ingestion_status"] == "review_required"
        pdf = c.get(f"/v1/catalog/books/{book}/source.pdf?revision_id={rev}", headers=headers())
        assert pdf.status_code == 200 and pdf.content == scanned_pdf()
        assert pdf.headers["x-source-sha256"] == result["source_sha256"]
        # The demo server stamps every response "mock" (server-wide); the payloads above and
        # below carry the book's own status.
        assert pdf.headers["x-data-status"] == "mock"
        pack = c.get(f"/v1/catalog/books/{book}/offline?revision_id={rev}", headers=headers())
        assert pack.status_code == 200, pack.text
        pages = pack.json()["data"]["pages"]
        page = pages[f"{rev}-p13"]
        assert page["source_kind"] == "official_pdf" and page["printed_page_label"] == "12"
        assert page["provenance_status"] == "unverified" and page["extraction_method"].startswith(
            "tesseract"
        )


def test_a_question_citing_a_printed_page_is_answered_from_it(connection, blob_dir):  # noqa: F811
    result = imported(connection, blob_dir)
    scope = dict(
        grade=6,
        medium="english",
        track="general_secondary",
        edition_id="nctb-2026",
        book_id=result["book_id"],
        revision_id=result["revision_id"],
        chapter_ids=[f"{result['revision_id']}-ch1"],  # 20 pages, 120 blocks: past the old 100
    )
    with client_for(connection, blob_dir) as c:
        sid = c.post(
            "/v1/tutor/sessions",
            json={"scope": scope, "mode": "explain"},
            headers=headers("a", "rb-s-0001"),
        )
        assert sid.status_code == 201, sid.text
        turn = c.post(
            f"/v1/tutor/sessions/{sid.json()['data']['id']}/turns",
            json={"question": "page 12", "language": "en"},
            headers=headers("a", "rb-t-0001"),
        )
        assert turn.status_code == 202, turn.text
        answer = events(c, turn.json()["data"]["events_path"])[-1]["data"]
    assert answer["answer_status"] == "grounded"
    assert {x["printed_page_label"] for x in answer["citations"]} == {"12"}
    assert all(x["verification_status"] == "verified_excerpt" for x in answer["citations"])


def test_tampered_files_and_text_fail_closed(connection, blob_dir):  # noqa: F811
    result = imported(connection, blob_dir)
    book, rev = result["book_id"], result["revision_id"]
    with client_for(connection, blob_dir) as c:
        page_url = f"/v1/catalog/pages/{rev}-p13?revision_id={rev}"
        ok = c.get(page_url, headers=headers())
        assert ok.status_code == 200 and ok.json()["data"]["printed_page_label"] == "12", ok.text
        with session(connection) as db, db.begin():
            db.execute(
                update(PageRow).where(PageRow.id == f"{rev}-p13").values(original_text="altered")
            )
        assert c.get(page_url, headers=headers()).status_code == 503
        path = sources.blob_path(result["source_sha256"])
        path.write_bytes(path.read_bytes()[:-10] + b"tampered!!")
        pdf = c.get(f"/v1/catalog/books/{book}/source.pdf?revision_id={rev}", headers=headers())
        assert pdf.status_code == 503


def test_book_pdfs_with_scripts_are_rejected(blob_dir):
    from pypdf import PdfReader, PdfWriter
    from pypdf.actions import JavaScript

    writer = PdfWriter(clone_from=PdfReader(io.BytesIO(scanned_pdf(2))))
    writer.add_open_action(JavaScript("app.alert('x');"))
    out = io.BytesIO()
    writer.write(out)
    with pytest.raises(ValueError, match="active"):
        check_book_pdf(out.getvalue())
    assert check_book_pdf(scanned_pdf(2)) == 2


def test_storage_constraints_hold_in_postgres(connection):  # noqa: F811
    bad = [
        # blob-stored but bytes inline
        "INSERT INTO source_revisions (id, book_id, edition_id, grade_id, subject_id, subject_title,"
        " title, medium, source_sha256, pdf_page_count, pdf_bytes, approved, pdf_store, source_kind,"
        " text_source, origin_url) VALUES ('x','b','e','grade-6','s','t','t','english',"
        "repeat('a',64), 30, '\\x00', false, 'blob', 'official_pdf', 'ocr', 'https://x')",
        # an official book without its origin
        "INSERT INTO source_revisions (id, book_id, edition_id, grade_id, subject_id, subject_title,"
        " title, medium, source_sha256, pdf_page_count, approved, pdf_store, source_kind,"
        " text_source) VALUES ('y','b','e','grade-6','s','t','t','english', repeat('a',64), 30,"
        " false, 'blob', 'official_pdf', 'ocr')",
        # a text-layer book outside the inline store
        "INSERT INTO source_revisions (id, book_id, edition_id, grade_id, subject_id, subject_title,"
        " title, medium, source_sha256, pdf_page_count, approved, pdf_store, source_kind,"
        " text_source, origin_url) VALUES ('z','b','e','grade-6','s','t','t','english',"
        " repeat('a',64), 30, false, 'blob', 'official_pdf', 'pdf_text', 'https://x')",
    ]
    for sql in bad:
        with pytest.raises(Exception), connection.begin_nested():
            connection.execute(text(sql))


def test_revision_is_never_replaced_silently(connection, blob_dir):  # noqa: F811
    imported(connection, blob_dir, approved=False)
    with pytest.raises(ValueError, match="never replaced"):
        imported(connection, blob_dir, approved=False)
    json.dumps(META)  # metadata stays plain JSON for the CLI


def test_nctb_chapter_headings_in_words_and_bangla_ordinals():
    pages = [
        "Contents\nChapter Title Page\nCHAPTER ONE Science 1\nCHAPTER TWO Living 13",
        "CHAPTER ONE\nScientific Process\n\nBody text.",
        "Body text.",
        "Chapter two\nLiving World\n\nBody.",
        "প্রথম অধ্যায়\nবৈজ্ঞানিক প্রক্রিয়া",  # a lower number than before: ignored
        "ব্রয়োদশ অধ্যায়\nশক্তি",  # an OCR-damaged ordinal still opens the next chapter
        "অধ্যায় ৫\nপদার্থ",
    ]
    assert [(i, t.split()[0]) for i, t in detect_chapters(pages)] == [
        (0, "Front"),
        (1, "CHAPTER"),
        (3, "Chapter"),
        (5, "ব্রয়োদশ"),
        (6, "অধ্যায়"),
    ]


def test_a_page_with_unreadable_maths_is_not_answered_from_ocr(connection, blob_dir):  # noqa: F811
    pages = ocr_pages()
    # Printed page 4 (PDF index 5): exponents the scan lost, as Tesseract really outputs them.
    pages[5]["text"] = "Science 4\n\nExercise 3.2\n\n1) 2x? + 3y? 2) 7m? - 2n\n\n3) (m+n)® - (m-n)®"
    with session(connection) as db, db.begin():
        result = import_test_book(db, pages=pages, approved=True)
        publish(db, result["revision_id"])

    class Spy:
        calls = 0

        async def generate(self, *args):
            Spy.calls += 1
            raise AssertionError("the model must not be asked about unreadable text")

    scope = dict(
        grade=6,
        medium="english",
        track="general_secondary",
        edition_id="nctb-2026",
        book_id=result["book_id"],
        revision_id=result["revision_id"],
        chapter_ids=[f"{result['revision_id']}-ch1"],
    )
    with client_for(connection, blob_dir) as c:
        c.app.state.tutor_provider = Spy()
        sid = c.post(
            "/v1/tutor/sessions",
            json={"scope": scope, "mode": "explain"},
            headers=headers("a", "rb-s-0002"),
        ).json()["data"]["id"]
        turn = c.post(
            f"/v1/tutor/sessions/{sid}/turns",
            json={"question": "page 4 problem 1", "language": "en"},
            headers=headers("a", "rb-t-0002"),
        )
        assert turn.status_code == 202, turn.text
        answer = events(c, turn.json()["data"]["events_path"])[-1]["data"]
    assert Spy.calls == 0
    # Flagship B: an unreadable exercise asks the learner to type it (nothing solved or quoted).
    assert answer["answer_status"] == "needs_clarification" and not answer["citations"]
    assert not answer.get("math") and answer["transcription"]["status"] == "failed"
    assert answer["transcription"]["math_expression"] is None
