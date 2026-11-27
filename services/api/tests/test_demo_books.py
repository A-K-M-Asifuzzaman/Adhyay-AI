"""Self-authored demonstration books, Bangla stemming and the medium-aware fallback tutor."""

import asyncio

from sqlalchemy import select
from sqlalchemy.orm import Session

from services.api import sources
from services.api.grounding import DeterministicTutor, Evidence
from services.api.retrieval import BM25, stem, tokens
from services.api.sources import BlockRow, ChapterRow, PageRow, RevisionRow, checked_page
from services.ingestion.demo_books import build, pages_for

from test_slice import connection, engine  # noqa: F401


def test_bangla_endings_fold_for_search_but_exact_forms_still_win():
    assert stem("সালোকসংশ্লেষণে") == stem("সালোকসংশ্লেষণ") == "সালোকসংশ্লেষণ"
    assert stem("পানির") == "পানি" and stem("ঘর") == "ঘর" and stem("water") == "water"
    docs = [tokens("উদ্ভিদ সালোকসংশ্লেষণ করে।"), tokens("মাটি ও পানি।")]
    assert BM25(docs).scores(tokens("সালোকসংশ্লেষণে কী হয়?"))[0] > 0
    exact, inflected = BM25([tokens("পানি"), tokens("পানির")]).scores(tokens("পানি"))
    assert exact > inflected > 0


def test_demo_books_are_labelled_verifiable_and_idempotent(connection, tmp_path, monkeypatch):  # noqa: F811
    monkeypatch.setattr(sources, "BLOB_DIR", tmp_path)
    with Session(connection, join_transaction_mode="create_savepoint") as db, db.begin():
        made = [build(db, lang) for lang in ("en", "bn")]
        assert [m["status"] for m in made] == ["created", "created"]
        assert [m["pages"] for m in made] == [29, 29]
        for m in made:
            r = db.get(RevisionRow, m["revision_id"])
            assert (r.source_kind, r.text_source, r.pdf_store, r.approved) == (
                "synthetic_fixture",
                "authored",
                "blob",
                True,
            )
            assert r.title.startswith("DEMONSTRATION CONTENT")
            pages = db.scalars(select(PageRow).where(PageRow.revision_id == r.id)).all()
            for p in pages:
                checked_page(r, p)  # authored text is held to its hash
            assert {p.printed_page_label for p in pages} == {str(n) for n in range(1, 30)}
        assert [build(db, lang)["status"] for lang in ("en", "bn")] == ["already present"] * 2


def test_page_order_puts_maths_after_science():
    pages = pages_for("en")
    assert [p["chapter"] for p in pages][-3:] == ["maths"] * 3
    assert pages[0]["text"].startswith(pages[0]["title"] + "\n\n")


def test_fallback_tutor_answers_only_in_the_books_language(connection, tmp_path, monkeypatch):  # noqa: F811
    monkeypatch.setattr(sources, "BLOB_DIR", tmp_path)
    with Session(connection, join_transaction_mode="create_savepoint") as db, db.begin():
        rev = build(db, "bn")["revision_id"]
        r = db.get(RevisionRow, rev)
        p = db.scalars(select(PageRow).where(PageRow.revision_id == rev)).first()
        b = db.scalars(
            select(BlockRow).where(BlockRow.page_id == p.id, BlockRow.kind == "paragraph")
        ).first()
        e = Evidence(r, db.get(ChapterRow, p.chapter_id), p, b)
        bn = asyncio.run(DeterministicTutor().generate("প্রশ্ন", "bn", [e]))
        en = asyncio.run(DeterministicTutor().generate("question", "en", [e]))
    assert bn.answer_status == "grounded" and "self-authored Bangla" in bn.limitations[0]
    assert en.answer_status == "unsupported" and not en.citations
