"""Does the exercise flow resolve, per maths book? For every exercise header found on a page
and up to three question numbers under it, ask the AI Teacher's own deterministic router
(services/api/reference.route, the path answer_turn takes before any search) for
"Exercise N question Q" in the book's language, with the whole book as scope. Page text is
read locally; only ids, counts and outcome labels are written. No models are loaded.

    python -m scripts.eval.flagship.exercise_probe --out docs/v2/flagship/eval/exercise-probe.json

Outcomes: solved_cited (worked solution, quoted from the page, answer check passed),
solved_unchecked (same, check failed), provisional (scanned page: the problem is offered for
the learner to confirm), type_it (located, but the engine cannot read the problem: the learner
is asked to type it), item_missing / ambiguous / not_found (the reference did not resolve).
"""

import argparse
import json
import re
from collections import Counter, defaultdict
from pathlib import Path

from sqlalchemy import select

from services.api import reference as refs
from services.api.db import make_sessions
from services.api.exercise import ANY_QUESTION, ANY_SUB, EN_TO_BN, headers
from services.api.reader import evidence, scope_for
from services.api.sources import ChapterRow, RevisionRow

PER_EXERCISE = 3


def outcome(routed) -> str:
    a = routed.answer if routed else None
    if a is None:
        return "no_answer"
    if a.math is not None:
        if a.answer_status == "needs_clarification":
            return "provisional"
        if a.answer_status == "grounded":
            return "solved_cited" if a.math.check.passed else "solved_unchecked"
        return "solved_uncited"
    ref = a.reference
    status = getattr(ref, "status", None) if ref is not None else None
    if status == "resolved":  # the two clarifications of a resolved reference (TYPE_IT below)
        return "type_it" if any(m in a.text for m in TYPE_IT) else "item_missing"
    return status or a.answer_status


TYPE_IT = ("could not read the problem reliably", "নির্ভরযোগ্যভাবে পড়তে পারিনি")


def items(pages) -> list[tuple[str, str, str, str]]:
    """(exercise, question, first subquestion or "", page id) per exercise header."""
    seen, out = set(), []
    for pid, (page, _) in pages.items():
        t = page.original_text.translate(refs.BN_DIGITS)
        marks = headers(page.original_text)
        for i, (_, end, n) in enumerate(marks):
            if not n:
                continue
            stop = marks[i + 1][0] if i + 1 < len(marks) else len(t)
            qs = {}
            found = list(ANY_QUESTION.finditer(t, end, stop))
            for j, m in enumerate(found):
                q = re.search(r"\d{1,2}", m.group()).group()
                nxt = found[j + 1].start() if j + 1 < len(found) else stop
                sub = ANY_SUB.search(t, m.end(), nxt)
                qs.setdefault(q, re.sub(r"[()\[\]\s]", "", sub.group()) if sub else "")
            for q, sub in list(qs.items())[:PER_EXERCISE]:
                if (n, q) not in seen:
                    seen.add((n, q))
                    out.append((n, q, sub, pid))
    return out


def run(text, lang, records, scope) -> str:
    try:
        return outcome(refs.route(text, lang, records, scope))
    except Exception as e:  # noqa: BLE001 - recorded, never hidden
        return f"error:{type(e).__name__}"


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--database-url", default="postgresql+psycopg:///adhyay_flagship")
    p.add_argument("--out", required=True)
    a = p.parse_args()
    books, per_item = {}, []
    with make_sessions(a.database_url)() as db:
        revs = db.scalars(select(RevisionRow).where(RevisionRow.source_kind == "official_pdf")
                          .order_by(RevisionRow.grade_id, RevisionRow.medium, RevisionRow.id)).all()  # fmt: skip
        for r in revs:
            if not refs.is_maths_book(r):
                continue
            chapters = db.scalars(select(ChapterRow.id).where(ChapterRow.revision_id == r.id)).all()
            records = evidence(db, r, None)
            scope = scope_for(r, None)
            lang = "en" if r.medium == "english" else "bn"
            c = Counter()
            for n, q, sub, pid in items(refs.pages_of(records)):
                for s in ([""] + [sub] if sub else [""]):
                    text = (f"Solve exercise {n} question {q}{f'({s})' if s else ''}" if lang == "en"
                            else f"অনুশীলনী {n.translate(EN_TO_BN)} প্রশ্ন {q.translate(EN_TO_BN)}{f'({s})' if s else ''} সমাধান করো")  # fmt: skip
                    ref = refs.parse(text)
                    level = "sub" if s else "question"
                    if (ref.exercise, ref.question, ref.subquestion or "") != (n, q, s):
                        c[f"{level}:unparsed_reference"] += 1
                        continue
                    o = run(text, lang, records, scope)
                    # Ambiguous: the app lists the candidate pages; the learner picks the page
                    # the header is on, and the same question is asked with that page in scope.
                    after = run(text, lang, records, scope.model_copy(update={"page_id": pid})) \
                        if o == "ambiguous" else o  # fmt: skip
                    c[f"{level}:{o}"] += 1
                    c[f"{level}:final:{after}"] += 1
                    per_item.append({"revision_id": r.id, "exercise": n, "question": q, "sub": s,
                                     "level": level, "outcome": o, "after_page_choice": after})  # fmt: skip
            c["items"] = sum(v for k, v in c.items() if ":final:" in k)
            books[r.id] = {"grade": r.grade_id, "medium": r.medium, "chapters": len(chapters), **c}
            print(r.id, dict(c), flush=True)
        db.rollback()
    total = defaultdict(int)
    for b in books.values():
        for k, v in b.items():
            if isinstance(v, int) and k != "chapters":
                total[k] += v
    def books_with(*keys):
        return sum(any(b.get(k, 0) > 0 for k in keys) for b in books.values())

    summary = {"books": len(books),
               "books_solving_some_item_cited": books_with(*(f"{lv}:final:solved_cited" for lv in ("question", "sub"))),
               "books_solving_some_item_first_ask": books_with("question:solved_cited", "sub:solved_cited"),
               "books_solving_some_item_incl_provisional": books_with(
                   *(f"{lv}:final:{o}" for lv in ("question", "sub") for o in ("solved_cited", "provisional"))),
               "items": dict(total), "per_exercise_cap": PER_EXERCISE}  # fmt: skip
    Path(a.out).write_text(json.dumps({"summary": summary, "books": books, "items": per_item},
                                      ensure_ascii=False, indent=1) + "\n")  # fmt: skip
    print(json.dumps(summary))


if __name__ == "__main__":
    main()
