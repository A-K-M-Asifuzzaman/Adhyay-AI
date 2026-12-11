"""I-01A: live end-to-end verification of the integrated backend against the real NCTB library.

    python -m scripts.eval.i01a_live_api --api http://127.0.0.1:8301 --database adhyay_i01a_library_test \
        --out FILE

Real HTTP to a running API (R-03 code, demo activation, multilingual retrieval over the
verified Qdrant library collection, local models), real Firebase Auth Emulator tokens, two
learners. The API is the system under test; PostgreSQL is read only to find which chapter
holds a page (what a learner does by opening that chapter). Records pass/fail and facts only,
never textbook text. Not a Flutter UI test: the app's own client is exercised by
apps/mobile/test/live (ADHYAY_LIVE=true).
"""

import argparse
import asyncio
import json
import subprocess
import uuid

import httpx

AUTH = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=emulator-only"
# (grade, medium, sha12) of the books used, and the pages the questions are about.
BOOKS = {
    "sci7en": ("7", "english", "98a19652ab9b"),
    "chem9bn": ("9", "bangla", "77a46c425639"),
    "sci7bn": ("7", "bangla", "ba8e1f9ff436"),
    "hmath9en": ("9", "english", "c60df22d87fd"),
}


class Learner:
    def __init__(self, api: str):
        token = httpx.post(AUTH, json={"returnSecureToken": True}).json()["idToken"]
        self.http = httpx.AsyncClient(base_url=api, timeout=180,
                                      headers={"Authorization": f"Bearer {token}"})  # fmt: skip

    async def call(self, method, path, body=None, key=None, **params):
        headers = {"Idempotency-Key": key or "i01a-" + uuid.uuid4().hex[:20]}
        r = await self.http.request(method, path, json=body, params=params or None,
                                    headers=headers)  # fmt: skip
        return r.status_code, (r.json() if r.headers.get("content-type", "").startswith(
            "application/json") else r.text)  # fmt: skip

    async def answer(self, turn):
        r = await self.http.get(turn["events_path"])
        events = [json.loads(line[6:]) for line in r.text.splitlines() if line.startswith("data: ")]
        return events[-1]["data"], [e["event"] for e in events]


def chapter_of(database: str, sha12: str, page: int) -> tuple[str, str]:
    sql = (
        "select r.id, p.chapter_id from source_pages p join source_revisions r on r.id = "
        f"p.revision_id where r.source_sha256 like '{sha12}%' and p.pdf_page_index = {page}"
    )
    out = subprocess.run(["psql", "-X", "-At", "-d", database, "-c", sql],
                         capture_output=True, text=True, check=True).stdout.strip()  # fmt: skip
    revision, chapter = out.split("|")
    return revision, chapter


async def run(a):
    results, facts = [], {}

    def check(name, ok, **detail):
        results.append({"check": name, "ok": bool(ok), **detail})
        print(("PASS " if ok else "FAIL ") + name, detail if not ok else "", flush=True)

    A, B = Learner(a.api), Learner(a.api)
    _, cap = await A.call("GET", "/v1/capabilities")
    offered = [m["id"] for m in cap["data"]["tutor_modes"] if m["available"]]
    check("capabilities advertise 8 modes (explain + 7)", len(offered) == 8, offered=offered)

    # --- official catalogue and library
    held = {}
    for name, (grade, medium, sha12) in BOOKS.items():
        _, page = await A.call(
            "GET", "/v1/nctb/official-books", grade=grade, medium=medium, limit=50
        )
        book = next(
            i for i in page["data"]["items"] if (i.get("source_sha256") or "").startswith(sha12)
        )
        check(
            f"{name}: official listing offers add_to_library",
            book["availability"] == "add_to_library",
        )
        # The app downloads the official PDF from NCTB and hashes it on the device; here the
        # catalogue's own SHA-256 stands in for that hash (no download in this test).
        code, _ = await A.call("POST", "/v1/library", {"book_id": book["book_id"],
                                                       "source_sha256": book["source_sha256"]})  # fmt: skip
        _, again = await A.call(
            "GET", "/v1/nctb/official-books", grade=grade, medium=medium, limit=50
        )
        now = next(i for i in again["data"]["items"] if i["book_id"] == book["book_id"])
        check(
            f"{name}: added to library -> available",
            code == 200 and now["availability"] == "available",
        )
        held[name] = book
    _, other = await B.call("GET", "/v1/nctb/official-books", grade="7", medium="english", limit=50)
    sci_b = next(i for i in other["data"]["items"] if i["book_id"] == held["sci7en"]["book_id"])
    check(
        "learner B still sees add_to_library for A's book",
        sci_b["availability"] == "add_to_library",
    )
    wrong = await A.call("POST", "/v1/library", {"book_id": held["sci7en"]["book_id"],
                                                 "source_sha256": "0" * 64})  # fmt: skip
    check("a file with the wrong SHA-256 is refused", wrong[0] in (404, 409), status=wrong[0])

    async def session(learner, book, pages, mode="explain"):
        revision, chapters = None, []
        for p in pages:
            revision, ch = chapter_of(a.database, BOOKS[book][2], p)
            chapters.append(ch)
        grade, medium, _ = BOOKS[book]
        scope = {"grade": int(grade), "medium": medium, "track": "general_secondary",
                 "edition_id": "nctb-2026", "book_id": held[book]["book_id"],
                 "revision_id": revision, "chapter_ids": list(dict.fromkeys(chapters))}  # fmt: skip
        return await learner.call("POST", "/v1/tutor/sessions", {"scope": scope, "mode": mode})

    async def ask(learner, sid, question, lang, **extra):
        code, body = await learner.call("POST", f"/v1/tutor/sessions/{sid}/turns",
                                        {"question": question, "language": lang, **extra})  # fmt: skip
        if code != 202:
            return code, None, None, None
        answer, events = await learner.answer(body["data"])
        return code, body["data"], answer, events

    def pages(answer):
        return [c["pdf_page_index"] for c in answer["citations"]]

    # --- English: explain, citation, follow-up, multi-part
    code, s = await session(A, "sci7en", [175, 8])
    check("create session (English book, 2 chapters)", code == 201, status=code)
    sid = s["data"]["id"]
    code, t1, ans, events = await ask(A, sid, "What is global warming?", "en")
    check("EN explain answers from page 175 with verified citations",
          code == 202 and 175 in pages(ans)
          and all(c["verification_status"] == "verified_excerpt" for c in ans["citations"]),
          cited=pages(ans) if ans else None)  # fmt: skip
    check("SSE stages and terminal event", events[:3] == ["start", "status", "status"]
          and events[-1] == "complete", events=events)  # fmt: skip
    cite = ans["citations"][0]
    pcode, page = await A.call("GET", f"/v1/catalog/pages/{cite['source_page_id']}")
    check("citation opens its page; the quote is on it", pcode == 200 and
          cite["quote"] in page["data"]["original_text"], status=pcode)  # fmt: skip
    code, t2, ans2, _ = await ask(A, sid, "Explain that more simply", "en", follow_up_to=t1["id"])
    check("follow-up 'more simply' -> explain_simply from the same page",
          t2["mode"] == "explain_simply" and pages(ans2) == pages(ans)[:len(pages(ans2))]
          and ans2["study"]["items"][0]["kind"] == "definition", mode=t2 and t2["mode"])  # fmt: skip
    code, t3, ans3, _ = await ask(
        A, sid, "What is global warming and which diseases of plants are caused by fungi?", "en"
    )
    check("EN multi-part question cites both parts' pages", set(pages(ans3)) >= {175, 8},
          cited=pages(ans3), status=ans3 and ans3["answer_status"])  # fmt: skip
    code, t4, ans4, _ = await ask(A, sid, "2x + 5 = 17", "en", mode="step_by_step")
    check("step-by-step maths uses the engine (x = 6)", ans4["study"]["items"][-1]["kind"] ==
          "math_answer" and "6" in ans4["study"]["items"][-1]["text"])  # fmt: skip

    # --- Bangla: definition, Test Me with a graded reply; Banglish
    code, s2 = await session(A, "chem9bn", [78])
    sid2 = s2["data"]["id"]
    code, b1, bans, _ = await ask(A, sid2, "অবস্থান্তর মৌল কাকে বলে?", "bn")
    check("BN definition answered from page 78", 78 in pages(bans), cited=pages(bans))
    code, b2, tq, _ = await ask(A, sid2, "অবস্থান্তর মৌল নিয়ে আমার পরীক্ষা নাও।", "bn", mode="test_me")
    q = tq and tq.get("study") and tq["study"]["items"][0]
    check("BN Test Me request (the R-03 failing phrase) asks a question",
          code == 202 and q and q["template"] == "question", status=code)  # fmt: skip
    if q:
        import re

        quote = next(c["quote"] for c in tq["citations"] if c["id"] == q["citation_ids"][0])
        blank = q["text"].split(": ", 1)[1]
        before, after = blank.split("____")
        expected = re.search(re.escape(before) + r"(.{1,60}?)" + re.escape(after), quote).group(1)
        _, b3, graded, _ = await ask(A, sid2, expected, "bn", mode="test_me", follow_up_to=b2["id"])
        check(
            "BN Test Me reply graded correct", graded["study"]["items"][0]["template"] == "correct"
        )
        _, _, wrong, _ = await ask(A, sid2, "সোডিয়াম", "bn", mode="test_me", follow_up_to=b2["id"])
        check("BN Test Me wrong reply graded incorrect",
              wrong["study"]["items"][0]["template"] == "incorrect")  # fmt: skip
    code, _, gl, _ = await ask(A, sid2, "obosthantor moul kake bole?", "bn")
    check("Banglish definition answered from page 78", gl and 78 in pages(gl),
          cited=gl and pages(gl), status=code)  # fmt: skip

    # --- Correct My Understanding (Bangla statement)
    code, s3 = await session(A, "sci7bn", [106])
    _, _, cu, _ = await ask(A, s3["data"]["id"], "আমার মনে হয় নিউট্রন ধনাত্মক আধানযুক্ত।", "bn",
                            mode="correct_understanding")  # fmt: skip
    check("BN Correct My Understanding disagrees with a false statement",
          cu and cu["study"]["items"][0]["template"] == "disagree")  # fmt: skip

    # --- Guide Me across three turns
    code, s4 = await session(A, "hmath9en", [332], mode="guide_me")
    sid4 = s4["data"]["id"]
    _, g1, h1, _ = await ask(A, sid4, "What is an impossible event?", "en")
    _, g2, h2, _ = await ask(A, sid4, "Can I have another hint?", "en", follow_up_to=g1["id"])
    _, g3, h3, _ = await ask(A, sid4, "Show me the answer", "en", follow_up_to=g2["id"])
    check("Guide Me: hints first, answer withheld",
          h1["study"]["reveal"] == "on_request" and h1["study"]["items"][-1]["kind"] == "hint")  # fmt: skip
    check("Guide Me: 'another hint' adds a hint, still withheld",
          len(h2["study"]["items"]) > len(h1["study"]["items"]) and h2["study"]["reveal"] == "on_request")  # fmt: skip
    check("Guide Me: 'show me the answer' reveals", h3["study"]["reveal"] == "immediate"
          and h3["study"]["items"][-1]["kind"] == "support")  # fmt: skip

    # --- conversation history, rename, feedback, delete
    _, hist = await A.call("GET", "/v1/tutor/sessions", limit=2)
    check("history lists A's conversations, newest first, paged",
          len(hist["data"]["items"]) == 2 and hist["data"]["next_cursor"] == "2")  # fmt: skip
    _, detail = await A.call("GET", f"/v1/tutor/sessions/{sid}")
    check("open a conversation restores its scope", detail["data"]["scope"]["book_id"] ==
          held["sci7en"]["book_id"] and detail["data"]["turn_count"] == 4)  # fmt: skip
    _, turns = await A.call("GET", f"/v1/tutor/sessions/{sid}/turns")
    items = turns["data"]["items"]
    check("turns restore questions, modes and re-verified answers",
          [t["mode"] for t in items] == ["explain", "explain_simply", "explain", "step_by_step"]
          and items[0]["question"] == "What is global warming?"
          and items[0]["answer"]["citations"][0]["verification_status"] == "verified_excerpt")  # fmt: skip
    code, ren = await A.call("PATCH", f"/v1/tutor/sessions/{sid}", {"title": "Climate revision"})
    check("rename", code == 200 and ren["data"]["title"] == "Climate revision")
    code, fb = await A.call("POST", "/v1/feedback", {"turn_id": t1["id"], "rating": "helpful"})
    code2, fb2 = await A.call("POST", "/v1/feedback", {"turn_id": t1["id"], "rating": "too_simple",
                                                       "comment": "I knew this."})  # fmt: skip
    check("feedback upsert keeps one rating per answer",
          code == 201 and fb2["data"]["id"] == fb["data"]["id"] and fb2["data"]["rating"] == "too_simple")  # fmt: skip

    # --- isolation (learner B)
    _, bh = await B.call("GET", "/v1/tutor/sessions")
    check("B's history is empty", bh["data"]["items"] == [])
    iso = [
        (await B.call("GET", f"/v1/tutor/sessions/{sid}"))[0],
        (await B.call("GET", f"/v1/tutor/sessions/{sid}/turns"))[0],
        (await B.http.get(t1["events_path"])).status_code,
        (await B.call("PATCH", f"/v1/tutor/sessions/{sid}", {"title": "x"}))[0],
        (await B.call("POST", "/v1/feedback", {"turn_id": t1["id"], "rating": "helpful"}))[0],
        (await B.call("DELETE", f"/v1/feedback/{fb['data']['id']}"))[0],
        (await B.call("POST", f"/v1/tutor/sessions/{sid}/cancel", {"idempotency_key": "x" * 12}))[
            0
        ],
        (await B.call("DELETE", f"/v1/tutor/sessions/{sid}"))[0],
    ]
    check("every A object is 404 for B", set(iso) == {404}, statuses=iso)
    bcode, _ = await session(B, "sci7en", [175])
    check("B cannot open a tutor session on a book not in B's library", bcode in (403, 404),
          status=bcode)  # fmt: skip

    # --- cancellation: a turn and its cancel at the same moment
    cancel_key = "i01a-cancel-" + uuid.uuid4().hex[:8]
    turn = asyncio.create_task(A.call("POST", f"/v1/tutor/sessions/{sid}/turns",
                                      {"question": "What causes the sea level to rise?",
                                       "language": "en"}, key=cancel_key))  # fmt: skip
    await asyncio.sleep(0.15)
    _, c1 = await A.call(
        "POST", f"/v1/tutor/sessions/{sid}/cancel", {"idempotency_key": cancel_key}
    )
    tcode, tbody = await turn
    _, c2 = await A.call(
        "POST", f"/v1/tutor/sessions/{sid}/cancel", {"idempotency_key": cancel_key}
    )
    outcome = (c1["data"]["state"], tcode)
    check("cancel during a running turn: cancelled -> 409, or already finished -> not_running",
          outcome in (("cancelled", 409), ("not_running", 202)), outcome=outcome)  # fmt: skip
    check("a second cancel is not_running (idempotent)", c2["data"]["state"] == "not_running")
    facts["cancel_race"] = outcome

    code, _ = await A.call("DELETE", f"/v1/tutor/sessions/{sid}")
    gone = (await A.call("GET", f"/v1/tutor/sessions/{sid}"))[0]
    check("delete removes the conversation", code == 200 and gone == 404)

    passed = sum(r["ok"] for r in results)
    return {"api": a.api, "passed": f"{passed}/{len(results)}", "facts": facts, "checks": results}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--api", default="http://127.0.0.1:8301")
    p.add_argument("--database", default="adhyay_i01a_library_test")
    p.add_argument("--out", required=True)
    a = p.parse_args()
    result = asyncio.run(run(a))
    with open(a.out, "w") as f:
        json.dump(result, f, ensure_ascii=False, indent=1)
    print(result["passed"])


if __name__ == "__main__":
    main()
