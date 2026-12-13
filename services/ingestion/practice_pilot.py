"""Load an AI-generated, machine-checked practice pilot into an official NCTB book.

    python -m services.ingestion.practice_pilot --database-url URL --bank FILE --review FILE
        [--accepted FILE]

`--bank` is a JSON list of candidate questions (or {"items": [...]}), each written by an AI
model from one page of the book. `--review` (required) is the independent review, a JSON list
of {"id", "verdict", "reasons", "accepted"}: only a verdict of "accept" admits an item, an id
the review names more than once is refused (`duplicate_review`), and a fill-in-the-blank is
graded against its review's `accepted` spellings, which must include the candidate's own
answer. `--accepted`, a JSON list of ids, can only narrow what the review admits. The cited
block must hold the whole evidence quote. Multiple-choice options are shuffled in an order
fixed by the question id (stable across re-runs). Each admitted item is checked again here against the
stored page text before it is saved as `authorship='ai_generated_grounded'`,
`review_status='machine_checked'` (not human-reviewed; learners see it as "ai_generated").
An item failing any check is refused with every reason; the others are imported. Existing ids
are kept unchanged (questions are immutable: a changed one needs a new id). Prints a JSON
summary: imported, skipped_existing, refused (id -> reasons), not_accepted.
"""

import argparse
import hashlib
import json
import random
import re
import unicodedata
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from services.api.content_policy import official_pdf_url
from services.api.practice import QuestionRow, phrase, practice_shown
from services.api.sources import BlockRow, ChapterRow, PageRow, RevisionRow
from services.ingestion.question_bank import norm

ID = re.compile(r"^[A-Za-z0-9_.:-]{1,128}$")
BLANK = "____"
MAX_BLOCK = 4000  # longer spans cannot be cited (grounding.make_citation)


def fold(text: str) -> str:
    """Case and whitespace insensitive form, for "does this text appear in the quote"."""
    return " ".join(unicodedata.normalize("NFC", text).casefold().split())


def collapse(text: str) -> tuple[str, list[int]]:
    """Whitespace-normalised text and, per character, its offset in the original."""
    out, pos = [], []
    for i, ch in enumerate(text):
        if ch.isspace():
            if out and out[-1] != " ":
                out.append(" ")
                pos.append(i)
        else:
            out.append(ch)
            pos.append(i)
    if out and out[-1] == " ":
        out.pop()
        pos.pop()
    return "".join(out), pos


def nctb_practice_allowed(db: Session, r: RevisionRow) -> bool:
    """An official NCTB revision whose practice `practice_shown` allows for a learner holding
    this exact file (the learner-copy basis): approved, validated, whole pages, NCTB credit."""
    if r.source_kind != "official_pdf" or not r.book_id.startswith("nctb-"):
        return False
    if official_pdf_url(r.book_id) is None:
        return False
    saved = {k: db.info.get(k) for k in ("learner", "library")}
    holder = "practice-pilot-importer"
    db.info.update(learner=holder, library={holder: {(r.book_id, r.source_sha256)}})
    try:
        return practice_shown(r)
    finally:
        for k, v in saved.items():
            if v is None:
                db.info.pop(k, None)
            else:
                db.info[k] = v


def shape_problems(item: dict) -> list[str]:
    def text(key):
        return isinstance(item.get(key), str) and item[key].strip() != ""

    problems = [f"missing_{k}" for k in ("revision_id", "chapter_id", "prompt") if not text(k)]
    problems += [f"missing_{k}" for k in ("evidence_quote", "rationale") if not text(k)]
    if not (isinstance(item.get("concept"), str) and ID.match(item["concept"])):
        problems.append("invalid_concept")
    if not isinstance(item.get("pdf_page_index"), int) or isinstance(item["pdf_page_index"], bool):
        problems.append("invalid_pdf_page_index")
    if item.get("difficulty") not in ("easy", "medium"):
        problems.append("invalid_difficulty")
    if item.get("kind") not in ("mcq", "fill_blank"):
        problems.append("invalid_kind")
    if text("prompt") and len(item["prompt"]) > 4000:
        problems.append("prompt_too_long")
    return problems


def answer_problems(item: dict, quote: str) -> list[str]:
    q = fold(quote)
    if item["kind"] == "mcq":
        options, correct = item.get("options"), item.get("correct")
        if not (
            isinstance(options, list)
            and len(options) == 4
            and all(isinstance(o, str) and o.strip() and len(o) <= 4000 for o in options)
        ):
            return ["mcq_needs_four_options"]
        problems = []
        if len({fold(o) for o in options}) != 4:
            problems.append("mcq_options_not_distinct")
        if not isinstance(correct, int) or isinstance(correct, bool) or not 0 <= correct < 4:
            return problems + ["mcq_invalid_correct"]
        if fold(options[correct]) not in q:
            problems.append("correct_option_not_in_quote")
        if any(fold(o) in q for i, o in enumerate(options) if i != correct):
            problems.append("distractor_in_quote")
        return problems
    answer = item.get("answer")
    problems = [] if item.get("options") in ([], None) else ["fill_blank_has_options"]
    if BLANK not in item["prompt"]:
        problems.append("prompt_has_no_blank")
    if not (isinstance(answer, str) and answer.strip()):
        return problems + ["missing_answer"]
    if fold(answer) not in q:
        problems.append("answer_not_in_quote")
    return problems


def check(db: Session, item: dict) -> tuple[list[str], str | None]:
    """Every reason to refuse this item, and the block its evidence quote starts in."""
    problems = shape_problems(item)
    if problems:
        return problems, None
    r = db.get(RevisionRow, item["revision_id"])
    if r is None:
        return ["revision_not_found"], None
    if not nctb_practice_allowed(db, r):
        problems.append("revision_not_official_nctb_practice")
    chapter = db.get(ChapterRow, item["chapter_id"])
    if chapter is None or chapter.revision_id != r.id:
        return problems + ["chapter_not_in_revision"], None
    page = db.scalars(
        select(PageRow).where(
            PageRow.revision_id == r.id, PageRow.pdf_page_index == item["pdf_page_index"]
        )
    ).first()
    if page is None or page.chapter_id != chapter.id:
        return problems + ["page_not_in_chapter"], None
    text, pos = collapse(page.original_text)
    quote = " ".join(item["evidence_quote"].split())
    at = text.find(quote)
    if at < 0:
        return problems + ["quote_not_on_page"], None
    start, end = pos[at], pos[at + len(quote) - 1] + 1
    blocks = [
        b
        for b in db.scalars(
            select(BlockRow).where(BlockRow.page_id == page.id).order_by(BlockRow.ordinal)
        )
        if b.span_start <= start < b.span_end
    ]
    # The cited block is what the learner sees after grading, so it must hold the whole
    # quote (and with it the answer the checks below find in the quote).
    whole = [b for b in blocks if end <= b.span_end]
    block = whole[0] if whole else None
    if not blocks:
        problems.append("no_block_at_quote")
    elif block is None:
        problems.append("quote_spans_blocks")
    elif block.span_end - block.span_start > MAX_BLOCK:
        problems.append("block_too_long_to_cite")
    problems += answer_problems(item, quote)
    return problems, None if block is None else block.id


def spellings_problems(item: dict, spellings) -> list[str]:
    """A reviewed fill-in-the-blank lists every correct spelling (the book's OCR spelling and
    standard ones); the list must include the candidate's own answer."""
    if not (
        isinstance(spellings, list)
        and spellings
        and all(isinstance(s, str) and s.strip() for s in spellings)
    ):
        return ["review_has_no_accepted_list"]
    if isinstance(item.get("answer"), str) and phrase(item["answer"]) not in {
        phrase(s) for s in spellings
    }:
        return ["review_accepted_lacks_answer"]
    return []


def shuffled(qid: str, options: list[str], correct: int) -> tuple[list[dict], str]:
    """The options in an order fixed by the question id (stable across re-runs), so the
    generator's habit of placing the answer first cannot be learnt; ids a-d by position."""
    order = list(range(len(options)))
    random.Random(hashlib.sha256(qid.encode()).hexdigest()).shuffle(order)
    return (
        [{"id": "abcd"[i], "text": options[j]} for i, j in enumerate(order)],
        "abcd"[order.index(correct)],
    )


def admitted(review: list, accepted: list | None) -> tuple[list[str], dict, set[str]]:
    """The ids the review admits (verdict "accept"; with an accepted-ids list too, both must
    admit it), each one's reviewed `accepted` spellings, and the ids the review names more
    than once: those are refused outright, so a "reject" is never outvoted by another row."""
    rows = [r for r in review if isinstance(r, dict) and isinstance(r.get("id"), str)]
    seen = [r["id"] for r in rows]
    twice = {i for i in seen if seen.count(i) > 1}
    spellings = {
        r["id"]: r.get("accepted")
        for r in rows
        if r.get("verdict") == "accept" and r["id"] not in twice
    }
    ids = [i for i in spellings if accepted is None or i in accepted]
    return ids, spellings, twice


def load(db: Session, bank: list[dict], review: list, accepted: list | None = None) -> dict:
    """Imports the items the review accepts (narrowed by [accepted], if given). A
    fill-in-the-blank is graded against its review's `accepted` spellings."""
    wanted, spellings, twice = admitted(review, accepted)

    def id_of(item) -> str | None:
        qid = item.get("id") if isinstance(item, dict) else None
        return qid if isinstance(qid, str) else None

    items = [i for i in bank if id_of(i) in wanted]
    ids = [i["id"] for i in items]
    summary = {
        "imported": [],
        "skipped_existing": [],
        "refused": {i: ["duplicate_review"] for i in sorted(twice)},
        "not_accepted": len(bank) - len(items),
    }
    for missing in sorted(set(wanted) - set(ids)):
        summary["refused"][missing] = ["accepted_id_not_in_bank"]
    prompts: dict[str, str] = {}
    for item in items:
        qid = item["id"]
        if not ID.match(qid):
            summary["refused"][qid] = ["invalid_id"]
            continue
        if ids.count(qid) > 1:
            summary["refused"][qid] = ["duplicate_id"]
            continue
        if db.get(QuestionRow, qid) is not None:
            summary["skipped_existing"].append(qid)
            continue
        problems, block_id = check(db, item)
        if item.get("kind") == "fill_blank":
            problems += spellings_problems(item, spellings.get(qid))
        if isinstance(item.get("prompt"), str):
            key = norm(item["prompt"])
            same = db.scalars(
                select(QuestionRow.prompt).where(
                    QuestionRow.revision_id == item.get("revision_id"), QuestionRow.id != qid
                )
            ).all()
            if key in prompts or any(norm(p) == key for p in same):
                problems.append("duplicate_prompt")
            prompts.setdefault(key, qid)
        if problems:
            summary["refused"][qid] = problems
            continue
        mcq = item["kind"] == "mcq"
        options, correct = shuffled(qid, item["options"], item["correct"]) if mcq else ([], None)
        db.add(
            QuestionRow(
                id=qid,
                version=1,
                revision_id=item["revision_id"],
                chapter_id=item["chapter_id"],
                block_id=block_id,
                concept_id=item["concept"],
                difficulty=item["difficulty"],
                prompt=item["prompt"],
                options=options,
                correct_option_id=correct,
                kind=item["kind"],
                answer=None if mcq else {"accepted": list(spellings[qid])},
                rationale=item["rationale"],
                authorship="ai_generated_grounded",
                review_status="machine_checked",
            )
        )
        summary["imported"].append(qid)
    db.flush()
    return summary


def read_bank(path: Path) -> list:
    data = json.loads(path.read_text(encoding="utf-8"))
    return data["items"] if isinstance(data, dict) else data


def main(argv=None) -> None:
    from services.api.db import make_sessions

    p = argparse.ArgumentParser(prog="services.ingestion.practice_pilot")
    p.add_argument("--database-url", required=True)
    p.add_argument("--bank", required=True, type=Path)
    p.add_argument(
        "--review", required=True, type=Path, help='JSON list of {"id", "verdict", "accepted"}'
    )
    p.add_argument("--accepted", type=Path, help="JSON list of ids: narrows the review only")
    a = p.parse_args(argv)
    bank = read_bank(a.bank)
    review = json.loads(a.review.read_text(encoding="utf-8"))
    accepted = None if a.accepted is None else json.loads(a.accepted.read_text(encoding="utf-8"))
    if not all(isinstance(x, list) for x in (bank, review, accepted) if x is not None):
        raise SystemExit("--bank, --review and --accepted must each hold a JSON list")
    with make_sessions(a.database_url)() as db, db.begin():
        summary = load(db, bank, review, accepted)
        print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
