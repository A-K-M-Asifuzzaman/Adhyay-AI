"""QA-01 proposed regression tests (audit evidence, not merged into the production suite).

Copy into services/api/tests/ to run. Closes the M12 gap: no existing test reaches the
per-excerpt limit on GET /v1/catalog/citations for a whole-page grant that also states a
per-excerpt limit, so removing reader.py's length check left the suite green."""

from sqlalchemy import select

from services.api.sources import BlockRow, PageRow
from test_real_books import blob_dir, client_for  # noqa: F401
from test_rights_conditions import FULL, published, session
from test_slice import connection, engine, headers  # noqa: F401

LIMIT = 40


def test_whole_page_grant_still_enforces_the_per_excerpt_limit_on_citations(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir, display=FULL | {"max_excerpt_chars": LIMIT})
    rev = result["revision_id"]
    with session(connection) as db:
        blocks = db.scalars(select(BlockRow).join(PageRow).where(PageRow.revision_id == rev)).all()
        spans = [(b.citation_id, b.span_end - b.span_start) for b in blocks]
    assert any(size > LIMIT for _, size in spans) and any(size <= LIMIT for _, size in spans)
    with client_for(connection, blob_dir) as c:
        for cid, size in spans:
            got = c.get(f"/v1/catalog/citations/{cid}?revision_id={rev}", headers=headers())
            assert got.status_code == (200 if size <= LIMIT else 404), (cid, size, got.status_code)
