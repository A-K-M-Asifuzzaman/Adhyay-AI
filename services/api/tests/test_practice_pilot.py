"""NCTB practice pilot: AI-generated questions, checked against their page by the importer
(services.ingestion.practice_pilot), stored as machine_checked and shown to learners labelled
"ai_generated", never as human-reviewed. The book is a self-made scan shaped like an NCTB book
(no NCTB text), added on the learner-copy basis."""

import pytest
from alembic import command
from sqlalchemy import select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from types import SimpleNamespace

from services.api.practice import LEARNER_READY, PROVENANCE, QuestionRow, typed_correct
from services.api.schemas import Question
from services.api.seed_demo import CHAPTER, QUESTIONS, REVISION, seed
from services.api.sources import BlockRow, PageRow, digest
from services.ingestion.practice_pilot import admitted, load, main, shuffled
from test_learner_library import BOOK, library_book
from test_migration_safety import scratch  # noqa: F401
from test_real_books import blob_dir, client_for, scanned_pdf, session  # noqa: F401
from test_slice import connection, engine, headers  # noqa: F401

QUOTE = "Paragraph 3 of page 12.  Water changes state\nwhen it is heated or cooled."


def item(rev, **changes):
    return {
        "id": "pilot-q1",
        "revision_id": rev,
        "chapter_id": f"{rev}-ch1",
        "pdf_page_index": 13,
        "kind": "mcq",
        "prompt": "According to the page, when does water change state?",
        "options": ["When it is heated or cooled", "When magnetised", "In the dark", "Never"],
        "correct": 0,
        "answer": None,
        "evidence_quote": QUOTE,
        "rationale": "The page says water changes state when it is heated or cooled.",
        "concept": "changes-of-state",
        "difficulty": "easy",
    } | changes


def blank(rev, **changes):
    return item(rev, **{
        "id": "pilot-q2",
        "kind": "fill_blank",
        "prompt": "Water changes ____ when it is heated or cooled.",
        "options": [],
        "correct": None,
        "answer": "state",
    } | changes)  # fmt: skip


def accept(i, spellings=None):
    """A review row accepting [i], listing its answer (or the given spellings)."""
    listed = [i["answer"]] if i.get("kind") == "fill_blank" else None
    listed = (spellings or {}).get(i["id"], listed)
    return {"id": i["id"], "verdict": "accept", "reasons": [], "accepted": listed}


def run(connection, bank, accepted=None, spellings=None, review=None):  # noqa: F811
    """Imports [bank] under a review accepting every item unless [review] is given."""
    review = [accept(i, spellings) for i in bank] if review is None else review
    with session(connection) as db, db.begin():
        return load(db, bank, review, accepted)


@pytest.fixture
def rev(connection, blob_dir, monkeypatch):  # noqa: F811
    return library_book(connection, monkeypatch)["revision_id"]


def test_learner_ready_includes_machine_checked_only_with_the_checked_states():
    assert set(LEARNER_READY) == {"developer_checked", "machine_checked", "teacher_reviewed"}
    assert PROVENANCE == {
        "self_authored_demo": "mock",
        "ai_generated_grounded": "ai_generated",
        "generated_learner_copy": "auto_generated",  # flagship E: never in LEARNER_READY
    }


def test_wire_question_accepts_ai_generated_and_nothing_unlisted():
    q = dict(id="q", concept_id="c", prompt="p ____", kind="fill_blank", options=[],
             time_limit_seconds=120)  # fmt: skip
    assert Question(**q, provenance_status="ai_generated").provenance_status == "ai_generated"
    with pytest.raises(ValueError):
        Question(**q, provenance_status="verified")


def test_constraints_allow_the_pilot_and_nothing_else(connection):  # noqa: F811
    demo = QUESTIONS[0][0]
    for authorship, status, ok in [
        ("ai_generated_grounded", "machine_checked", True),
        ("self_authored_demo", "machine_checked", True),
        ("ai_generated", "machine_checked", False),
        ("ai_generated_grounded", "ai_checked", False),
    ]:
        with connection.begin_nested() as nested:
            stmt = text(
                "INSERT INTO practice_questions (id, version, revision_id, chapter_id, block_id,"
                " concept_id, difficulty, prompt, options, correct_option_id, kind, review_status,"
                " answer, rationale, authorship) SELECT 'constraint-q', version, revision_id,"
                " chapter_id, block_id, concept_id, difficulty, prompt, options,"
                " correct_option_id, kind, :status, answer, rationale, :authorship"
                " FROM practice_questions WHERE id = :demo"
            )
            params = dict(status=status, authorship=authorship, demo=demo)
            if ok:
                connection.execute(stmt, params)
            else:
                with pytest.raises(IntegrityError):
                    connection.execute(stmt, params)
            nested.rollback()


def test_0021_downgrade_removes_pilot_questions_and_restores_the_old_rules(scratch):  # noqa: F811
    config, engine = scratch  # noqa: F811
    command.upgrade(config, "head")
    with Session(engine) as db, db.begin():
        seed(db)
    copy = (
        "INSERT INTO practice_questions (id, version, revision_id, chapter_id, block_id,"
        " concept_id, difficulty, prompt, options, correct_option_id, kind, review_status,"
        " answer, rationale, authorship) SELECT 'ai-q', version, revision_id, chapter_id,"
        " block_id, concept_id, difficulty, prompt, options, correct_option_id, kind,"
        " 'machine_checked', answer, rationale, 'ai_generated_grounded'"
        " FROM practice_questions WHERE id = :demo"
    )
    with engine.begin() as c:
        c.execute(text(copy), {"demo": QUESTIONS[0][0]})
    command.downgrade(config, "0020")
    with engine.connect() as c:
        ids = set(c.execute(text("SELECT id FROM practice_questions")).scalars())
        assert ids == {q[0] for q in QUESTIONS}
        with pytest.raises(IntegrityError):
            c.execute(text(copy), {"demo": QUESTIONS[0][0]})
    command.upgrade(config, "head")
    with engine.begin() as c:
        c.execute(text(copy), {"demo": QUESTIONS[0][0]})


def test_importer_saves_checked_items_cited_to_the_quoted_block(connection, rev):  # noqa: F811
    bank = [item(rev), blank(rev), item(rev, id="pilot-not-accepted", prompt="Other?")]
    summary = run(connection, bank, ["pilot-q1", "pilot-q2"])
    assert summary == {
        "imported": ["pilot-q1", "pilot-q2"],
        "skipped_existing": [],
        "refused": {},
        "not_accepted": 1,
    }
    with session(connection) as db:
        page = db.scalars(
            select(PageRow).where(PageRow.revision_id == rev, PageRow.pdf_page_index == 13)
        ).one()
        start = page.original_text.index("Paragraph 3 of page 12.")
        q1, q2 = db.get(QuestionRow, "pilot-q1"), db.get(QuestionRow, "pilot-q2")
        block = db.get(BlockRow, q1.block_id)
        assert block.page_id == page.id and block.span_start <= start < block.span_end
        assert (q1.authorship, q1.review_status) == ("ai_generated_grounded", "machine_checked")
        assert [o["id"] for o in q1.options] == list("abcd")
        assert sorted(o["text"] for o in q1.options) == sorted(item(rev)["options"])
        key = {o["id"]: o["text"] for o in q1.options}[q1.correct_option_id]
        assert key == "When it is heated or cooled"
        assert q2.answer == {"accepted": ["state"]} and q2.correct_option_id is None
    # Questions are immutable: a second run keeps them as they are.
    again = run(connection, [item(rev, prompt="Changed?")])
    assert again["skipped_existing"] == ["pilot-q1"] and again["imported"] == []


@pytest.mark.parametrize(
    "changes, reason",
    [
        # (a) revision, chapter and page
        (dict(revision_id="no-such-revision"), "revision_not_found"),
        (dict(chapter_id=CHAPTER), "chapter_not_in_revision"),
        (dict(pdf_page_index=23), "page_not_in_chapter"),
        (dict(pdf_page_index=999), "page_not_in_chapter"),
        # (b) the evidence is on the page
        (dict(evidence_quote="Water boils at the top of the mountain."), "quote_not_on_page"),
        # (d) multiple choice
        (dict(options=["When it is heated or cooled", "In the dark", "Never"]),
         "mcq_needs_four_options"),
        (dict(options=["When it is heated or cooled", "Never", "never", "In the dark"]),
         "mcq_options_not_distinct"),
        (dict(correct=1), "correct_option_not_in_quote"),
        (dict(options=["When it is heated or cooled", "Water", "In the dark", "Never"]),
         "distractor_in_quote"),
        (dict(correct=4), "mcq_invalid_correct"),
        # shape
        (dict(difficulty="hard"), "invalid_difficulty"),
        (dict(kind="numeric"), "invalid_kind"),
        (dict(evidence_quote="  "), "missing_evidence_quote"),
    ],
)  # fmt: skip
def test_importer_refuses_an_mcq_that_fails_a_check(connection, rev, changes, reason):  # noqa: F811
    summary = run(connection, [item(rev, **changes)])
    assert summary["imported"] == [] and reason in summary["refused"]["pilot-q1"], summary


@pytest.mark.parametrize(
    "changes, reason",
    [
        (dict(answer="temperature"), "answer_not_in_quote"),
        (dict(prompt="Water changes what when it is heated or cooled?"), "prompt_has_no_blank"),
        (dict(answer=None), "missing_answer"),
        (dict(options=["state"]), "fill_blank_has_options"),
    ],
)
def test_importer_refuses_a_fill_blank_that_fails_a_check(connection, rev, changes, reason):  # noqa: F811
    summary = run(connection, [blank(rev, **changes)])
    assert summary["imported"] == [] and reason in summary["refused"]["pilot-q2"], summary


def test_review_admits_only_accepted_verdicts():
    review = [
        {"id": "a", "verdict": "accept", "reasons": [], "accepted": ["x"]},
        {"id": "b", "verdict": "reject", "reasons": ["off page"], "accepted": []},
        {"id": "c", "verdict": "accept", "reasons": []},
    ]
    assert admitted(review, None) == (["a", "c"], {"a": ["x"], "c": None}, set())
    assert admitted(review, ["c", "b"])[0] == ["c"]  # --accepted only narrows the review
    # Named twice: refused whatever the rows say, so a "reject" is never outvoted.
    twice = review + [{"id": "b", "verdict": "accept", "reasons": [], "accepted": ["y"]}]
    assert admitted(twice, None) == (["a", "c"], {"a": ["x"], "c": None}, {"b"})


def test_a_review_naming_an_id_twice_imports_neither(connection, rev):  # noqa: F811
    q = blank(rev)
    review = [accept(q), {"id": q["id"], "verdict": "reject", "reasons": ["off page"]}]
    summary = run(connection, [q], review=review)
    assert summary["imported"] == [] and summary["refused"] == {q["id"]: ["duplicate_review"]}
    # Nor can a second "accept" silently replace the spellings of the first.
    review = [accept(q), accept(q, {q["id"]: ["state", "anything"]})]
    assert run(connection, [q], review=review)["refused"] == {q["id"]: ["duplicate_review"]}


def test_the_review_file_is_required(tmp_path):
    bank, ids = tmp_path / "bank.json", tmp_path / "ids.json"
    bank.write_text("[]")
    ids.write_text("[]")
    with pytest.raises(SystemExit) as refused:
        main(["--database-url", "postgresql+psycopg:///unused", "--bank", str(bank),
              "--accepted", str(ids)])  # fmt: skip
    assert refused.value.code == 2  # argparse: --review is missing; nothing was opened


def test_a_quote_across_two_blocks_is_refused(connection, rev):  # noqa: F811
    with session(connection) as db:
        page = db.scalars(
            select(PageRow).where(PageRow.revision_id == rev, PageRow.pdf_page_index == 13)
        ).one()
        first, second = db.scalars(
            select(BlockRow).where(BlockRow.page_id == page.id).order_by(BlockRow.ordinal)
        ).all()[:2]
    assert first.span_end <= second.span_start  # this book's blocks do not overlap
    quote = page.original_text[max(first.span_start, first.span_end - 40) : second.span_start + 40]
    summary = run(connection, [item(rev, evidence_quote=quote, correct=0,
                                    options=["Zzz", "Yyy", "Xxx", "Www"])])  # fmt: skip
    assert "quote_spans_blocks" in summary["refused"]["pilot-q1"], summary


def test_options_are_shuffled_stably_per_question():
    options = ["right", "w1", "w2", "w3"]
    positions = set()
    for n in range(24):
        stored, key = shuffled(f"pilot-{n}", options, 0)
        assert shuffled(f"pilot-{n}", options, 0) == (stored, key)  # the same on every run
        assert [o["id"] for o in stored] == list("abcd")
        assert {o["id"]: o["text"] for o in stored}[key] == "right"
        positions.add(key)
    assert len(positions) > 1  # the authored first place is not where the answer always lands


def test_reviewed_spellings_become_the_accepted_answers(connection, rev):  # noqa: F811
    spellings = {"pilot-q2": ["state", "states"], "pilot-q1": None}
    summary = run(connection, [item(rev), blank(rev)], spellings=spellings)
    assert summary["imported"] == ["pilot-q1", "pilot-q2"], summary  # an mcq needs no list
    with session(connection) as db:
        assert db.get(QuestionRow, "pilot-q2").answer == {"accepted": ["state", "states"]}


@pytest.mark.parametrize(
    "listed, reason",
    [
        (None, "review_has_no_accepted_list"),
        ([], "review_has_no_accepted_list"),
        (["states", " "], "review_has_no_accepted_list"),
        (["states"], "review_accepted_lacks_answer"),
    ],
)
def test_a_reviewed_fill_blank_needs_a_list_with_its_answer(connection, rev, listed, reason):  # noqa: F811
    summary = run(connection, [blank(rev)], spellings={"pilot-q2": listed})
    assert summary["refused"] == {"pilot-q2": [reason]}, summary


def test_every_reviewed_spelling_is_graded_correct():
    q = SimpleNamespace(
        kind="fill_blank", answer={"accepted": ["carbon-di-oxide", "carbon dioxide"]}
    )
    assert typed_correct(q, "carbon dioxide") and typed_correct(q, "Carbon-di-oxide")
    assert not typed_correct(q, "carbon")
    alone = SimpleNamespace(kind="fill_blank", answer={"accepted": ["carbon-di-oxide"]})
    assert not typed_correct(alone, "carbon dioxide")  # why the review lists every spelling


def test_importer_refuses_duplicates(connection, rev):  # noqa: F811
    # (f) the same id twice: neither is imported, whichever was meant.
    bank = [item(rev), item(rev, prompt="Another prompt?")]
    summary = run(connection, bank, review=[accept(item(rev))])
    assert summary["refused"] == {"pilot-q1": ["duplicate_id"]} and summary["imported"] == []
    # The same prompt (after normalisation) under two ids: the first only.
    twin = item(rev, id="pilot-q3", prompt="according to the page — when does WATER change state")
    summary = run(connection, [item(rev), twin])
    assert summary["imported"] == ["pilot-q1"]
    assert summary["refused"] == {"pilot-q3": ["duplicate_prompt"]}
    # ... and against a question already stored for the revision.
    summary = run(connection, [item(rev, id="pilot-q4")])
    assert summary["refused"] == {"pilot-q4": ["duplicate_prompt"]}
    # An accepted id missing from the bank is reported, not silently dropped.
    review = [{"id": "pilot-q9", "verdict": "accept", "reasons": []}]
    assert run(connection, [], review=review)["refused"] == {
        "pilot-q9": ["accepted_id_not_in_bank"]
    }


def test_importer_refuses_a_book_that_is_not_official_nctb(connection, rev):  # noqa: F811
    # (g) the self-authored demonstration book: a valid page and quote, the wrong book.
    with session(connection) as db:
        page = db.scalars(select(PageRow).where(PageRow.chapter_id == CHAPTER)).first()
    quote = page.original_text[:60]
    summary = run(connection, [item(REVISION, chapter_id=CHAPTER,
                                    pdf_page_index=page.pdf_page_index, evidence_quote=quote,
                                    options=["Zzz", "Yyy", "Xxx", "Www"])])  # fmt: skip
    assert "revision_not_official_nctb_practice" in summary["refused"]["pilot-q1"], summary


def test_a_learner_sees_pilot_questions_labelled_ai_generated(connection, rev, blob_dir):  # noqa: F811
    assert run(connection, [item(rev), blank(rev)])["imported"] == ["pilot-q1", "pilot-q2"]
    with client_for(connection, blob_dir) as c:
        books = "/v1/catalog/books?grade=6&medium=english&edition_id=nctb-2026"
        scope = dict(grade=6, medium="english", track="general_secondary",
                     edition_id="nctb-2026", book_id=BOOK, revision_id=rev,
                     chapter_ids=[f"{rev}-ch1"])  # fmt: skip
        body = {"scope": scope, "item_count": 2, "difficulty": "easy"}
        # Not in the learner's library yet: no practice, as for the reader.
        assert c.post("/v1/assessments", json=body,
                      headers=headers("a", "pilot-set-0001")).status_code == 404  # fmt: skip
        added = c.post("/v1/library", json={"book_id": BOOK, "source_sha256": digest(scanned_pdf())},
                       headers=headers("a", key="pilot-lib-0001"))  # fmt: skip
        assert added.status_code == 200, added.text
        assert c.get(books, headers=headers("a")).json()["data"]["items"]
        r = c.post("/v1/assessments", json=body, headers=headers("a", "pilot-set-0002"))
        assert r.status_code == 201, r.text
        data = r.json()["data"]
        assert {q["provenance_status"] for q in data["questions"]} == {"ai_generated"}
        assert c.get(f"/v1/assessments/{data['id']}", headers=headers("a")).json()["data"] == data
        tid = c.post("/v1/attempts", json={"assessment_id": data["id"]},
                     headers=headers("a", "pilot-att-0001")).json()["data"]["id"]  # fmt: skip
        mcq = next(q for q in data["questions"] if q["id"] == "pilot-q1")
        right = next(o["id"] for o in mcq["options"] if o["text"] == "When it is heated or cooled")
        answers = [{"question_id": "pilot-q1", "option_id": right},
                   {"question_id": "pilot-q2", "text": "State"}]  # fmt: skip
        result = c.post(f"/v1/attempts/{tid}/submit", json={"answers": answers},
                        headers=headers("a", "pilot-sub-0001"))  # fmt: skip
        assert result.status_code == 200, result.text
        graded = result.json()["data"]
        assert graded["correct_count"] == 2
        assert all(i["citations"][0]["verification_status"] == "verified_excerpt"
                   for i in graded["items"])  # fmt: skip
        assert all("Paragraph 3 of page 12." in i["citations"][0]["quote"]
                   for i in graded["items"])  # fmt: skip


def test_demo_questions_stay_mock_beside_pilot_ones(connection, blob_dir):  # noqa: F811
    with session(connection) as db, db.begin():
        demo = db.get(QuestionRow, QUESTIONS[0][0])
        db.add(QuestionRow(**{c.key: getattr(demo, c.key) for c in QuestionRow.__table__.columns}
                           | dict(id="ai-in-demo", prompt="An AI-written question?",
                                  authorship="ai_generated_grounded",
                                  review_status="machine_checked")))  # fmt: skip
    from test_slice import SCOPE

    with client_for(connection, blob_dir) as c:
        body = {"scope": SCOPE, "item_count": 20, "difficulty": "easy"}
        r = c.post("/v1/assessments", json=body, headers=headers("a", "mixed-set-0001"))
        assert r.status_code == 201, r.text
        got = {q["id"]: q["provenance_status"] for q in r.json()["data"]["questions"]}
        assert got.pop("ai-in-demo") == "ai_generated"
        assert set(got.values()) == {"mock"}
