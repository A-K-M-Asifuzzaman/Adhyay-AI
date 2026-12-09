"""Load the self-authored practice question bank (F-04) into both demonstration books.

    python -m services.ingestion.question_bank --database-url URL

Each item names the printed page whose text supports its answer; the question is linked to
that page's first block (its citation) in the English and the Bangla edition. An item whose
answer is not found on its page is refused, so the bank cannot drift from the books.
Existing questions are kept (questions are immutable: a changed one needs a new id).
"""

import argparse
import json
import re
import unicodedata
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from services.api.practice import QuestionRow
from services.api.sources import BlockRow, ChapterRow, PageRow, RevisionRow

BANK = Path(__file__).parent / "fixtures" / "question-bank-selfauthored.json"
BOOKS = {"en": "demo-selfauthored-en", "bn": "demo-selfauthored-bn"}
BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
TRUE = {"en": "True", "bn": "সত্য"}
FALSE = {"en": "False", "bn": "মিথ্যা"}
# Small numbers the pages write as words (English and Bangla), for the support check only.
WORDS = {
    "2": ["two", "twice", "দুটি", "দুবার", "দুই"],
    "4": ["four", "চারটি", "চার"],
    "7": ["seven", "সাতটি", "সাত"],
    "8": ["eight", "আটটি", "আট"],
    "20": ["twenty", "বিশ"],
}


def norm(text: str) -> str:
    text = unicodedata.normalize("NFC", text).casefold().translate(BN_DIGITS)
    # Keep the whole Bengali block: vowel signs and the virama are not \w in Python.
    return " ".join(re.sub(r"[^\w\s/%.\u0980-\u09ff]", " ", text).split())


def supported(item: dict, lang: str, page_text: str) -> bool:
    page = norm(page_text)
    side = item[lang]
    if item["kind"] == "mcq":
        option = norm(side["options"][side["correct"]])
        words = [w for w in option.split() if len(w) > 2] or option.split()
        return bool(words) and sum(w in page for w in words) / len(words) >= 0.5
    if item["kind"] in ("short_answer", "fill_blank"):
        return any(norm(a) in page for a in side["accepted"])
    if item["kind"] == "true_false":  # the page states the fact that decides the statement
        return norm(side["evidence"]) in page
    value = item["answer"]["value"]
    return norm(value) in page or any(w in page for w in WORDS.get(value, []))


def candidate_problems(item: dict, lang: str, page_text: str, existing: list[str]) -> list[str]:
    """Checks for a generated (or newly written) question before it may become a draft:
    its answer must be on its cited page, and it must not repeat an existing question.
    Passing makes it a "draft"; only a reviewer moves it to "developer_checked" or
    "teacher_reviewed", and only those reach learners. No generation happens here."""
    problems = []
    if not supported(item, lang, page_text):
        problems.append("answer_not_on_page")

    def words(text: str) -> set[str]:
        return set(re.findall(r"[\w\u0980-\u09ff]+", norm(text)))

    mine = words(item[lang]["prompt"])
    for other in existing:
        theirs = words(other)
        if len(mine & theirs) / max(1, len(mine | theirs)) >= 0.8:
            problems.append("duplicate")
            break
    return problems


def load(db: Session, bank: dict | None = None) -> dict:
    bank = bank or json.loads(BANK.read_text())
    added, kept = 0, 0
    for lang, book_id in BOOKS.items():
        r = db.scalars(
            select(RevisionRow)
            .where(RevisionRow.book_id == book_id)
            .order_by(RevisionRow.id.desc())
        ).first()
        if r is None:
            continue
        chapters = {
            c.id.rsplit("-", 1)[-1]: c
            for c in db.scalars(select(ChapterRow).where(ChapterRow.revision_id == r.id))
        }
        pages = {
            p.printed_page_label: p
            for p in db.scalars(select(PageRow).where(PageRow.revision_id == r.id))
        }
        counts: dict[str, int] = {}
        for item in bank["items"]:
            page = pages[item["page"]]
            chapter = chapters[item["chapter"]]
            if page.chapter_id != chapter.id:
                raise ValueError(f"page {item['page']} is not in chapter {item['chapter']}")
            if not supported(item, lang, page.original_text):
                raise ValueError(f"{lang} page {item['page']}: the answer is not on the page")
            block = db.scalars(
                select(BlockRow).where(BlockRow.page_id == page.id).order_by(BlockRow.ordinal)
            ).first()
            n = counts[item["page"]] = counts.get(item["page"], 0) + 1
            qid = f"bank-{r.id}-p{item['page']}-{n}"
            if db.get(QuestionRow, qid) is not None:
                kept += 1
                continue
            side = item[lang]
            kind = item["kind"]
            options, correct, answer = [], None, None
            if kind == "mcq":
                options = [{"id": "abcd"[i], "text": t} for i, t in enumerate(side["options"])]
                correct = "abcd"[side["correct"]]
            elif kind == "true_false":
                options = [{"id": "true", "text": TRUE[lang]}, {"id": "false", "text": FALSE[lang]}]
                correct = "true" if item["answer_true"] else "false"
            elif kind == "numeric":
                spec = item["answer"]
                answer = {
                    "value": spec["value"],
                    "tolerance": spec["tolerance"],
                    "unit": spec[f"unit_{lang}"] or None,
                }
            else:
                answer = {"accepted": side["accepted"]}
            db.add(
                QuestionRow(
                    id=qid,
                    version=1,
                    revision_id=r.id,
                    chapter_id=chapter.id,
                    block_id=block.id,
                    concept_id=f"bank-{item['concept']}",
                    difficulty=item["difficulty"],
                    prompt=side["prompt"],
                    options=options,
                    correct_option_id=correct,
                    kind=kind,
                    answer=answer,
                    rationale=side["rationale"],
                    authorship="self_authored_demo",
                    review_status="developer_checked",
                )
            )
            added += 1
    db.flush()
    return {"added": added, "kept": kept}


def main(argv=None) -> None:
    from services.api.db import make_sessions

    p = argparse.ArgumentParser(prog="services.ingestion.question_bank")
    p.add_argument("--database-url", required=True)
    a = p.parse_args(argv)
    with make_sessions(a.database_url)() as db, db.begin():
        print(json.dumps(load(db)))


if __name__ == "__main__":
    main()
