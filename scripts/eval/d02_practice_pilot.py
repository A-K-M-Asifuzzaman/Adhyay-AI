"""D-02: the NCTB practice pilot over real HTTP, graded against the reviewed answer keys.

    python -m scripts.eval.d02_practice_pilot --api http://127.0.0.1:8305 \
        --database adhyay_d01_combined_test --bank CANDIDATES.json --review REVIEW.json --out FILE

The bank and review files hold the pilot's textbook-derived questions and are kept outside the
repository. Two emulator learners. Checks chapter filtering, that nothing reveals an answer
before submission, server grading (correct, wrong, blank, an accepted alternative spelling),
results with rationale and verified evidence, duplicate-submission protection, progress,
isolation between learners, and that removing the book from the library withdraws it all.
"""

import argparse
import asyncio
import json
import uuid

from scripts.eval.i01a_live_api import BOOKS, Learner, _data

LEAK_KEYS = {"correct_option_id", "accepted", "answer", "rationale", "expected", "correct"}


def leaks(obj) -> set:
    found = set()
    if isinstance(obj, dict):
        found |= LEAK_KEYS & obj.keys()
        for v in obj.values():
            found |= leaks(v)
    elif isinstance(obj, list):
        for v in obj:
            found |= leaks(v)
    return found


async def run(a):
    results = []

    def check(name, ok, **detail):
        results.append({"check": name, "ok": bool(ok), **detail})
        print(("PASS " if ok else "FAIL ") + name, detail if not ok else "", flush=True)

    bank = {q["id"]: q for q in json.load(open(a.bank))}
    review = {r["id"]: r for r in json.load(open(a.review))}
    accepted = {i for i, r in review.items() if r["verdict"] == "accept"}

    A, B = Learner(a.api), Learner(a.api)
    try:
        grade, medium, sha12 = BOOKS["sci7en"]
        _, page = await A.call(
            "GET", "/v1/nctb/official-books", grade=grade, medium=medium, limit=50
        )
        book = next(
            i for i in (_data(page) or {}).get("items", [])
            if (i.get("source_sha256") or "").startswith(sha12)
        )  # fmt: skip
        revision = "nctb-2026-pU1i5pWcuC3Vig9-98a19652ab9b"
        chapter = f"{revision}-ch14"
        scope = {"grade": 7, "medium": "english", "track": "general_secondary",
                 "edition_id": "nctb-2026", "book_id": book["book_id"],
                 "revision_id": revision, "chapter_ids": [chapter]}  # fmt: skip

        code, _ = await A.call("POST", "/v1/assessments", {"scope": scope, "item_count": 5})
        check("practice refused before the learner holds the book", code == 404, status=code)
        code, _ = await A.call(
            "POST",
            "/v1/library",
            {"book_id": book["book_id"], "source_sha256": book["source_sha256"]},
        )
        check("book added to the library", code == 200, status=code)

        code, body = await A.call(
            "POST", "/v1/assessments", {"scope": scope, "item_count": 20, "difficulty": "any"}
        )
        assessment = _data(body) or {}
        qs = assessment.get("questions", [])
        ids = {q["id"] for q in qs}
        expected_ch14 = {i for i in accepted if bank[i]["chapter_id"] == chapter}
        check("assessment holds exactly the accepted Chapter Fourteen questions",
              code == 201 and ids == expected_ch14, status=code, got=len(ids), want=len(expected_ch14))  # fmt: skip
        check("every question is labelled ai_generated",
              qs and all(q.get("provenance_status") == "ai_generated" for q in qs))  # fmt: skip
        check("no answer, key or rationale before submission", not leaks(assessment),
              leaked=sorted(leaks(assessment)))  # fmt: skip

        # Answer: first correctly (mcq), second wrongly (mcq), a fill-in with an alternative
        # accepted spelling, leave the rest blank.
        mcqs = [q for q in qs if q["kind"] == "mcq"]
        fills = [q for q in qs if q["kind"] == "fill_blank"]
        answers, expect_correct = [], set()

        def option_id(q, text):
            return next(o["id"] for o in q["options"] if o["text"] == text)

        right, wrong = mcqs[0], mcqs[1]
        src = bank[right["id"]]
        answers.append({"question_id": right["id"],
                        "option_id": option_id(right, src["options"][src["correct"]])})  # fmt: skip
        expect_correct.add(right["id"])
        src = bank[wrong["id"]]
        bad = next(t for k, t in enumerate(src["options"]) if k != src["correct"])
        answers.append({"question_id": wrong["id"], "option_id": option_id(wrong, bad)})
        if fills:
            alt = review[fills[0]["id"]]["accepted"][-1]  # the last listed spelling
            answers.append({"question_id": fills[0]["id"], "text": alt})
            expect_correct.add(fills[0]["id"])
        blank = len(qs) - len(answers)

        code, body = await A.call("POST", "/v1/attempts", {"assessment_id": assessment["id"]})
        attempt = _data(body) or {}
        check("attempt started", code == 201, status=code)
        key = "d02-submit-" + uuid.uuid4().hex[:16]
        code, first = await A.call(
            "POST", f"/v1/attempts/{attempt['id']}/submit", {"answers": answers}, key=key
        )
        check("submitted and graded", code == 200, status=code, body=str(first)[:200])
        code2, again = await A.call(
            "POST", f"/v1/attempts/{attempt['id']}/submit", {"answers": answers}, key=key
        )
        check(
            "a repeated submission replays the same grading",
            code2 == 200 and again == first,
            status=code2,
        )
        code3, _ = await A.call("POST", f"/v1/attempts/{attempt['id']}/submit", {"answers": []},
                                key="d02-other-" + uuid.uuid4().hex[:12])  # fmt: skip
        check("a different second submission is refused", code3 == 409, status=code3)

        code, body = await A.call("GET", f"/v1/attempts/{attempt['id']}/result")
        result = _data(body) or {}
        items = {i["question_id"]: i for i in result.get("items", [])}
        got_correct = {q for q, i in items.items() if i.get("correct")}
        check("server grading matches the reviewed keys (correct, wrong, alternative spelling)",
              got_correct == expect_correct, got=sorted(got_correct), want=sorted(expect_correct))  # fmt: skip
        check("score and blanks are counted", result.get("correct_count") == len(expect_correct)
              and result.get("total_count") == len(qs), correct=result.get("correct_count"), total=result.get("total_count"), blank=blank)  # fmt: skip
        check("every item has a rationale and verified textbook evidence",
              items and all(i.get("rationale") and i.get("citations")
                            and all(c.get("verification_status") == "verified_excerpt" for c in i["citations"])
                            for i in items.values()))  # fmt: skip
        cite = next(iter(items.values()))["citations"][0]
        pcode, src_page = await A.call("GET", f"/v1/catalog/pages/{cite['source_page_id']}")
        check("an evidence quote opens on its page",
              pcode == 200 and cite["quote"] in (_data(src_page) or {}).get("original_text", ""), status=pcode)  # fmt: skip

        code, body = await A.call("GET", "/v1/learning/progress")
        scores = (_data(body) or {}).get("recent_scores", [])
        check("progress records the NCTB practice score",
              any(s.get("id") == attempt["id"] for s in scores), scores=len(scores))  # fmt: skip

        # Learner B: none of A's practice, and no practice without the book.
        for path in (f"/v1/assessments/{assessment['id']}", f"/v1/attempts/{attempt['id']}",
                     f"/v1/attempts/{attempt['id']}/result"):  # fmt: skip
            code, _ = await B.call("GET", path)
            check(f"learner B gets 404 for {path.split('/')[2]}", code == 404, status=code)
        code, body = await B.call("GET", "/v1/learning/progress")
        check(
            "learner B's progress is empty",
            code == 200 and not (_data(body) or {}).get("recent_scores"),
        )
        code, _ = await B.call("POST", "/v1/assessments", {"scope": scope, "item_count": 5})
        check("learner B cannot practise a book not in B's library", code == 404, status=code)

        # Withdrawal: removing the book takes its practice away from A too.
        code, _ = await A.call("DELETE", f"/v1/library/{book['book_id']}")
        check("book removed from the library", code in (200, 204), status=code)
        for path in (f"/v1/assessments/{assessment['id']}", f"/v1/attempts/{attempt['id']}/result"):
            code, _ = await A.call("GET", path)
            check(
                f"after removal, {path.split('/')[2]} is withdrawn (404)", code == 404, status=code
            )
        code, _ = await A.call("POST", "/v1/assessments", {"scope": scope, "item_count": 5})
        check("after removal, new practice is refused", code == 404, status=code)
    finally:
        await A.aclose()
        await B.aclose()
    return results


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--api", default="http://127.0.0.1:8305")
    p.add_argument("--database", default="adhyay_d01_combined_test")
    p.add_argument("--bank", required=True)
    p.add_argument("--review", required=True)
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
