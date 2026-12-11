"""New v2 library operations against authorized self-authored fixtures."""

from services.api import rights
from services.api.seed_demo import BOOK, EDITION, REVISION
from services.api.sources import RevisionRow

from test_rights_conditions import current
from test_rights_remediation import excerpts_only
from test_real_books import blob_dir, client_for  # noqa: F401
from test_slice import (  # noqa: F401
    BOOKS,
    SCOPE,
    client,
    connection,
    create_session,
    create_turn,
    edit,
    engine,
    events,
    headers,
)

SEARCH = f"/v1/catalog/books/{BOOK}/page-search"


def test_editions_discover_year_without_exposing_unapproved_books(connection, client):  # noqa: F811
    assert client.get("/v1/catalog/editions").status_code == 401
    with edit(connection) as db:
        db.get(RevisionRow, REVISION).edition_year = 2025
    assert client.get("/v1/catalog/editions", headers=headers()).json()["data"]["items"] == [
        {"id": EDITION, "year": 2025}
    ]
    assert client.get(BOOKS, headers=headers()).json()["data"]["items"][0]["edition_year"] == 2025
    with edit(connection) as db:
        rights.revoke(db, current(db, REVISION, "student_display").id, "qa", "withdrawn")
    assert client.get("/v1/catalog/editions", headers=headers()).json()["data"]["items"] == []


def test_search_anchors_are_exact_paginated_and_respect_revocation(connection, client):  # noqa: F811
    params = {"revision_id": REVISION, "q": " WATER ", "limit": 1}
    assert client.get(SEARCH, params=params).status_code == 401
    assert (
        client.get(SEARCH, params=params | {"revision_id": "wrong"}, headers=headers()).status_code
        == 404
    )
    first = client.get(SEARCH, params=params, headers=headers()).json()["data"]
    second = client.get(
        SEARCH, params=params | {"cursor": first["next_cursor"]}, headers=headers()
    ).json()["data"]
    assert first["items"] == [
        dict(
            page_id="demo-r1-page-0",
            chapter_id="demo-r1-changes",
            section_id="demo-r1-section-0",
            printed_page_label="D-7",
        )
    ]
    assert second["items"][0]["page_id"] == "demo-r1-page-1"
    assert second["next_cursor"] is None
    escaped = client.get(SEARCH, params=params | {"q": "%%"}, headers=headers())
    assert escaped.json()["data"]["items"] == []
    assert client.get(SEARCH, params=params | {"q": "  "}, headers=headers()).status_code == 422
    with edit(connection) as db:
        rights.revoke(db, current(db, REVISION, "student_display").id, "qa", "withdrawn")
    assert client.get(SEARCH, params=params, headers=headers()).status_code == 404


def test_excerpt_only_display_does_not_allow_page_search(connection, blob_dir):  # noqa: F811
    source = excerpts_only(connection, blob_dir)
    with client_for(connection, blob_dir) as excerpt_client:
        url = f"/v1/catalog/books/{source['book_id']}/page-search"
        response = excerpt_client.get(
            url, params={"revision_id": source["revision_id"], "q": "water"}, headers=headers()
        )
        assert response.status_code == 404


def test_page_scope_survives_retry_replay_and_constrains_sources(client):  # noqa: F811
    pinned = SCOPE | {"page_id": "demo-r1-page-0"}
    session = create_session(client, pinned).json()["data"]
    assert session["scope"]["page_id"] == pinned["page_id"]
    accepted = create_turn(client, session["id"])
    assert accepted.status_code == 202
    path = accepted.json()["data"]["events_path"]
    answer = events(client, path)[-1]["data"]
    assert answer["citations"]
    assert {c["source_page_id"] for c in answer["citations"]} == {pinned["page_id"]}
    assert create_turn(client, session["id"]).json() == accepted.json()
    assert events(client, path)[-1]["data"] == answer
    invalid = client.post(
        "/v1/tutor/sessions",
        json={"scope": SCOPE | {"page_id": "other-book-page"}},
        headers=headers(key="different-page-session"),
    )
    assert invalid.status_code == 404
