"""Conditional rights: dates, revocation, scope, excerpt limits, attribution and caches.

Every book here is self-made test content (the scanned test book of test_real_books); every
grant names "test rights holder" and test evidence. No real permission is represented."""

from datetime import datetime, timedelta

import pytest
from sqlalchemy import select, text
from sqlalchemy.exc import DBAPIError

from services.api import rights
from services.api.grounding import DeterministicTutor
from services.api.rights import GrantRow, RightsError, pick
from services.api.sources import BlockRow, PageRow, RevisionRow, TutorTurnRow, digest
from services.ingestion.importer import import_book

from test_real_books import (  # noqa: F401
    META,
    OCR,
    START,
    TEST_CREDIT,
    blob_dir,
    client_for,
    grant,
    imported,
    ocr_pages,
    scanned_pdf,
    session,
)
from test_slice import URL, connection, engine, events, headers  # noqa: F401
from test_source_authorization import citation_of, reachable, scope

FULL = dict(audience="all_learners", full_page_display=True, attribution=TEST_CREDIT)
# Excerpts only, with every term a holder must state (synthetic test values).
ALLOWANCE = dict(max_total_excerpt_chars=50_000, excerpt_allowance_hours=24)
SHA = "a" * 64


def published(connection, blob_dir, display=FULL, redistribution=None):  # noqa: F811
    uses = {"student_display": display}
    if redistribution is not None:
        uses["redistribution"] = redistribution
    return imported(connection, blob_dir, uses=uses)


def current(db, revision_id, use):
    return rights.grant_of(db.get(RevisionRow, revision_id), use, processor="openai")


def ask(c, result, key, question="page 12"):
    s = c.post(
        "/v1/tutor/sessions",
        json={"scope": scope(result), "mode": "explain"},
        headers=headers("a", f"rc-s-{key:0>6}"),
    )
    if s.status_code != 201:
        return s.status_code, None
    t = c.post(
        f"/v1/tutor/sessions/{s.json()['data']['id']}/turns",
        json={"question": question, "language": "en"},
        headers=headers("a", f"rc-t-{key:0>6}"),
    )
    if t.status_code != 202:
        return t.status_code, None
    return 202, t.json()["data"]["events_path"]


def answer_of(c, path):
    r = c.get(path, headers=headers())
    return r.status_code, (events(c, path)[-1]["data"] if r.status_code == 200 else None)


def row(use, **kw):
    base = dict(
        book_id="b", source_sha256=SHA, use=use, rights_holder="h", evidence_reference="e",
        effective_from=START, audience="project_team", recorded_by="t", full_page_display=False,
        pdf_download=False,
    )  # fmt: skip
    return GrantRow(**(base | kw))


# --- the engine ------------------------------------------------------------------------------


def test_absent_future_expired_revoked_ambiguous_and_mis_scoped_grants_all_deny():
    now = rights.now()
    soon, past = now + timedelta(days=1), now - timedelta(days=1)
    assert pick([], "student_display") is None
    assert pick([row("student_display", effective_from=soon)], "student_display") is None
    expiring = row("student_display", expires_at=soon)
    assert pick([expiring], "student_display") is expiring
    assert pick([expiring], "student_display", at=soon) is None  # the end is exclusive
    assert pick([expiring], "student_display", at=soon - timedelta(seconds=1)) is expiring
    assert pick([row("student_display", expires_at=past)], "student_display") is None
    revoked = row("student_display", revoked_at=past, revoked_by="t", revocation_reason="r")
    assert pick([revoked], "student_display") is None
    assert pick([row("student_display"), row("student_display")], "student_display") is None
    pilot = row("student_display", audience="pilot_testers")
    assert pick([pilot], "student_display", audience="all_learners") is None
    assert pick([pilot], "student_display", audience="pilot_testers") is pilot
    assert pick([pilot], "student_display", audience="project_team") is pilot
    ai = row("third_party_ai", processors=["another-provider"])
    assert pick([ai], "third_party_ai", processor="openai") is None
    assert pick([ai], "third_party_ai") is None  # no processor named: deny
    assert pick([row("student_display")], "redistribution") is None  # one use never covers another


def test_a_new_edition_or_another_file_has_no_rights():
    granted = rights.self_authored(None, "book", SHA)
    old = RevisionRow(book_id="book", source_sha256=SHA, approved=True,
                      technical_status="technically_validated")  # fmt: skip
    new = RevisionRow(book_id="book", source_sha256="b" * 64, approved=True,
                      technical_status="technically_validated")  # fmt: skip
    other = RevisionRow(book_id="other", source_sha256=SHA, approved=True,
                        technical_status="technically_validated")  # fmt: skip
    for r in (old, new, other):
        r.attached_grants = granted
    assert rights.student_visible(old) and rights.may_send_to_ai(old)
    assert not rights.student_visible(new) and not rights.may_send_to_ai(new)
    assert not rights.student_visible(other) and not rights.may_offline(other)


def test_grants_are_complete_single_book_and_never_overlap(connection):  # noqa: F811
    with session(connection) as db, db.begin():
        with pytest.raises(RightsError, match="evidence_reference"):
            grant(db, "student_display", evidence_reference=" ")
        with pytest.raises(RightsError, match="SHA-256"):
            grant(db, "student_display", sha="*")  # no wildcard: one exact file
        with pytest.raises(RightsError, match="time zone"):
            grant(db, "student_display", effective_from=datetime(2026, 1, 1))
        with pytest.raises(RightsError, match="names its processors"):
            grant(db, "third_party_ai")
        with pytest.raises(RightsError, match="display grant"):
            grant(db, "redistribution", max_excerpt_chars=100)
        with pytest.raises(RightsError, match="end after"):
            grant(db, "student_display", expires_at=START)
        first = grant(db, "student_display", expires_at=START + timedelta(days=90), **FULL)
        with pytest.raises(RightsError, match="overlaps"):
            grant(db, "student_display", effective_from=START + timedelta(days=30), **FULL)
        # A renewal starting when the first ends is fine.
        grant(db, "student_display", effective_from=first.expires_at, **FULL)


def test_a_statutory_basis_cites_the_section_and_the_rule_in_force(connection):  # noqa: F811
    """Copyright Act 2023 s.70(1) exempts acts only "as specified in the rules": citing the act
    alone, or a section without its rule, is refused. Test wording, not a real exception."""
    with session(connection) as db, db.begin():
        for evidence in ("Copyright Act 2023", "Copyright Act 2023 section 70(1)"):
            with pytest.raises(RightsError, match="statutory basis"):
                grant(db, "local_processing", basis="statutory_exception",
                      evidence_reference=evidence)  # fmt: skip
        with pytest.raises(RightsError, match="basis must be"):
            grant(db, "local_processing", basis="free_download")
        g = grant(db, "local_processing", basis="statutory_exception",
                  evidence_reference="TEST ONLY: section 70(1), test rule 9 (not a real rule)")  # fmt: skip
        assert g.basis == "statutory_exception"
        assert grant(db, "student_display", **FULL).basis == "holder_grant"


def test_grants_and_review_records_are_permanent(connection, blob_dir):  # noqa: F811
    rev = imported(connection, blob_dir, approved=False)["revision_id"]
    with session(connection) as db, db.begin():
        g = current(db, rev, "local_processing")
        for sql in (
            f"UPDATE source_grants SET audience = 'all_learners' WHERE id = {g.id}",
            f"UPDATE source_grants SET evidence_reference = 'x' WHERE id = {g.id}",
            f"DELETE FROM source_grants WHERE id = {g.id}",
        ):
            with pytest.raises(DBAPIError, match="permanent|cannot be changed"):
                with db.begin_nested():
                    db.execute(text(sql))
        rights.revoke(db, g.id, "test owner", "test")  # gaining a revocation is the one change
        with pytest.raises(RightsError, match="already revoked"):
            rights.revoke(db, g.id, "test owner", "again")
        with pytest.raises(DBAPIError, match="cannot be changed"):
            with db.begin_nested():
                db.execute(text(f"UPDATE source_grants SET revoked_by = 'x' WHERE id = {g.id}"))
        from services.ingestion import review

        page = db.scalar(select(PageRow).where(PageRow.revision_id == rev))
        grant(db, "local_processing", effective_from=rights.now())
        review.record_page(db, rev, page.pdf_page_index, page.text_sha256, "tester", "accept")
        for sql in ("UPDATE source_reviews SET reviewer = 'x'", "DELETE FROM source_reviews"):
            with pytest.raises(DBAPIError, match="permanent|cannot be changed"):
                with db.begin_nested():
                    db.execute(text(sql))


# --- through the API -------------------------------------------------------------------------


def test_expiry_revocation_and_renewal_on_every_route(connection, blob_dir):  # noqa: F811
    result = published(
        connection, blob_dir, redistribution=dict(audience="all_learners", offline_packs=True)
    )
    rev = result["revision_id"]
    cite = citation_of(connection, result)
    with client_for(connection, blob_dir) as c:
        assert all(v for k, v in reachable(c, result, cite).items() if k != "pdf")
        with session(connection) as db, db.begin():
            rights.revoke(db, current(db, rev, "student_display").id, "test owner", "test")
        assert not any(reachable(c, result, cite).values())  # revoked: gone everywhere
        with session(connection) as db, db.begin():
            past = rights.now() - timedelta(minutes=1)
            grant(db, "student_display", effective_from=past - timedelta(days=1),
                  expires_at=past, **FULL)  # fmt: skip
        assert not any(reachable(c, result, cite).values())  # expired: still gone
        with session(connection) as db, db.begin():
            grant(db, "student_display", effective_from=rights.now() - timedelta(seconds=1), **FULL)
        assert reachable(c, result, cite)["page"]  # renewed: back, under the new grant


def test_one_book_approved_never_opens_another(connection, blob_dir):  # noqa: F811
    a = published(connection, blob_dir)
    meta = META | {"token": "testbook0000002", "egov_url": META["egov_url"] + "2"}
    with session(connection) as db, db.begin():
        grant(db, "local_processing", book_id=f"nctb-2026-{meta['token']}")
        b = import_book(db, meta=meta, pdf=scanned_pdf(), pages=ocr_pages(), ocr=OCR, approved=True)
        from test_real_books import accept_every_page
        from services.ingestion import review

        accept_every_page(db, b["revision_id"])
        review.authorize(db, b["revision_id"], "t", "t", technical_status="technically_validated")
    with client_for(connection, blob_dir) as c:
        assert reachable(c, a, citation_of(connection, a))["page"]
        got = reachable(c, b, citation_of(connection, b))
        assert not any(v for k, v in got.items() if k != "books")  # the list is checked below
        books = c.get("/v1/catalog/books?grade=6&medium=english&edition_id=nctb-2026",
                      headers=headers()).json()["data"]["items"]  # fmt: skip
        assert [x["id"] for x in books] == [a["book_id"]]


def test_excerpt_limits_cover_the_whole_answer_and_govern_stored_answers(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir)
    rev = result["revision_id"]
    with client_for(connection, blob_dir) as c:
        status, path = ask(c, result, "1")
        assert status == 202
        full = answer_of(c, path)[1]
        assert full["answer_status"] == "grounded" and len(full["citations"]) >= 2
        first = len(full["citations"][0]["quote"])
        limit = first + len(full["citations"][1]["quote"]) - 1  # room for one excerpt, not two
        with session(connection) as db, db.begin():
            rights.revoke(db, current(db, rev, "student_display").id, "test owner", "stricter")
            grant(db, "student_display", effective_from=rights.now() - timedelta(seconds=1),
                  audience="all_learners", max_excerpt_chars=limit, **ALLOWANCE,
                  attribution="Excerpt courtesy of the test rights holder.")  # fmt: skip
        # The stored answer replays under the grant in force now.
        status, shown = answer_of(c, path)
        assert status == 200 and shown["answer_status"] == "partial"
        assert sum(len(x["quote"]) for x in shown["citations"]) <= limit
        assert len(shown["claims"]) == 1 and shown["text"] == shown["claims"][0]["text"]
        assert any("limited to" in x for x in shown["limitations"])
        assert "Excerpt courtesy of the test rights holder." in shown["limitations"]
        assert all(x["attribution"] for x in shown["citations"])
        # A new answer is limited too, and pages, sections and the pack are not shown.
        status, path2 = ask(c, result, "2")
        second = answer_of(c, path2)[1]
        assert sum(len(x["quote"]) for x in second["citations"]) <= limit
        issued = {x["id"] for x in shown["citations"] + second["citations"]}
        urls = {
            "page": f"/v1/catalog/pages/{rev}-p13?revision_id={rev}",
            "sections": f"/v1/catalog/chapters/{rev}-ch1/sections?revision_id={rev}",
            "offline": f"/v1/catalog/books/{result['book_id']}/offline?revision_id={rev}",
        }
        assert {k: c.get(u, headers=headers()).status_code for k, u in urls.items()} == {
            k: 404 for k in urls
        }
        # Only excerpts are permitted: a citation is served only if it was issued to this
        # learner and fits; any other block's citation is refused, however short.
        with session(connection) as db:
            blocks = db.scalars(
                select(BlockRow).join(PageRow).where(PageRow.revision_id == rev).limit(8)
            ).all()
            spans = [(b.citation_id, b.span_end - b.span_start) for b in blocks]
        for cid, size in spans:
            got = c.get(f"/v1/catalog/citations/{cid}?revision_id={rev}", headers=headers())
            assert got.status_code == (200 if size <= limit and cid in issued else 404)
            if got.status_code == 200:
                assert got.json()["data"]["attribution"].startswith("Excerpt courtesy")


def test_attribution_accompanies_every_kind_of_excerpt(connection, blob_dir):  # noqa: F811
    credit = "Source: test rights holder, used with permission."
    result = published(
        connection, blob_dir, display=FULL | {"attribution": credit},
        redistribution=dict(audience="all_learners", offline_packs=True),
    )  # fmt: skip
    rev, book = result["revision_id"], result["book_id"]
    with client_for(connection, blob_dir) as c:
        q = f"revision_id={rev}"
        page = c.get(f"/v1/catalog/pages/{rev}-p13?{q}", headers=headers()).json()["data"]
        sections = c.get(f"/v1/catalog/chapters/{rev}-ch1/sections?{q}", headers=headers())
        pack = c.get(f"/v1/catalog/books/{book}/offline?{q}", headers=headers()).json()["data"]
        cite = citation_of(connection, result)
        citation = c.get(f"/v1/catalog/citations/{cite}?{q}", headers=headers()).json()["data"]
        _, path = ask(c, result, "3")
        answer = answer_of(c, path)[1]
    assert page["attribution"] == credit and citation["attribution"] == credit
    assert all(s["attribution"] == credit for s in sections.json()["data"]["items"])
    assert all(p["attribution"] == credit for p in pack["pages"].values())
    assert all(x["attribution"] == credit for x in pack["citations"].values())
    assert credit in answer["limitations"] and all(
        x["attribution"] == credit for x in answer["citations"]
    )


def test_pdf_download_and_offline_packs_need_their_own_terms(connection, blob_dir):  # noqa: F811
    result = published(
        connection, blob_dir, redistribution=dict(audience="all_learners", offline_packs=True)
    )
    rev, book = result["revision_id"], result["book_id"]
    q = f"revision_id={rev}"
    with client_for(connection, blob_dir) as c:
        assert (
            c.get(f"/v1/catalog/books/{book}/source.pdf?{q}", headers=headers()).status_code == 404
        )
        assert c.get(f"/v1/catalog/books/{book}/offline?{q}", headers=headers()).status_code == 200
        with session(connection) as db, db.begin():
            rights.revoke(db, current(db, rev, "student_display").id, "test owner", "excerpts only")
            grant(db, "student_display", effective_from=rights.now() - timedelta(seconds=1),
                  audience="all_learners", attribution=TEST_CREDIT, max_excerpt_chars=3000,
                  **ALLOWANCE)  # fmt: skip
        # Redistribution alone cannot put whole pages on a device without full-page display.
        assert c.get(f"/v1/catalog/books/{book}/offline?{q}", headers=headers()).status_code == 404


def test_official_list_says_available_only_while_published(connection, blob_dir, monkeypatch):  # noqa: F811
    from services.api import nctb_links

    row = {"grade": "6", "version": "english", "title": "Science (test scan)", "serial": "1",
           "subject_family": "science", "official_page": "https://nctb.gov.bd/pages/x",
           "token": META["token"]}  # fmt: skip
    monkeypatch.setattr(nctb_links, "catalogue", lambda: {"academic_year": 2026, "books": [row]})
    url = "/v1/nctb/official-books?grade=6&medium=english"
    with client_for(connection, blob_dir) as c:
        state = lambda: c.get(url, headers=headers()).json()["data"]["items"][0]["availability"]  # noqa: E731
        assert state() == "official_link"
        result = published(connection, blob_dir)
        assert state() == "available"
        with session(connection) as db, db.begin():
            g = current(db, result["revision_id"], "student_display")
            rights.revoke(db, g.id, "test owner", "test revocation")
        # Still processed, so this learner may add their own copy; no longer shown to all.
        assert state() == "add_to_library"


def test_audiences_nest_from_project_team_to_all_learners(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir, display=FULL | dict(audience="pilot_testers"))
    cite = citation_of(connection, result)
    with client_for(connection, blob_dir) as c:
        assert not any(reachable(c, result, cite).values())  # a public deployment
        c.app.state.audience = "pilot_testers"
        assert reachable(c, result, cite)["page"]
        c.app.state.audience = "project_team"
        assert reachable(c, result, cite)["page"]


def test_the_tutor_also_needs_local_processing(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir)
    with client_for(connection, blob_dir) as c:
        with session(connection) as db, db.begin():
            g = current(db, result["revision_id"], "local_processing")
            rights.revoke(db, g.id, "test owner", "processing withdrawn")
        assert ask(c, result, "4")[0] == 403  # no retrieval or answering
        page = f"/v1/catalog/pages/{result['revision_id']}-p13?revision_id={result['revision_id']}"
        assert c.get(page, headers=headers()).status_code == 200  # display is a separate right


def test_a_revocation_during_a_turn_discards_the_answer(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir)
    rev = result["revision_id"]

    class RevokingTutor(DeterministicTutor):
        async def generate(self, question, language, evidence):
            with session(connection) as db, db.begin():
                rights.revoke(db, current(db, rev, "student_display").id, "test owner", "mid-turn")
            return await super().generate(question, language, evidence)

    with client_for(connection, blob_dir) as c:
        c.app.state.tutor_provider = RevokingTutor()
        assert ask(c, result, "5")[0] == 403
    with session(connection) as db:
        assert (
            db.scalar(select(TutorTurnRow).where(TutorTurnRow.idempotency_key == "rc-t-000005"))
            is None
        )


def test_a_stored_answer_is_not_replayed_after_revocation(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir)
    with client_for(connection, blob_dir) as c:
        _, path = ask(c, result, "6")
        assert answer_of(c, path)[0] == 200
        with session(connection) as db, db.begin():
            g = current(db, result["revision_id"], "student_display")
            rights.revoke(db, g.id, "test owner", "test")
        assert c.get(path, headers=headers()).status_code == 404


# --- embedding jobs --------------------------------------------------------------------------


def test_the_rights_check_for_embedding_reads_current_grants(engine):  # noqa: F811
    from sqlalchemy.orm import Session

    from services.ingestion.index import authorized_tokens

    sha = digest(b"rights-check-test-file")
    with Session(engine) as db, db.begin():
        g = rights.record(
            db, book_id="nctb-2026-rightscheck00001", source_sha256=sha, use="third_party_ai",
            rights_holder="test rights holder", evidence_reference="test", effective_from=START,
            recorded_by="test", processors=["openai"],
        )  # fmt: skip
        gid = g.id
    try:
        files = {("rightscheck00001", sha), ("rightscheck00002", sha)}
        assert authorized_tokens(URL, "third_party_ai", files) == {("rightscheck00001", sha)}
        assert authorized_tokens(URL, "local", files) == set()  # a different use
        with Session(engine) as db, db.begin():
            rights.revoke(db, gid, "test owner", "test")
        assert authorized_tokens(URL, "third_party_ai", files) == set()
    finally:
        with Session(engine) as db, db.begin():
            db.execute(text("SET LOCAL adhyay.purge = 'on'"))
            db.execute(text(f"DELETE FROM source_grants WHERE id = {gid}"))


def test_an_embedding_run_stops_sending_a_book_whose_grant_is_withdrawn(tmp_path, monkeypatch):
    import asyncio
    import json
    from argparse import Namespace

    from services.api.retrieval import HashEmbedder
    from services.ingestion import index as indexer

    class External(HashEmbedder):
        external = True
        sent: list[str] = []

        async def embed(self, texts):
            External.sent += texts
            return await super().embed(texts)

    rows = [
        {"id": f"{tok}-p{i}-c0", "text": f"{tok} passage {i}", "token": tok, "source_sha256": SHA,
         "edition": "2026", "grade": "6", "title": "t", "pdf_page_index": i, "printed_page": i,
         "verified_eligible": True, "quality_flags": [], "tokens": 5}
        for tok in ("kept", "withdrawn") for i in range(3)
    ]  # fmt: skip
    path = tmp_path / "chunks.jsonl"
    path.write_text("".join(json.dumps(r) + "\n" for r in rows))
    answers = iter([{("kept", SHA), ("withdrawn", SHA)}, {("kept", SHA)}])
    monkeypatch.setattr(indexer, "authorized_tokens", lambda url, use, files: next(answers))
    a = Namespace(chunks=path, qdrant_path=tmp_path / "q", qdrant_url=None, limit=None,
                  database_url="db")  # fmt: skip
    run = asyncio.run(indexer.index(a, External()))
    assert run["withdrawn_during_run"] == 3 and run["added"] == 3
    assert all(t.startswith("kept") for t in External.sent)


def test_revoking_a_processing_grant_can_delete_its_vectors(connection, blob_dir, tmp_path):  # noqa: F811
    import asyncio

    from qdrant_client import QdrantClient

    from services.api.retrieval import Doc, HashEmbedder, VectorIndex
    from services.ingestion import review

    rev = imported(connection, blob_dir, approved=False)["revision_id"]
    path = tmp_path / "qdrant"
    client = QdrantClient(path=str(path))
    index = VectorIndex(HashEmbedder(), client)
    asyncio.run(index.ensure([Doc("b1", "this book", rev), Doc("o1", "another book", "other-rev")]))
    client.close()
    with session(connection) as db, db.begin():
        g = rights.revoke(db, current(db, rev, "local_processing").id, "test owner", "withdrawn")
        assert review.withdraw_vectors(db, g, path) == 0
    client = QdrantClient(path=str(path))
    index = VectorIndex(HashEmbedder(), client)
    assert index.count(rev) == 0 and index.count("other-rev") == 1
    client.close()
