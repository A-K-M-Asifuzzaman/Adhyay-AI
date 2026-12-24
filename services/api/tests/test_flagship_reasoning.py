"""Flagship workstream B: question references, exercise location, the maths pathway and the
verification indicators. Every page text here is self-authored synthetic fixture text that
imitates the NCTB layout; no textbook text is used."""

import asyncio
import json

import pytest
import sympy as sp

from services.api import rights
from services.api.exercise import locate, maths_problem
from services.api.grounding import Evidence, verify_answer
from services.api.math_solver import MathInputError, explain, solve
from services.api.reader import scope_for
from services.api.reference import indicators, intent, parse, route
from services.api.seed_demo import PDF
from services.api.sources import SELF_AUTHORED, BlockRow, ChapterRow, PageRow, RevisionRow, digest

# --- 1. Reference parsing ------------------------------------------------------------------


@pytest.mark.parametrize(
    "question, expected",
    [
        ("অনুশীলনী ১(ক) সমাধান কর", dict(question="1", subquestion="ক")),
        ("page 19 exercise 1(a)", dict(page="19", question="1", subquestion="a")),
        ("p.19 q5(b)", dict(page="19", question="5", subquestion="b")),
        ("pg 7", dict(page="7")),
        ("5 (ii) on page 42", dict(page="42", question="5", subquestion="ii")),
        ("প্রশ্ন ৫", dict(question="5")),
        ("Q3", dict(question="3")),
        ("২(ii)", dict(question="2", subquestion="ii")),
        ("১.ক", dict(question="1", subquestion="ক")),
        ("exercise 1.2", dict(exercise="1.2")),
        ("অনুশীলনী ৩.২", dict(exercise="3.2")),
        ("Ex. 3.1 Q 2", dict(exercise="3.1", question="2")),
        ("exercise 2.3 question 4 (c)", dict(exercise="2.3", question="4", subquestion="c")),
        ("পৃষ্ঠা ১৯ এর অনুশীলনী ১.২ এর ৩ নং প্রশ্ন", dict(page="19", exercise="1.2", question="3")),
        ("১৯ নং পৃষ্ঠার ২ নং প্রশ্নের (খ)", dict(page="19", question="2", subquestion="খ")),
        ("10 no page 2 no math", dict(page="10", question="2")),
        ("page no. 120 sum 3", dict(page="120", question="3")),
        ("problem 4 on p. 33", dict(page="33", question="4")),
        ("১৯ পৃষ্ঠা", dict(page="19")),
        ("ক্লাস ৮ পৃষ্ঠা ১৯", dict(grade=8, page="19")),
        ("class 10 p.5", dict(grade=10, page="5")),
        ("Class 8 math page 19 exercise 1(a)",
         dict(grade=8, subject="math", page="19", question="1", subquestion="a")),
        ("অষ্টম শ্রেণির গণিত বইয়ের ১৯ পৃষ্ঠার ১(ক)",
         dict(grade=8, subject="math", page="19", question="1", subquestion="ক")),
        ("৮ম শ্রেণি বাংলা ভার্সন গণিত পৃষ্ঠা ১৯",
         dict(grade=8, medium="bangla", subject="math", page="19")),
        ("class 9 english version physics page 30 question 2",
         dict(grade=9, medium="english", subject="physics", page="30", question="2")),
        ("grade seven science p12", dict(grade=7, subject="science", page="12")),
        ("chapter 2 page 19 question 1(a)", dict(chapter=2, page="19", question="1", subquestion="a")),
        ("২য় অধ্যায়ের ১৯ পৃষ্ঠার ১(ক)", dict(chapter=2, page="19", question="1", subquestion="ক")),
        ("ক্লাস ৭ বিজ্ঞান ২০ পেজ", dict(grade=7, subject="science", page="20")),
        ("higher math class 9 page 5", dict(grade=9, subject="higher_math", page="5")),
        ("solve 2x+3=7", {}),
        ("What is photosynthesis?", {}),
        ("What happened in 1971?", {}),
    ],
)  # fmt: skip
def test_references_are_parsed_in_bangla_english_and_mixed_text(question, expected):
    ref = parse(question)
    got = {k: v for k, v in vars(ref).items() if v is not None and k != "rest"}
    assert got == expected


@pytest.mark.parametrize(
    "question, expected",
    [
        ("give me similar questions", "practice"),
        ("আরও প্রশ্ন দাও", "practice"),
        ("এরকম কিছু অংক দাও", "practice"),
        ("explain page 19 with an animation", "visualize"),
        ("অ্যানিমেশন দিয়ে বোঝাও", "visualize"),
        ("show it on a number line", "visualize"),
        ("teach me the prerequisite first", "prerequisite"),
        ("আগে কী জানতে হবে?", "prerequisite"),
        ("What is photosynthesis?", None),
        ("solve 2x+3=7", None),
    ],
)
def test_intents_are_deterministic(question, expected):
    assert intent(question) == expected


# --- 2. Exercise location on synthetic pages -----------------------------------------------

BN_PAGE = (
    "অনুশীলনী ২.১\n১। সরল কর:\n(ক) ৩/৪ + ১/২   (খ) ২/৩ − ১/৬\n২। সমাধান কর:\n(ক) ২x + ৩ = ৭\n"
    "(খ) ৫x − ২ = ৩x + ৪\nঅনুশীলনী ২.২\n১। উৎপাদকে বিশ্লেষণ কর: x² + ৫x + ৬"
)
EN_PAGE = (
    "Exercise 3.1\n1. Simplify: (a) 3/4 + 1/2 (b) 2/3 - 1/6\n2. Solve the equations.\n"
    "(a) 2x + 3 = 7 (b) 5x - 2 = 3x + 4\n(i) x + y = 10, x - y = 2\n"
    "3. Find the area of a rectangle whose length is 8 cm and width is 5 cm."
)


@pytest.mark.parametrize(
    "text, where, problem",
    [
        (BN_PAGE, ("2.1", "1", "ক"), "3/4 + 1/2"),
        (BN_PAGE, ("2.1", "2", "খ"), "5x − 2 = 3x + 4"),
        (BN_PAGE, (None, "2", "ক"), "2x + 3 = 7"),
        (BN_PAGE, ("2.2", "1", None), "factorise x² + 5x + 6"),
        (EN_PAGE, (None, "1", "b"), "2/3 - 1/6"),
        (EN_PAGE, (None, "2", "a"), "2x + 3 = 7"),
        (EN_PAGE, (None, "2", "i"), "x + y = 10, x - y = 2"),
        (EN_PAGE, (None, "3", None),
         "Find the area of a rectangle whose length is 8 cm and width is 5 cm."),
    ],
)  # fmt: skip
def test_exercise_items_are_located_and_their_problem_extracted(text, where, problem):
    start, end = locate(text, *where)
    assert maths_problem(text[start:end]) == problem


@pytest.mark.parametrize(
    "where", [("2.3", None, None), (None, "9", None), ("2.1", "1", "ঘ"), (None, None, None)]
)
def test_missing_items_are_not_guessed(where):
    assert locate(BN_PAGE, *where) is None


# --- 3. Maths pathway: hand-derived answers, independently checked -------------------------


@pytest.mark.parametrize(
    "problem, language, answer, method",
    [
        ("2x + 3 = 7", "en", "x = 2", "substitution"),
        ("3x - 7 = 2x + 5", "en", "x = 12", "substitution"),
        ("x^2 - 5x + 6 = 0", "en", "x = 2, x = 3", "substitution"),
        ("x^2 + 1 = 0", "en", "no real solution", "re-evaluation"),
        ("1/2 + 1/3", "en", "5/6", "re-evaluation"),
        ("৩/৪ ÷ ১/২", "bn", "৩/২", "re-evaluation"),
        ("2x + y = 7, x - y = 2", "en", "x = 3, y = 1", "substitution"),
        ("x + y = 10 এবং x - y = 2", "bn", "x = ৬, y = ৪", "substitution"),
        ("2x + 3 < 7", "en", "x < 2", "substitution"),
        ("3 - 2x >= 1", "en", "x ≤ 1", "substitution"),
        ("factorise x^2 + 5x + 6", "en", "(x + 2)×(x + 3)", "equivalence"),
        ("expand (x + 2)(x + 3)", "en", "x^2 + 5x + 6", "equivalence"),
        ("area of a rectangle with length 5 cm and width 3 cm", "en", "15 cm²", "re-evaluation"),
        ("আয়তক্ষেত্রের দৈর্ঘ্য ৮ মিটার ও প্রস্থ ৫ মিটার হলে ক্ষেত্রফল কত?", "bn", "৪০ m²",
         "re-evaluation"),
        ("triangle base 6 cm height 4 cm area", "en", "12 cm²", "re-evaluation"),
        ("square side 4 m perimeter", "en", "16 m", "re-evaluation"),
        ("circle radius 7 cm area", "en", "49π cm² ≈ 153.94 cm²", "re-evaluation"),
        ("hypotenuse of a right triangle with sides 3 cm and 4 cm", "en", "5 cm", "re-evaluation"),
        ("hypotenuse 13 cm and one side 5 cm, find the other side", "en", "12 cm",
         "re-evaluation"),
        ("distance 120 km time 2 h speed?", "en", "60 km/h", "re-evaluation"),
        ("বেগ ৪০ কিমি/ঘণ্টা, সময় ৩ ঘণ্টা হলে দূরত্ব কত?", "bn", "১২০ km", "re-evaluation"),
    ],
)  # fmt: skip
def test_maths_work_is_exact_and_independently_checked(problem, language, answer, method):
    work = explain(problem, language)
    assert work["final_answer"] == answer
    assert work["check"]["method"] == method and work["check"]["passed"] is True
    assert work["concept"] and work["formula"] and work["steps"] and work["given"]


def test_sympy_agrees_with_the_hand_derived_answers():
    x, y = sp.symbols("x y")
    assert sp.solve(sp.Eq(2 * x + 3, 7), x) == [2]
    assert sp.solve([2 * x + y - 7, x - y - 2], [x, y]) == {x: 3, y: 1}
    assert sp.solve(sp.Lt(2 * x + 3, 7), x) == (x < 2) & (-sp.oo < x)
    assert sp.factor(x**2 + 5 * x + 6) == (x + 2) * (x + 3)
    assert sp.sqrt(13**2 - 5**2) == 12 and sp.Rational(1, 2) + sp.Rational(1, 3) == sp.Rational(
        5, 6
    )


@pytest.mark.parametrize(
    "hostile",
    ["x + y = 3, x + y = 3, x = 1", "2x + 3 < 7 < 9", "x^2 < 4", "rectangle area length 5 cm width 3 m",
     "speed 40 km/h", '__import__("os") < 1', "factorise 6"],
)  # fmt: skip
def test_unsupported_maths_is_refused(hostile):
    with pytest.raises(MathInputError):
        solve(hostile)


# --- 4. Routing over synthetic pages -------------------------------------------------------

P18 = "অধ্যায় ২\nঅনুশীলনী ২.১\n১। সরল কর:\n(ক) ৩/৪ + ১/২   (খ) ২/৩ − ১/৬\n"
P19 = (
    "২। সমাধান কর:\n(ক) ২x + ৩ = ৭\n(খ) ৫x − ২ = ৩x + ৪\n"
    "৩। নিচের চিত্রটি দেখে ত্রিভুজের প্রকার লেখ।\nঅনুশীলনী ২.২\n১। উৎপাদকে বিশ্লেষণ কর: x² + ৫x + ৬\n"
)


def book(
    labels=("18", "19"), texts=(P18, P19), subject="গণিত", text_source="authored", kind="paragraph"
):
    data = PDF.read_bytes()
    r = RevisionRow(
        id="flb-r1", book_id="flb-book", edition_id="flb-ed", grade_id="grade-8",
        medium="bangla", subject_id="flb-s", subject_title=subject, title=subject,
        source_sha256=digest(data), pdf_page_count=2, pdf_bytes=data, approved=True,
        text_source=text_source, **SELF_AUTHORED,
    )  # fmt: skip
    r.attached_grants = rights.self_authored(None, r.book_id, r.source_sha256)
    c = ChapterRow(id="flb-ch2", revision_id=r.id, title="Synthetic chapter", ordinal=1)
    out = []
    for i, (label, text) in enumerate(zip(labels, texts)):
        p = PageRow(id=f"flb-p{i}", chapter_id=c.id, revision_id=r.id, pdf_page_index=i,
                    printed_page_label=label, original_text=text, text_sha256=digest(text))  # fmt: skip
        start = 0
        for j, line in enumerate(text.split("\n")):
            if line:
                b = BlockRow(id=f"flb-b{i}-{j}", page_id=p.id, span_start=start,
                             span_end=start + len(line), citation_id=f"flb-c{i}-{j}", kind=kind)  # fmt: skip
                out.append(Evidence(r, c, p, b))
            start += len(line) + 1
    return out


def ask(records, question, mode="step_by_step", page_id=None):
    scope = scope_for(records[0].revision, None).model_copy(update={"page_id": page_id})
    routed = route(question, "bn", records, scope, mode)
    return routed, scope


def test_a_book_wide_exercise_question_is_resolved_by_printed_page_and_solved():
    records = book()
    routed, scope = ask(records, "পৃষ্ঠা ১৯ এর ২(ক) সমাধান কর")
    a = routed.answer
    assert a.answer_status == "grounded" and a.reference.status == "resolved"
    assert (a.reference.page_id, a.reference.printed_page, a.reference.pdf_page_index) == (
        "flb-p1",
        "19",
        1,
    )  # printed 19 is PDF index 1, never assumed equal
    assert a.reference.chapter_id == "flb-ch2" and a.math.final_answer == "x = ২"
    assert a.math.check.passed and [c.printed_page_label for c in a.citations] == ["19"]
    assert a.study.mode == "step_by_step" and a.study.items[-1].kind == "math_answer"
    final = asyncio.run(_finish(a, records, scope))
    assert final.verification.model_dump() == {"source": "verified", "calculation": "verified"}
    verify_answer(final, records, scope)  # a replay re-derives everything


async def _finish(answer, records, scope):
    from services.api.tutor import finish

    return finish(answer, "", "bn", records, (), scope, None, None, "step_by_step")


def test_the_scoped_page_answers_an_exercise_question_without_a_page_number():
    routed, _ = ask(book(), "অনুশীলনী ২(খ) সমাধান কর", page_id="flb-p1")
    assert routed.answer.math.final_answer == "x = ৩"


def test_chapter_number_refers_to_the_selected_books_contents():
    records = book()
    chosen, _ = ask(records, "Explain equations in chapter 2")
    assert chosen.reference.chapter_id == "flb-ch2"
    assert chosen.query == "Explain equations in"
    assert chosen.records == records
    wrong, _ = ask(records, "chapter 3, page 19, question 2(a)")
    assert wrong.answer.answer_status == "needs_clarification"
    assert wrong.answer.math is None


def test_an_exercise_is_found_across_the_book_and_runs_over_to_the_next_page():
    routed, _ = ask(book(), "অনুশীলনী ২.১ এর ২(ক)")
    assert routed.answer.reference.page_id == "flb-p1"  # header on 18, question on 19


def test_a_page_label_on_two_pages_asks_which_one():
    routed, _ = ask(book(labels=("19", "19")), "page 19 2(a)")
    a = routed.answer
    assert a.answer_status == "needs_clarification" and a.reference.status == "ambiguous"
    assert [c.page_id for c in a.reference.candidates] == ["flb-p0", "flb-p1"]
    assert indicators(a).calculation == "unavailable"


@pytest.mark.parametrize(
    "question, status",
    [
        ("page 99 1(a)", "not_found"),  # no such printed page
        ("প্রশ্ন ২(ক)", "none"),  # book-wide, no page: ask for it
        ("class 9 page 19 2(a)", "not_found"),  # another class's book
        ("page 19 7(a)", "resolved"),  # page found, item not on it
        ("page 19 question 3(ক)", "resolved"),  # no such part; the whole question has no maths
        ("page 19 question 3", "resolved"),  # found, but no expression in a maths book: type it
    ],
)
def test_unresolvable_references_ask_instead_of_guessing(question, status):
    a = ask(book(), question)[0].answer
    assert a.answer_status == "needs_clarification" and a.reference.status == status
    assert not a.citations and a.math is None


def test_unreliable_ocr_is_never_quoted_and_the_read_problem_must_be_confirmed():
    records = book(text_source="ocr", kind="pdf_fallback")
    a = ask(records, "page 19 2(ক)")[0].answer
    assert a.answer_status == "needs_clarification" and not a.citations and not a.claims
    assert a.math is None and a.reference.page_id == "flb-p1"  # never solved from OCR
    assert (a.transcription.status, a.transcription.read_method) == ("provisional", "text")
    assert indicators(a).model_dump() == {"source": "insufficient", "calculation": "unavailable"}
    verify_answer(a, records, scope_for(records[0].revision, None))
    from services.api.reference import confirm

    confirmed = confirm("হ্যাঁ", a, "bn", "step_by_step")  # solved only once confirmed
    assert confirmed.math.final_answer == "x = ২" and confirmed.transcription.status == "confirmed"
    damaged = book(
        texts=(P18, P19.replace("৩ = ৭", "৩? = ৭")), text_source="ocr", kind="pdf_fallback"
    )
    d = ask(damaged, "page 19 2(ক)")[0].answer  # an OCR-damage mark: type it, nothing offered
    assert (d.transcription.status, d.transcription.math_expression, d.math) == (
        "failed",
        None,
        None,
    )
    unread = ask(records, "page 19 question 3")[0].answer  # nothing parses: type it
    assert unread.answer_status == "needs_clarification" and unread.math is None


def test_a_typed_problem_goes_to_the_maths_engine_not_the_tutor():
    a = ask(book(), "সমাধান কর: 2x + 3 = 11", mode="explain")[0].answer
    assert a.answer_status == "not_found" and not a.citations and a.math.final_answer == "x = ৪"
    assert indicators(a).model_dump() == {"source": "unavailable", "calculation": "verified"}


def test_a_page_reference_narrows_the_search_to_that_page():
    routed, _ = ask(book(), "explain page 18", mode="explain")
    assert routed.answer is None and {e.page.id for e in routed.records} == {"flb-p0"}


def test_a_non_maths_exercise_searches_the_book_for_its_answer():
    routed, _ = ask(book(subject="বিজ্ঞান"), "page 19 question 3", mode="explain")
    assert routed.answer is None and routed.query and routed.reference.status == "resolved"


def test_tampered_maths_or_indicators_fail_verification():
    records = book()
    a = ask(records, "page 19 2(ক)", mode="explain")[0].answer
    scope = scope_for(records[0].revision, None)
    bad = a.model_copy(update={"math": a.math.model_copy(update={"final_answer": "x = 5"})})
    with pytest.raises(ValueError):
        verify_answer(bad, records, scope)
    wrong = a.model_copy(update={"verification": indicators(a).model_copy(
        update={"calculation": "failed"})})  # fmt: skip
    with pytest.raises(ValueError):
        verify_answer(wrong, records, scope)


# --- 5. Book-wide scope through the API (flagship 4.1) -------------------------------------

from services.api.tests.test_slice import (  # noqa: E402,F401  (fixtures)
    SCOPE,
    client,
    connection,
    create_turn,
    engine,
    events,
    headers,
)

BOOK_WIDE = {k: v for k, v in SCOPE.items() if k != "chapter_ids"}


def test_a_session_without_chapters_covers_the_whole_book(client):  # noqa: F811
    r = client.post("/v1/tutor/sessions", json={"scope": BOOK_WIDE, "mode": "explain"},
                    headers=headers(key="flb-session-0001"))  # fmt: skip
    assert r.status_code == 201, r.text
    assert "chapter_ids" not in r.json()["data"]["scope"]
    turn = create_turn(client, r.json()["data"]["id"], key="flb-turn-0001")
    assert turn.status_code == 202, turn.text
    final = events(client, turn.json()["data"]["events_path"])[-1]["data"]
    assert final["answer_status"] == "grounded" and final["citations"]
    assert final["verification"] == {"source": "verified", "calculation": "not_applicable"}


@pytest.mark.parametrize(
    "change",
    [{"book_id": "other"}, {"grade": 7}, {"edition_id": "wrong"}, {"page_id": "invented"},
     {"revision_id": "stale"}],
)  # fmt: skip
def test_a_book_wide_scope_keeps_every_scope_check(client, change):  # noqa: F811
    r = client.post("/v1/tutor/sessions", json={"scope": BOOK_WIDE | change, "mode": "explain"},
                    headers=headers(key="flb-session-0002"))  # fmt: skip
    assert r.status_code == 404, r.text


def test_practice_still_names_its_chapters(client):  # noqa: F811
    r = client.post("/v1/assessments", json={"scope": BOOK_WIDE},
                    headers=headers(key="flb-assess-0001"))  # fmt: skip
    assert r.status_code == 422


def test_intents_point_elsewhere_without_searching(client):  # noqa: F811
    r = client.post("/v1/tutor/sessions", json={"scope": SCOPE, "mode": "explain"},
                    headers=headers(key="flb-session-0003"))  # fmt: skip
    sid = r.json()["data"]["id"]
    turn = create_turn(client, sid, question="give me similar questions", key="flb-turn-0003")
    final = events(client, turn.json()["data"]["events_path"])[-1]["data"]
    assert final["action"] == {
        "intent": "practice",
        "chapter_id": SCOPE["chapter_ids"][0],
        "mode": "",
    }
    assert final["citations"] == [] and final["verification"]["source"] == "insufficient"
    maths = create_turn(client, sid, question="solve 2x + 3 = 11", key="flb-turn-0004")
    final = events(client, maths.json()["data"]["events_path"])[-1]["data"]
    assert final["math"]["final_answer"] == "x = 4" and final["math"]["check"]["passed"]
    assert final["verification"] == {"source": "unavailable", "calculation": "verified"}


@pytest.mark.parametrize(
    "question, search",
    [
        ("explain photosynthesis with an animation", "explain photosynthesis"),
        ("অ্যানিমেশন দিয়ে ভগ্নাংশ বোঝাও", "ভগ্নাংশ বোঝাও"),
    ],
)
def test_the_intent_phrase_is_not_searched(question, search):
    from services.api.reference import without_intent

    assert without_intent(question) == search


def test_a_missing_part_never_picks_one_of_several_problems():
    a = ask(book(), "page 19 2(ঘ)")[0].answer  # question 2 has no part ঘ, and two problems
    assert a.answer_status == "needs_clarification" and not a.citations and a.math is None
    assert a.reference.question == "2" and a.reference.subquestion == "ঘ"
    assert maths_problem("(a) 2x + 3 = 7 (b) 5x - 2 = 3x + 4", only=True) is None
    assert maths_problem("2. Solve 2x + 3 = 7", only=True) == "2x + 3 = 7"


# --- 6. Page-image reading and the provisional transcription workflow ----------------------


@pytest.mark.parametrize(
    "text, expression, failing",
    [
        ("Solve: 2x + 3 = 7", "2x + 3 = 7", []),
        ("২x + ৩ = ৭", "2x+3=7", []),  # Bangla digits
        ("x² + 5x + 6", "x^2+5x+6", []),  # superscript power
        ("2x + 3 = 7", "2x+3=1", ["numbers_in_text"]),  # a misread number
        ("2x + 3 = 7", "2y+3=7", ["variables_in_text"]),
        ("3 + 1 = x", "3/1=x", ["fractions_match"]),
        ("x + 1 = 2", "(x+1=2", ["brackets_balanced"]),
        ("x + 1 = 2", "x+*1=2", ["symbols_valid"]),
        ("In the figure, find x if x + 3 = 7", "x+3=7", ["no_figure_needed"]),
        ("প্রমাণ কর যে ত্রিভুজের কোণগুলো সমান", None, ["expression_present", "symbols_valid",
                                                    "numbers_in_text", "no_figure_needed"]),
    ],
)  # fmt: skip
def test_a_reading_is_checked_against_its_own_text(text, expression, failing):
    from services.api.vision_exercise import checks

    assert [c["name"] for c in checks(text, expression) if not c["passed"]] == failing


def test_vision_is_off_unless_a_local_model_server_is_configured(monkeypatch):
    from services.api import vision_exercise as v

    monkeypatch.delenv("ADHYAY_EXERCISE_VISION_URL", raising=False)
    assert v.endpoint() is None
    monkeypatch.setenv("ADHYAY_EXERCISE_VISION_URL", "https://models.example.com")
    assert v.endpoint() is None  # never a hosted endpoint
    monkeypatch.setenv("ADHYAY_EXERCISE_VISION_URL", "http://127.0.0.1:11434")
    assert v.endpoint() == "http://127.0.0.1:11434"


@pytest.mark.parametrize(
    "env,expected",
    [
        ({"ADHYAY_LOCAL_LLM_MODEL": "m", "ADHYAY_LOCAL_LLM_KEEP_ALIVE": "60m"}, "60m"),
        ({"ADHYAY_LOCAL_LLM_MODEL": "other", "ADHYAY_LOCAL_LLM_KEEP_ALIVE": "60m"}, "60s"),
        ({"ADHYAY_LOCAL_LLM_MODEL": "m"}, "60s"),
        ({"ADHYAY_LOCAL_LLM_KEEP_ALIVE": "60m"}, "60s"),
        ({}, "60s"),
    ],
    ids=["teacher-model", "another-model", "no-stay-set", "other-than-default", "nothing-set"],
)
def test_a_page_read_keeps_the_teachers_model_loaded(monkeypatch, env, expected):
    import httpx

    from services.api import vision_exercise as v

    for name in ("ADHYAY_LOCAL_LLM_MODEL", "ADHYAY_LOCAL_LLM_KEEP_ALIVE"):
        monkeypatch.delenv(name, raising=False)
    for name, value in env.items():
        monkeypatch.setenv(name, value)
    sent = []

    def reply(request):
        sent.append((json.loads(request.content), request.extensions["timeout"]["read"]))
        return httpx.Response(200, json={"message": {"content": "{}"}})

    async def read():
        async with httpx.AsyncClient(transport=httpx.MockTransport(reply)) as http:
            await v.read_once(http, "http://127.0.0.1:1", "m", b"png", "1", "a")

    asyncio.run(read())
    [(body, timeout)] = sent
    assert body["keep_alive"] == expected and timeout == v.READ_TIMEOUT
    assert body["model"] == "m" and body["options"] == {"temperature": 0, "num_predict": 200}


def test_a_page_read_recognises_the_teachers_default_model(monkeypatch):
    from services.api.settings import Settings
    from services.api.vision_exercise import keep_alive

    monkeypatch.delenv("ADHYAY_LOCAL_LLM_MODEL", raising=False)
    monkeypatch.setenv("ADHYAY_LOCAL_LLM_KEEP_ALIVE", "60m")
    assert keep_alive(Settings.model_fields["local_llm_model"].default) == "60m"
    assert keep_alive("another-model") == "60s"


def _seen(monkeypatch, status, expression, text, labels=True):
    from services.api import vision_exercise as v

    reads = [
        v.Read("m-small", 5.0, expression, labels, text),
        v.Read("m-large", 9.0, expression, labels, text),
    ]

    async def fake(revision, index, question, sub):
        return v.VisionResult(status, expression, text, ["m-small", "m-large"], 14, reads)

    monkeypatch.setenv("ADHYAY_EXERCISE_VISION_URL", "http://127.0.0.1:11434")
    monkeypatch.setattr(v, "read_page_item", fake)


def _image_turn(monkeypatch, status, expression, text, question="page 19 question 3", labels=True):
    from services.api.reference import with_vision

    _seen(monkeypatch, status, expression, text, labels)
    records = book(text_source="ocr", kind="pdf_fallback")
    routed, scope = ask(records, question)
    assert routed.vision is not None
    return asyncio.run(with_vision(routed, "en", "step_by_step")).answer, records, scope


def test_agreeing_checked_image_reads_are_solved_but_stay_provisional(monkeypatch):
    a, records, scope = _image_turn(monkeypatch, "agreed", "5x - 2 = 3x + 4", "5x − 2 = 3x + 4")
    t = a.transcription
    assert a.answer_status == "needs_clarification" and not a.citations
    assert (t.status, t.read_method, t.page_id, t.printed_page) == (
        "provisional", "page_image_local_model", "flb-p1", "19")  # fmt: skip
    assert (
        t.models == ["m-small", "m-large"] and t.read_ms == 14 and all(c.passed for c in t.checks)
    )
    assert a.math.final_answer == "x = 3" and a.math.check.passed
    final = asyncio.run(_finish(a, records, scope))
    verify_answer(final, records, scope)


@pytest.mark.parametrize(
    "status, expression, text, outcome",
    [
        ("candidate", "5x - 2 = 3x + 4", "5x − 2 = 3x + 4", "provisional"),  # reads differ
        ("agreed", "5x - 2 = 3x + 9", "5x − 2 = 3x + 4", "provisional"),  # a number not in the text
        ("agreed", "x + 3 = 7", "In the figure, x + 3 = 7", "failed"),  # needs its figure
        ("none", None, "", "failed"),  # nothing readable: never made up
    ],
)
def test_unchecked_image_reads_are_shown_for_confirmation_without_working(
    monkeypatch, status, expression, text, outcome
):
    a, records, scope = _image_turn(monkeypatch, status, expression, text)
    assert a.answer_status == "needs_clarification" and a.math is None and not a.citations
    assert a.transcription.status == outcome and a.transcription.math_expression == (
        expression if outcome == "provisional" else None
    )
    verify_answer(asyncio.run(_finish(a, records, scope)), records, scope)


@pytest.mark.parametrize(
    "reply, method, answer",
    [("yes", "page_image_local_model", "x = 3"), ("5x - 2 = 3x + 8", "learner_typed", "x = 5")],
)
def test_the_learner_confirms_or_corrects_a_provisional_reading(monkeypatch, reply, method, answer):
    from services.api.reference import confirm

    prior, records, scope = _image_turn(monkeypatch, "agreed", "5x - 2 = 3x + 4", "5x − 2 = 3x + 4")
    a = confirm(reply, prior, "en", "step_by_step")
    assert (a.transcription.status, a.transcription.read_method) == ("confirmed", method)
    assert a.math.final_answer == answer and a.reference.page_id == "flb-p1"
    verify_answer(asyncio.run(_finish(a, records, scope)), records, scope)
    assert confirm("what is a set?", prior, "en", "explain") is None  # not a confirmation
    assert confirm("yes", a, "en", "explain") is None  # already confirmed


def test_a_transcription_that_disagrees_with_the_maths_fails_verification(monkeypatch):
    a, records, scope = _image_turn(monkeypatch, "agreed", "5x - 2 = 3x + 4", "5x − 2 = 3x + 4")
    bad = a.model_copy(
        update={"transcription": a.transcription.model_copy(update={"math_expression": "x = 9"})}
    )
    with pytest.raises(ValueError):
        verify_answer(asyncio.run(_finish(bad, records, scope)), records, scope)


def test_the_page_is_rendered_to_an_image_in_memory(tmp_path, monkeypatch):
    from services.api.vision_exercise import render

    monkeypatch.chdir(tmp_path)
    image = render(PDF.read_bytes(), 0)
    assert image.startswith(b"\x89PNG") and len(image) > 1000
    assert list(tmp_path.iterdir()) == []  # nothing written next to the process


def test_a_problem_typed_after_type_it_is_solved_against_the_page(monkeypatch):
    from services.api.reference import confirm

    monkeypatch.delenv("ADHYAY_EXERCISE_VISION_URL", raising=False)
    records = book(text_source="ocr", kind="pdf_fallback")
    prior = ask(records, "page 19 question 3")[0].answer  # nothing readable: type it
    assert prior.transcription.status == "failed" and prior.math is None
    a = confirm("2x + 3 = 11", prior, "bn", "step_by_step")  # the app sends just the expression
    assert (a.transcription.status, a.transcription.read_method) == ("confirmed", "learner_typed")
    assert a.reference.page_id == "flb-p1" and a.math.check.passed
    scope = scope_for(records[0].revision, None)
    verify_answer(asyncio.run(_finish(a, records, scope)), records, scope)


@pytest.mark.parametrize(
    "text, labels",
    [("x=3", True), ("  ...  ", True), ("5x − 2 = 3x + 4", False)],  # short, not maths, wrong item
)
def test_an_implausible_reading_fails_instead_of_asking_to_confirm(monkeypatch, text, labels):
    a, records, scope = _image_turn(monkeypatch, "candidate", "x = 3", text, labels=labels)
    t = a.transcription
    assert (t.status, t.math_expression, a.math) == ("failed", None, None)
    assert a.reference.page_id == "flb-p1" and a.answer_status == "needs_clarification"
    verify_answer(asyncio.run(_finish(a, records, scope)), records, scope)


class _BrokenTeacher:
    """A local model that fails: the deterministic maths must still be answered."""

    async def explain_math(self, *args):
        raise RuntimeError("model unavailable")

    async def generate(self, *args):
        raise AssertionError("maths is never sent to the tutor")


@pytest.mark.parametrize("question", ["Factorise: x^2 + 5x + 6", "উৎপাদকে বিশ্লেষণ করো: x² + 5x + 6"])
def test_factorising_survives_a_failing_local_model_and_replays(question):
    from services.api.grounding import DemoRetriever
    from services.api.tutor import answer_turn

    records = book()
    scope = scope_for(records[0].revision, None)
    a, _, _ = asyncio.run(
        answer_turn(DemoRetriever(), _BrokenTeacher(), question, "en", records, (), scope)
    )
    assert a.math.concept == "factorisation" and a.math.check.passed and a.explanation is None
    verify_answer(a, records, scope)  # the stored problem re-derives the same work


def test_a_follow_up_on_a_maths_answer_re_explains_the_same_work():
    from services.api.grounding import DemoRetriever
    from services.api.tutor import answer_turn

    records = book()
    scope = scope_for(records[0].revision, None)
    first, _, _ = asyncio.run(
        answer_turn(
            DemoRetriever(),
            _BrokenTeacher(),
            "Solve for x: 5x - 8 = 3x + 6",
            "en",
            records,
            (),
            scope,
        )
    )
    again, _, _ = asyncio.run(answer_turn(DemoRetriever(), _BrokenTeacher(), "Explain step 2 more simply.",
                                          "en", records, (), scope, prior_answer=first))  # fmt: skip
    assert again.math.final_answer == first.math.final_answer and again.study.mode == "step_by_step"
    verify_answer(again, records, scope)


def test_ordinal_question_numbers_are_read():
    from services.api.reference import SOLVE, parse

    ref = parse("page 49 1st math solution")
    assert (ref.page, ref.question) == ("49", "1")
    assert SOLVE.search(parse("page 49 1 (is)").rest)
    assert SOLVE.search(parse("solve page 49").rest)
    assert not SOLVE.search(parse("explain page 49").rest)


def test_question_and_part_are_found_on_the_page_layout():
    from services.api.reference import parse
    from services.api.vision_exercise import find_question

    for asked, part in (("page 51 1 no question 1 solve", "1"), ("page 51 1(2)", "2"),
                        ("page 51 question 1 part 3", "3")):  # fmt: skip
        ref = parse(asked)
        assert (ref.page, ref.question, ref.subquestion) == ("51", "1", part)

    def word(text, left, top):
        return (text, left, top, 20, 20)

    # A worked example "1)" above the exercise is not part of question 1.
    words = [word("1)", 200, 100), word("Exercise", 150, 300), word("1.", 120, 380),
             word("Find", 180, 380), word("1)", 200, 430), word("2)", 500, 430),
             word("2.", 120, 600), word("1)", 200, 650)]  # fmt: skip
    stem, parts, bottom = find_question(words, 1000, "1")
    assert [w[0] for w in stem] == ["1.", "Find"]
    assert sorted(parts) == ["1", "2"] and parts["1"][2] == 430 and bottom < 600
    assert find_question(words, 1000, "7") is None
