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
    ap.add_argument("--owner-confirm", action="store_true",
                    help="only the owner case and its Bangla variants, then the confirm step")  # fmt: skip
    args = ap.parse_args()
    db = create_engine(f"postgresql+psycopg:///{args.database}").connect()
    db.execute(text("SET TRANSACTION READ ONLY"))
    email = f"flb-{uuid.uuid4().hex[:8]}@example.test"
    token = httpx.post(
        EMULATOR, json={"email": email, "password": "flagship-b-1", "returnSecureToken": True}
    ).json()["idToken"]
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
    if args.owner_confirm:
        return owner_confirm(api, db, key)
    for b in chosen:
        grade = int(b.grade_id.removeprefix("grade-"))
        listing = api.get(
            "/v1/nctb/official-books", params={"grade": grade, "medium": b.medium}
        ).json()
        sha = next(
            i["source_sha256"] for i in listing["data"]["items"] if i["book_id"] == b.book_id
        )
        added = api.post(
            "/v1/library", json={"book_id": b.book_id, "source_sha256": sha}, headers=key()
        )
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
            (
                "other_class",
                "explain",
                "class 10 page 5 1(a)" if grade != 9 else "class 6 page 5 1(a)",
            ),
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
            final = [json.loads(x[6:]) for x in ev.splitlines() if x.startswith("data: ")][-1][
                "data"
            ]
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

    def turn(name, scope, mode, question, language):
        s = api.post("/v1/tutor/sessions", json={"scope": scope, "mode": mode}, headers=key())
        if s.status_code != 201:
            print(json.dumps({"case": name, "session": s.status_code}))
            return
        t0 = time.perf_counter()
        r = api.post(f"/v1/tutor/sessions/{s.json()['data']['id']}/turns",
                     json={"question": question, "language": language}, headers=key())  # fmt: skip
        ms = round((time.perf_counter() - t0) * 1000)
        if r.status_code != 202:
            print(json.dumps({"case": name, "turn": r.status_code, "ms": ms}))
            return
        ev = api.get(r.json()["data"]["events_path"]).text
        final = [json.loads(x[6:]) for x in ev.splitlines() if x.startswith("data: ")][-1]["data"]
        ref = final.get("reference") or {}
        math = final.get("math") or {}
        print(json.dumps({
            "case": name, "mode": mode, "lang": language, "ms": ms,
            "answer_status": final["answer_status"], "verification": final.get("verification"),
            "reference": {k: ref.get(k) for k in ("status", "book_id", "page_id", "printed_page",
                                                  "pdf_page_index", "chapter_id", "question",
                                                  "subquestion")} | {"candidates": len(ref.get("candidates", []))}
            if ref else None,
            "math": {"check_passed": math["check"]["passed"], "method": math["check"]["method"],
                     "has_concept": bool(math["concept"]), "has_formula": bool(math["formula"]),
                     "steps": len(math["steps"]), "has_final": bool(math["final_answer"])} if math else None,
            "study_items": len((final.get("study") or {}).get("items", [])),
            "citations": len(final["citations"]),
            "citation_pages": sorted({c["printed_page_label"] for c in final["citations"]}),
            "limitations": len(final["limitations"]),
        }, ensure_ascii=False))  # fmt: skip

    def scope_of(revision_id, **extra):
        b = db.execute(text("select book_id, edition_id, grade_id, medium from source_revisions where id = :r"),
                       {"r": revision_id}).one()  # fmt: skip
        grade = int(b.grade_id.removeprefix("grade-"))
        listing = api.get(
            "/v1/nctb/official-books", params={"grade": grade, "medium": b.medium}
        ).json()
        sha = next(
            i["source_sha256"] for i in listing["data"]["items"] if i["book_id"] == b.book_id
        )
        api.post("/v1/library", json={"book_id": b.book_id, "source_sha256": sha}, headers=key())
        return dict(grade=grade, medium=b.medium, track="general_secondary", edition_id=b.edition_id,
                    book_id=b.book_id, revision_id=revision_id, **extra)  # fmt: skip

    # A second learner: the per-learner turn rate limit (30 a minute) stays in force.
    email = f"flb-{uuid.uuid4().hex[:8]}@example.test"
    token = httpx.post(
        EMULATOR, json={"email": email, "password": "flagship-b-1", "returnSecureToken": True}
    ).json()["idToken"]
    api = httpx.Client(base_url=args.api, headers={"Authorization": f"Bearer {token}"}, timeout=60)
    en9 = scope_of("nctb-2026-xRY6S1rHN20EoMR-d0b7aebc13ae")
    bn9 = scope_of("nctb-2026-HwrCrAtDhb9K484-6131d29fe293")
    bn7 = scope_of("nctb-2026-oMoHb1etKy5MuwX-8a4de8c4fdfb")
    for mode in ("step_by_step", "explain"):
        turn(
            "owner_c9_en_p19_1a",
            en9,
            mode,
            "Class 9 Mathematics, English Version, page 19, question 1(a)",
            "en",
        )
    turn(
        "owner_c9_en_p19_1a_bangla_question",
        en9,
        "step_by_step",
        "নবম শ্রেণির গণিত ইংলিশ ভার্সন পৃষ্ঠা ১৯ প্রশ্ন ১(a) সমাধান কর",
        "bn",
    )
    turn(
        "c9_bn_p19_1ka_english_question",
        bn9,
        "step_by_step",
        "class 9 math bangla version page 19 question 1(ক)",
        "en",
    )
    turn("c9_bn_p19_1ka_bangla_question", bn9, "step_by_step", "পৃষ্ঠা ১৯ এর ১(ক) সমাধান কর", "bn")
    turn("ambiguous_page_c9_en", en9, "explain", "page 9 question 1(a)", "en")
    turn("ambiguous_page_c7_bn", bn7, "explain", "পৃষ্ঠা ১ এর ১(ক)", "bn")
    turn("wrong_version", en9, "explain", "class 9 math bangla version page 19 1(a)", "en")
    turn("unavailable_page", en9, "explain", "page 900 question 1(a)", "en")
    turn("book_wide_topic", en9, "explain", "What is a set?", "en")
    turn("retrieval_failure", en9, "explain", "Explain the life cycle of a star.", "en")
    turn("book_wide_topic_bn", bn9, "explain", "সেট কাকে বলে?", "bn")
    # The coordinator's baseline case: class 8 Bangla maths, scoped to printed page 19.
    rid = "nctb-2026-h4caIbfzbyxWmNc-8e299d4afe4d"
    turn(
        "baseline_p19_1ka",
        scope_of(rid, chapter_ids=[f"{rid}-ch2"], page_id=f"{rid}-p23"),
        "step_by_step",
        "অনুশীলনী ১(ক) সমাধান কর",
        "bn",
    )


def owner_confirm(api, db, key) -> None:
    """The owner's case end to end: the provisional reading of the scanned page, then the
    learner's confirming follow-up. Structural fields only: never the expression or text."""

    def shape(final, ms):
        t = final.get("transcription") or {}
        ref = final.get("reference") or {}
        math = final.get("math") or {}
        return {
            "ms": ms, "answer_status": final["answer_status"], "verification": final.get("verification"),
            "reference": {k: ref.get(k) for k in ("status", "page_id", "printed_page", "pdf_page_index",
                                                  "question", "subquestion")},
            "transcription": {
                "status": t.get("status"), "read_method": t.get("read_method"), "models": t.get("models"),
                "read_ms": t.get("read_ms"), "has_expression": bool(t.get("math_expression")),
                "problem_text_chars": len(t.get("problem_text") or ""),
                "checks_passed": sum(c["passed"] for c in t.get("checks", [])), "checks": len(t.get("checks", [])),
                "checks_failed": [c["name"] for c in t.get("checks", []) if not c["passed"]],
            } if t else None,
            "math": {"check_passed": math["check"]["passed"], "steps": len(math["steps"]),
                     "has_final": bool(math["final_answer"]), "has_concept": bool(math["concept"])} if math else None,
            "citations": len(final["citations"]),
        }  # fmt: skip

    def ask(session, question, language, follow_up_to=None):
        body = {"question": question, "language": language}
        if follow_up_to:
            body["follow_up_to"] = follow_up_to
        t0 = time.perf_counter()
        r = api.post(f"/v1/tutor/sessions/{session}/turns", json=body, headers=key())
        if r.status_code != 202:
            return None, {"turn": r.status_code}
        ev = api.get(r.json()["data"]["events_path"]).text
        events = [json.loads(x[6:]) for x in ev.splitlines() if x.startswith("data: ")]
        ms = round((time.perf_counter() - t0) * 1000)
        last = events[-1]
        if last.get("event") != "complete" and "answer_status" not in last.get("data", {}):
            return None, {
                "ms": ms,
                "event": last.get("event"),
                "code": (last.get("data") or {}).get("code"),
            }
        return r.json()["data"].get("turn_id") or r.json()["data"].get("id"), shape(
            last["data"], ms
        )

    def scope_of(revision_id):
        b = db.execute(text("select book_id, edition_id, grade_id, medium from source_revisions where id = :r"),
                       {"r": revision_id}).one()  # fmt: skip
        grade = int(b.grade_id.removeprefix("grade-"))
        listing = api.get(
            "/v1/nctb/official-books", params={"grade": grade, "medium": b.medium}
        ).json()
        sha = next(
            i["source_sha256"] for i in listing["data"]["items"] if i["book_id"] == b.book_id
        )
        api.post("/v1/library", json={"book_id": b.book_id, "source_sha256": sha}, headers=key())
        return dict(grade=grade, medium=b.medium, track="general_secondary", edition_id=b.edition_id,
                    book_id=b.book_id, revision_id=revision_id)  # fmt: skip

    en9 = scope_of("nctb-2026-xRY6S1rHN20EoMR-d0b7aebc13ae")
    bn9 = scope_of("nctb-2026-HwrCrAtDhb9K484-6131d29fe293")
    cases = [
        ("owner_c9_en_p19_1a", en9, "Class 9 Mathematics, English Version, page 19, question 1(a)", "en", "yes"),
        ("owner_c9_en_p19_1a_bangla_question", en9, "নবম শ্রেণির গণিত ইংলিশ ভার্সন পৃষ্ঠা ১৯ প্রশ্ন ১(a) সমাধান কর", "bn", "হ্যাঁ"),
        ("c9_bn_p19_1ka_bangla_question", bn9, "পৃষ্ঠা ১৯ এর ১(ক) সমাধান কর", "bn", "হ্যাঁ"),
    ]  # fmt: skip
    for name, scope, question, language, yes in cases:
        s = api.post(
            "/v1/tutor/sessions", json={"scope": scope, "mode": "step_by_step"}, headers=key()
        )
        tid, first = ask(s.json()["data"]["id"], question, language)
        print(json.dumps({"case": name, "step": "read"} | first, ensure_ascii=False))
        t = first.get("transcription") or {}
        if tid and t.get("status") in ("provisional", "failed") and t.get("has_expression"):
            _, second = ask(s.json()["data"]["id"], yes, language, follow_up_to=tid)
            print(json.dumps({"case": name, "step": "confirm"} | second, ensure_ascii=False))
        elif tid and t.get("status") == "failed":
            # Nothing was read: the learner types the problem. A self-made expression exercises
            # the correction path on the real page reference (it is not the page's problem).
            _, second = ask(s.json()["data"]["id"], "x + 2 = 5", language, follow_up_to=tid)
            print(
                json.dumps(
                    {"case": name, "step": "learner_typed_synthetic"} | second, ensure_ascii=False
                )
            )


if __name__ == "__main__":
    main()
