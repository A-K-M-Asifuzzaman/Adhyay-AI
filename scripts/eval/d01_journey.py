"""D-01: the demonstration student journey against one running API, over real HTTP.

    python -m scripts.eval.d01_journey --api http://127.0.0.1:8303 \
        --database adhyay_d01_combined_test --out FILE

One emulator learner. An NCTB textbook from the official catalogue is added to the library
and the AI Teacher answers from it with verified citations. Practice then runs on the
self-authored demonstration book: NCTB books have no practice questions yet, and none are
invented here. Submit, results and learning progress follow. Nothing is assumed about which
answer is correct: the server grades.
"""

import argparse
import asyncio
import json
import uuid

from scripts.eval.i01a_live_api import BOOKS, Learner, _data, chapter_of

DEMO = {
    "grade": 6,
    "medium": "english",
    "track": "general_secondary",
    "edition_id": "demo-original-2026",
    "book_id": "demo-water",
    "revision_id": "demo-water-r1",
    "chapter_ids": ["demo-r1-changes"],
}


async def run(a):
    results = []

    def check(name, ok, **detail):
        results.append({"check": name, "ok": bool(ok), **detail})
        print(("PASS " if ok else "FAIL ") + name, detail if not ok else "", flush=True)

    me = Learner(a.api)
    try:
        # 1. NCTB textbook from the official catalogue into the learner's library.
        grade, medium, sha12 = BOOKS["sci7en"]
        code, page = await me.call(
            "GET", "/v1/nctb/official-books", grade=grade, medium=medium, limit=50
        )
        items = (_data(page) or {}).get("items", [])
        book = next((i for i in items if (i.get("source_sha256") or "").startswith(sha12)), None)
        check("official NCTB Science (Class 7, English) is offered", book is not None, status=code)
        if book is None:
            return results
        code, _ = await me.call(
            "POST",
            "/v1/library",
            {"book_id": book["book_id"], "source_sha256": book["source_sha256"]},
        )
        check("added to the learner's library", code == 200, status=code)
        code, eds = await me.call("GET", "/v1/catalog/editions")
        ids = {e.get("id") for e in (_data(eds) or {}).get("items", [])} if code == 200 else set()
        check("editions now list both NCTB and the demonstration edition",
              {"nctb-2026", "demo-original-2026"} <= ids, status=code, editions=sorted(ids))  # fmt: skip

        # 2. Chapter, AI Teacher, evidence.
        revision, chapter = chapter_of(a.database, sha12, 175)
        scope = {"grade": int(grade), "medium": medium, "track": "general_secondary",
                 "edition_id": "nctb-2026", "book_id": book["book_id"],
                 "revision_id": revision, "chapter_ids": [chapter]}  # fmt: skip
        code, s = await me.call("POST", "/v1/tutor/sessions", {"scope": scope, "mode": "explain"})
        sid = (_data(s) or {}).get("id")
        check("tutor session on the chapter", code == 201 and bool(sid), status=code)
        code, t = await me.call(
            "POST", f"/v1/tutor/sessions/{sid}/turns",
            {"question": "What is global warming?", "language": "en"},
        )  # fmt: skip
        answer, events = await me.answer(_data(t))
        cites = (answer or {}).get("citations", [])
        check("AI Teacher answers with verified textbook citations",
              code == 202 and bool(cites)
              and all(c.get("verification_status") == "verified_excerpt" for c in cites),
              status=code, events=events)  # fmt: skip
        if cites:
            pcode, src = await me.call("GET", f"/v1/catalog/pages/{cites[0]['source_page_id']}")
            check("evidence opens its page and the quote is on it",
                  pcode == 200 and cites[0]["quote"] in (_data(src) or {}).get("original_text", ""),
                  status=pcode)  # fmt: skip
        ecode, ebody = await me.call(
            "POST", "/v1/learning/events",
            {"id": "d01-" + uuid.uuid4().hex[:20], "kind": "chapter_opened",
             "book_id": book["book_id"], "revision_id": revision, "chapter_id": chapter},
        )  # fmt: skip
        check("reading is recorded as a learning event", ecode in (200, 201), status=ecode,
              body=str(ebody)[:160])  # fmt: skip

        # 3. NCTB practice: the D-02 pilot chapters have AI-generated questions checked against
        # the page, labelled as such; any other chapter has none (404), and none are invented.
        code, body = await me.call("POST", "/v1/assessments", {"scope": scope, "item_count": 3})
        nctb_qs = (_data(body) or {}).get("questions", [])
        check("NCTB chapter practice is the labelled pilot, or none at all",
              (code == 201 and nctb_qs
               and all(q.get("provenance_status") == "ai_generated" for q in nctb_qs))
              or code == 404, status=code, body=str(body)[:160])  # fmt: skip
        other = {**scope, "chapter_ids": [chapter.rsplit("-ch", 1)[0] + "-ch1"]}
        code, _ = await me.call("POST", "/v1/assessments", {"scope": other, "item_count": 3})
        check(
            "a chapter outside the pilot has no practice questions (404)", code == 404, status=code
        )

        # 4. Practice, submit, results on the demonstration book.
        code, body = await me.call("POST", "/v1/assessments", {"scope": DEMO, "item_count": 3})
        assessment = _data(body) or {}
        questions = assessment.get("questions", [])
        check("demonstration practice set is created", code == 201 and bool(questions),
              status=code, body=str(body)[:200])  # fmt: skip
        if not questions:
            return results
        code, body = await me.call("POST", "/v1/attempts", {"assessment_id": assessment["id"]})
        attempt = _data(body) or {}
        check("attempt started", code == 201 and attempt.get("state") == "in_progress", status=code)
        first = questions[0]
        answers = (
            [{"question_id": first["id"], "option_id": first["options"][0]["id"]}]
            if first.get("options") else []
        )  # fmt: skip
        code, body = await me.call(
            "POST", f"/v1/attempts/{attempt['id']}/submit", {"answers": answers}
        )
        check("answers submitted and graded by the server", code == 200, status=code,
              body=str(body)[:200])  # fmt: skip
        code, body = await me.call("GET", f"/v1/attempts/{attempt['id']}/result")
        result = _data(body) or {}
        items = result.get("items", [])
        check("result lists every question with the server's verdict and rationale",
              code == 200 and len(items) == len(questions)
              and all("correct" in i and i.get("rationale") for i in items),
              status=code, correct=result.get("correct"), total=result.get("total"))  # fmt: skip

        # 5. Learning progress reflects both the reading and the practice.
        code, body = await me.call("GET", "/v1/learning/progress")
        progress = _data(body) or {}
        check("progress shows the reading and the practice score",
              code == 200 and bool(progress.get("history")) and bool(progress.get("recent_scores")),
              status=code, history=len(progress.get("history", [])),
              scores=len(progress.get("recent_scores", [])))  # fmt: skip
        for path in ("/v1/learning/analytics", "/v1/learning/mastery"):
            code, _ = await me.call("GET", path)
            check(f"{path} answers", code == 200, status=code)
    finally:
        await me.aclose()
    return results


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--api", default="http://127.0.0.1:8303")
    p.add_argument("--database", default="adhyay_d01_combined_test")
    p.add_argument("--out", required=True)
    a = p.parse_args()
    results = asyncio.run(run(a))
    passed = sum(r["ok"] for r in results)
    print(f"{passed}/{len(results)}")
    with open(a.out, "w") as f:
        json.dump(results, f, indent=1)
    raise SystemExit(0 if results and passed == len(results) else 1)


if __name__ == "__main__":
    main()
