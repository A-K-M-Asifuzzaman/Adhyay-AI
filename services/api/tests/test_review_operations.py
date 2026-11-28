"""Review sheets and reference transcriptions, on self-made data (no NCTB text, no real names:
the people here are labelled test roles)."""

import csv
import json

import pytest
from sqlalchemy import select

from services.api import rights
from services.api.sources import PageRow, ReviewRow, RevisionRow
from services.ingestion import groundtruth, review
from services.ingestion.review import ReviewError

from test_real_books import blob_dir, grant, imported, session  # noqa: F401
from test_slice import connection, engine  # noqa: F401


def test_a_review_sheet_round_trips_with_a_correction_file(connection, blob_dir, tmp_path):  # noqa: F811
    rev = imported(connection, blob_dir, approved=False)["revision_id"]
    path = tmp_path / "sheet.csv"
    with session(connection) as db, db.begin():
        local = rights.grant_of(db.get(RevisionRow, rev), "local_processing")
        rights.revoke(db, local.id, "test owner", "test: withdrawn")
        with pytest.raises(ReviewError, match="local processing"):
            review.sheet(db, rev, path)
        grant(db, "local_processing", effective_from=rights.now())
        assert review.sheet(db, rev, path) == 30
    rows = list(csv.DictReader(path.open(encoding="utf-8")))
    assert "Water changes state" not in path.read_text()  # identity and flags only, no text
    rows[3]["decision"] = "accept"
    rows[4]["decision"] = "correct"
    rows[4]["correction_file"] = "p4.txt"
    (tmp_path / "p4.txt").write_text("Corrected page text.", encoding="utf-8")
    rows[5]["page_text_sha256"] = "0" * 64  # edited after export: refused, nothing recorded
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, review.SHEET)
        w.writeheader()
        w.writerows(rows[:5])
    with session(connection) as db, db.begin():
        assert review.import_package(db, path, "test reviewer") == {
            "recorded": 2,
            "left_unreviewed": 3,
        }
        row = db.scalar(select(ReviewRow).where(ReviewRow.action == "page_correct"))
        assert row.correction == "Corrected page text." and row.pdf_page_index == 4
        rows[3]["decision"] = "accept"
        with path.open("w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, review.SHEET)
            w.writeheader()
            w.writerow(rows[5] | {"decision": "accept"})
        with pytest.raises(ReviewError, match="changed since"):
            review.import_package(db, path, "test reviewer")


ENTRY = {"id": "R001", "token": "tok", "pdf_page_index": 0, "category": "mathematics"}


def write(sheets, slot, **fields):
    sheet = groundtruth.blank(ENTRY, slot) | {"transcribed_at": "2026-12-01"} | fields
    (sheets / f"R001-{slot}.json").write_text(json.dumps(sheet, ensure_ascii=False))


def state(sheets):
    return groundtruth.check([ENTRY], sheets)["per_page"]["R001"]["state"]


def test_reference_transcriptions_need_two_people_and_settle_disagreements(tmp_path):
    text = "ক্ষেত্রফল = ১২ বর্গমিটার। The area is 12 square metres."
    assert state(tmp_path) == "missing"
    write(tmp_path, "a", transcriber="test transcriber A", content_type="formula", text=text)
    assert state(tmp_path) == "missing"
    write(tmp_path, "b", transcriber="test transcriber A", content_type="formula", text=text)
    assert state(tmp_path) == "invalid"  # one person cannot be both independent copies
    write(tmp_path, "b", transcriber="test transcriber B", content_type="formula", text=text)
    assert state(tmp_path) == "agreed"
    write(tmp_path, "b", transcriber="test transcriber B", content_type="formula",
          text=text.replace("১২", "১৮"))  # fmt: skip
    assert state(tmp_path) == "needs_adjudication"  # a single digit is a disagreement
    write(tmp_path, "adjudication", transcriber="test transcriber B", content_type="formula",
          text=text)  # fmt: skip
    assert state(tmp_path) == "needs_adjudication"  # the adjudicator must be a third person
    write(tmp_path, "adjudication", transcriber="test adjudicator", content_type="formula",
          text=text)  # fmt: skip
    assert state(tmp_path) == "adjudicated"
    assert groundtruth.reference([ENTRY], tmp_path) == {"R001": text}
    write(tmp_path, "a", transcriber="", content_type="formula", text=text)
    assert state(tmp_path) == "invalid"


def test_scoring_measures_stored_ocr_against_the_settled_text(tmp_path):
    sheets, data = tmp_path / "sheets", tmp_path / "data"
    sheets.mkdir()
    (data / "ocr").mkdir(parents=True)
    truth = "The area is 12 square metres."
    for slot, who in (("a", "test transcriber A"), ("b", "test transcriber B")):
        write(sheets, slot, transcriber=who, content_type="prose", text=truth)
    ocr = {"pdf_page_index": 0, "text": "The area is 18 square metres.", "mean_confidence": 90}
    (data / "ocr" / "tok.jsonl").write_text(json.dumps(ocr) + "\n")
    result = groundtruth.score([ENTRY], sheets, data)
    assert result["pages_scored"] == 1
    assert result["overall"]["digit_error_rate"] == 0.5 and result["overall"]["wer"] == round(
        1 / 6, 4
    )
    with pytest.raises(SystemExit, match="local-processing"):
        groundtruth.main(["score", "--plan", str(tmp_path / "p.json"), "--sheets", str(sheets)])


def test_the_reference_plan_is_stratified_and_reads_no_text():
    sample = [
        {"token": f"t{i}", "page": i, "grade": g, "versions": ["bangla"], "title": title,
         "content_type": kind}
        for i, (g, title, kind) in enumerate(
            [(g, t, k) for g in ("6", "7") for t in ("গণিত", "রসায়ন", "ইতিহাস")
             for k in ("prose", "formula", "table")] * 4
        )
    ]  # fmt: skip
    entries = groundtruth.plan(sample)
    cats = {e["category"] for e in entries}
    assert cats == {"mathematics", "chemistry", "humanities"}
    maths = [e for e in entries if e["category"] == "mathematics"]
    assert len(maths) == 20 and {e["content_type"] for e in maths} == {"prose", "formula", "table"}
    assert (
        all("text" not in e for e in entries)
        and entries[0]["pdf_page_number"] == entries[0]["pdf_page_index"] + 1
    )


def test_assigned_two_person_review_with_adjudication_and_chapter_progress(connection, blob_dir):  # noqa: F811
    from test_real_books import import_test_book, ocr_pages

    pages = ocr_pages()
    pages[5]["text"] = "Science 4\n\nExercise 3.2\n\n1) 2x? + 3y? 2) 7m? - 2n"  # lost exponents
    a, b, c, d = "test reviewer A", "test reviewer B", "test reviewer C", "test adjudicator D"
    with session(connection) as db, db.begin():
        rev = import_test_book(db, pages=pages)["revision_id"]
        with pytest.raises(ReviewError, match="different people"):
            review.assign(db, rev, "stage 1", "test coordinator", first=[a], second=[a])
        with pytest.raises(ReviewError, match="second reviewers"):
            review.assign(db, rev, "stage 1", "test coordinator", first=[a])
        made = review.assign(db, rev, "stage 1", "test coordinator", first=[a, b], second=[c])
        assert made["assigned"] == {"first": 30, "second": 1}
        texts = {p.pdf_page_index: p.text_sha256 for p in db.scalars(
            select(PageRow).where(PageRow.revision_id == rev))}  # fmt: skip
        first = {i: (a, b)[n % 2] for n, i in enumerate(range(30))}
        with pytest.raises(ReviewError, match="assigned to others"):
            review.record_page(db, rev, 0, texts[0], "someone else", "accept")
        for i in range(30):
            review.record_page(db, rev, i, texts[i], first[i], "accept")
        assert review.page_states(db, rev)[5] == "second_check"
        review.record_page(db, rev, 5, texts[5], c, "correct", "1) 2x² + 3y² 2) 7m² − 2n")
        assert review.page_states(db, rev)[5] == "disputed"
        with pytest.raises(ReviewError, match="third person"):
            review.assign_adjudicator(db, rev, 5, b, "test coordinator")  # voted on page 5
        with pytest.raises(ReviewError, match="not disputed"):
            review.assign_adjudicator(db, rev, 4, d, "test coordinator")
        review.assign_adjudicator(db, rev, 5, d, "test coordinator")
        progress = review.progress(db, rev)
        assert progress["book"]["disputed"] == 1 and not progress["can_validate"]
        assert sum(ch["pages"] for ch in progress["chapters"]) == 30
        assert sum(ch["disputed"] for ch in progress["chapters"]) == 1
        with pytest.raises(ReviewError, match="1 disputed"):
            review.authorize(db, rev, "test owner", "e", technical_status="technically_validated")
        review.record_page(db, rev, 5, texts[5], d, "correct", "1) 2x² + 3y² 2) 7m² − 2n")
        assert review.page_states(db, rev)[5] == "corrected_or_excluded"  # needs a new revision
        trail = db.scalars(select(ReviewRow).where(ReviewRow.pdf_page_index == 5,
                                                   ReviewRow.revision_id == rev)).all()  # fmt: skip
        assert [(r.reviewer, r.role, r.action) for r in trail] == [
            (b, "first", "page_accept"),
            (c, "second", "page_correct"),
            (d, "adjudicator", "page_correct"),
        ]
        assert all(r.page_text_sha256 == texts[5] for r in trail)  # what each person saw


def test_an_adjudicator_never_replaces_the_second_reviewer():
    flagged = True
    one = {"A": ("page_accept", "first")}
    assert review.page_state(one, flagged) == "second_check"
    # An adjudicator's accept without a dispute is an ordinary vote, and still two people.
    assert review.page_state(one | {"D": ("page_accept", "adjudicator")}, flagged) == "accepted"
    assert review.page_state({"D": ("page_accept", "adjudicator")}, flagged) == "second_check"
    dispute = {"A": ("page_accept", "first"), "C": ("page_correct", "second")}
    assert review.page_state(dispute, flagged) == "disputed"
    assert review.page_state(dispute | {"D": ("page_accept", "adjudicator")}, flagged) == "accepted"
    assert review.page_state({}, flagged) == "unreviewed"
    assert review.page_state({"A": ("page_accept", None)}, False) == "accepted"
