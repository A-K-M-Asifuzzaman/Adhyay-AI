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
import re
import subprocess
import sys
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
        resp = httpx.post(AUTH, json={"returnSecureToken": True}, timeout=15)
        if resp.status_code != 200:
            raise RuntimeError(
                f"Firebase Auth Emulator signUp failed ({resp.status_code}): {resp.text[:200]}"
            )
        payload = resp.json()
        token = payload.get("idToken")
        if not token:
            raise RuntimeError(f"Firebase Auth Emulator response missing idToken: {payload}")
        self.http = httpx.AsyncClient(
            base_url=api,
            timeout=180,
            headers={"Authorization": f"Bearer {token}"},
        )

    async def aclose(self):
        await self.http.aclose()

    async def call(self, method, path, body=None, key=None, **params):
        headers = {"Idempotency-Key": key or "i01a-" + uuid.uuid4().hex[:20]}
        try:
            r = await self.http.request(
                method, path, json=body, params=params or None, headers=headers
            )
        except httpx.HTTPError as exc:
            return 0, {"error": {"code": "transport_error", "message": str(exc)}}
        if r.headers.get("content-type", "").startswith("application/json"):
            try:
                return r.status_code, r.json()
            except ValueError:
                return r.status_code, r.text
        return r.status_code, r.text

    async def answer(self, turn):
        if not isinstance(turn, dict) or not turn.get("events_path"):
            return None, []
        try:
            r = await self.http.get(turn["events_path"])
        except httpx.HTTPError:
            return None, []
        if r.status_code != 200:
            return None, []
        events = []
        for line in r.text.splitlines():
            if line.startswith("data: "):
                try:
                    events.append(json.loads(line[6:]))
                except ValueError:
                    continue
        if not events:
            return None, []
        return events[-1].get("data"), [e.get("event") for e in events]


def _data(body):
    return body.get("data") if isinstance(body, dict) else None


def chapter_of(database: str, sha12: str, page: int) -> tuple[str, str]:
    sql = (
        "select r.id, p.chapter_id from source_pages p join source_revisions r on r.id = "
        f"p.revision_id where r.source_sha256 like '{sha12}%' and p.pdf_page_index = {page}"
    )
    out = subprocess.run(
        ["psql", "-X", "-At", "-d", database, "-c", sql],
        capture_output=True,
        text=True,
        check=True,
    ).stdout.strip()
    revision, chapter = out.split("|")
    return revision, chapter


async def run(a):
    results, facts = [], {}

    def check(name, ok, **detail):
        results.append({"check": name, "ok": bool(ok), **detail})
        print(("PASS " if ok else "FAIL ") + name, detail if not ok else "", flush=True)

    A, B = Learner(a.api), Learner(a.api)
    try:
        cap_code, cap = await A.call("GET", "/v1/capabilities")
        cap_data = _data(cap) or {}
        offered = [m["id"] for m in cap_data.get("tutor_modes", []) if m.get("available")]
        check(
            "capabilities advertise 8 modes (explain + 7)",
            cap_code == 200 and len(offered) == 8,
            status=cap_code,
            offered=offered,
        )

        # --- official catalogue and library
        held = {}
        for name, (grade, medium, sha12) in BOOKS.items():
            pcode, page = await A.call(
                "GET", "/v1/nctb/official-books", grade=grade, medium=medium, limit=50
            )
            items = (_data(page) or {}).get("items", [])
            book = next(
                (i for i in items if (i.get("source_sha256") or "").startswith(sha12)),
                None,
            )
            check(
                f"{name}: official listing offers add_to_library",
                pcode == 200 and book is not None and book.get("availability") == "add_to_library",
                status=pcode,
                availability=book.get("availability") if book else None,
            )
            if book is None:
                continue
            # The app downloads the official PDF from NCTB and hashes it on the device; here the
            # catalogue's own SHA-256 stands in for that hash (no download in this test).
            code, _ = await A.call(
                "POST",
                "/v1/library",
                {"book_id": book["book_id"], "source_sha256": book["source_sha256"]},
            )
            acode, again = await A.call(
                "GET", "/v1/nctb/official-books", grade=grade, medium=medium, limit=50
            )
            again_items = (_data(again) or {}).get("items", [])
            now = next((i for i in again_items if i.get("book_id") == book["book_id"]), None)
            check(
                f"{name}: added to library -> available",
                code == 200
                and acode == 200
                and now is not None
                and now.get("availability") == "available",
                status=code,
            )
            held[name] = book

        if "sci7en" in held:
            bcat_code, other = await B.call(
                "GET", "/v1/nctb/official-books", grade="7", medium="english", limit=50
            )
            other_items = (_data(other) or {}).get("items", [])
            sci_b = next(
                (i for i in other_items if i.get("book_id") == held["sci7en"]["book_id"]), None
            )
            check(
                "learner B still sees add_to_library for A's book",
                bcat_code == 200
                and sci_b is not None
                and sci_b.get("availability") == "add_to_library",
                status=bcat_code,
            )
            wrong = await A.call(
                "POST",
                "/v1/library",
                {"book_id": held["sci7en"]["book_id"], "source_sha256": "0" * 64},
            )
            check(
                "a file with the wrong SHA-256 is refused",
                wrong[0] in (404, 409),
                status=wrong[0],
            )

        async def session(learner, book, pages, mode="explain"):
            if book not in held:
                return 0, {"error": f"book {book} not in held library"}
            revision, chapters = None, []
            for p in pages:
                revision, ch = chapter_of(a.database, BOOKS[book][2], p)
                chapters.append(ch)
            grade, medium, _ = BOOKS[book]
            scope = {
                "grade": int(grade),
                "medium": medium,
                "track": "general_secondary",
                "edition_id": "nctb-2026",
                "book_id": held[book]["book_id"],
                "revision_id": revision,
                "chapter_ids": list(dict.fromkeys(chapters)),
            }
            return await learner.call("POST", "/v1/tutor/sessions", {"scope": scope, "mode": mode})

        async def ask(learner, sid, question, lang, **extra):
            if not sid:
                return 0, None, None, []
            code, body = await learner.call(
                "POST",
                f"/v1/tutor/sessions/{sid}/turns",
                {"question": question, "language": lang, **extra},
            )
            turn_data = _data(body)
            if code != 202 or not isinstance(turn_data, dict):
                return code, None, None, []
            answer, events = await learner.answer(turn_data)
            return code, turn_data, answer, events

        def pages(answer):
            if not isinstance(answer, dict):
                return []
            return [c["pdf_page_index"] for c in answer.get("citations", [])]

        def study_items(answer):
            if not isinstance(answer, dict):
                return []
            study = answer.get("study")
            if not isinstance(study, dict):
                return []
            return study.get("items") or []

        # --- English: explain, citation, follow-up, multi-part
        code, s = await session(A, "sci7en", [175, 8])
        sid = (_data(s) or {}).get("id")
        check("create session (English book, 2 chapters)", code == 201 and bool(sid), status=code)

        code, t1, ans, events = await ask(A, sid, "What is global warming?", "en")
        cites = ans.get("citations", []) if isinstance(ans, dict) else []
        check(
            "EN explain answers from page 175 with verified citations",
            code == 202
            and 175 in pages(ans)
            and bool(cites)
            and all(c.get("verification_status") == "verified_excerpt" for c in cites),
            status=code,
            cited=pages(ans),
        )
        check(
            "SSE stages and terminal event",
            len(events) >= 4
            and events[:3] == ["start", "status", "status"]
            and events[-1] == "complete",
            events=events,
        )
        if cites:
            cite = cites[0]
            pcode, page = await A.call("GET", f"/v1/catalog/pages/{cite['source_page_id']}")
            page_text = (_data(page) or {}).get("original_text", "")
            check(
                "citation opens its page; the quote is on it",
                pcode == 200 and cite["quote"] in page_text,
                status=pcode,
            )
        else:
            check(
                "citation opens its page; the quote is on it", False, reason="no citations returned"
            )

        t1_id = t1.get("id") if isinstance(t1, dict) else None
        code, t2, ans2, _ = await ask(A, sid, "Explain that more simply", "en", follow_up_to=t1_id)
        ans2_items = study_items(ans2)
        check(
            "follow-up 'more simply' -> explain_simply from the same page",
            code == 202
            and isinstance(t2, dict)
            and t2.get("mode") == "explain_simply"
            and bool(pages(ans2))
            and pages(ans2) == pages(ans)[: len(pages(ans2))]
            and bool(ans2_items)
            and ans2_items[0].get("kind") == "definition",
            status=code,
            mode=t2.get("mode") if isinstance(t2, dict) else None,
        )
        code, _, ans3, _ = await ask(
            A, sid, "What is global warming and which diseases of plants are caused by fungi?", "en"
        )
        check(
            "EN multi-part question cites both parts' pages",
            code == 202 and set(pages(ans3)) >= {175, 8},
            status=code,
            cited=pages(ans3),
            answer_status=ans3.get("answer_status") if isinstance(ans3, dict) else None,
        )
        code, _, ans4, _ = await ask(A, sid, "2x + 5 = 17", "en", mode="step_by_step")
        ans4_items = study_items(ans4)
        check(
            "step-by-step maths uses the engine (x = 6)",
            code == 202
            and bool(ans4_items)
            and ans4_items[-1].get("kind") == "math_answer"
            and "6" in ans4_items[-1].get("text", ""),
            status=code,
        )

        # --- Bangla: definition, Test Me with a graded reply; Banglish
        code, s2 = await session(A, "chem9bn", [78])
        sid2 = (_data(s2) or {}).get("id")
        code, _, bans, _ = await ask(A, sid2, "অবস্থান্তর মৌল কাকে বলে?", "bn")
        check(
            "BN definition answered from page 78",
            code == 202 and 78 in pages(bans),
            status=code,
            cited=pages(bans),
        )
        code, b2, tq, _ = await ask(A, sid2, "অবস্থান্তর মৌল নিয়ে আমার পরীক্ষা নাও।", "bn", mode="test_me")
        tq_items = study_items(tq)
        q = tq_items[0] if tq_items else None
        check(
            "BN Test Me request (the R-03 failing phrase) asks a question",
            code == 202 and isinstance(q, dict) and q.get("template") == "question",
            status=code,
        )
        if isinstance(q, dict) and isinstance(b2, dict) and isinstance(tq, dict):
            cite_ids = q.get("citation_ids") or []
            quote = next(
                (
                    c["quote"]
                    for c in tq.get("citations", [])
                    if cite_ids and c["id"] == cite_ids[0]
                ),
                "",
            )
            parts = q.get("text", "").split(": ", 1)
            blank = parts[1] if len(parts) == 2 else ""
            if "____" in blank and quote:
                before, after = blank.split("____", 1)
                m = re.search(re.escape(before) + r"(.{1,60}?)" + re.escape(after), quote)
            else:
                m = None
            if m:
                expected = m.group(1)
                g_code, _, graded, _ = await ask(
                    A, sid2, expected, "bn", mode="test_me", follow_up_to=b2["id"]
                )
                g_items = study_items(graded)
                check(
                    "BN Test Me reply graded correct",
                    g_code == 202 and bool(g_items) and g_items[0].get("template") == "correct",
                    status=g_code,
                )
                w_code, _, wrong, _ = await ask(
                    A, sid2, "সোডিয়াম", "bn", mode="test_me", follow_up_to=b2["id"]
                )
                w_items = study_items(wrong)
                check(
                    "BN Test Me wrong reply graded incorrect",
                    w_code == 202 and bool(w_items) and w_items[0].get("template") == "incorrect",
                    status=w_code,
                )
            else:
                check("BN Test Me reply graded correct", False, reason="could not extract blank")
                check(
                    "BN Test Me wrong reply graded incorrect",
                    False,
                    reason="could not extract blank",
                )
        else:
            check("BN Test Me reply graded correct", False, reason="no Test Me question returned")
            check(
                "BN Test Me wrong reply graded incorrect",
                False,
                reason="no Test Me question returned",
            )

        code, _, gl, _ = await ask(A, sid2, "obosthantor moul kake bole?", "bn")
        check(
            "Banglish definition answered from page 78",
            code == 202 and 78 in pages(gl),
            cited=pages(gl),
            status=code,
        )

        # --- Correct My Understanding (Bangla statement)
        _, s3 = await session(A, "sci7bn", [106])
        sid3 = (_data(s3) or {}).get("id")
        code, _, cu, _ = await ask(
            A,
            sid3,
            "আমার মনে হয় নিউট্রন ধনাত্মক আধানযুক্ত।",
            "bn",
            mode="correct_understanding",
        )
        cu_items = study_items(cu)
        check(
            "BN Correct My Understanding disagrees with a false statement",
            code == 202 and bool(cu_items) and cu_items[0].get("template") == "disagree",
            status=code,
        )

        # --- Guide Me across three turns
        _, s4 = await session(A, "hmath9en", [332], mode="guide_me")
        sid4 = (_data(s4) or {}).get("id")
        c1_g, g1, h1, _ = await ask(A, sid4, "What is an impossible event?", "en")
        c2_g, g2, h2, _ = await ask(
            A,
            sid4,
            "Can I have another hint?",
            "en",
            follow_up_to=g1.get("id") if isinstance(g1, dict) else None,
        )
        c3_g, _, h3, _ = await ask(
            A,
            sid4,
            "Show me the answer",
            "en",
            follow_up_to=g2.get("id") if isinstance(g2, dict) else None,
        )
        h1_items, h2_items, h3_items = study_items(h1), study_items(h2), study_items(h3)
        h1_reveal = (h1.get("study") or {}).get("reveal") if isinstance(h1, dict) else None
        h2_reveal = (h2.get("study") or {}).get("reveal") if isinstance(h2, dict) else None
        h3_reveal = (h3.get("study") or {}).get("reveal") if isinstance(h3, dict) else None
        check(
            "Guide Me: hints first, answer withheld",
            c1_g == 202
            and h1_reveal == "on_request"
            and bool(h1_items)
            and h1_items[-1].get("kind") == "hint",
            status=c1_g,
        )
        check(
            "Guide Me: 'another hint' adds a hint, still withheld",
            c2_g == 202 and len(h2_items) > len(h1_items) and h2_reveal == "on_request",
            status=c2_g,
        )
        check(
            "Guide Me: 'show me the answer' reveals",
            c3_g == 202
            and h3_reveal == "immediate"
            and bool(h3_items)
            and h3_items[-1].get("kind") == "support",
            status=c3_g,
        )

        # --- conversation history, rename, feedback, delete
        hcode, hist = await A.call("GET", "/v1/tutor/sessions", limit=2)
        hdata = _data(hist) or {}
        check(
            "history lists A's conversations, newest first, paged",
            hcode == 200 and len(hdata.get("items", [])) == 2 and hdata.get("next_cursor") == "2",
            status=hcode,
        )
        dcode, detail = await A.call("GET", f"/v1/tutor/sessions/{sid}")
        ddata = _data(detail) or {}
        check(
            "open a conversation restores its scope",
            dcode == 200
            and "sci7en" in held
            and (ddata.get("scope") or {}).get("book_id") == held["sci7en"]["book_id"]
            and ddata.get("turn_count") == 4,
            status=dcode,
            turn_count=ddata.get("turn_count"),
        )
        tcode_list, turns = await A.call("GET", f"/v1/tutor/sessions/{sid}/turns")
        items = (_data(turns) or {}).get("items", [])
        check(
            "turns restore questions, modes and re-verified answers",
            tcode_list == 200
            and [t.get("mode") for t in items]
            == ["explain", "explain_simply", "explain", "step_by_step"]
            and bool(items)
            and items[0].get("question") == "What is global warming?"
            and ((items[0].get("answer") or {}).get("citations") or [{}])[0].get(
                "verification_status"
            )
            == "verified_excerpt",
            status=tcode_list,
        )
        code, ren = await A.call(
            "PATCH", f"/v1/tutor/sessions/{sid}", {"title": "Climate revision"}
        )
        check(
            "rename",
            code == 200 and (_data(ren) or {}).get("title") == "Climate revision",
            status=code,
        )
        fb_id = None
        if t1_id:
            code, fb = await A.call("POST", "/v1/feedback", {"turn_id": t1_id, "rating": "helpful"})
            code2, fb2 = await A.call(
                "POST",
                "/v1/feedback",
                {"turn_id": t1_id, "rating": "too_simple", "comment": "I knew this."},
            )
            fb_data, fb2_data = _data(fb) or {}, _data(fb2) or {}
            fb_id = fb_data.get("id")
            check(
                "feedback upsert keeps one rating per answer",
                code == 201
                and code2 in (200, 201)
                and bool(fb_id)
                and fb2_data.get("id") == fb_id
                and fb2_data.get("rating") == "too_simple",
                status=(code, code2),
            )
        else:
            check("feedback upsert keeps one rating per answer", False, reason="no turn id")

        # --- isolation (learner B)
        bh_code, bh = await B.call("GET", "/v1/tutor/sessions")
        check(
            "B's history is empty",
            bh_code == 200 and (_data(bh) or {}).get("items") == [],
            status=bh_code,
        )
        events_status = (
            (await B.http.get(t1["events_path"])).status_code
            if isinstance(t1, dict) and t1.get("events_path")
            else 0
        )
        iso = [
            (await B.call("GET", f"/v1/tutor/sessions/{sid}"))[0],
            (await B.call("GET", f"/v1/tutor/sessions/{sid}/turns"))[0],
            events_status,
            (await B.call("PATCH", f"/v1/tutor/sessions/{sid}", {"title": "x"}))[0],
            (
                await B.call(
                    "POST", "/v1/feedback", {"turn_id": t1_id or "missing", "rating": "helpful"}
                )
            )[0],
            (await B.call("DELETE", f"/v1/feedback/{fb_id or 'missing'}"))[0],
            (
                await B.call(
                    "POST", f"/v1/tutor/sessions/{sid}/cancel", {"idempotency_key": "x" * 12}
                )
            )[0],
            (await B.call("DELETE", f"/v1/tutor/sessions/{sid}"))[0],
        ]
        check("every A object is 404 for B", set(iso) == {404}, statuses=iso)
        bcode, _ = await session(B, "sci7en", [175])
        check(
            "B cannot open a tutor session on a book not in B's library",
            bcode in (403, 404),
            status=bcode,
        )

        # --- cancellation: a turn and its cancel at the same moment
        cancel_key = "i01a-cancel-" + uuid.uuid4().hex[:8]
        turn = asyncio.create_task(
            A.call(
                "POST",
                f"/v1/tutor/sessions/{sid}/turns",
                {"question": "What causes the sea level to rise?", "language": "en"},
                key=cancel_key,
            )
        )
        await asyncio.sleep(0.15)
        c1_code, c1 = await A.call(
            "POST", f"/v1/tutor/sessions/{sid}/cancel", {"idempotency_key": cancel_key}
        )
        tcode, _ = await turn
        c2_code, c2 = await A.call(
            "POST", f"/v1/tutor/sessions/{sid}/cancel", {"idempotency_key": cancel_key}
        )
        c1_state = (_data(c1) or {}).get("state")
        c2_state = (_data(c2) or {}).get("state")
        outcome = (c1_state, tcode)
        check(
            "cancel during a running turn: cancelled -> 409, or already finished -> not_running",
            c1_code == 200 and outcome in (("cancelled", 409), ("not_running", 202)),
            status=c1_code,
            outcome=outcome,
        )
        check(
            "a second cancel is not_running (idempotent)",
            c2_code == 200 and c2_state == "not_running",
            status=c2_code,
            state=c2_state,
        )
        facts["cancel_race"] = outcome

        code, _ = await A.call("DELETE", f"/v1/tutor/sessions/{sid}")
        gone = (await A.call("GET", f"/v1/tutor/sessions/{sid}"))[0]
        check("delete removes the conversation", code == 200 and gone == 404, status=(code, gone))

        passed = sum(r["ok"] for r in results)
        return {
            "api": a.api,
            "passed": f"{passed}/{len(results)}",
            "all_passed": passed == len(results),
            "facts": facts,
            "checks": results,
        }
    finally:
        await A.aclose()
        await B.aclose()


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
    if not result["all_passed"]:
        sys.exit(1)


if __name__ == "__main__":
    main()
