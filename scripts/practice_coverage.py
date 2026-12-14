"""Coverage of the local practice generator over every official revision (flagship E).

Reads the database in a READ ONLY transaction, runs services.api.practice_generator on each
chapter locally and prints counts only: no textbook text, no questions, no terms. Writes the
same counts as Markdown (book table) and CSV (chapter table) when asked.

    heavy.sh 1800 python -m scripts.practice_coverage \
        --database-url postgresql+psycopg:///adhyay_flagship \
        --markdown docs/v2/flagship/E-COVERAGE.md --csv docs/v2/flagship/E-COVERAGE-chapters.csv

`--nli` also applies the local mDeBERTa NLI gate (practice_generator.nli_check), as the API
does when its local entailment model is configured, and counts what it rejects.
"""

import argparse
import csv
import sys
import time
from collections import Counter
from pathlib import Path

from sqlalchemy import create_engine, select, text
from sqlalchemy.orm import Session

from services.api.practice_generator import GENERATOR, chapter_blocks, generate, nli_check
from services.api.sources import ChapterRow, RevisionRow

NLI = Path.home() / (
    "Library/Application Support/Adhyay/models/"
    "MoritzLaurer--mDeBERTa-v3-base-xnli-multilingual-nli-2mil7/"
    "b5113eb38ab63efdd7f280f8c144ea8b13f978ce"
)
REASONS = [
    "not_definitional", "numeric_or_formula", "ocr_garbled", "mixed_script", "too_short",
    "too_long", "not_statement", "term_invalid", "term_repeated", "duplicate",
    "ambiguous_blank", "too_few_distractors", "block_too_long", "nli_unclear",
    "nli_distractor_entailed",
]  # fmt: skip


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--database-url", required=True)
    ap.add_argument("--limit", type=int, default=1000, help="at most this many revisions")
    ap.add_argument("--grade", help="only this class, e.g. grade-6 (run classes in batches)")
    ap.add_argument("--markdown")
    ap.add_argument("--csv")
    ap.add_argument("--nli", action="store_true")
    ap.add_argument("--sample-csv", help="write a review form: ids of a deterministic sample")
    ap.add_argument("--sample", type=int, default=40)
    ap.add_argument(
        "--show",
        metavar="BLOCK_ID",
        help="FOR HUMAN REVIEWERS ONLY: print the items of one block, with textbook text",
    )
    args = ap.parse_args(argv)
    if args.show:
        return show(args.database_url, args.show)
    engine = create_engine(args.database_url)
    books, chapters, sample = [], [], []
    entails = None
    if args.nli:
        from services.api.entailment import LocalEntailment

        model = LocalEntailment(NLI)
        entails = lambda p, h: model._run(p, h).entailment  # noqa: E731  (one thread)
    started = time.monotonic()
    with Session(engine) as db:
        db.execute(text("SET TRANSACTION READ ONLY"))
        revisions = db.scalars(
            select(RevisionRow)
            .where(
                RevisionRow.source_kind == "official_pdf",
                *([RevisionRow.grade_id == args.grade] if args.grade else []),
            )
            .order_by(RevisionRow.grade_id, RevisionRow.medium, RevisionRow.title)
            .limit(args.limit)
        ).all()
        for r in revisions:
            book = Counter()
            for ch in db.scalars(
                select(ChapterRow)
                .where(ChapterRow.revision_id == r.id)
                .order_by(ChapterRow.ordinal)
            ):
                t0 = time.monotonic()
                report = generate(chapter_blocks(db, r.id, ch.id))
                if entails is not None:
                    report.items = nli_check(report.items, entails, report)
                ms = int((time.monotonic() - t0) * 1000)
                kinds = Counter(i.kind for i in report.items)
                row = {
                    "grade": r.grade_id, "medium": r.medium, "revision_id": r.id,
                    "chapter_id": ch.id, "sentences": report.sentences,
                    "mcq": kinds["mcq"], "fill_blank": kinds["fill_blank"], "ms": ms,
                    **{k: report.rejected[k] for k in REASONS},
                }  # fmt: skip
                unknown = set(report.rejected) - set(REASONS)
                assert not unknown, unknown
                chapters.append(row)
                sample.extend((r, ch, i) for i in report.items)
                book.update({k: v for k, v in row.items() if isinstance(v, int)})
                book["chapters"] += 1
                book["chapters_with_items"] += bool(report.items)
            books.append((r, book))
            print(
                f"{r.grade_id} {r.medium:7} {r.id[-12:]} chapters={book['chapters']}"
                f" with_items={book['chapters_with_items']} mcq={book['mcq']}"
                f" fill={book['fill_blank']} sentences={book['sentences']}",
                flush=True,
            )
    engine.dispose()
    total = Counter()
    for _, b in books:
        total.update(b)
    print("TOTAL", dict(total), f"seconds={int(time.monotonic() - started)}")
    nli = args.nli
    if args.markdown:
        Path(args.markdown).write_text(markdown(books, total, chapters, nli))
    if args.sample_csv:
        if entails is None:  # rules only for the run: the sample still passes the NLI gate
            from services.api.entailment import LocalEntailment

            model = LocalEntailment(NLI)
            entails = lambda p, h: model._run(p, h).entailment  # noqa: E731
        write_form(args.sample_csv, sample, args.sample, entails)
    if args.csv:
        with open(args.csv, "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=list(chapters[0]))
            w.writeheader()
            w.writerows(chapters)
    return 0


FORM = ["n", "revision_id", "chapter_id", "page_id", "printed_page", "block_id", "kind",
        "sentence_sha256", "verification", "answer_correct_y_n", "distractors_all_wrong_y_n",
        "sentence_readable_y_n", "useful_1_to_3", "reviewer", "notes"]  # fmt: skip


def write_form(path, items, n, entails) -> None:
    """Ids only, so the form can be shared: a reviewer opens the page in the book, or runs
    `--show BLOCK_ID` locally, and fills in the right-hand columns."""
    from services.api.practice_generator import digest

    ordered = sorted(items, key=lambda x: digest(GENERATOR, x[2].candidate.sentence, x[2].kind))
    picked = []
    for r, ch, item in ordered:
        if len(picked) == n:
            break
        picked += [(r, ch, i) for i in nli_check([item], entails)]
    with open(path, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(FORM)
        for k, (r, ch, item) in enumerate(picked[:n], 1):
            b = item.candidate.block
            method = "rules+nli" if "nli_self_entailed" in item.checks else "rules"
            w.writerow([k, r.id, ch.id, b.page_id, b.page_label, b.id, item.kind,
                        digest(item.candidate.sentence), method] + [""] * 6)  # fmt: skip


def show(url, block_id) -> int:
    """Prints the generated items of one block. Prints textbook text: for a human reviewer
    holding the book, never for automated runs or logs."""
    from services.api.sources import BlockRow, PageRow

    engine = create_engine(url)
    with Session(engine) as db:
        db.execute(text("SET TRANSACTION READ ONLY"))
        b = db.get(BlockRow, block_id)
        p = db.get(PageRow, b.page_id)
        for item in generate(chapter_blocks(db, p.revision_id, p.chapter_id)).items:
            if item.candidate.block.id == block_id:
                print(item.kind, item.prompt, list(item.options), "answer:", item.candidate.term)
    engine.dispose()
    return 0


def markdown(books, total, chapters, nli) -> str:
    chapter_ms = sorted(c["ms"] for c in chapters)
    lines = [
        "# E coverage: local practice generator over the official revisions",
        "",
        f"Generator `{GENERATOR}`. Produced by `scripts/practice_coverage.py` against"
        " `adhyay_flagship` in a READ ONLY transaction: counts only, no textbook text. Nothing"
        " was written to any database. Per-chapter counts: `E-COVERAGE-chapters.csv`.",
        "",
        "## Totals",
        "",
        f"- Revisions: {len(books)}; chapters: {total['chapters']};"
        f" chapters with at least one accepted item: {total['chapters_with_items']}",
        f"- Sentences scanned: {total['sentences']}",
        f"- Accepted: MCQ {total['mcq']}, fill-in-the-blank {total['fill_blank']}",
        f"- Generation time per chapter: median {chapter_ms[len(chapter_ms) // 2]} ms,"
        f" max {chapter_ms[-1]} ms (this machine, one process)",
        "",
        "Rejected sentences or candidates, by reason:",
        "",
        "| Reason | Count |",
        "|---|---:|",
        *(f"| {k} | {total[k]} |" for k in REASONS),
        "",
    ]
    lines[2] += (
        " The local NLI gate (mDeBERTa, entailment >= 0.5) was applied after the rules."
        if nli
        else " Rules only: the local NLI gate was not applied in this run."
    )
    lines += [
        "## Per book",
        "",
        "| Class | Version | Book | Chapters | With items | MCQ | Fill | Sentences |"
        " Not definitional | Numeric/formula | OCR garbled | Mixed script | Ambiguous blank |"
        " Too few distractors | NLI rejected |",
        "|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for r, b in books:
        lines.append(
            f"| {r.grade_id.removeprefix('grade-')} | {r.medium} | {r.title} | {b['chapters']} |"
            f" {b['chapters_with_items']} | {b['mcq']} | {b['fill_blank']} | {b['sentences']} |"
            f" {b['not_definitional']} | {b['numeric_or_formula']} | {b['ocr_garbled']} |"
            f" {b['mixed_script']} | {b['ambiguous_blank']} | {b['too_few_distractors']} |"
            f" {b['nli_unclear'] + b['nli_distractor_entailed']} |"
        )
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    sys.exit(main())
