"""Quality audit of the local practice generator without reading textbook text (flagship E).

Step 1, one class per heavy lock (rules + local NLI scores; READ ONLY; records ids, hashes
and numbers only):
    heavy.sh 900 python -m scripts.practice_audit scan --database-url ... --grade grade-6 \
        --out /tmp/audit-grade-6.json
Step 2 (no models, no database except chapter ordinals/titles flags):
    python -m scripts.practice_audit merge --database-url ... --scans /tmp/audit-*.json \
        --chapters docs/v2/flagship/E-COVERAGE-chapters.csv \
        --report docs/v2/flagship/E-AUDIT.md --sample docs/v2/flagship/E-REVIEW-SAMPLE.csv
"""

import argparse
import csv
import json
import re
import sys
import unicodedata
from collections import Counter, defaultdict
from pathlib import Path

from sqlalchemy import create_engine, select, text
from sqlalchemy.orm import Session

from scripts.practice_coverage import NLI
from services.api.practice_generator import (
    BLANK,
    GENERATOR,
    NLI_THRESHOLD,
    chapter_blocks,
    digest,
    generate,
    occurrences,
    sentences,
    words,
)
from services.api.sources import BlockRow, ChapterRow, RevisionRow

FAMILY_GROUPS = {"arabic": "religious_language", "sanskrit": "religious_language",
                 "pali": "religious_language"}  # fmt: skip


def families() -> dict[str, str]:
    from services.api import nctb_links

    return {
        b["token"]: FAMILY_GROUPS.get(b["subject_family"], b["subject_family"])
        for b in nctb_links.catalogue()["books"]
    }


def numeric_label(label: str) -> bool:
    return bool(label) and all(unicodedata.category(ch) == "Nd" for ch in label.strip())


def scan(args) -> int:
    from services.api.entailment import LocalEntailment

    model = LocalEntailment(NLI)
    fam = families()
    engine = create_engine(args.database_url)
    records = []
    with Session(engine) as db:
        db.execute(text("SET TRANSACTION READ ONLY"))
        revisions = db.scalars(
            select(RevisionRow)
            .where(RevisionRow.source_kind == "official_pdf", RevisionRow.grade_id == args.grade)
            .order_by(RevisionRow.medium, RevisionRow.title)
        ).all()
        for r in revisions:
            family = fam.get(r.book_id.rsplit("-", 1)[-1], "unknown")
            for ch in db.scalars(select(ChapterRow).where(ChapterRow.revision_id == r.id)):
                blocks = chapter_blocks(db, r.id, ch.id)
                kinds = dict(
                    db.execute(
                        select(BlockRow.id, BlockRow.kind).where(
                            BlockRow.id.in_([b.id for b in blocks])
                        )
                    ).all()
                )
                chapter = [s for b in blocks for s in sentences(b.text)]
                items = generate(blocks).items
                used = Counter(d for i in items if i.kind == "mcq" for d in i.options)
                mcqs = sum(i.kind == "mcq" for i in items)
                for item in items:
                    c = item.candidate
                    own = model._run(c.sentence, c.sentence).entailment
                    worst = max(
                        (
                            model._run(c.sentence, c.stem.replace(BLANK, d)).entailment
                            for d in item.options
                            if d != c.term
                        ),
                        default=0.0,
                    )
                    answer = set(words(c.term))
                    distractors = [d for d in item.options if d != c.term]
                    records.append({
                        "grade": r.grade_id, "medium": r.medium, "family": family,
                        "revision_id": r.id, "chapter_id": ch.id, "page_id": c.block.page_id,
                        "printed_page": c.block.page_label, "block_id": c.block.id,
                        "block_kind": kinds.get(c.block.id, ""), "kind": item.kind,
                        "pattern": f"{c.language}:{c.family}",
                        "sentence_sha256": digest(c.sentence),
                        "term_sha256": digest(" ".join(words(c.term))),
                        "term_chars": len(c.term), "term_words": len(words(c.term)),
                        "term_sentences": sum(occurrences(s, c.term) > 0 for s in chapter),
                        "chapter_sentences": len(chapter),
                        "stem_chars": len(c.stem),
                        "distractor_shares_word": any(answer & set(words(d)) for d in distractors),
                        "distractor_reused": mcqs >= 3
                        and any(used[d] > max(2, mcqs // 2) for d in distractors),
                        "self_entailment": round(own, 4), "max_distractor_entailment": round(worst, 4),
                        "accepted": own >= NLI_THRESHOLD
                        and (item.kind != "mcq" or worst < NLI_THRESHOLD),
                    })  # fmt: skip
            print(r.grade_id, r.medium, r.id[-12:], len(records), flush=True)
    engine.dispose()
    Path(args.out).write_text(json.dumps(records))
    print("records", len(records), "accepted", sum(x["accepted"] for x in records))
    return 0


def pick(rows, n, taken):
    out = []
    for x in sorted(rows, key=lambda x: digest(GENERATOR, x["sentence_sha256"], x["kind"])):
        key = (x["sentence_sha256"], x["kind"])
        if len(out) == n:
            break
        if key not in taken:
            taken.add(key)
            out.append(x)
    return out


def sample(records, size=120, slice_size=20) -> list[dict]:
    """Stratified: every (class, version, subject family) group gets one MCQ and one fill-in
    where it has them, larger groups first until the budget; then a slice near the NLI
    threshold (half accepted, half rejected by the gate)."""
    accepted = [x for x in records if x["accepted"]]
    groups = defaultdict(list)
    for x in accepted:
        groups[(x["grade"], x["medium"], x["family"])].append(x)
    taken, out = set(), []
    order = sorted(groups, key=lambda g: (-len(groups[g]), g))
    budget = size - slice_size
    # Round 1: one item per group, alternating the preferred kind; round 2: the other kind.
    for k, g in enumerate(order):
        prefer = ("mcq", "fill_blank")[k % 2]
        pool = [x for x in groups[g] if x["kind"] == prefer] or groups[g]
        out += [x | {"stratum": "group"} for x in pick(pool, 1, taken)]
    for g in order:
        if len(out) >= budget:
            break
        have = {x["kind"] for x in out if (x["grade"], x["medium"], x["family"]) == g}
        pool = [x for x in groups[g] if x["kind"] not in have]
        out += [x | {"stratum": "group"} for x in pick(pool, 1, taken)]
    while len(out) < budget:  # round 3: one more from each group, largest first
        before = len(out)
        for g in order:
            if len(out) >= budget:
                break
            out += [x | {"stratum": "group"} for x in pick(groups[g], 1, taken)]
        if len(out) == before:
            break
    near_ok = [x for x in accepted if x["self_entailment"] < 0.65
               or x["max_distractor_entailment"] >= 0.35]  # fmt: skip
    near_no = [x for x in records if not x["accepted"] and (
        0.35 <= x["self_entailment"] < NLI_THRESHOLD
        or NLI_THRESHOLD <= x["max_distractor_entailment"] < 0.65)]  # fmt: skip
    out += [x | {"stratum": "nli_near_accepted"} for x in pick(near_ok, slice_size // 2, taken)]
    out += [x | {"stratum": "nli_near_rejected"} for x in pick(near_no, slice_size // 2, taken)]
    return out


SAMPLE_COLUMNS = ["n", "stratum", "grade", "medium", "family", "kind", "revision_id",
                  "chapter_id", "page_id", "printed_page", "block_id", "sentence_sha256",
                  "gate", "verdict", "issue", "reviewer", "notes"]  # fmt: skip


def merge(args) -> int:
    records = [x for p in args.scans for x in json.loads(Path(p).read_text())]
    acc = [x for x in records if x["accepted"]]
    rows = sample(records)
    with open(args.sample, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(SAMPLE_COLUMNS)
        for k, x in enumerate(rows, 1):
            w.writerow([k, x["stratum"], x["grade"], x["medium"], x["family"], x["kind"],
                        x["revision_id"], x["chapter_id"], x["page_id"], x["printed_page"],
                        x["block_id"], x["sentence_sha256"],
                        "accepted" if x["accepted"] else "rejected_by_nli", "", "", "", ""])  # fmt: skip
    lines = report_lines(records, acc, rows, args)
    Path(args.report).write_text("\n".join(lines) + "\n")
    print("\n".join(lines))
    return 0


def pct(a, b):
    return f"{a} / {b}" + (f" ({100 * a / b:.1f}%)" if b else "")


def report_lines(records, acc, rows, args):
    n = len(acc)
    by_book_term = Counter((x["revision_id"], x["term_sha256"]) for x in acc)
    cross = sum(
        1 for x in acc if by_book_term[(x["revision_id"], x["term_sha256"])] > 2
    )  # same answer term in 3+ items of one book (both kinds of one sentence count twice)
    freq = Counter(
        "1" if x["term_sentences"] <= 1 else "2-3" if x["term_sentences"] <= 3
        else "4-10" if x["term_sentences"] <= 10 else ">10" for x in acc)  # fmt: skip
    generic = sum(x["term_sentences"] > 0.1 * max(x["chapter_sentences"], 1) for x in acc)
    mcq = [x for x in acc if x["kind"] == "mcq"]
    out = [
        "# E audit: automated quality checks and a stratified review sample",
        "",
        f"Generator `{GENERATOR}`. `scripts/practice_audit.py`, one class per heavy lock,"
        " READ ONLY, ids/hashes/numbers only. Items here are rules-accepted items scored by"
        " the local NLI model; 'accepted' means they also pass the NLI gate (as served).",
        "",
        f"- Rules-accepted items scored: {len(records)}; passing the NLI gate: {n}",
        "",
        "## Automated checks (counts over gate-passing items)",
        "",
        "| Check | Count |",
        "|---|---:|",
        f"| Answer term occurs in only 1 chapter sentence (possible OCR variant or rare term) |"
        f" {pct(freq['1'], n)} |",
        f"| Answer term in 2-3 / 4-10 / >10 chapter sentences | {freq['2-3']} / {freq['4-10']}"
        f" / {freq['>10']} |",
        f"| Answer term in >10% of the chapter's sentences (generic term) | {pct(generic, n)} |",
        f"| Same answer term in 3+ items of one book | {pct(cross, n)} |",
        f"| Answer term of 1-2 characters | {pct(sum(x['term_chars'] <= 2 for x in acc), n)} |",
        f"| Answer term longer than 30 characters | {pct(sum(x['term_chars'] > 30 for x in acc), n)} |",
        f"| MCQ with a distractor sharing a word with the answer |"
        f" {pct(sum(x['distractor_shares_word'] for x in mcq), len(mcq))} |",
        f"| MCQ whose distractor is reused in more than half of its chapter's MCQs |"
        f" {pct(sum(x['distractor_reused'] for x in mcq), len(mcq))} |",
        f"| Evidence page with a non-numeric printed label |"
        f" {pct(sum(not numeric_label(x['printed_page']) for x in acc), n)} |",
        f"| Evidence block from a whole-page OCR fallback block (`pdf_fallback`) |"
        f" {pct(sum(x['block_kind'] == 'pdf_fallback' for x in acc), n)} |",
        f"| Stem longer than 250 characters | {pct(sum(x['stem_chars'] > 250 for x in acc), n)} |",
        "",
        "Gate-passing items by pattern: "
        + ", ".join(f"{k} {v}" for k, v in sorted(Counter(x["pattern"] for x in acc).items())),
        "",
        "## Per subject family (class 9 = the joint class 9-10 books)",
        "",
        "| Family | Items scored | Passing gate | NLI-rejected share | MCQ share |",
        "|---|---:|---:|---:|---:|",
    ]
    fam = defaultdict(list)
    for x in records:
        fam[x["family"]].append(x)
    for f, xs in sorted(fam.items(), key=lambda kv: -len(kv[1])):
        ok = [x for x in xs if x["accepted"]]
        out.append(
            f"| {f} | {len(xs)} | {len(ok)} | {100 * (len(xs) - len(ok)) / len(xs):.1f}% |"
            f" {100 * sum(x['kind'] == 'mcq' for x in ok) / max(len(ok), 1):.1f}% |"
        )
    out += zero_chapters(args)
    strata = Counter((x["grade"], x["medium"]) for x in rows)
    out += [
        "",
        "## Review sample (`E-REVIEW-SAMPLE.csv`, guide: `E-REVIEW-GUIDE.md`)",
        "",
        f"- {len(rows)} items: "
        + ", ".join(
            f"{k} {v}" for k, v in sorted(Counter(x["stratum"] for x in rows).items())
        ),  # fmt: skip
        "- By class and version: "
        + ", ".join(
            f"{g.removeprefix('grade-')}/{m} {v}" for (g, m), v in sorted(strata.items())
        ),  # fmt: skip
        "- By family: "
        + ", ".join(
            f"{k} {v}" for k, v in sorted(Counter(x["family"] for x in rows).items())
        ),  # fmt: skip
        "- By kind: "
        + ", ".join(
            f"{k} {v}" for k, v in sorted(Counter(x["kind"] for x in rows).items())
        ),  # fmt: skip
    ]
    return out


def zero_chapters(args):
    """Chapters with no accepted item (rules + NLI, from the committed coverage CSV),
    classified by the first matching cause."""
    fam = families()
    engine = create_engine(args.database_url)
    with Session(engine) as db:
        db.execute(text("SET TRANSACTION READ ONLY"))
        meta = {
            cid: (title == "Front matter" or ordinal == 0, rid)
            for cid, title, ordinal, rid in db.execute(
                select(ChapterRow.id, ChapterRow.title, ChapterRow.ordinal, ChapterRow.revision_id)
            ).all()
        }
    engine.dispose()
    causes, by_class, by_family = Counter(), defaultdict(Counter), defaultdict(Counter)
    with open(args.chapters) as f:
        for row in csv.DictReader(f):
            v = {k: int(x) for k, x in row.items() if re.fullmatch(r"\d+", x or "")}
            if v["mcq"] + v["fill_blank"]:
                continue
            s = max(v["sentences"], 1)
            rejected_candidates = sum(v[k] for k in (
                "term_invalid", "term_repeated", "duplicate", "ambiguous_blank",
                "too_few_distractors", "nli_unclear", "nli_distractor_entailed"))  # fmt: skip
            front, _ = meta[row["chapter_id"]]
            cause = (
                "front_matter" if front
                else "very_short" if v["sentences"] < 40
                else "ocr_quality" if (v["ocr_garbled"] + v["mixed_script"]) / s >= 0.15
                else "maths_formula_heavy" if v["numeric_or_formula"] / s >= 0.5
                else "no_definitional_sentence" if rejected_candidates == 0
                else "candidates_all_rejected"
            )  # fmt: skip
            causes[cause] += 1
            by_class[row["grade"].removeprefix("grade-") + "/" + row["medium"]][cause] += 1
            by_family[fam.get(row["revision_id"].split("-")[2], "unknown")][cause] += 1
    names = list(causes)
    out = [
        "",
        f"## Chapters with no accepted item: {sum(causes.values())}",
        "",
        "First matching cause: front matter (importer's front-matter chapter) > fewer than 40"
        " sentences > >=15% of sentences OCR-garbled or mixed-script > >=50% with numbers or"
        " formula symbols > no definitional candidate at all > candidates found but all"
        " rejected.",
        "",
        "| Cause | Chapters |",
        "|---|---:|",
        *(f"| {k} | {v} |" for k, v in causes.most_common()),
        "",
        "| Class/version | " + " | ".join(names) + " |",
        "|---|" + "---:|" * len(names),
        *(f"| {k} | " + " | ".join(str(c[n]) for n in names) + " |" for k, c in sorted(by_class.items())),
        "",
        "| Subject family | " + " | ".join(names) + " |",
        "|---|" + "---:|" * len(names),
        *(f"| {k} | " + " | ".join(str(c[n]) for n in names) + " |" for k, c in sorted(by_family.items())),
    ]  # fmt: skip
    return out


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("scan")
    s.add_argument("--database-url", required=True)
    s.add_argument("--grade", required=True)
    s.add_argument("--out", required=True)
    m = sub.add_parser("merge")
    m.add_argument("--database-url", required=True)
    m.add_argument("--scans", nargs="+", required=True)
    m.add_argument("--chapters", required=True)
    m.add_argument("--report", required=True)
    m.add_argument("--sample", required=True)
    args = ap.parse_args(argv)
    return scan(args) if args.cmd == "scan" else merge(args)


if __name__ == "__main__":
    sys.exit(main())
