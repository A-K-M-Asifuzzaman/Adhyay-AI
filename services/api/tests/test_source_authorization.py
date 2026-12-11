"""Technical validation and per-use rights are separate, and no route serves around them.

Uses the self-made scanned book from test_real_books (no NCTB text)."""

import pytest
from sqlalchemy import func, select

from services.api import rights, sources
from services.api.rights import lifecycle
from services.api.sources import BlockRow, PageRow, ReviewRow, RevisionRow
from services.ingestion import review
from services.ingestion.review import ReviewError

from test_real_books import (  # noqa: F401
    PUBLISHED,
    TEST_CREDIT,
    accept_every_page,
    blob_dir,
    client_for,
    grant,
    import_test_book,
    imported,
    scanned_pdf,
    session,
)
from test_slice import connection, engine, events, headers  # noqa: F401


def urls(result: dict, citation: str) -> dict[str, str]:
    book, rev = result["book_id"], result["revision_id"]
    q = f"revision_id={rev}"
    return {
        "books": "/v1/catalog/books?grade=6&medium=english&edition_id=nctb-2026",
        "chapters": f"/v1/catalog/books/{book}/chapters?{q}",
        "sections": f"/v1/catalog/chapters/{rev}-ch1/sections?{q}",
        "page": f"/v1/catalog/pages/{rev}-p13?{q}",
        "citation": f"/v1/catalog/citations/{citation}?{q}",
        "pdf": f"/v1/catalog/books/{book}/source.pdf?{q}",
        "offline": f"/v1/catalog/books/{book}/offline?{q}",
    }


def scope(result: dict) -> dict:
    return dict(
        grade=6,
        medium="english",
        track="general_secondary",
        edition_id="nctb-2026",
        book_id=result["book_id"],
        revision_id=result["revision_id"],
        chapter_ids=[f"{result['revision_id']}-ch1"],
    )


def citation_of(connection, result) -> str:  # noqa: F811
    with session(connection) as db:
        return db.scalar(
            select(BlockRow.citation_id)
            .join(PageRow, PageRow.id == BlockRow.page_id)
            .where(PageRow.revision_id == result["revision_id"], BlockRow.kind != "pdf_fallback")
            .limit(1)
        )


def reachable(c, result: dict, citation: str) -> dict[str, bool]:
    """Which routes serve this book's content to a learner."""
    out = {}
    for name, url in urls(result, citation).items():
        r = c.get(url, headers=headers())
        out[name] = r.status_code == 200 and (name != "books" or bool(r.json()["data"]["items"]))
    s = c.post(
        "/v1/tutor/sessions",
        json={"scope": scope(result), "mode": "explain"},
        headers=headers("a", f"az-s-{len(out)}-{result['revision_id'][-6:]}"),
    )
    out["tutor"] = s.status_code == 201
    a = c.post(
        "/v1/assessments",
        json={"scope": scope(result), "item_count": 1},
        headers=headers("a", f"az-a-{result['revision_id'][-6:]}"),
    )
    # The test book has no question bank: past the scope check, practice says so.
    out["practice"] = a.status_code == 201 or "No practice questions" in a.text
    e = c.post(
        "/v1/learning/events",
        json={
            "id": f"az-event-{result['revision_id'][-6:]}",
            "kind": "chapter_opened",
            "book_id": result["book_id"],
            "revision_id": result["revision_id"],
            "chapter_id": f"{result['revision_id']}-ch1",
        },
        headers=headers("a"),
    )
    out["progress"] = e.status_code in (200, 201)
    return out


@pytest.mark.parametrize(
    "case",
    [
        dict(approved=False),  # imported, nothing reviewed
        dict(technical_status=None, uses=PUBLISHED),  # granted, not validated
        dict(technical_status="technically_validated", uses={}),  # validated, no display grant
        # validated, but displayed only to the project team, not this deployment's learners
        dict(
            technical_status="technically_validated",
            uses={
                "student_display": dict(
                    audience="project_team", full_page_display=True, attribution=TEST_CREDIT
                )
            },  # fmt: skip
        ),
    ],
)
def test_a_book_without_every_clearance_is_unreachable_everywhere(connection, blob_dir, case):  # noqa: F811
    result = imported(connection, blob_dir, approved=False)
    rev = result["revision_id"]
    if case.get("approved") is not False:
        with session(connection) as db, db.begin():
            accept_every_page(db, rev)
            review.authorize(
                db, rev, "test reviewer", "test", approved=True,
                technical_status=case["technical_status"],
            )  # fmt: skip
            for use, terms in case["uses"].items():
                if use != "local_processing":
                    grant(db, use, **dict(terms))
    citation = citation_of(connection, result)
    with client_for(connection, blob_dir) as c:
        assert not any(reachable(c, result, citation).values())


def test_a_published_book_is_reachable_everywhere(connection, blob_dir):  # noqa: F811
    result = imported(connection, blob_dir)
    with client_for(connection, blob_dir) as c:
        got = reachable(c, result, citation_of(connection, result))
    assert all(got.values()), got


def test_display_without_redistribution_keeps_the_pdf_and_offline_pack_on_the_server(
    connection,  # noqa: F811
    blob_dir,  # noqa: F811
):
    result = imported(
        connection,
        blob_dir,
        uses={
            "student_display": dict(
                audience="all_learners", full_page_display=True, attribution=TEST_CREDIT
            )
        },  # fmt: skip
    )
    with client_for(connection, blob_dir) as c:
        got = reachable(c, result, citation_of(connection, result))
    assert {k for k, v in got.items() if not v} == {"pdf", "offline"}, got


class ExternalSpy:
    external = True
    calls = 0

    async def generate(self, *args):
        ExternalSpy.calls += 1
        raise AssertionError("no third-party AI call without a third-party AI grant")


def test_an_external_ai_provider_is_refused_without_a_third_party_ai_grant(connection, blob_dir):  # noqa: F811
    result = imported(connection, blob_dir)  # published for display, AI processing pending
    ExternalSpy.calls = 0
    with client_for(connection, blob_dir) as c:
        c.app.state.tutor_provider = ExternalSpy()
        sid = c.post(
            "/v1/tutor/sessions",
            json={"scope": scope(result), "mode": "explain"},
            headers=headers("a", "az-ext-s-01"),
        )
        assert sid.status_code == 201, sid.text
        turn = c.post(
            f"/v1/tutor/sessions/{sid.json()['data']['id']}/turns",
            json={"question": "page 12", "language": "en"},
            headers=headers("a", "az-ext-t-01"),
        )
    assert turn.status_code == 403 and ExternalSpy.calls == 0


def test_lifecycle_labels_follow_validation_and_current_grants():
    r = RevisionRow(
        approved=False, technical_status="needs_review", book_id="b", source_sha256="a" * 64
    )
    every = {g.use: g for g in rights.self_authored(None, "b", "a" * 64)}
    r.attached_grants = []
    assert lifecycle(r) == "needs_review"
    r.technical_status = "technically_validated"
    assert lifecycle(r) == "rights_pending"
    r.attached_grants = [every["third_party_ai"]]
    assert lifecycle(r) == "approved_for_specific_use"
    assert rights.may_send_to_ai(r) and not rights.may_send_to_ai(r, processor="other")
    r.attached_grants += [every["student_display"]]
    assert lifecycle(r) == "approved_for_specific_use"  # publication switch still off
    r.approved = True
    assert lifecycle(r) == "published"
    assert not rights.may_offline(r) and not rights.may_download_pdf(r)


def test_validation_needs_a_person_to_accept_every_page(connection, blob_dir):  # noqa: F811
    result = imported(connection, blob_dir, approved=False)
    rev = result["revision_id"]
    with session(connection) as db, db.begin():
        with pytest.raises(ReviewError, match="30 pages unreviewed"):
            review.authorize(db, rev, "r", "e", technical_status="technically_validated")
        pages = list(db.scalars(select(PageRow).where(PageRow.revision_id == rev)))
        with pytest.raises(ReviewError, match="changed since"):
            review.record_page(db, rev, 3, "0" * 64, "r", "accept")
        with pytest.raises(ReviewError, match="correction is required"):
            review.record_page(db, rev, 3, pages[3].text_sha256, "r", "correct")
        with pytest.raises(ReviewError, match="named reviewer"):
            review.record_page(db, rev, 3, pages[3].text_sha256, " ", "accept")
        accept_every_page(db, rev)
        review.record_page(db, rev, 3, pages[3].text_sha256, "r2", "correct", "fixed text")
        with pytest.raises(ReviewError, match="1 disputed"):
            review.authorize(db, rev, "r", "e", technical_status="technically_validated")
        review.record_page(db, rev, 3, pages[3].text_sha256, "r3", "accept")
        with pytest.raises(ReviewError, match="1 disputed"):  # a third accept is not a ruling
            review.authorize(db, rev, "r", "e", technical_status="technically_validated")
        review.record_page(db, rev, 3, pages[3].text_sha256, "r2", "accept", note="re-checked")
        with pytest.raises(ReviewError, match="written evidence"):
            review.authorize(db, rev, "r", "", technical_status="technically_validated")
        review.authorize(db, rev, "r", "e", technical_status="technically_validated")
        trail = db.scalar(
            select(func.count()).select_from(ReviewRow).where(ReviewRow.revision_id == rev)
        )
        assert trail == 30 + 3 + 1  # every decision kept, superseded ones included
        # Validated, and allowed local processing only: never published by that alone.
        assert review.status(db, rev)["lifecycle"] == "approved_for_specific_use"
        assert pages[3].original_text != "fixed text"  # a review never edits stored text
    assert sources.blob_path(result["source_sha256"]).read_bytes() == scanned_pdf()


def test_a_review_package_round_trips_without_touching_the_source(connection, blob_dir, tmp_path):  # noqa: F811
    result = imported(connection, blob_dir, approved=False)
    rev = result["revision_id"]
    out = tmp_path / "package"
    with session(connection) as db, db.begin():
        local = rights.grant_of(db.get(RevisionRow, rev), "local_processing")
        rights.revoke(db, local.id, "test owner", "test: withdrawn")
        with pytest.raises(ReviewError, match="local processing"):
            review.package(db, rev, out, images=False)  # withdrawn: no more processing
        grant(db, "local_processing", effective_from=rights.now())
        assert review.package(db, rev, out, pages=[0, 5, 13], images=False) == 3
    import json

    items = {p.name: json.loads(p.read_text()) for p in sorted(out.glob("page-*.json"))}
    item = items["page-0013.json"]
    assert item["printed_page_label"] == "12" and item["decision"] == ""
    assert (
        item["chapter"] == "Chapter 1 Matter" and item["source_sha256"] == result["source_sha256"]
    )
    item["decision"] = "accept"
    (out / "page-0013.json").write_text(json.dumps(item))
    with session(connection) as db, db.begin():
        assert review.import_package(db, out, "teacher") == {"recorded": 1, "left_unreviewed": 2}
        assert review.status(db, rev)["pages_reviewed"] == 1
    assert sources.blob_path(result["source_sha256"]).read_bytes() == scanned_pdf()


def test_an_external_embedder_counts_as_sending_text_to_a_third_party(connection, blob_dir):  # noqa: F811
    from services.api.retrieval import HybridRetriever, VectorIndex

    class ExternalEmbedder:
        external, model, calls = True, "external-embedder", 0

        async def embed(self, texts):
            ExternalEmbedder.calls += 1
            raise AssertionError("no text may be embedded by a third party without the right")

    result = imported(connection, blob_dir)  # displayed; third-party AI processing pending
    with client_for(connection, blob_dir) as c:
        c.app.state.retriever = HybridRetriever(VectorIndex(ExternalEmbedder()))
        sid = c.post(
            "/v1/tutor/sessions",
            json={"scope": scope(result), "mode": "explain"},
            headers=headers("a", "az-emb-s-01"),
        ).json()["data"]["id"]
        turn = c.post(
            f"/v1/tutor/sessions/{sid}/turns",
            json={"question": "What changes when water is heated?", "language": "en"},
            headers=headers("a", "az-emb-t-01"),
        )
    assert turn.status_code == 403 and ExternalEmbedder.calls == 0


@pytest.mark.parametrize(
    "argv",
    [
        ["services.ingestion.nctb", "ocr", "--data", "x"],
        ["services.ingestion.nctb", "chunk", "--data", "x"],
    ],
)  # fmt: skip
def test_nctb_tools_refuse_new_processing_without_the_rights_database(argv):
    import importlib

    module = importlib.import_module(argv[0])
    with pytest.raises(SystemExit, match="database-url"):
        module.main(argv[1:])


def test_importing_needs_a_current_local_grant_for_the_exact_file(connection, blob_dir):  # noqa: F811
    from services.ingestion.importer import import_book

    from test_real_books import META, OCR, ocr_pages

    with session(connection) as db, db.begin():
        with pytest.raises(ValueError, match="no current local-processing grant"):
            import_book(db, meta=META, pdf=scanned_pdf(), pages=ocr_pages(), ocr=OCR)
        grant(db, "local_processing", sha="b" * 64)  # another file of the same book
        with pytest.raises(ValueError, match="no current local-processing grant"):
            import_book(db, meta=META, pdf=scanned_pdf(), pages=ocr_pages(), ocr=OCR)


def test_nctb_chunks_are_never_indexed_without_the_rights_database(tmp_path):
    import asyncio
    import json
    from argparse import Namespace

    from services.api.retrieval import HashEmbedder
    from services.ingestion.index import index

    chunks = tmp_path / "chunks.jsonl"
    row = {
        "id": "t-p0-c0",
        "text": "x",
        "token": "t",
        "egov_url": "https://drive.egovcloud.gov.bd/x",
    }
    chunks.write_text(json.dumps(row) + "\n")
    a = Namespace(chunks=chunks, qdrant_path=tmp_path / "q", qdrant_url=None, limit=None)
    with pytest.raises(SystemExit, match="local-processing right"):
        asyncio.run(index(a, HashEmbedder()))


def test_flagged_pages_need_a_second_independent_reviewer(connection, blob_dir):  # noqa: F811
    from test_real_books import ocr_pages

    pages = ocr_pages()
    pages[5]["text"] = "Science 4\n\nExercise 3.2\n\n1) 2x? + 3y? 2) 7m? - 2n"  # lost exponents
    with session(connection) as db, db.begin():
        rev = import_test_book(db, pages=pages)["revision_id"]
        assert review.flagged_pages(db, rev) == {5}
        for p in db.scalars(select(PageRow).where(PageRow.revision_id == rev)):
            review.record_page(db, rev, p.pdf_page_index, p.text_sha256, "first", "accept")
        assert review.unaccepted(db, rev)["second_check"] == [5]
        page5 = db.scalar(
            select(PageRow).where(PageRow.revision_id == rev, PageRow.pdf_page_index == 5)
        )
        review.record_page(db, rev, 5, page5.text_sha256, "first", "accept")  # same person again
        with pytest.raises(ReviewError, match="1 flagged pages without a second reviewer"):
            review.authorize(db, rev, "r", "e", technical_status="technically_validated")
        review.record_page(db, rev, 5, page5.text_sha256, "second", "correct", "2x² + 3y²")
        assert review.unaccepted(db, rev)["disputed"] == [5]  # a disagreement blocks
        review.record_page(db, rev, 5, page5.text_sha256, "second", "accept")  # second re-checks
        review.authorize(db, rev, "r", "e", technical_status="technically_validated")
