"""Aggregate exercise-parsing coverage over the imported books. Reads page text locally and
prints only counts per book (never any text): pages, pages with an exercise header, headers,
numbered questions and subquestions inside exercise sections, and, for maths books, how many
subquestions the maths engine can parse.

    PGHOST=... PGPORT=... python -m scripts.ops.exercise_coverage --database adhyay_flagship
"""

import argparse
import re
from collections import Counter

from sqlalchemy import create_engine, text

from services.api.exercise import ANY_QUESTION, ANY_SUB, headers, maths_problem
from services.api.reference import BN_DIGITS, subject_matches


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--database", default="adhyay_flagship")
    ap.add_argument("--maths-only", action="store_true")
    args = ap.parse_args()
    engine = create_engine(f"postgresql+psycopg:///{args.database}")
    total = Counter()
    with engine.connect() as db:
        db.execute(text("SET TRANSACTION READ ONLY"))
        books = db.execute(text(
            "select id, grade_id, medium, subject_title, title from source_revisions "
            "where source_kind = 'official_pdf' order by grade_id, medium, id"
        )).all()  # fmt: skip
        print("revision\tgrade\tmedium\tmaths\tpages\tex_pages\theaders\tquestions\tsubs\tparsed")
        for rid, grade, medium, subject, title in books:
            maths = subject_matches("math", f"{subject} {title}") or subject_matches(
                "higher_math", f"{subject} {title}"
            )
            if args.maths_only and not maths:
                continue
            c = Counter()
            for (page,) in db.execute(
                text("select original_text from source_pages where revision_id = :r"), {"r": rid}
            ):
                c["pages"] += 1
                marks = headers(page)
                if not marks:
                    continue
                c["ex_pages"] += 1
                c["headers"] += len(marks)
                body = page.translate(BN_DIGITS)[marks[0][0] :]
                qs = list(ANY_QUESTION.finditer(body))
                c["questions"] += len(qs)
                subs = list(ANY_SUB.finditer(body))
                c["subs"] += len(subs)
                if maths:
                    for i, m in enumerate(subs):
                        end = subs[i + 1].start() if i + 1 < len(subs) else len(body)
                        c["parsed"] += maths_problem(re.sub(r"\s+", " ", body[m.start() : end])) is not None
            total.update(c)
            print(f"{rid}\t{grade}\t{medium}\t{int(maths)}\t{c['pages']}\t{c['ex_pages']}\t"
                  f"{c['headers']}\t{c['questions']}\t{c['subs']}\t{c['parsed']}")  # fmt: skip
    print("TOTAL\t\t\t\t" + "\t".join(str(total[k]) for k in
          ("pages", "ex_pages", "headers", "questions", "subs", "parsed")))  # fmt: skip


if __name__ == "__main__":
    main()
