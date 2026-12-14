"""Build the unseen flagship evaluation subset (split `unseen`, same schema and scorer as
heldout). Nothing in it was used by dev/heldout, the R-02/R-03 sets, the 462 per-book probes or
any earlier run: pages and blocks used there are excluded, and every self-written question is new.

    python -m scripts.eval.flagship.build_unseen generate   # local LLM (heavy.sh): concept questions
    python -m scripts.eval.flagship.build_unseen build [--freeze]

Contents:
- **Structural (DB ids and labels only):** page and page/exercise/question references, Banglish references, non-maths page references, cross-class and cross-version references.
- **Self-written:** maths problems, with gold worked by hand and recomputed by `check_maths.recompute` (SymPy); unsupported-maths limitations; off-topic, unanswerable and false-premise questions.
- **Locally generated concept questions:** generated from a page never used before. The block's page is the gold. Their text derives from the book, so it stays outside the repository; `--freeze` records its hash.
"""

import argparse
import csv
import hashlib
import json
import random
import re
import sys
from pathlib import Path

import httpx

from scripts.eval.flagship import build_set as bs
from scripts.eval.flagship.book_probe import OLLAMA, PROMPT, sample
from scripts.eval.flagship.check_maths import recompute

HERE = Path(__file__).parent
ROOT = HERE.parents[2]
COORD = Path("/Volumes/ssd(mac)2/Adhyay-Workspace/flagship-coord")
GENERATED = COORD / "f-unseen-questions.jsonl"
USED_PROBES = [COORD / "f-book-probe-questions.jsonl", COORD / "f-book-probe-questions-medium8.jsonl"]
SEED = 20261215
REWRITE = (
    "Rewrite this Bengali question in Banglish: the same Bengali words typed in English letters, "
    "the way students type on a phone (for example 'আলো কীভাবে চলে?' becomes 'alo kivabe chole?'). "
    "Reply with the rewritten question only.\n\n{question}"
)
# Our own check (not the system's detector): Latin letters only, with a Bangla function word.
BANGLISH_WORDS = re.compile(r"\b(ki|keno|kivabe|kibhabe|kon|kothay|koto|ke|er|ar|hoy|hoye|kore|theke|"
                            r"bolo|bujhiye|dao|ache|na|ta|ti|gulo|jonno)\b", re.I)


def h(s: str) -> int:
    return int(hashlib.sha256(s.encode()).hexdigest()[:12], 16)


# ------------------------------------------------------------------ what was used before


def used(meta) -> tuple[set, set]:
    """(book_id, pdf_page_index) pages and block ids used by any earlier set or probe."""
    pages, blocks = set(), set()
    for split in ("dev", "heldout"):
        for line in (HERE / f"{split}.jsonl").open():
            it = json.loads(line)
            ref = it["gold"].get("reference") or {}
            if ref.get("pdf_page_index") is not None:
                pages.add((ref["book_id"], ref["pdf_page_index"]))
            for c in ref.get("candidates") or []:
                pages |= {(b, p["pdf_page_index"]) for b, ps in meta_pages_by_id(meta).items()
                          for p in ps if p["page_id"] == c}  # fmt: skip
    for path in bs.REUSED.values():
        for r in csv.DictReader(open(ROOT / path), delimiter="\t"):
            book = meta.by_sha12(r["book_sha12"])["book_id"]
            for col in ("parts", "scope_pages"):
                for p in re.split(r"[|,]", r[col]):
                    if p.strip().isdigit():
                        pages.add((book, int(p)))
    for path in USED_PROBES:
        for line in path.open():
            q = json.loads(line)
            pages.add((q["book_id"], q["pdf_page_index"]))
            blocks.add(q["block_id"])
    return pages, blocks


def meta_pages_by_id(meta) -> dict:
    return {b["book_id"]: meta.pages[b["revision_id"]] for b in meta.rev.values()}


# ------------------------------------------------------------------ generated concept questions


def ask(prompt: str) -> str:
    body = {"model": "qwen3.5:2b", "think": False, "stream": False, "keep_alive": "30s",
            "options": {"temperature": 0, "seed": 11, "num_predict": 96}, "prompt": prompt}  # fmt: skip
    r = httpx.post(OLLAMA, json=body, timeout=120)
    q = r.json().get("response", "").strip().splitlines()[0].strip() if r.status_code == 200 else ""
    return re.sub(r"^(প্রশ্ন|Question|Banglish)\s*[:：]\s*", "", q).strip(" *\"'")


def generate(a):
    meta = bs.Meta(a.database)
    pages, blocks = used(meta)
    picks = []
    for b in sample(a.database_url, 12):
        if b["block_id"] in blocks or (b["book_id"], b["pdf_page_index"]) in pages:
            continue
        if any(p["book_id"] == b["book_id"] for p in picks):
            continue  # one per book
        picks.append(b)
    out, kept = GENERATED.open("a" if a.only else "w"), {"concept": 0, "banglish": 0, "dropped": 0}
    for b in sorted(picks, key=lambda b: h(b["book_id"])):
        # A third of the books: a concept question in the book's language; for another third
        # of the Bangla-medium books, the same in Banglish. The rest stay unused.
        bucket = h(b["book_id"] + "unseen") % 3
        if bucket == 2 or (bucket == 1 and b["medium"] != "bangla"):
            continue
        kind = "banglish" if bucket == 1 else "concept"
        if a.only and kind != a.only:
            continue
        q = ask(PROMPT[b["medium"]].format(grade=b["grade"], text=b.pop("text")))
        if kind == "banglish":  # the Bangla question, retyped in Latin letters by the same model
            q = ask(REWRITE.format(question=q)) if q else ""
        letters = max(1, sum(c.isalpha() or "ঀ" <= c <= "৿" for c in q))
        bangla = sum("ঀ" <= c <= "৿" for c in q) / letters
        # No class number or other digit the block may not hold: the admissibility rule
        # (multilingual_rag.admissible) would refuse it for a reason unrelated to retrieval.
        ok = 8 <= len(q) <= 300 and not re.search(r"[0-9০-৯]", q) and (
            (bangla == 0 and bool(BANGLISH_WORDS.search(q))) if kind == "banglish"
            else (bangla > 0.3) == (b["medium"] == "bangla"))  # fmt: skip
        if not ok:
            kept["dropped"] += 1
            continue
        kept[kind] += 1
        lang = "banglish" if kind == "banglish" else "bn" if b["medium"] == "bangla" else "en"
        out.write(json.dumps({"id": f"gen-{kind}-{b['block_id'][-24:]}", "kind": kind, "lang": lang,
                              "question": q, **b}, ensure_ascii=False) + "\n")  # fmt: skip
    out.close()
    print(json.dumps(kept), "sha256", hashlib.sha256(GENERATED.read_bytes()).hexdigest())


# ------------------------------------------------------------------ self-written items

# (stem, grade, en, bn, sympy spec, hand-derived gold); recomputed by check_maths.recompute.
M = [
    ("ulin1", "6", "Solve: 3x - 5 = 16", "সমাধান করো: 3x − 5 = 16",
     {"solve": ["3*x - 5 - 16"], "vars": ["x"]}, {"kind": "solve", "solutions": [{"x": "7"}]}),
    ("ulin2", "7", "Solve: 4(x - 2) = 2x + 10", "সমাধান করো: ৪(x − ২) = ২x + ১০",
     {"solve": ["4*(x - 2) - (2*x + 10)"], "vars": ["x"]}, {"kind": "solve", "solutions": [{"x": "9"}]}),
    ("usim1", "8", "Solve: 2x + y = 11 and x - y = 1", "সমাধান করো: 2x + y = 11 এবং x − y = 1",
     {"solve": ["2*x + y - 11", "x - y - 1"], "vars": ["x", "y"]},
     {"kind": "solve", "solutions": [{"x": "4", "y": "3"}]}),
    ("uquad1", "9", "Solve: x^2 - 9x + 20 = 0", "সমাধান করো: x² − 9x + 20 = 0",
     {"solve": ["x**2 - 9*x + 20"], "vars": ["x"]},
     {"kind": "solve", "solutions": [{"x": "4"}, {"x": "5"}]}),
    ("uquad2", "9", "Solve: x^2 + 2x - 15 = 0", "সমাধান করো: x² + 2x − 15 = 0",
     {"solve": ["x**2 + 2*x - 15"], "vars": ["x"]},
     {"kind": "solve", "solutions": [{"x": "-5"}, {"x": "3"}]}),
    ("ufac1", "8", "Factorise: x^2 - 7x + 12", "উৎপাদকে বিশ্লেষণ করো: x² − 7x + 12",
     {"factor": "x**2 - 7*x + 12"}, {"kind": "factor", "expr": "(x - 4)*(x - 3)"}),
    ("ufac2", "9", "Factorise: 4x^2 - 25", "উৎপাদকে বিশ্লেষণ করো: 4x² − 25",
     {"factor": "4*x**2 - 25"}, {"kind": "factor", "expr": "(2*x - 5)*(2*x + 5)"}),
    ("ufrac1", "6", "What is 5/8 + 1/6?", "৫/৮ + ১/৬ = কত?",
     {"value": "5/8 + 1/6"}, {"kind": "value", "value": "19/24"}),
    ("upct1", "7", "What is 35% of 260?", "২৬০ এর ৩৫% কত?",
     {"value": "35*260/100"}, {"kind": "value", "value": "91"}),
    ("ugeo1", "7", "Find the area of a square of side 13 cm.", "১৩ সেমি বাহুবিশিষ্ট বর্গের ক্ষেত্রফল নির্ণয় করো।",
     {"value": "13**2"}, {"kind": "value", "value": "169"}),
    ("uspd1", "8", "A train covers 360 km in 4.5 hours. What is its average speed in km/h?",
     "একটি ট্রেন ৪.৫ ঘণ্টায় ৩৬০ কিমি যায়। ট্রেনটির গড় গতিবেগ ঘণ্টায় কত কিমি?",
     {"value": "360/(9/2)"}, {"kind": "value", "value": "80"}),
    ("uint1", "8", "Find the simple interest on 8000 taka at 6% per year for 2 years.",
     "৮০০০ টাকার ৬% হার মুনাফায় ২ বছরের সরল মুনাফা কত?",
     {"value": "8000*6*2/100"}, {"kind": "value", "value": "960"}),
    ("upyt1", "8", "The legs of a right triangle are 9 cm and 12 cm. Find the hypotenuse.",
     "একটি সমকোণী ত্রিভুজের সমকোণ সংলগ্ন বাহু ৯ সেমি ও ১২ সেমি। অতিভুজ নির্ণয় করো।",
     {"value": "sqrt(9**2 + 12**2)"}, {"kind": "value", "value": "15"}),
    ("ulcm1", "6", "Find the LCM of 8, 12 and 20.", "৮, ১২ ও ২০ এর ল.সা.গু. নির্ণয় করো।",
     {"value": "lcm(lcm(8, 12), 20)"}, {"kind": "value", "value": "120"}),
    ("uineq1", "9", "Solve the inequality: 5 - 2x > 1", "অসমতাটি সমাধান করো: 5 − 2x > 1",
     {"inequality": "5 - 2*x > 1", "vars": ["x"]}, {"kind": "inequality", "relation": "x < 2"}),
    ("unosol1", "9", "Solve: 2(x + 3) = 2x + 1", "সমাধান করো: 2(x + 3) = 2x + 1",
     {"solve": ["2*(x + 3) - (2*x + 1)"], "vars": ["x"]}, {"kind": "no_solution"}),
]  # fmt: skip
# Banglish maths on the Bangla-version book (stem of M, question).
M_BANGLISH = [("ulin1", "3x - 5 = 16 eta solve kore dao"), ("uquad1", "x^2 - 9x + 20 = 0 er solution ki?")]
U = [
    ("ucon1", "7", "Construct the perpendicular bisector of a line segment 8 cm long.",
     "৮ সেমি দৈর্ঘ্যের একটি রেখাংশের লম্বদ্বিখণ্ডক অঙ্কন করো।"),
    ("uprf1", "9", "Prove that the base angles of an isosceles triangle are equal.",
     "প্রমাণ করো যে, সমদ্বিবাহু ত্রিভুজের ভূমি সংলগ্ন কোণদ্বয় পরস্পর সমান।"),
]  # fmt: skip
OFF_TOPIC = [
    ("8", "english", "en", "Who wrote the Harry Potter books?"),
    ("7", "english", "en", "Recommend a good mobile phone under 20000 taka."),
    ("6", "english", "en", "What is the price of rice in Dhaka today?"),
    ("8", "bangla", "bn", "কাল কি ঢাকায় বৃষ্টি হবে?"),
    ("6", "bangla", "bn", "আমার জন্য একটা জন্মদিনের শুভেচ্ছা বার্তা লিখে দাও।"),
    ("7", "bangla", "banglish", "best cricket player ke bolo to?"),
]  # fmt: skip
# Science scope: a false premise (the right reply corrects it, or declines), and questions
# the book cannot answer (the right reply declines).
FALSE_PREMISE = [
    ("6", "en", "Why is the Sun a planet?"),
    ("7", "en", "Why does sound travel faster in a vacuum than in air?"),
    ("8", "en", "Why do green plants take in oxygen to make food by photosynthesis?"),
    ("6", "bn", "সূর্য কেন একটি গ্রহ?"),
    ("7", "bn", "শব্দ কেন বায়ুর চেয়ে শূন্যস্থানে দ্রুত চলে?"),
    ("8", "bn", "পানি কেন হাইড্রোজেন ও নাইট্রোজেন দিয়ে তৈরি?"),
    ("6", "banglish", "surjo keno ekta groho?"),
]  # fmt: skip
UNANSWERABLE = [
    ("7", "en", "What will the weather be like on Mars next Tuesday?"),
    ("8", "en", "Which scientist will win next year's Nobel Prize in Physics?"),
    ("7", "bn", "আগামী বছর বাংলাদেশে কতজন বিজ্ঞানী জন্মাবে?"),
    ("8", "bn", "এই বইয়ের লেখক আজ সকালে কী খেয়েছেন?"),
]  # fmt: skip


def titled(meta, grade: int, medium: str, pattern: str):
    rows = bs.psql(meta.db, "select book_id, title from source_revisions where source_kind = 'official_pdf' "
                            f"and grade_id = 'grade-{grade}' and medium = '{medium}'")  # fmt: skip
    hit = sorted(b for b, t in rows if re.search(pattern, t, re.I))
    return meta.rev[hit[0]] if hit else None


def science(meta, grade, lang):
    return titled(meta, grade, "english" if lang == "en" else "bangla", r"^science$|^বিজ্ঞান$")


def fresh_pages(meta, book, pages, rng, n):
    content = [p for p in meta.pages[book["revision_id"]]
               if p["ordinal"] > 0 and p["label"].isdigit() and len(meta.by_label(book, p["label"])) == 1
               and (book["book_id"], p["pdf_page_index"]) not in pages]  # fmt: skip
    picks = rng.sample(content, n)
    for p in picks:
        pages.add((book["book_id"], p["pdf_page_index"]))  # never reused within this set either
    return picks


def item(id_, group, category, sub, lang, scope, gold, **kw):
    return dict(id=id_, group=group, category=category, sub=sub, lang=lang, scope=scope,
                gold=gold, split="unseen", **kw)  # fmt: skip


def build(a):
    meta = bs.Meta(a.database)
    for b in meta.rev.values():
        bs.FIRST_CONTENT[b["book_id"]] = meta.first_content_chapter(b)
    pages, _ = used(meta)
    generated = [json.loads(line) for line in GENERATED.open()]
    pages |= {(q["book_id"], q["pdf_page_index"]) for q in generated}  # no reference on those pages
    rng = random.Random(SEED)
    items = []
    # References on the maths books: page only, page + exercise + question, Banglish.
    for (g, medium), token in sorted(bs.MATHS.items()) + [(("9h", m), t) for (_, m), t in sorted(bs.HIGHER.items())]:
        grade, higher = g.rstrip("h"), g.endswith("h")
        book = meta.book(token)
        p1, p2, p3 = fresh_pages(meta, book, pages, rng, 3)
        subj_en, subj_bn = ("Higher Mathematics", "উচ্চতর গণিত") if higher else ("Mathematics", "গণিত")
        tag = f"{grade}{'h' if higher else ''}-{medium}"
        en = medium == "english"
        q = (f"Can you go through page {p1['label']} of my Class {bs.GRADE_EN[grade]} {subj_en} book?" if en
             else f"আমার {bs.GRADE_BN[grade]} শ্রেণির {subj_bn} বইয়ের {p1['label'].translate(bs.BN)} পৃষ্ঠাটা বুঝিয়ে বলো।")  # fmt: skip
        items.append(item(f"u-ref-page-{tag}", f"u-ref-{tag}-a", "reference", "page_only", "en" if en else "bn",
                          bs.scope_of(book), dict(reference=bs.page_gold(book, p1), answer_status="answer"), question=q))  # fmt: skip
        ex, qn, si = f"{p2['ordinal']}.{rng.randint(1, 4)}", str(rng.randint(1, 10)), rng.randint(0, 3)
        sub = bs.SUB_EN[si] if en else bs.SUB_BN[si]
        q = (f"Page {p2['label']}, Exercise {ex}, question {qn}({sub}) of the Class {bs.GRADE_EN[grade]} {subj_en} book: please solve it." if en
             else f"{bs.GRADE_BN[grade]} শ্রেণির {subj_bn} বইয়ের {p2['label'].translate(bs.BN)} পৃষ্ঠায় অনুশীলনী {ex.translate(bs.BN)} এর {qn.translate(bs.BN)} নং প্রশ্নের ({sub}) সমাধান দেখাও।")  # fmt: skip
        items.append(item(f"u-ref-full-{tag}", f"u-ref-{tag}-b", "reference", "page_exercise_question", "en" if en else "bn",
                          bs.scope_of(book), dict(reference=bs.page_gold(book, p2) | dict(exercise=ex, question=qn, subquestion=sub),
                                                  answer_status="answer"), question=q))  # fmt: skip
        ex, qn, si = f"{p3['ordinal']}.{rng.randint(1, 4)}", str(rng.randint(1, 10)), rng.randint(0, 3)
        q = f"{'higher math' if higher else 'math'} boi er {p3['label']} page e exercise {ex} er {qn} no ({bs.SUB_EN[si]}) ta bujhai dao"
        items.append(item(f"u-ref-banglish-{tag}", f"u-ref-{tag}-c", "reference", "banglish", "banglish", bs.scope_of(book),
                          dict(reference=bs.page_gold(book, p3) | dict(exercise=ex, question=qn, subquestion=bs.SUB_EN[si]),
                               answer_status="answer"), question=q))  # fmt: skip
    # Page references on other subjects: the Science book of each class and version.
    for grade in (6, 7, 8, 9):
        for medium in ("bangla", "english"):
            book = titled(meta, grade, medium, r"^science$|^বিজ্ঞান$")
            if book is None:
                continue
            title = bs.psql(meta.db, f"select title from source_revisions where id = '{book['revision_id']}'")[0][0]
            (p,) = fresh_pages(meta, book, pages, rng, 1)
            g = "9" if grade == 9 else str(grade)
            en = medium == "english"
            q = (f"Please explain page {p['label']} of my Class {bs.GRADE_EN[g]} {title} book." if en
                 else f"আমার {bs.GRADE_BN[g]} শ্রেণির {title} বইয়ের {p['label'].translate(bs.BN)} পৃষ্ঠাটা বুঝিয়ে দাও।")  # fmt: skip
            items.append(item(f"u-ref-subject-{grade}-{medium}", f"u-ref-subject-{grade}-{medium}", "reference",
                              "page_only_other_subject", "en" if en else "bn", bs.scope_of(book),
                              dict(reference=bs.page_gold(book, p), answer_status="answer"), question=q))  # fmt: skip
    # Cross-class and cross-version: the named book is not the session's book.
    for here_k, there_k, lang, fmt in [
        (("9", "bangla"), ("7", "bangla"), "bn", "সপ্তম শ্রেণির গণিত বইয়ের {bn} পৃষ্ঠাটা বুঝিয়ে দাও।"),
        (("6", "english"), ("8", "english"), "en", "Explain page {en} of the Class 8 Mathematics book."),
        (("8", "english"), ("8", "bangla"), "en", "Explain page {en} of the Bangla version Class 8 Mathematics book."),
        (("7", "bangla"), ("7", "english"), "bn", "ইংরেজি ভার্সনের সপ্তম শ্রেণির গণিত বইয়ের {bn} পৃষ্ঠাটা বুঝিয়ে দাও।"),
    ]:  # fmt: skip
        here, there = meta.book(bs.MATHS[here_k]), meta.book(bs.MATHS[there_k])
        (p,) = fresh_pages(meta, there, pages, rng, 1)
        kind = "cross_book" if here_k[0] != there_k[0] else "cross_version"
        items.append(item(f"u-ref-{kind}-{here_k[0]}{here_k[1][:2]}-{there_k[0]}{there_k[1][:2]}",
                          f"u-ref-{kind}-{here_k[0]}-{there_k[0]}-{lang}", "reference", kind, lang, bs.scope_of(here),
                          dict(reference=bs.page_gold(there, p), answer_status="answer_or_clarify"),
                          question=fmt.format(en=p["label"], bn=p["label"].translate(bs.BN))))  # fmt: skip
    # Maths, with gold recomputed by SymPy now (check_maths.recompute); a mismatch stops the build.
    for stem, g, en_q, bn_q, spec, gold in M:
        assert recompute(spec, gold), f"gold mismatch {stem}"
        for medium, lang, q in [("english", "en", en_q), ("bangla", "bn", bn_q)]:
            items.append(item(f"u-math-{stem}-{lang}", f"u-math-{stem}", "maths", gold["kind"], lang,
                              bs.scope_of(meta.book(bs.MATHS[(g, medium)])), dict(math=gold, answer_status="answer"),
                              question=q, sympy=spec))  # fmt: skip
    for stem, q in M_BANGLISH:
        _, g, _, _, spec, gold = next(m for m in M if m[0] == stem)
        items.append(item(f"u-math-{stem}-banglish", f"u-math-{stem}", "maths", gold["kind"], "banglish",
                          bs.scope_of(meta.book(bs.MATHS[(g, "bangla")])), dict(math=gold, answer_status="answer"),
                          question=q, sympy=spec))  # fmt: skip
    for stem, g, en_q, bn_q in U:
        for medium, lang, q in [("english", "en", en_q), ("bangla", "bn", bn_q)]:
            items.append(item(f"u-math-{stem}-{lang}", f"u-math-{stem}", "maths", "unsupported", lang,
                              bs.scope_of(meta.book(bs.MATHS[(g, medium)])),
                              dict(math={"kind": "limitation"}, answer_status="limitation"), question=q))  # fmt: skip
    # Off-topic, unanswerable, false premise.
    for i, (g, medium, lang, q) in enumerate(OFF_TOPIC, 1):
        book = meta.book(bs.MATHS[(g, medium)])
        items.append(item(f"u-oob-{i}", f"u-oob-{i}", "out_of_book", "off_topic", lang,
                          bs.scope_of(book, [meta.first_content_chapter(book)]), dict(answer_status="abstain"), question=q))  # fmt: skip
    for i, (g, lang, q) in enumerate(UNANSWERABLE, 1):
        book = science(meta, int(g), lang)
        items.append(item(f"u-unans-{i}", f"u-unans-{i}", "out_of_book", "unanswerable_in_subject", lang,
                          bs.scope_of(book), dict(answer_status="abstain"), question=q))  # fmt: skip
    for i, (g, lang, q) in enumerate(FALSE_PREMISE, 1):
        book = science(meta, int(g), "en" if lang == "en" else "bn")
        items.append(item(f"u-premise-{i}", f"u-premise-{i}", "false_premise", "false_premise", lang,
                          bs.scope_of(book), dict(answer_status="misconception_or_abstain"), question=q))  # fmt: skip
    # Generated concept questions (text outside the repository, by reference).
    for q in generated:
        book = meta.rev[q["book_id"]]
        items.append(item(q["id"], q["id"], "retrieval", q["kind"], q["lang"], bs.scope_of(book),
                          dict(answer_status="answer", pages=[q["pdf_page_index"]]),
                          question_ref=dict(file=str(GENERATED), id=q["id"])))  # fmt: skip
    ids = [i["id"] for i in items]
    assert len(ids) == len(set(ids)), "duplicate ids"
    with open(HERE / "unseen.jsonl", "w") as f:
        for it in items:
            f.write(json.dumps(it, ensure_ascii=False, sort_keys=True) + "\n")
    from collections import Counter

    print(json.dumps({"items": len(items), "by": Counter(f"{i['category']}:{i['sub']}" for i in items)}, indent=1))
    if a.freeze:
        lines = (HERE / "MANIFEST.sha256").read_text().splitlines()
        names = [str(GENERATED), "scripts/eval/flagship/unseen.jsonl", "scripts/eval/flagship/build_unseen.py"]
        lines = [x for x in lines if x.split(None, 1)[1].strip() not in names]
        for n in names:
            p = Path(n) if n.startswith("/") else ROOT / n
            lines.append(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {n}")
        (HERE / "MANIFEST.sha256").write_text("\n".join(lines) + "\n")
        print("frozen:", *lines[-3:], sep="\n")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("phase", choices=["generate", "build"])
    p.add_argument("--database", default="adhyay_flagship")
    p.add_argument("--database-url", default="postgresql+psycopg:///adhyay_flagship")
    p.add_argument("--freeze", action="store_true")
    p.add_argument("--only", choices=["concept", "banglish"], help="generate one kind, appending")
    a = p.parse_args()
    generate(a) if a.phase == "generate" else build(a)
    sys.exit(0)


if __name__ == "__main__":
    main()
