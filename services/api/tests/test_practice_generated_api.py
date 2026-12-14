"""Generated practice over HTTP (flagship E): only for a learner who holds the exact official
file, stored and shown only to that learner, no answer key before submission, the evidence
citation after it, one grading per attempt. The book is a self-made scan shaped like an NCTB
book with self-written text (no NCTB text), added on the learner-copy basis."""

# Imported pytest fixtures are intentionally named by test function parameters.
# ruff: noqa: F811

import json
from contextlib import contextmanager

from sqlalchemy import select

from services.api.practice import QuestionRow
from services.api.seed_demo import BOOK as DEMO_BOOK
from services.api.sources import digest
from services.ingestion.importer import import_book
from test_learner_library import BOOK
from test_real_books import (  # noqa: F401
    META,
    OCR,
    blob_dir,
    client_for,
    ocr_pages,
    scanned_pdf,
    session,
)
from test_slice import SCOPE as DEMO_SCOPE
from test_slice import connection, engine, headers  # noqa: F401

DEFINITIONS = (
    "Matter that has a fixed shape and a fixed volume is called a solid. "
    "Matter that takes the shape of its container is called a liquid. "
    "Matter that spreads out to fill any closed container is called a gas. "
    "The change of a liquid into vapour at its surface is called evaporation. "
    "The change of vapour back into a liquid on cooling is called condensation. "
    "Two or more elements joined together in fixed amounts are called a compound."
)


def pages():
    out = ocr_pages()
    out[3] = out[3] | {"text": out[3]["text"] + "\n\n" + DEFINITIONS}
    return out


def book(connection, monkeypatch, *holders):
    from services.api import nctb_links

    row = {"grade": "6", "version": "english", "title": "Science (test scan)", "serial": "1",
           "subject_family": "science", "official_page": "https://nctb.gov.bd/pages/x",
           "token": META["token"]}  # fmt: skip
    monkeypatch.setattr(nctb_links, "catalogue", lambda: {"academic_year": 2026, "books": [row]})
    with session(connection) as db, db.begin():
        result = import_book(db, meta=META, pdf=scanned_pdf(), pages=pages(), ocr=OCR,
                             library=True)  # fmt: skip
    rev = result["revision_id"]
    scope = dict(grade=6, medium="english", track="general_secondary", edition_id="nctb-2026",
                 book_id=BOOK, revision_id=rev, chapter_ids=[f"{rev}-ch1"])  # fmt: skip
    return scope


@contextmanager
def enabled(connection, blob_dir):
    """A server with ADHYAY_GENERATED_PRACTICE on (it is off by default)."""
    with client_for(connection, blob_dir) as c:
        c.app.state.generated_practice = True
        yield c


def hold(c, user):
    body = {"book_id": BOOK, "source_sha256": digest(scanned_pdf())}
    r = c.post("/v1/library", json=body, headers=headers(user, key=f"lib-{user}-0001"))
    assert r.status_code == 200, r.text


def create(c, scope, user="a", key="gen-0001", **changes):
    body = {"scope": scope, "item_count": 20, "difficulty": "any", "generate": "mixed", **changes}
    return c.post("/v1/assessments", json=body, headers=headers(user, key))


def keys(connection, ids):
    with session(connection) as db:
        rows = db.scalars(select(QuestionRow).where(QuestionRow.id.in_(ids))).all()
        return {
            q.id: (
                q.kind,
                q.correct_option_id or q.answer["accepted"][0],
                q.owner_uid,
                q.provenance,
            )
            for q in rows
        }


def test_generated_practice_only_for_the_learner_who_holds_the_book(
    connection, blob_dir, monkeypatch
):
    scope = book(connection, monkeypatch)
    with enabled(connection, blob_dir) as c:
        assert create(c, scope).status_code == 404  # not in the library: nothing at all
        hold(c, "a")
        r = create(c, scope, key="gen-0002")
        assert r.status_code == 201, r.text
        data = r.json()["data"]
        kinds = {q["kind"] for q in data["questions"]}
        assert kinds == {"mcq", "fill_blank"}
        assert all(q["provenance_status"] == "auto_generated" for q in data["questions"])
        raw = json.dumps(r.json())
        for secret in ("correct", "rationale", "accepted", 'provenance"'):
            assert secret not in raw
        stored = keys(connection, [q["id"] for q in data["questions"]])
        for q in data["questions"]:
            kind, answer, owner, provenance = stored[q["id"]]
            assert owner == "test-a"
            assert provenance["generator"] == "local-cloze-v1"
            assert provenance["basis"] == "learner_copy" and provenance["block_id"]
            assert provenance["verification"]["method"] == "deterministic_rules"
            if kind == "fill_blank":
                assert answer.casefold() not in q["prompt"].casefold()
        # Repeating the request generates nothing new: the same question ids exist once.
        again = create(c, scope, key="gen-0003").json()["data"]["questions"]
        assert {q["id"] for q in again} == {q["id"] for q in data["questions"]}
        # The shared bank path is untouched: no generated question ever appears there.
        bank = {"scope": scope, "item_count": 5, "difficulty": "any"}
        assert (
            c.post("/v1/assessments", json=bank, headers=headers("a", "bank-0001")).status_code
            == 404
        )


def test_generated_questions_are_isolated_per_learner(connection, blob_dir, monkeypatch):
    scope = book(connection, monkeypatch)
    with enabled(connection, blob_dir) as c:
        hold(c, "a")
        a = create(c, scope).json()["data"]
        assert create(c, scope, user="b", key="gen-b-0001").status_code == 404  # b lacks the file
        hold(c, "b")
        b = create(c, scope, user="b", key="gen-b-0002").json()["data"]
        assert not {q["id"] for q in a["questions"]} & {q["id"] for q in b["questions"]}
        assert c.get(f"/v1/assessments/{a['id']}", headers=headers("b")).status_code == 404
        r = c.post(
            "/v1/attempts", json={"assessment_id": a["id"]}, headers=headers("b", "att-b-0001")
        )
        assert r.status_code == 404
        # Removing the book closes the learner's generated practice too.
        assert c.delete(f"/v1/library/{BOOK}", headers=headers("a")).status_code == 200
        assert c.get(f"/v1/assessments/{a['id']}", headers=headers("a")).status_code == 404


def test_grading_shows_the_evidence_once(connection, blob_dir, monkeypatch):
    scope = book(connection, monkeypatch)
    with enabled(connection, blob_dir) as c:
        hold(c, "a")
        data = create(c, scope).json()["data"]
        att = c.post("/v1/attempts", json={"assessment_id": data["id"]},
                     headers=headers("a", "att-0001")).json()["data"]["id"]  # fmt: skip
        stored = keys(connection, [q["id"] for q in data["questions"]])
        answers = [
            {"question_id": q, "option_id": key}
            if kind == "mcq"
            else {"question_id": q, "text": key}
            for q, (kind, key, _, _) in stored.items()
        ]
        body = {"answers": answers}
        r = c.post(f"/v1/attempts/{att}/submit", json=body, headers=headers("a", "sub-0001"))
        assert r.status_code == 200, r.text
        result = r.json()["data"]
        assert result["correct_count"] == result["total_count"] == len(data["questions"])
        for item in result["items"]:
            assert item["rationale"] and item["citations"][0]["quote"]
            assert item["citations"][0]["book_id"] == BOOK
        # Replay with the same key: the same grading. A new key: refused, graded once.
        again = c.post(f"/v1/attempts/{att}/submit", json=body, headers=headers("a", "sub-0001"))
        assert again.status_code == 200 and again.json()["data"] == result
        other = c.post(f"/v1/attempts/{att}/submit", json=body, headers=headers("a", "sub-0002"))
        assert other.status_code == 409


def test_generation_options_and_scope(connection, blob_dir, monkeypatch):
    scope = book(connection, monkeypatch)
    with enabled(connection, blob_dir) as c:
        hold(c, "a")
        assert create(c, scope, difficulty="easy").status_code == 422  # not calibrated
        mcq = create(c, scope, key="gen-mcq-0001", generate="mcq", item_count=3).json()["data"]
        assert len(mcq["questions"]) == 3 and {q["kind"] for q in mcq["questions"]} == {"mcq"}
        fill = create(c, scope, key="gen-fill-0001", generate="fill_blank").json()["data"]
        assert {q["kind"] for q in fill["questions"]} == {"fill_blank"}
        assert all(q["options"] == [] for q in fill["questions"])
        # The self-authored demonstration chapter has no definitional sentence: no items.
        demo = dict(DEMO_SCOPE, book_id=DEMO_BOOK)
        assert create(c, demo, key="gen-demo-0001").status_code == 404


def test_the_local_nli_model_gates_generation_when_configured(connection, blob_dir, monkeypatch):
    from services.api.entailment import Judgement

    class Unconvinced:  # stands in for the local model: entails nothing
        async def judge(self, premise, hypothesis):
            return Judgement(0.0, 1.0, 0.0)

    scope = book(connection, monkeypatch)
    with enabled(connection, blob_dir) as c:
        hold(c, "a")
        c.app.state.retriever.entailment = Unconvinced()
        assert create(c, scope).status_code == 404  # every item rejected: nothing to show
        del c.app.state.retriever.entailment
        data = create(c, scope, key="gen-0009").json()["data"]
        stored = keys(connection, [q["id"] for q in data["questions"]])
        assert all(
            p["verification"]["method"] == "deterministic_rules" for *_, p in stored.values()
        )


def test_generated_practice_is_off_by_default(connection, blob_dir, monkeypatch):
    """Until the owner confirms the rights boundary: a holder gets 404, as before E, and the
    demonstration book's own practice is unaffected."""
    scope = book(connection, monkeypatch)
    with client_for(connection, blob_dir) as c:
        hold(c, "a")
        assert create(c, scope).status_code == 404
        demo = {"scope": DEMO_SCOPE, "item_count": 3, "difficulty": "easy"}
        assert (
            c.post("/v1/assessments", json=demo, headers=headers("a", "demo-0001")).status_code
            == 201
        )
    with session(connection) as db:
        assert not db.scalars(select(QuestionRow).where(QuestionRow.owner_uid.is_not(None))).all()


def own_page(connection):
    """A self-written page of definitions added to the self-authored demonstration chapter
    (rolled back with the test)."""
    from services.api.seed_demo import CHAPTER, REVISION
    from services.api.sources import BlockRow, PageRow
    from test_slice import edit

    lines = [s.strip() + "." for s in DEFINITIONS.split(".") if s.strip()]
    text = "\n" + "\n".join(lines) + "\n"
    with edit(connection) as db:
        db.add(PageRow(id="demo-r1-page-e1", chapter_id=CHAPTER, revision_id=REVISION,
                       section_id="demo-r1-section-e1", section_title="Definitions",
                       pdf_page_index=2, printed_page_label="D-9", original_text=text,
                       text_sha256=digest(text), extraction_method="pypdf-6.21.4-born-digital",
                       confidence=None, representation="structured"))  # fmt: skip
        db.flush()
        for k, line in enumerate(lines):
            start = text.index("\n" + line + "\n") + 1
            db.add(BlockRow(id=f"demo-r1-pe-{k}", page_id="demo-r1-page-e1", ordinal=k,
                            kind="paragraph", span_start=start, span_end=start + len(line),
                            citation_id=f"demo-r1-cite-e-{k}"))  # fmt: skip


def test_own_work_book_generates_with_the_flag_off(connection, blob_dir):
    """The project's own demonstration book needs no NCTB permission: generation works there
    with ADHYAY_GENERATED_PRACTICE off, and still only for the learner."""
    own_page(connection)
    with client_for(connection, blob_dir) as c:
        data = create(c, DEMO_SCOPE, key="own-0001").json()["data"]
        assert {q["provenance_status"] for q in data["questions"]} == {"auto_generated"}
        stored = keys(connection, [q["id"] for q in data["questions"]])
        assert {p["basis"] for *_, p in stored.values()} == {"own_work"}
        # Grading is covered above; this added page is not in the demonstration PDF, so its
        # citation cannot be issued here.
        assert c.get(f"/v1/assessments/{data['id']}", headers=headers("b")).status_code == 404
