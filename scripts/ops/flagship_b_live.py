"""Live check of the flagship reasoning flows against a dev API (default :8304). Signs up a
throwaway emulator learner, adds books to their library, asks page/exercise, maths, intent
and book-wide questions, and prints ONLY structural fields (status, indicators, reference
ids/labels, check result, citation counts/pages, timings). Exercise items are picked locally
from the page text; the text itself is never printed.

    PGHOST=... PGPORT=... python -m scripts.ops.flagship_b_live --api http://127.0.0.1:8304
"""

import argparse
import json
import re
import time
import uuid

import httpx
from sqlalchemy import create_engine, text

from services.api.exercise import ANY_QUESTION, ANY_SUB, headers, maths_problem
from services.api.reference import BN_DIGITS

EMULATOR = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-key"
EN_TO_BN = str.maketrans("0123456789", "০১২৩৪৫৬৭৮৯")


def pick(db, revision_id: str):
    """(printed label, question, sub) of the first exercise subquestion the engine parses."""
    rows = db.execute(text(
        "select printed_page_label, original_text from source_pages where revision_id = :r "
        "and printed_page_label <> '' order by pdf_page_index"), {"r": revision_id}).all()  # fmt: skip
    for label, page in rows:
        marks = headers(page)
        if not marks:
            continue
        body = page.translate(BN_DIGITS)
        subs = list(ANY_SUB.finditer(body, marks[0][0]))
        for i, m in enumerate(subs):
            qs = [q for q in ANY_QUESTION.finditer(body, marks[0][0], m.start())]
            if not qs:
                continue
            number = re.search(r"\d+", qs[-1].group(0)).group(0)
            end = subs[i + 1].start() if i + 1 < len(subs) else len(body)
            if maths_problem(body[m.start() : end]) is not None:
                letter = re.search(r"[(\[]?\s*([^\s()\[\]]+)\s*[)\]]", m.group(0)).group(1)
                return label, number, letter
    return None


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--api", default="http://127.0.0.1:8304")
    ap.add_argument("--database", default="adhyay_flagship")
    args = ap.parse_args()
    db = create_engine(f"postgresql+psycopg:///{args.database}").connect()
    db.execute(text("SET TRANSACTION READ ONLY"))
    email = f"flb-{uuid.uuid4().hex[:8]}@example.test"
    token = httpx.post(EMULATOR, json={"email": email, "password": "flagship-b-1", "returnSecureToken": True}).json()["idToken"]
    api = httpx.Client(base_url=args.api, headers={"Authorization": f"Bearer {token}"}, timeout=60)

    def key():
        return {"Idempotency-Key": uuid.uuid4().hex}

    books = db.execute(text(
        "select id, book_id, edition_id, grade_id, medium, subject_title from source_revisions "
        "where subject_title in ('গণিত', 'Mathematics', 'বিজ্ঞান', 'Science') and grade_id in "
        "('grade-6','grade-7','grade-8','grade-9') order by grade_id, medium, subject_title"
    )).all()  # fmt: skip
    chosen = [b for b in books if (b.grade_id, b.medium, b.subject_title) in {
        ("grade-6", "bangla", "গণিত"), ("grade-7", "english", "Mathematics"),
        ("grade-8", "bangla", "গণিত"), ("grade-9", "english", "Mathematics"),
        ("grade-8", "english", "Science")}]  # fmt: skip
    for b in chosen:
        grade = int(b.grade_id.removeprefix("grade-"))
        listing = api.get("/v1/nctb/official-books", params={"grade": grade, "medium": b.medium}).json()
        sha = next(i["source_sha256"] for i in listing["data"]["items"] if i["book_id"] == b.book_id)
        added = api.post("/v1/library", json={"book_id": b.book_id, "source_sha256": sha}, headers=key())
        bn = b.medium == "bangla"
        scope = dict(grade=grade, medium=b.medium, track="general_secondary", edition_id=b.edition_id,
                     book_id=b.book_id, revision_id=b.id)  # fmt: skip
        maths = b.subject_title in ("গণিত", "Mathematics")
        item = pick(db, b.id) if maths else None
        questions = []
        if item:
            label, q, sub = item
            questions.append(("exercise", "step_by_step",
                              f"পৃষ্ঠা {label.translate(EN_TO_BN)} এর {q.translate(EN_TO_BN)}({sub}) সমাধান কর"
                              if bn else f"page {label} question {q}({sub}) solve"))  # fmt: skip
        questions += [
            ("typed", "explain", "সমাধান কর: 2x + 3 = 11" if bn else "solve 2x + 3 = 11"),
            ("missing_page", "explain", "page 9999 1(a)"),
            ("no_page", "explain", "প্রশ্ন ২(ক)" if bn else "question 2(a)"),
            ("other_class", "explain", "class 10 page 5 1(a)" if grade != 9 else "class 6 page 5 1(a)"),
            ("practice", "explain", "আরও প্রশ্ন দাও" if bn else "give me similar questions"),
        ]
        print(json.dumps({"book": b.book_id, "revision": b.id, "grade": grade, "medium": b.medium,
                          "maths": maths, "library_add": added.status_code,
                          "picked": [item[0], item[1], "sub"] if item else None}))  # fmt: skip
        for name, mode, question in questions:
            s = api.post("/v1/tutor/sessions", json={"scope": scope, "mode": mode}, headers=key())
            if s.status_code != 201:
                print(json.dumps({"case": name, "session": s.status_code}))
                continue
            t0 = time.perf_counter()
            r = api.post(f"/v1/tutor/sessions/{s.json()['data']['id']}/turns",
                         json={"question": question, "language": "bn" if bn else "en"}, headers=key())  # fmt: skip
            ms = round((time.perf_counter() - t0) * 1000)
            if r.status_code != 202:
                print(json.dumps({"case": name, "turn": r.status_code, "ms": ms}))
                continue
            ev = api.get(r.json()["data"]["events_path"]).text
            final = [json.loads(x[6:]) for x in ev.splitlines() if x.startswith("data: ")][-1]["data"]
            ref = final.get("reference") or {}
            print(json.dumps({
                "case": name, "ms": ms, "answer_status": final["answer_status"],
                "verification": final.get("verification"),
                "reference": {k: ref.get(k) for k in ("status", "page_id", "printed_page", "pdf_page_index",
                                                      "chapter_id", "question", "subquestion")} | {
                    "candidates": len(ref.get("candidates", []))} if ref else None,
                "math_check_passed": (final.get("math") or {}).get("check", {}).get("passed"),
                "math_concept_present": bool((final.get("math") or {}).get("concept")),
                "citations": len(final["citations"]),
                "citation_pages": sorted({c["printed_page_label"] for c in final["citations"]}),
                "action": final.get("action"), "study_mode": (final.get("study") or {}).get("mode"),
            }, ensure_ascii=False))  # fmt: skip
    # The coordinator's baseline case: class 8 Bangla maths, scoped to printed page 19.
    b = next(b for b in chosen if b.id == "nctb-2026-h4caIbfzbyxWmNc-8e299d4afe4d")
    scope = dict(grade=8, medium="bangla", track="general_secondary", edition_id=b.edition_id,
                 book_id=b.book_id, revision_id=b.id, chapter_ids=[f"{b.id}-ch2"], page_id=f"{b.id}-p23")  # fmt: skip
    s = api.post("/v1/tutor/sessions", json={"scope": scope, "mode": "step_by_step"}, headers=key())
    t0 = time.perf_counter()
    r = api.post(f"/v1/tutor/sessions/{s.json()['data']['id']}/turns",
                 json={"question": "অনুশীলনী ১(ক) সমাধান কর", "language": "bn"}, headers=key())  # fmt: skip
    ms = round((time.perf_counter() - t0) * 1000)
    ev = api.get(r.json()["data"]["events_path"]).text if r.status_code == 202 else ""
    final = [json.loads(x[6:]) for x in ev.splitlines() if x.startswith("data: ")][-1]["data"] if ev else {}
    ref = final.get("reference") or {}
    print(json.dumps({"case": "baseline_p19_1ka", "turn": r.status_code, "ms": ms,
                      "answer_status": final.get("answer_status"), "verification": final.get("verification"),
                      "reference_status": ref.get("status"), "printed_page": ref.get("printed_page"),
                      "pdf_page_index": ref.get("pdf_page_index"),
                      "math_check_passed": (final.get("math") or {}).get("check", {}).get("passed"),
                      "citations": len(final.get("citations", []))}))  # fmt: skip


if __name__ == "__main__":
    main()
