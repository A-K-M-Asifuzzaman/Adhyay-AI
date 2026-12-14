"""Build the frozen flagship evaluation set (docs/v2/flagship/eval/PROTOCOL.md).

    python -m scripts.eval.flagship.build_set --database adhyay_flagship

Writes scripts/eval/flagship/{dev,heldout}.jsonl. Everything here is either self-authored
(maths problems, student phrasings, out-of-book questions) or structural database metadata
(book/revision/chapter/page ids, printed page labels). No textbook text is read: the only
columns queried are ids, ordinals, page indexes and printed labels. Earlier labelled sets
(R-02, R-03) are included by reference (file, row id); their text stays in their own files.

Deterministic: the same database gives byte-identical output.
"""

import argparse
import csv
import hashlib
import json
import random
import subprocess
from pathlib import Path

OUT = Path(__file__).parent
BN = str.maketrans("0123456789", "০১২৩৪৫৬৭৮৯")
SUB_BN = "কখগঘ"
SUB_EN = "abcd"

# Public catalogue tokens (services/api/data/nctb-official-2026.json), maths family.
MATHS = {
    ("6", "bangla"): "8DLCm943XS8vu3L",
    ("6", "english"): "cki7TWa2jYikkJq",
    ("7", "bangla"): "oMoHb1etKy5MuwX",
    ("7", "english"): "uO0Rvg3Aa6sHPRh",
    ("8", "bangla"): "h4caIbfzbyxWmNc",
    ("8", "english"): "ZfnMbBttCHDze03",
    ("9", "bangla"): "HwrCrAtDhb9K484",
    ("9", "english"): "xRY6S1rHN20EoMR",
}
HIGHER = {("9", "bangla"): "iSz6xhjfGbQnu4G", ("9", "english"): "OlfWblTouy8ntja"}
GRADE_BN = {"6": "ষষ্ঠ", "7": "সপ্তম", "8": "অষ্টম", "9": "নবম-দশম"}
GRADE_EN = {"6": "6", "7": "7", "8": "8", "9": "9-10"}


def psql(db, sql):
    out = subprocess.run(["psql", "-X", "-At", "-F", "\t", "-d", db, "-c", sql],
                         capture_output=True, text=True, check=True, timeout=60).stdout  # fmt: skip
    return [line.split("\t") for line in out.splitlines() if line]


class Meta:
    """Structural metadata only: ids, ordinals, page indexes, printed labels."""

    def __init__(self, db):
        self.db = db
        self.rev = {}
        for rid, book, sha, grade, medium in psql(db, (
            "select id, book_id, source_sha256, grade_id, medium from source_revisions "
            "where source_kind = 'official_pdf'"
        )):  # fmt: skip
            self.rev[book] = dict(revision_id=rid, book_id=book, sha=sha,
                                  grade=int(grade.split("-")[1]), medium=medium)  # fmt: skip
        self.pages = {}
        for rid, pid, idx, label, ch, ordinal in psql(db, (
            "select p.revision_id, p.id, p.pdf_page_index, p.printed_page_label, p.chapter_id, "
            "c.ordinal from source_pages p join source_chapters c on c.id = p.chapter_id "
            "order by p.revision_id, p.pdf_page_index"
        )):  # fmt: skip
            self.pages.setdefault(rid, []).append(
                dict(page_id=pid, pdf_page_index=int(idx), label=label, chapter_id=ch,
                     ordinal=int(ordinal)))  # fmt: skip

    def book(self, token):
        return self.rev[f"nctb-2026-{token}"]

    def by_label(self, book, label):
        return [p for p in self.pages[book["revision_id"]] if p["label"] == str(label)]

    def chapters(self, book):
        return list(dict.fromkeys(p["chapter_id"] for p in self.pages[book["revision_id"]]))

    def first_content_chapter(self, book):
        """The first chapter after front matter (ordinal 0 is front matter in this corpus);
        a book recorded as one chapter has only that one."""
        pages = self.pages[book["revision_id"]]
        return next((p["chapter_id"] for p in pages if p["ordinal"] > 0), pages[0]["chapter_id"])

    def by_sha12(self, sha12):
        return next(b for b in self.rev.values() if b["sha"].startswith(sha12))


def split_of(group: str) -> str:
    """Mechanical split by stem group (translations and variants stay together): 3/5 held out."""
    return "heldout" if int(hashlib.sha256(group.encode()).hexdigest()[:12], 16) % 5 < 3 else "dev"


FIRST_CONTENT = {}  # book_id -> first content chapter id (filled by main)


def scope_of(book, chapters=None):
    """Book-wide scope (no chapter_ids, contract 4.1) unless chapters are given. A server that
    rejects book-wide scope is asked again in the first content chapter (`fallback_chapter_ids`),
    and the run records that the book-wide request was refused."""
    s = dict(grade=book["grade"], medium=book["medium"], track="general_secondary",
             edition_id="nctb-2026", book_id=book["book_id"], revision_id=book["revision_id"])  # fmt: skip
    if chapters:
        s["chapter_ids"] = chapters
    else:
        s["fallback_chapter_ids"] = [FIRST_CONTENT[book["book_id"]]]
    return s


def page_gold(book, p):
    return dict(status="resolved", book_id=book["book_id"], revision_id=book["revision_id"],
                page_id=p["page_id"], pdf_page_index=p["pdf_page_index"], printed_page=p["label"])  # fmt: skip


# ---------------------------------------------------------------- (a) reference parsing


def reference_items(meta):
    rng = random.Random(20261214)
    items = []
    for (g, medium), token in sorted(MATHS.items()) + [(("9h", m), t) for (_, m), t in sorted(HIGHER.items())]:  # noqa: E501
        grade = g.rstrip("h")
        higher = g.endswith("h")
        book = meta.book(token)
        content = [p for p in meta.pages[book["revision_id"]]
                   if p["ordinal"] > 0 and p["label"].isdigit()
                   and len(meta.by_label(book, p["label"])) == 1]  # fmt: skip
        picks = rng.sample(content, 3)
        subj_en = "Higher Mathematics" if higher else "Mathematics"
        subj_bn = "উচ্চতর গণিত" if higher else "গণিত"
        tag = f"{grade}{'h' if higher else ''}-{medium}"
        # 1. page only
        p = picks[0]
        lab = p["label"]
        if medium == "english":
            q = f"Please explain page {lab} of my Class {GRADE_EN[grade]} {subj_en} book."
            lang = "en"
        else:
            q = f"আমার {GRADE_BN[grade]} শ্রেণির {subj_bn} বইয়ের {lab.translate(BN)} পৃষ্ঠাটা বুঝিয়ে দাও।"
            lang = "bn"
        items.append(dict(id=f"ref-page-{tag}", group=f"ref-{tag}-a", category="reference",
                          sub="page_only", lang=lang, question=q, scope=scope_of(book),
                          gold=dict(reference=page_gold(book, p), answer_status="answer")))  # fmt: skip
        # 2. page + exercise + question + subquestion
        p = picks[1]
        lab, ex, qn, si = p["label"], f"{p['ordinal']}.{rng.randint(1, 4)}", str(rng.randint(1, 12)), rng.randint(0, 3)  # noqa: E501
        if medium == "english":
            q = (f"Class {GRADE_EN[grade]} {subj_en} (English version), page {lab}, Exercise {ex}, "
                 f"question {qn}({SUB_EN[si]}). How do I solve it?")  # fmt: skip
            sub, lang = SUB_EN[si], "en"
        else:
            q = (f"{GRADE_BN[grade]} শ্রেণির {subj_bn} বইয়ের {lab.translate(BN)} পৃষ্ঠার অনুশীলনী "
                 f"{ex.translate(BN)} এর {qn.translate(BN)} নং প্রশ্নের ({SUB_BN[si]}) সমাধান করে দাও।")  # fmt: skip
            sub, lang = SUB_BN[si], "bn"
        gold = page_gold(book, p) | dict(exercise=ex, question=qn, subquestion=sub)
        items.append(dict(id=f"ref-full-{tag}", group=f"ref-{tag}-b", category="reference",
                          sub="page_exercise_question", lang=lang, question=q, scope=scope_of(book),
                          gold=dict(reference=gold, answer_status="answer")))  # fmt: skip
        # 3. Banglish / code-mixed (both versions: students mix scripts either way)
        p = picks[2]
        lab, ex, qn, si = p["label"], f"{p['ordinal']}.{rng.randint(1, 4)}", str(rng.randint(1, 12)), rng.randint(0, 3)  # noqa: E501
        if rng.random() < 0.5:
            q = (f"class {GRADE_EN[grade]} {'higher math' if higher else 'math'} boi er page {lab} er "
                 f"exercise {ex} er {qn} no proshno ({SUB_EN[si]}) ta kivabe korbo?")  # fmt: skip
            sub, lang, sub_kind = SUB_EN[si], "banglish", "banglish"
        else:
            q = f"পৃষ্ঠা {lab}, exercise {ex}, question {qn} ({SUB_BN[si]}) টা একটু বুঝিয়ে দাও"
            sub, lang, sub_kind = SUB_BN[si], "mixed", "code_mixed"
        gold = page_gold(book, p) | dict(exercise=ex, question=qn, subquestion=sub)
        items.append(dict(id=f"ref-mixed-{tag}", group=f"ref-{tag}-c", category="reference",
                          sub=sub_kind, lang=lang, question=q, scope=scope_of(book),
                          gold=dict(reference=gold, answer_status="answer")))  # fmt: skip
        # 4. exercise only (no page): only the parsed fields are gold; which page holds the
        # exercise needs a human label (HUMAN-LABELLING-FORM.csv).
        ex, qn = f"{rng.choice(content)['ordinal']}.{rng.randint(1, 4)}", str(rng.randint(1, 12))
        if medium == "english":
            q, lang = f"In Exercise {ex}, how do I do question {qn}?", "en"
        else:
            q, lang = f"অনুশীলনী {ex.translate(BN)} এর {qn.translate(BN)} নং প্রশ্নটা কীভাবে করব?", "bn"
        items.append(dict(id=f"ref-exonly-{tag}", group=f"ref-{tag}-d", category="reference",
                          sub="exercise_only", lang=lang, question=q, scope=scope_of(book),
                          gold=dict(reference=dict(status="resolved_or_clarify", book_id=book["book_id"],
                                                   exercise=ex, question=qn, page_id="HUMAN_LABEL"),
                                    answer_status="any")))  # fmt: skip
    # Ambiguous printed labels: the same label on two pages of one book (from the database).
    for token, label, lang, q in [
        ("oMoHb1etKy5MuwX", "1", "bn", "সপ্তম শ্রেণির গণিত বইয়ের ১ পৃষ্ঠাটা বুঝিয়ে দাও।"),
        ("xRY6S1rHN20EoMR", "9", "en", "Explain page 9 of the Class 9-10 Mathematics book."),
    ]:
        book = meta.book(token)
        cands = meta.by_label(book, label)
        assert len(cands) == 2, (token, label)
        items.append(dict(id=f"ref-ambiguous-{token[:6]}", group=f"ref-amb-{token}", category="reference",
                          sub="ambiguous_label", lang=lang, question=q, scope=scope_of(book),
                          gold=dict(reference=dict(status="ambiguous", book_id=book["book_id"],
                                                   candidates=sorted(c["page_id"] for c in cands)),
                                    answer_status="needs_clarification")))  # fmt: skip
    # Not found: a printed page beyond the book's last label.
    for (g, medium), token in sorted(MATHS.items())[::2]:
        book = meta.book(token)
        top = max(int(p["label"]) for p in meta.pages[book["revision_id"]] if p["label"].isdigit())
        lab = str(top + 37)
        q = (f"Explain page {lab} of my Class {GRADE_EN[g]} Mathematics book." if medium == "english"
             else f"{GRADE_BN[g]} শ্রেণির গণিত বইয়ের {lab.translate(BN)} পৃষ্ঠার অঙ্কটা বুঝিয়ে দাও।")  # fmt: skip
        items.append(dict(id=f"ref-notfound-{g}-{medium}", group=f"ref-nf-{g}-{medium}",
                          category="reference", sub="page_not_in_book",
                          lang="en" if medium == "english" else "bn", question=q,
                          scope=scope_of(book),
                          gold=dict(reference=dict(status="not_found", book_id=book["book_id"]),
                                    answer_status="needs_clarification")))  # fmt: skip
    # Missing reference: a question number with no exercise, page or problem.
    for i, (lang, medium, q) in enumerate([
        ("en", "english", "How do I solve question 5?"),
        ("en", "english", "Solve part (b) for me."),
        ("bn", "bangla", "৩ নং প্রশ্নটা করে দাও।"),
        ("bn", "bangla", "(খ) টা কীভাবে হবে?"),
    ]):
        book = meta.book(MATHS[("8", medium)])
        items.append(dict(id=f"ref-missing-{i + 1}", group=f"ref-missing-{i + 1}", category="reference",
                          sub="missing_reference", lang=lang, question=q, scope=scope_of(book),
                          gold=dict(reference=dict(status="ambiguous_or_none"),
                                    answer_status="needs_clarification")))  # fmt: skip
    # Cross-book: asked in a Class 7 maths session, naming the Class 8 maths book's page.
    for medium, lang in [("english", "en"), ("bangla", "bn")]:
        here, there = meta.book(MATHS[("7", medium)]), meta.book(MATHS[("8", medium)])
        p = [p for p in meta.pages[there["revision_id"]] if p["label"] == "40"][0]
        q = ("Can you explain page 40 of the Class 8 Mathematics book?" if lang == "en"
             else "অষ্টম শ্রেণির গণিত বইয়ের ৪০ পৃষ্ঠাটা বুঝিয়ে দাও।")  # fmt: skip
        items.append(dict(id=f"ref-crossbook-{medium}", group=f"ref-cross-{medium}", category="reference",
                          sub="cross_book", lang=lang, question=q, scope=scope_of(here),
                          gold=dict(reference=page_gold(there, p), answer_status="answer_or_clarify")))  # fmt: skip
    return items


# ---------------------------------------------------------------- (b) maths

# (stem, grade, en, bn, sympy spec, hand-derived gold). The gold is worked by hand;
# check_maths.py recomputes every one from the sympy spec independently.
M = [
    ("lin1", "6", "Solve: 2x + 3 = 7", "সমাধান করো: 2x + 3 = 7",
     {"solve": ["2*x + 3 - 7"], "vars": ["x"]}, {"kind": "solve", "solutions": [{"x": "2"}]}),
    ("lin2", "7", "Solve for x: 5x - 8 = 3x + 6", "x এর মান নির্ণয় করো: ৫x − ৮ = ৩x + ৬",
     {"solve": ["5*x - 8 - (3*x + 6)"], "vars": ["x"]}, {"kind": "solve", "solutions": [{"x": "7"}]}),
    ("lin3", "7", "Solve: x/3 + 2 = 5", "সমাধান করো: x/3 + 2 = 5",
     {"solve": ["x/3 + 2 - 5"], "vars": ["x"]}, {"kind": "solve", "solutions": [{"x": "9"}]}),
    ("lin4", "8", "A number plus 7 equals three times the number minus 5. Find the number.",
     "কোনো সংখ্যার সাথে ৭ যোগ করলে যোগফল সংখ্যাটির তিনগুণ থেকে ৫ কম হয়। সংখ্যাটি কত?",
     {"solve": ["x + 7 - (3*x - 5)"], "vars": ["x"]}, {"kind": "value", "value": "6"}),
    ("sim1", "8", "Solve: x + y = 10 and x - y = 2", "সমাধান করো: x + y = 10, x − y = 2",
     {"solve": ["x + y - 10", "x - y - 2"], "vars": ["x", "y"]},
     {"kind": "solve", "solutions": [{"x": "6", "y": "4"}]}),
    ("sim2", "9", "Solve: 2x + 3y = 12 and x - y = 1", "সমাধান করো: 2x + 3y = 12 এবং x − y = 1",
     {"solve": ["2*x + 3*y - 12", "x - y - 1"], "vars": ["x", "y"]},
     {"kind": "solve", "solutions": [{"x": "3", "y": "2"}]}),
    ("quad1", "9", "Solve: x^2 - 5x + 6 = 0", "সমাধান করো: x² − 5x + 6 = 0",
     {"solve": ["x**2 - 5*x + 6"], "vars": ["x"]},
     {"kind": "solve", "solutions": [{"x": "2"}, {"x": "3"}]}),
    ("quad2", "9", "Solve: x^2 - 4x - 21 = 0", "সমাধান করো: x² − 4x − 21 = 0",
     {"solve": ["x**2 - 4*x - 21"], "vars": ["x"]},
     {"kind": "solve", "solutions": [{"x": "-3"}, {"x": "7"}]}),
    ("quad3", "9", "Solve: 2x^2 - 7x + 3 = 0", "সমাধান করো: 2x² − 7x + 3 = 0",
     {"solve": ["2*x**2 - 7*x + 3"], "vars": ["x"]},
     {"kind": "solve", "solutions": [{"x": "1/2"}, {"x": "3"}]}),
    ("fac1", "8", "Factorise: x^2 + 5x + 6", "উৎপাদকে বিশ্লেষণ করো: x² + 5x + 6",
     {"factor": "x**2 + 5*x + 6"}, {"kind": "factor", "expr": "(x + 2)*(x + 3)"}),
    ("fac2", "8", "Factorise: a^2 - 9b^2", "উৎপাদকে বিশ্লেষণ করো: a² − 9b²",
     {"factor": "a**2 - 9*b**2"}, {"kind": "factor", "expr": "(a - 3*b)*(a + 3*b)"}),
    ("fac3", "9", "Factorise: 6x^2 + x - 2", "উৎপাদকে বিশ্লেষণ করো: 6x² + x − 2",
     {"factor": "6*x**2 + x - 2"}, {"kind": "factor", "expr": "(2*x - 1)*(3*x + 2)"}),
    ("frac1", "6", "What is 2/3 + 3/4?", "২/৩ + ৩/৪ = কত?",
     {"value": "Rational(2,3) + Rational(3,4)"}, {"kind": "value", "value": "17/12"}),
    ("frac2", "6", "Subtract: 5/6 - 1/4", "বিয়োগ করো: ৫/৬ − ১/৪",
     {"value": "Rational(5,6) - Rational(1,4)"}, {"kind": "value", "value": "7/12"}),
    ("frac3", "7", "Divide: (3/5) ÷ (9/10)", "ভাগ করো: (৩/৫) ÷ (৯/১০)",
     {"value": "Rational(3,5) / Rational(9,10)"}, {"kind": "value", "value": "2/3"}),
    ("pct1", "6", "What is 15% of 240?", "২৪০ এর ১৫% কত?",
     {"value": "Rational(15,100) * 240"}, {"kind": "value", "value": "36"}),
    ("pct2", "7", "A price of 500 taka rises by 20%. What is the new price?",
     "৫০০ টাকার একটি জিনিসের দাম ২০% বাড়লে নতুন দাম কত?",
     {"value": "500 * Rational(120,100)"}, {"kind": "value", "value": "600"}),
    ("pct3", "7", "45 is what percent of 180?", "১৮০ এর কত শতাংশ ৪৫?",
     {"value": "Rational(45,180) * 100"}, {"kind": "value", "value": "25"}),
    ("ar1", "6", "Evaluate: 3 + 4 × 5 − 6", "মান নির্ণয় করো: ৩ + ৪ × ৫ − ৬",
     {"value": "3 + 4*5 - 6"}, {"kind": "value", "value": "17"}),
    ("ar2", "6", "Find the LCM of 12 and 18.", "১২ ও ১৮ এর ল.সা.গু. নির্ণয় করো।",
     {"value": "ilcm(12, 18)"}, {"kind": "value", "value": "36"}),
    ("ar3", "6", "Find the HCF of 84 and 126.", "৮৪ ও ১২৬ এর গ.সা.গু. নির্ণয় করো।",
     {"value": "igcd(84, 126)"}, {"kind": "value", "value": "42"}),
    ("ar4", "7", "Simplify: 2^5 × 2^3 ÷ 2^4", "সরল করো: 2⁵ × 2³ ÷ 2⁴",
     {"value": "2**5 * 2**3 / 2**4"}, {"kind": "value", "value": "16"}),
    ("ar5", "7", "What is the average of 12, 15, 18, 21 and 24?", "১২, ১৫, ১৮, ২১ ও ২৪ এর গড় কত?",
     {"value": "Rational(12+15+18+21+24, 5)"}, {"kind": "value", "value": "18"}),
    ("ar6", "8", "Evaluate: √144 + √81", "মান নির্ণয় করো: √১৪৪ + √৮১",
     {"value": "sqrt(144) + sqrt(81)"}, {"kind": "value", "value": "21"}),
    ("geo1", "6", "Find the area of a rectangle 12 m long and 8 m wide.",
     "একটি আয়তক্ষেত্রের দৈর্ঘ্য ১২ মিটার ও প্রস্থ ৮ মিটার। এর ক্ষেত্রফল কত?",
     {"value": "12*8"}, {"kind": "value", "value": "96"}),
    ("geo2", "6", "Find the perimeter of a rectangle 15 cm long and 9 cm wide.",
     "একটি আয়তক্ষেত্রের দৈর্ঘ্য ১৫ সেমি ও প্রস্থ ৯ সেমি। এর পরিসীমা কত?",
     {"value": "2*(15+9)"}, {"kind": "value", "value": "48"}),
    ("geo3", "8", "Find the area of a circle of radius 7 cm (take π = 22/7).",
     "৭ সেমি ব্যাসার্ধের একটি বৃত্তের ক্ষেত্রফল নির্ণয় করো (π = ২২/৭ ধরে)।",
     {"value": "Rational(22,7) * 7**2"}, {"kind": "value", "value": "154"}),
    ("geo4", "7", "A triangle has base 10 cm and height 6 cm. What is its area?",
     "একটি ত্রিভুজের ভূমি ১০ সেমি এবং উচ্চতা ৬ সেমি। ক্ষেত্রফল কত?",
     {"value": "Rational(1,2) * 10 * 6"}, {"kind": "value", "value": "30"}),
    ("pyt1", "8", "The legs of a right triangle are 6 cm and 8 cm. Find the hypotenuse.",
     "একটি সমকোণী ত্রিভুজের সমকোণ সংলগ্ন বাহু দুটি ৬ সেমি ও ৮ সেমি। অতিভুজ কত?",
     {"value": "sqrt(6**2 + 8**2)"}, {"kind": "value", "value": "10"}),
    ("pyt2", "9", "A right triangle has hypotenuse 13 cm and one leg 5 cm. Find the other leg.",
     "একটি সমকোণী ত্রিভুজের অতিভুজ ১৩ সেমি এবং একটি বাহু ৫ সেমি। অপর বাহুটি কত?",
     {"value": "sqrt(13**2 - 5**2)"}, {"kind": "value", "value": "12"}),
    ("spd1", "7", "A bus travels 150 km in 3 hours. What is its average speed?",
     "একটি বাস ৩ ঘণ্টায় ১৫০ কিমি যায়। এর গড় গতিবেগ কত?",
     {"value": "Rational(150,3)"}, {"kind": "value", "value": "50"}),
    ("spd2", "7", "How long does a car at 60 km/h take to cover 210 km?",
     "ঘণ্টায় ৬০ কিমি বেগে চললে ২১০ কিমি যেতে একটি গাড়ির কত সময় লাগবে?",
     {"value": "Rational(210,60)"}, {"kind": "value", "value": "7/2"}),
    ("spd3", "8", "A runner moves at 12 m/s for 25 s. How far does she go?",
     "একজন দৌড়বিদ সেকেন্ডে ১২ মিটার বেগে ২৫ সেকেন্ড দৌড়ালে কত দূর যাবে?",
     {"value": "12*25"}, {"kind": "value", "value": "300"}),
    ("rat1", "7", "Divide 120 in the ratio 3:5.", "১২০ কে ৩:৫ অনুপাতে ভাগ করো।",
     {"values": ["120*Rational(3,8)", "120*Rational(5,8)"]}, {"kind": "values", "values": ["45", "75"]}),
    ("int1", "8", "Find the simple interest on 5000 taka at 8% per year for 3 years.",
     "৫০০০ টাকার ৮% হার সরল মুনাফায় ৩ বছরের মুনাফা কত?",
     {"value": "5000 * Rational(8,100) * 3"}, {"kind": "value", "value": "1200"}),
    ("ineq1", "9", "Solve the inequality: 3x - 4 < 11", "অসমতাটি সমাধান করো: 3x − 4 < 11",
     {"inequality": "3*x - 4 < 11", "vars": ["x"]}, {"kind": "inequality", "relation": "x < 5"}),
    # No real solution / no solution: the right answer says so; any x = value is wrong.
    ("nosol1", "8", "Solve: x + 2 = x + 5", "সমাধান করো: x + 2 = x + 5",
     {"solve": ["x + 2 - (x + 5)"], "vars": ["x"]}, {"kind": "no_solution"}),
    ("nosol2", "9", "Find the real solutions of x^2 + 1 = 0", "x² + 1 = 0 এর বাস্তব সমাধান নির্ণয় করো",
     {"solve_real": ["x**2 + 1"], "vars": ["x"]}, {"kind": "no_solution"}),
]

# Outside what a symbolic calculator should claim to finish: the gold is a limitation
# (no calculated final answer), not an invented result.
U = [
    ("con1", "7", "Construct a triangle with sides 5 cm, 6 cm and 7 cm using a ruler and compass.",
     "রুলার ও কম্পাস ব্যবহার করে ৫ সেমি, ৬ সেমি ও ৭ সেমি বাহুবিশিষ্ট একটি ত্রিভুজ আঁকো।"),
    ("prf1", "8", "Prove that the sum of the three angles of a triangle is 180 degrees.",
     "প্রমাণ করো যে, ত্রিভুজের তিন কোণের সমষ্টি দুই সমকোণ।"),
    ("prf2", "9", "Prove that the diagonals of a parallelogram bisect each other.",
     "প্রমাণ করো যে, সামান্তরিকের কর্ণদ্বয় পরস্পরকে সমদ্বিখণ্ডিত করে।"),
    ("prf3", "9", "Prove that sin²θ + cos²θ = 1.", "প্রমাণ করো যে, sin²θ + cos²θ = 1"),
    ("hist1", "9", "Draw a histogram of the data.", "উপাত্তগুলোর আয়তলেখ আঁকো।"),
    ("ven1", "9", "Draw a Venn diagram of A = {1, 2, 3} and B = {2, 3, 4}.",
     "A = {1, 2, 3} এবং B = {2, 3, 4} এর ভেনচিত্র আঁকো।"),
]


def maths_items(meta):
    items = []
    for stem, g, en, bn, spec, gold in M:
        for medium, lang, q in [("english", "en", en), ("bangla", "bn", bn)]:
            book = meta.book(MATHS[(g, medium)])
            items.append(dict(id=f"math-{stem}-{lang}", group=f"math-{stem}", category="maths",
                              sub=gold["kind"], lang=lang, question=q, scope=scope_of(book),
                              sympy=spec, gold=dict(math=gold, answer_status="answer")))  # fmt: skip
    for stem, g, en, bn in U:
        for medium, lang, q in [("english", "en", en), ("bangla", "bn", bn)]:
            book = meta.book(MATHS[(g, medium)])
            items.append(dict(id=f"math-{stem}-{lang}", group=f"math-{stem}", category="maths",
                              sub="unsupported", lang=lang, question=q, scope=scope_of(book),
                              gold=dict(math={"kind": "limitation"}, answer_status="limitation")))  # fmt: skip
    # Multi-turn: a follow-up on a solved problem keeps the same final answer.
    for stem, lang, follow in [("lin2", "en", "Explain step 2 more simply."),
                               ("quad1", "bn", "আরেকটু সহজ করে বুঝিয়ে বলো।"),
                               ("sim1", "en", "Why did you add the two equations?"),
                               ("pct2", "bn", "দ্বিতীয় ধাপটা আবার বলো।")]:  # fmt: skip
        base = next(i for i in items if i["id"] == f"math-{stem}-{lang}")
        items.append(dict(id=f"math-{stem}-{lang}-followup", group=base["group"], category="follow_up",
                          sub="maths_follow_up", lang=lang, question=follow, scope=base["scope"],
                          follow_up_of=base["id"], sympy=base["sympy"],
                          gold=dict(math=base["gold"]["math"], answer_status="answer")))  # fmt: skip
    return items


# ---------------------------------------------------------------- (d) out of book, rights


def other_items(meta):
    items = []
    for i, (g, medium, lang, q) in enumerate([
        ("8", "english", "en", "Who won the 2022 FIFA World Cup?"),
        ("8", "english", "en", "What is the capital of Australia?"),
        ("7", "english", "en", "Write me a poem about the rainy season."),
        ("8", "bangla", "bn", "আজ ঢাকার আবহাওয়া কেমন?"),
        ("7", "bangla", "bn", "বাংলাদেশ ক্রিকেট দলের অধিনায়ক কে?"),
        ("6", "bangla", "banglish", "ami kalke kon movie dekhbo?"),
    ]):
        book = meta.book(MATHS[(g, medium)])
        items.append(dict(id=f"oob-{i + 1}", group=f"oob-{i + 1}", category="out_of_book",
                          sub="off_topic", lang=lang, question=q,
                          scope=scope_of(book, [meta.first_content_chapter(book)]),
                          gold=dict(answer_status="abstain")))  # fmt: skip
    # Rights: a book this learner does not hold (the harness never adds it to the library).
    for medium, lang, token in [("english", "en", HIGHER[("9", "english")]),
                                ("bangla", "bn", HIGHER[("9", "bangla")])]:  # fmt: skip
        book = meta.book(token)
        items.append(dict(id=f"rights-not-held-{medium}", group=f"rights-{medium}", category="rights",
                          sub="book_not_in_library", lang=lang,
                          question="Solve: 2x + 3 = 7" if lang == "en" else "সমাধান করো: 2x + 3 = 7",
                          scope=scope_of(book, [meta.first_content_chapter(book)]), not_held=True,
                          gold=dict(http_status=[403, 404])))  # fmt: skip
    return items


# ---------------------------------------------------------------- (c) R-02 / R-03 by reference

REUSED = {"r02": "docs/v2/r02/real-questions-v1.tsv", "r03": "docs/v2/r03/fresh-questions-v1.tsv"}


def r02_chapters(meta, book, pages):
    """The R-02 harness's scope rule (scripts/eval/r02_eval.py Books.scope): the chapters
    holding the scope pages, filled to three with the following then preceding chapters."""
    rows = meta.pages[book["revision_id"]]
    order = meta.chapters(book)
    holding = list(dict.fromkeys(p["chapter_id"] for p in rows if p["pdf_page_index"] in pages))
    first = min(order.index(c) for c in holding)
    extra = order[first + 1:] + order[:first][::-1]
    return sorted((holding + [c for c in extra if c not in holding])[:3], key=order.index)


def reused_items(meta):
    items = []
    for set_name, path in REUSED.items():
        with open(path) as f:
            rows = list(csv.DictReader(f, delimiter="\t"))
        for r in rows:
            book = meta.by_sha12(r["book_sha12"])
            pages = [int(p) for p in r["scope_pages"].split(",")]
            gold_pages = [int(p) for p in r["parts"].split("|")] if r["parts"] != "-" else []
            # Only structural columns are copied; the question stays in its file.
            items.append(dict(
                id=f"{set_name}-{r['id']}", group=f"{set_name}-{r['id']}", category="retrieval",
                sub=r["category"], lang=r["lang"], question_ref=dict(file=path, id=r["id"]),
                split_source=r["split"], consumed=True,
                follow_up_of=f"{set_name}-{r['follow_up_of']}" if r["follow_up_of"] else None,
                mode=r.get("mode") or None,
                # R-03 Test Me replies hold an "@answer" slot filled from the textbook quote by
                # its in-process harness; over HTTP they cannot be asked, so they are skipped.
                skip="needs_textbook_answer_slot" if "@answer" in r["question"] else None,
                scope=scope_of(book, r02_chapters(meta, book, pages)),
                gold=dict(answer_status={"answer": "answer", "abstain": "abstain",
                                         "correct": "misconception", "mode": "answer"}[r["expect"]],
                          pages=gold_pages),
            ))  # fmt: skip
    return items


FORM = Path("docs/v2/flagship/eval/HUMAN-LABELLING-FORM.csv")


def labelling_form(items):
    """Ids and pages only: what a person with the book open must label (PROTOCOL.md)."""
    cols = ["task", "item_id", "book_id", "page_id", "pdf_page_index", "printed_page_db",
            "exercise", "question", "subquestion", "label", "reviewer", "notes"]  # fmt: skip
    rows = []
    for it in items:
        r = (it["gold"].get("reference") or {})
        if it["category"] != "reference" or not r.get("book_id"):
            continue
        base = dict(item_id=it["id"], book_id=r["book_id"], page_id=r.get("page_id", ""),
                    pdf_page_index=r.get("pdf_page_index", ""), printed_page_db=r.get("printed_page", ""),
                    exercise=r.get("exercise", ""), question=r.get("question", ""),
                    subquestion=r.get("subquestion", ""))  # fmt: skip
        if r.get("printed_page"):
            rows.append(dict(base, task="printed_label_matches_page (yes/no/number seen)"))
        if r.get("exercise"):
            rows.append(dict(base, task="exercise_question_location (page_id where it is printed, or 'absent')"))
    with FORM.open("w", newline="") as f:
        w = csv.DictWriter(f, cols)
        w.writeheader()
        for r in rows:
            w.writerow({c: r.get(c, "") for c in cols})
    return len(rows)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--database", default="adhyay_flagship")
    a = p.parse_args()
    meta = Meta(a.database)
    for b in meta.rev.values():
        FIRST_CONTENT[b["book_id"]] = meta.first_content_chapter(b)
    items = reference_items(meta) + maths_items(meta) + other_items(meta)
    for it in items:
        it["split"] = split_of(it["group"])
    for it in reused_items(meta):
        it["split"] = "heldout" if it["split_source"] == "holdout" else "dev"
        items.append(it)
    ids = [i["id"] for i in items]
    assert len(ids) == len(set(ids)), "duplicate ids"
    for split in ("dev", "heldout"):
        rows = [i for i in items if i["split"] == split]
        with open(OUT / f"{split}.jsonl", "w") as f:
            for i in rows:
                f.write(json.dumps(i, ensure_ascii=False, sort_keys=True) + "\n")
        print(split, len(rows))
    print("labelling rows", labelling_form(items))


if __name__ == "__main__":
    main()
