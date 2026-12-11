"""Attribution, per-revision identity, and offline packs versus PDF download.

Self-made test books only; every grant names a test rights holder."""

import json
from datetime import timedelta
from pathlib import Path

import pytest

from services.api.content_policy import official_pdf_url
from services.api import rights
from services.api.rights import RightsError
from services.ingestion import review
from services.ingestion.importer import import_book

from test_real_books import (  # noqa: F401
    META,
    OCR,
    TEST_CREDIT,
    accept_every_page,
    blob_dir,
    client_for,
    grant,
    imported,
    ocr_pages,
    scanned_pdf,
    session,
)
from test_rights_conditions import ALLOWANCE, FULL, answer_of, ask, current, published
from test_slice import client as slice_client  # noqa: F401
from test_slice import connection, engine, events, headers  # noqa: F401
from test_source_authorization import citation_of, reachable

EXAMPLES = Path(__file__).parents[3] / "contracts/http/examples"


def routes(result):
    rev, book = result["revision_id"], result["book_id"]
    q = f"revision_id={rev}"
    return {
        "page": f"/v1/catalog/pages/{rev}-p13?{q}",
        "pack": f"/v1/catalog/books/{book}/offline?{q}",
        "pdf": f"/v1/catalog/books/{book}/source.pdf?{q}",
    }


def codes(c, result):
    return {k: c.get(u, headers=headers()).status_code for k, u in routes(result).items()}


def test_an_external_book_without_valid_attribution_is_never_shown(connection, blob_dir):  # noqa: F811
    result = imported(connection, blob_dir, uses={"student_display": FULL})
    rev = result["revision_id"]
    with session(connection) as db, db.begin():
        g = current(db, rev, "student_display")
        rights.revoke(db, g.id, "test owner", "replace with one lacking attribution")
        # Recorded directly (as a hand-entered or migrated grant might be), not through
        # review grant, which refuses it.
        grant(db, "student_display", effective_from=rights.now() - timedelta(seconds=1),
              audience="all_learners", full_page_display=True)  # fmt: skip
        with pytest.raises(review.ReviewError, match="attribution"):
            review.grant(
                db, rev, "student_display", rights_holder="h", evidence_reference="e",
                effective_from=rights.now() + timedelta(days=400), recorded_by="t",
            )  # fmt: skip
        for bad in ("", "   ", "bell\x07", "line\nbreak", "x" * 501):
            with pytest.raises(RightsError, match="attribution"):
                grant(db, "student_display", attribution=bad,
                      effective_from=rights.now() + timedelta(days=800))  # fmt: skip
    with client_for(connection, blob_dir) as c:
        assert not any(reachable(c, result, citation_of(connection, result)).values())


def test_each_revision_carries_only_its_own_attribution(connection, blob_dir):  # noqa: F811
    a = published(connection, blob_dir, redistribution=dict(audience="all_learners",
                                                            offline_packs=True))  # fmt: skip
    meta = META | {"token": "testbook0000003", "egov_url": META["egov_url"] + "3"}
    other_credit = "Second test book, made for these tests."
    with session(connection) as db, db.begin():
        bid = f"nctb-2026-{meta['token']}"
        grant(db, "local_processing", book_id=bid)
        b = import_book(db, meta=meta, pdf=scanned_pdf(), pages=ocr_pages(), ocr=OCR, approved=True)
        accept_every_page(db, b["revision_id"])
        review.authorize(db, b["revision_id"], "t", "t", technical_status="technically_validated")
        grant(db, "student_display", book_id=bid, **(FULL | {"attribution": other_credit}))
    with client_for(connection, blob_dir) as c:
        for n, (result, credit) in enumerate(((a, TEST_CREDIT), (b, other_credit))):
            rev = result["revision_id"]
            q = f"revision_id={rev}"
            page = c.get(f"/v1/catalog/pages/{rev}-p13?{q}", headers=headers()).json()["data"]
            assert (page["attribution"], page["revision_id"]) == (credit, rev)
            cite = c.get(f"/v1/catalog/citations/{citation_of(connection, result)}?{q}",
                         headers=headers()).json()["data"]  # fmt: skip
            assert (cite["attribution"], cite["revision_id"], cite["source_kind"]) == (
                credit, rev, "official_pdf",
            )  # fmt: skip
            sections = c.get(f"/v1/catalog/chapters/{rev}-ch1/sections?{q}", headers=headers())
            assert {s["attribution"] for s in sections.json()["data"]["items"]} == {credit}
            _, path = ask(c, result, f"attr{n}")
            answer = answer_of(c, path)[1]
            assert {x["attribution"] for x in answer["citations"]} == {credit}
            assert {x["revision_id"] for x in answer["citations"]} == {rev}
            other = other_credit if credit == TEST_CREDIT else TEST_CREDIT
            assert other not in json.dumps(answer) and other not in json.dumps(page)
        pack = c.get(routes(a)["pack"], headers=headers()).json()["data"]
        assert other_credit not in json.dumps(pack)


@pytest.mark.parametrize(
    "redistribution,expect",
    [
        (None, dict(pack=404, pdf=404)),  # display only
        (dict(offline_packs=True), dict(pack=200, pdf=404)),
        (dict(pdf_download=True), dict(pack=404, pdf=200)),
        (dict(offline_packs=True, pdf_download=True), dict(pack=200, pdf=200)),
    ],
)
def test_offline_packs_and_pdf_download_are_permitted_separately(
    connection,  # noqa: F811
    blob_dir,  # noqa: F811
    redistribution,
    expect,
):
    d = None if redistribution is None else dict(audience="all_learners") | redistribution
    result = published(connection, blob_dir, redistribution=d)
    with client_for(connection, blob_dir) as c:
        got = codes(c, result)
        assert {k: got[k] for k in ("pack", "pdf")} == expect and got["page"] == 200
        page = c.get(routes(result)["page"], headers=headers()).json()["data"]
        # An official book's PDF is always NCTB's own download, never this API's copy: the
        # API serves it only under a redistribution grant (codes above).
        assert page["pdf_asset_path"] == official_pdf_url(page["book_id"])
        books = c.get("/v1/catalog/books?grade=6&medium=english&edition_id=nctb-2026",
                      headers=headers()).json()["data"]["items"]  # fmt: skip
        # The app keeps a book offline as records plus PDF: offered only when both are allowed.
        assert books[0]["rights_status"] == (
            "rehosting_authorized" if expect == dict(pack=200, pdf=200) else "unknown"
        )
        if expect["pack"] == 200:
            pack = c.get(routes(result)["pack"], headers=headers()).json()["data"]
            assert all(
                x["pdf_asset_path"] == official_pdf_url(page["book_id"])
                for x in pack["citations"].values()
            )


def test_a_redistribution_grant_must_say_what_it_allows(connection):  # noqa: F811
    with session(connection) as db, db.begin():
        with pytest.raises(RightsError, match="offline packs, PDF download or both"):
            grant(db, "redistribution", audience="all_learners")
        with pytest.raises(RightsError, match="belong to a redistribution grant"):
            grant(db, "student_display", offline_packs=True)


BOTH = dict(audience="all_learners", offline_packs=True, pdf_download=True)


@pytest.mark.parametrize(
    "state",
    ["not_yet_effective", "expired", "revoked", "wrong_audience", "excerpts_only"],
)
def test_whole_book_routes_close_in_every_unauthorised_state(connection, blob_dir, state):  # noqa: F811
    now = rights.now()
    if state == "excerpts_only":
        result = published(connection, blob_dir, display=dict(audience="all_learners",
                           attribution=TEST_CREDIT, max_excerpt_chars=3000, **ALLOWANCE),
                           redistribution=BOTH)  # fmt: skip
    elif state == "wrong_audience":
        result = published(connection, blob_dir,
                           redistribution=BOTH | dict(audience="pilot_testers"))  # fmt: skip
    else:
        result = published(connection, blob_dir)
        with session(connection) as db, db.begin():
            if state == "not_yet_effective":
                grant(db, "redistribution", effective_from=now + timedelta(days=1), **BOTH)
            elif state == "expired":
                grant(db, "redistribution", effective_from=now - timedelta(days=2),
                      expires_at=now - timedelta(seconds=1), **BOTH)  # fmt: skip
            else:
                g = grant(db, "redistribution", **BOTH)
                rights.revoke(db, g.id, "test owner", "withdrawn")
    with client_for(connection, blob_dir) as c:
        got = codes(c, result)
    assert (got["pack"], got["pdf"]) == (404, 404), got


def test_new_downloads_stop_when_redistribution_is_revoked(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir, redistribution=BOTH)
    with client_for(connection, blob_dir) as c:
        assert codes(c, result) == dict(page=200, pack=200, pdf=200)
        with session(connection) as db, db.begin():
            g = current(db, result["revision_id"], "redistribution")
            rights.revoke(db, g.id, "test owner", "withdrawn")
        assert codes(c, result) == dict(page=200, pack=404, pdf=404)
        page = c.get(routes(result)["page"], headers=headers()).json()["data"]
        assert page["pdf_asset_path"] == official_pdf_url(page["book_id"])  # NCTB's, not ours


def test_a_stored_answer_follows_the_pdf_terms_in_force_now(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir, redistribution=BOTH)
    with client_for(connection, blob_dir) as c:
        _, path = ask(c, result, "pdfterm1")
        assert all(x["pdf_asset_path"] for x in answer_of(c, path)[1]["citations"])
        with session(connection) as db, db.begin():
            g = current(db, result["revision_id"], "redistribution")
            rights.revoke(db, g.id, "test owner", "withdrawn")
        shown = answer_of(c, path)[1]
        # The original page stays NCTB's own download; this API's copy closed (route codes).
        assert shown["citations"] and all(
            x["pdf_asset_path"] == official_pdf_url(x["book_id"]) for x in shown["citations"]
        )
        assert all(x["attribution"] == TEST_CREDIT for x in shown["citations"])


def test_refusals_never_carry_restricted_text(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir)
    cite = citation_of(connection, result)
    rev = result["revision_id"]
    with session(connection) as db, db.begin():
        rights.revoke(db, current(db, rev, "student_display").id, "test owner", "withdrawn")
    with client_for(connection, blob_dir) as c:
        for url in (
            f"/v1/catalog/citations/{cite}?revision_id={rev}",
            f"/v1/catalog/pages/{rev}-p13?revision_id={rev}",
            f"/v1/catalog/chapters/{rev}-ch1/sections?revision_id={rev}",
        ):
            r = c.get(url, headers=headers())
            assert r.status_code == 404
            assert "Water changes state" not in r.text and TEST_CREDIT not in r.text


@pytest.mark.parametrize(
    "fixture,url",
    [
        ("page-0", "/v1/catalog/pages/demo-r1-page-0"),
        ("citation", "/v1/catalog/citations/demo-r1-cite-1-evaporation"),
        ("sections", "/v1/catalog/chapters/demo-r1-changes/sections?revision_id=demo-water-r1"),
    ],
)
def test_captured_examples_carry_every_field_the_server_sends(slice_client, fixture, url):  # noqa: F811
    """The app's tests read these captures; they must not drift from the live responses."""
    live = slice_client.get(url, headers=headers()).json()["data"]
    saved = json.loads((EXAMPLES / f"{fixture}.json").read_text())["data"]
    if fixture == "sections":
        live, saved = live["items"][0], saved["items"][0]
    assert set(live) == set(saved)
