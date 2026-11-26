"""The offline pack is exactly what the per-record endpoints return, in one response."""

# ruff: noqa: F811

from services.api.seed_demo import BOOK, REVISION
from services.api.tests.test_slice import (  # noqa: F401
    BOOKS,
    client,
    connection,
    engine,
    headers,
)

PACK = f"/v1/catalog/books/{BOOK}/offline?revision_id={REVISION}"


def data(client, path):
    response = client.get(path, headers=headers())
    assert response.status_code == 200, response.text
    return response.json()["data"]


def test_pack_equals_the_individual_endpoints(client):
    pack = data(client, PACK)
    assert pack["book"] == data(client, BOOKS)["items"][0]
    chapters = data(client, f"/v1/catalog/books/{BOOK}/chapters?revision_id={REVISION}")
    assert pack["chapters"] == chapters["items"]
    for c in chapters["items"]:
        sections = data(client, f"/v1/catalog/chapters/{c['id']}/sections?revision_id={REVISION}")
        assert pack["sections"][c["id"]] == sections["items"]
    page_ids = {p for s in pack["sections"].values() for x in s for p in x["source_page_ids"]}
    assert set(pack["pages"]) == page_ids
    for pid, page in pack["pages"].items():
        assert page == data(client, f"/v1/catalog/pages/{pid}?revision_id={REVISION}")
    cited = {b["citation_id"] for s in pack["sections"].values() for x in s for b in x["blocks"]}
    assert set(pack["citations"]) == cited and len(cited) == 6
    for cid, citation in pack["citations"].items():
        assert citation == data(client, f"/v1/catalog/citations/{cid}?revision_id={REVISION}")
        page = pack["pages"][citation["source_page_id"]]
        assert (
            page["original_text"][citation["span_start"] : citation["span_end"]]
            == (citation["quote"])
        )


def test_pack_is_exact_revision_and_authenticated(client):
    assert client.get(PACK.replace(REVISION, "stale"), headers=headers()).status_code == 404
    assert client.get(f"/v1/catalog/books/{BOOK}/offline", headers=headers()).status_code == 422
    assert client.get(PACK).status_code == 401
