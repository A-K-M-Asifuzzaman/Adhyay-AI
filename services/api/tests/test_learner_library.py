"""Content policy: an official book reaches a learner on the learner-copy basis, only once that
learner holds the exact official file, and never anyone else."""

from sqlalchemy import select

from services.api.content_policy import official_pdf_url
from services.api.sources import RevisionRow, digest
from services.ingestion.importer import import_book
from test_real_books import (  # noqa: F401
    META,
    OCR,
    blob_dir,
    client_for,
    ocr_pages,
    scanned_pdf,
    session,
)
from test_rights_conditions import answer_of, ask
from test_slice import connection, engine, headers  # noqa: F401

BOOK = f"nctb-2026-{META['token']}"
LIST = "/v1/nctb/official-books?grade=6&medium=english"


def library_book(connection, monkeypatch):  # noqa: F811
    from services.api import nctb_links

    row = {"grade": "6", "version": "english", "title": "Science (test scan)", "serial": "1",
           "subject_family": "science", "official_page": "https://nctb.gov.bd/pages/x",
           "token": META["token"]}  # fmt: skip
    monkeypatch.setattr(nctb_links, "catalogue", lambda: {"academic_year": 2026, "books": [row]})
    with session(connection) as db, db.begin():
        # No grant of any kind is recorded: the library import is the only basis.
        return import_book(db, meta=META, pdf=scanned_pdf(), pages=ocr_pages(), ocr=OCR,
                           library=True)  # fmt: skip


def test_library_import_needs_no_grant_shows_nothing(connection, blob_dir, monkeypatch):  # noqa: F811
    result = library_book(connection, monkeypatch)
    rev = result["revision_id"]
    page = f"/v1/catalog/pages/{rev}-p13?revision_id={rev}"
    with client_for(connection, blob_dir) as c:
        item = c.get(LIST, headers=headers("a")).json()["data"]["items"][0]
        assert item["availability"] == "add_to_library"
        assert item["pdf_url"] == official_pdf_url(BOOK) and item["source_sha256"] == digest(
            scanned_pdf()
        )
        assert c.get(page, headers=headers("a")).status_code == 404
        assert ask(c, result, "lib1")[0] == 404  # no AI Teacher: the book is not in scope


def test_adding_the_file_opens_it_for_that_learner(connection, blob_dir, monkeypatch):  # noqa: F811
    result = library_book(connection, monkeypatch)
    rev = result["revision_id"]
    page = f"/v1/catalog/pages/{rev}-p13?revision_id={rev}"
    with client_for(connection, blob_dir) as c:
        wrong = c.post("/v1/library", json={"book_id": BOOK, "source_sha256": "0" * 64},
                       headers=headers("a", key="lib-key-0001"))  # fmt: skip
        assert wrong.status_code == 409  # another edition or a damaged download adds nothing
        added = c.post("/v1/library", json={"book_id": BOOK, "source_sha256": digest(scanned_pdf())},
                       headers=headers("a", key="lib-key-0002"))  # fmt: skip
        assert added.status_code == 200 and added.json()["data"]["revision_id"] == rev
        assert c.get(LIST, headers=headers("a")).json()["data"]["items"][0]["availability"] == (
            "available"
        )
        shown = c.get(page, headers=headers("a")).json()["data"]
        # Whole pages, NCTB's credit, and the original PDF from NCTB's own download.
        assert shown["original_text"] and shown["attribution"].startswith("National Curriculum")
        assert shown["pdf_asset_path"] == official_pdf_url(BOOK)
        status, path = ask(c, result, "lib2")  # the AI Teacher answers from the book
        answer = answer_of(c, path)[1]
        assert status == 202 and answer["citations"]
        assert all(x["book_id"] == BOOK for x in answer["citations"])
        books = c.get("/v1/catalog/books?grade=6&medium=english&edition_id=nctb-2026",
                      headers=headers("a")).json()["data"]["items"]  # fmt: skip
        assert books[0]["rights_status"] == "learner_copy"
        # This API never sends the official PDF itself.
        pdf = f"/v1/catalog/books/{BOOK}/source.pdf?revision_id={rev}"
        assert c.get(pdf, headers=headers("a")).status_code == 404
        # Another learner who has not added it sees nothing of it.
        assert c.get(page, headers=headers("b")).status_code == 404
        assert c.get(LIST, headers=headers("b")).json()["data"]["items"][0]["availability"] == (
            "add_to_library"
        )
        # Removing it closes it again on the next request.
        assert c.delete(f"/v1/library/{BOOK}", headers=headers("a")).status_code == 200
        assert c.get(page, headers=headers("a")).status_code == 404
    with session(connection) as db:
        assert db.scalar(select(RevisionRow.technical_status).where(RevisionRow.id == rev)) == (
            "technically_validated"
        )


def test_imported_pdf_matches_by_hash(connection, blob_dir, monkeypatch):  # noqa: F811
    """Personal import: the device hashes the learner's PDF; only the hash is sent."""
    result = library_book(connection, monkeypatch)
    with client_for(connection, blob_dir) as c:
        other = c.post("/v1/library", json={"source_sha256": "1" * 64},
                       headers=headers("a", key="lib-key-0003"))  # fmt: skip
        assert other.status_code == 404  # not an official book Adhyay has: stays on the device
        same = c.post("/v1/library", json={"source_sha256": digest(scanned_pdf())},
                      headers=headers("a", key="lib-key-0004"))  # fmt: skip
        assert (
            same.status_code == 200 and same.json()["data"]["revision_id"] == result["revision_id"]
        )
