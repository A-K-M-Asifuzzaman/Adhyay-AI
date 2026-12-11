"""Per-excerpt and per-answer citation limits (QA-01-R1, finding L02).

The unit is the Python string length of the stored quote: Unicode code points (NFC as
stored), not bytes and not visible characters. A Bangla conjunct such as ক্ষ is 3 code
points. Mutant M12 (removing the getCitation length check) passed the whole suite; the
route test below fails on it."""

from dataclasses import dataclass, field, replace

import pytest
from sqlalchemy import select

from services.api import rights
from services.api.rights import keep_within
from services.api.sources import BlockRow, PageRow, RevisionRow
from test_real_books import blob_dir, client_for  # noqa: F401
from test_rights_conditions import FULL, published, session
from test_slice import connection, engine, headers  # noqa: F401


def test_getcitation_enforces_the_limit_below_at_and_above(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir)
    rev = result["revision_id"]
    with session(connection) as db:
        spans = [
            (b.citation_id, b.span_end - b.span_start)
            for b in db.scalars(select(BlockRow).join(PageRow).where(PageRow.revision_id == rev))
        ]
    sizes = sorted({s for _, s in spans})
    limit = sizes[len(sizes) // 2]  # an exact block length, so below, equal and above all occur
    with session(connection) as db, db.begin():
        r = db.get(RevisionRow, rev)
        rights.revoke(db, rights.grant_of(r, "student_display").id, "test owner", "L02 boundary")
        rights.record(
            db, book_id=r.book_id, source_sha256=r.source_sha256, use="student_display",
            rights_holder="test rights holder", evidence_reference="synthetic L02 grant",
            effective_from=rights.now(), recorded_by="test", **FULL, max_excerpt_chars=limit,
        )  # fmt: skip
    assert {s < limit for _, s in spans} == {True, False} and any(s == limit for _, s in spans)
    with client_for(connection, blob_dir) as c:
        for cid, size in spans:
            got = c.get(f"/v1/catalog/citations/{cid}?revision_id={rev}", headers=headers())
            assert got.status_code == (200 if size <= limit else 404), (cid, size, limit)
            if got.status_code == 200:
                assert len(got.json()["data"]["quote"]) == size


@dataclass(frozen=True)
class Cit:
    id: str
    quote: str
    printed_page_label: str = "12"
    pdf_page_index: int = 11


@dataclass(frozen=True)
class Claim:
    text: str
    citation_ids: list


@dataclass(frozen=True)
class Ans:
    claims: list
    citations: list
    limitations: list = field(default_factory=list)
    answer_status: str = "grounded"
    text: str = ""

    def model_copy(self, update):
        return replace(self, **update)


def answer(*quotes):
    cits = [Cit(f"c{i}", q) for i, q in enumerate(quotes)]
    return Ans([Claim(q, [c.id]) for q, c in zip(quotes, cits)], cits)


def note(_pages):
    return "limited"


def kept(a):
    return [c.id for c in a.citations]


BN = "ক্ষমতা"  # 3 visible graphemes, 6 code points (ক ্ ষ ম ত া)


def test_bangla_is_measured_in_code_points():
    assert len(BN) == 6
    a = answer(BN, BN + "।")
    assert kept(keep_within(a, 6, "bn", note)) == ["c0"]  # 6 fits exactly, 7 more does not
    assert kept(keep_within(a, 5, "bn", note)) == []
    assert kept(keep_within(a, 13, "bn", note)) == ["c0", "c1"]


@pytest.mark.parametrize(
    ("limit", "expect"), [(19, ["c0"]), (20, ["c0", "c1"]), (21, ["c0", "c1"])]
)
def test_multi_citation_answers_stop_at_the_whole_claim_that_overflows(limit, expect):
    a = answer("x" * 10, "y" * 10)
    out = keep_within(a, limit, "en", note)
    assert kept(out) == expect
    assert (out.answer_status == "partial") == (expect != ["c0", "c1"])


def test_a_quote_already_held_costs_nothing_and_shared_citations_count_once():
    cits = [Cit("c0", "a" * 10), Cit("c1", "b" * 10)]
    a = Ans([Claim("one", ["c0"]), Claim("two", ["c0", "c1"])], cits)
    assert kept(keep_within(a, 20, "en", note)) == ["c0", "c1"]  # c0 counted once
    assert kept(keep_within(a, 10, "en", note, free={"c1"})) == ["c0", "c1"]  # c1 already held
