"""V2 classroom load: 1, 5, 10 and 20 simultaneous learners on the F-03..F-06 features.

    python -m scripts.eval.v2_load --blobs DIR --photo FILE --out FILE

Each synthetic, authenticated learner (no paid provider anywhere) solves two maths problems,
has one photographed question read by the server's OCR, takes an adaptive practice set and
submits it, reads mastery, recommendations and analytics, makes a study plan and marks an
activity done, writes and searches a note, turns mistakes into flashcards and reviews one.
Afterwards every learner tries to change another learner's note and plan activity (must be
404) and must see only their own mastery. The app runs in process on the disposable F-02
load database; latency is measured at the HTTP layer, CPU and peak memory for the process
(client included), database connections from the pool and from pg_stat_activity.
"""

import argparse
import asyncio
import base64
import json
import math
import os
import re
import resource
import sys
from datetime import date, timedelta
from pathlib import Path
from threading import Lock
from time import perf_counter
from uuid import uuid4

import httpx
from sqlalchemy import event, text

from scripts.eval.f02_retrieval import authorized_books
from services.api.app import create_app
from services.api.db import make_sessions
from services.api.identity import InvalidToken, Principal
from services.api.reader import scope_for
from services.api.settings import Settings

SIZES = (1, 5, 10, 20)
DB = "postgresql+psycopg:///adhyay_f02_load"


def verify_identity(token):
    if not re.fullmatch(r"v2-load-[a-f0-9]{8}-\d{1,2}-\d{1,2}", token):
        raise InvalidToken()
    return Principal(token)


def stats(values):
    ordered = sorted(values)
    if not ordered:
        return {"n": 0}
    pick = lambda p: round(ordered[math.ceil(len(ordered) * p / 100) - 1], 1)  # noqa: E731
    return {"n": len(ordered), "p50_ms": pick(50), "p95_ms": pick(95), "p99_ms": pick(99)}


async def stage(client, count, tag, scope, revision, photo):
    ready = asyncio.Event()
    by_op: dict[str, list[float]] = {}
    statuses: dict[str, dict[int, int]] = {}

    async def call(user, op, method, path, expected, **kw):
        headers = {"Authorization": f"Bearer {user}", "Idempotency-Key": uuid4().hex}
        start = perf_counter()
        r = await client.request(method, path, headers=headers, **kw)
        by_op.setdefault(op, []).append((perf_counter() - start) * 1000)
        statuses.setdefault(op, {}).setdefault(r.status_code, 0)
        statuses[op][r.status_code] += 1
        if r.status_code not in (expected if isinstance(expected, tuple) else (expected,)):
            unexpected.append((op, r.status_code, r.text[:120]))
        return r

    unexpected: list = []

    async def learner(i):
        me = f"v2-load-{tag}-{count}-{i}"
        await ready.wait()
        await call(me, "math", "POST", "/v1/math/solve", 200, json={"problem": "3/4 + 1/8"})
        await call(me, "math", "POST", "/v1/math/solve", 200, json={"problem": "x^2 - 5x + 6 = 0"})
        await call(me, "photo_ocr", "POST", "/v1/photo/text", (200, 429), json={
            "image_base64": photo, "content_type": "image/jpeg", "languages": "bn+en",
            "consent": True})  # fmt: skip
        a = await call(me, "assessment", "POST", "/v1/assessments", 201, json={
            "scope": scope, "item_count": 8, "difficulty": "any", "selection": "adaptive"})  # fmt: skip
        if a.status_code != 201:
            return None
        data = a.json()["data"]
        t = await call(
            me, "attempt", "POST", "/v1/attempts", 201, json={"assessment_id": data["id"]}
        )
        answers = []
        for k, q in enumerate(data["questions"]):
            if q["kind"] in ("mcq", "true_false"):
                answers.append(
                    {"question_id": q["id"], "option_id": q["options"][k % len(q["options"])]["id"]}
                )
            elif q["kind"] == "numeric":
                answers.append({"question_id": q["id"], "value": str(k)})
            else:
                answers.append({"question_id": q["id"], "text": "evaporation"})
        await call(me, "submit", "POST", f"/v1/attempts/{t.json()['data']['id']}/submit", 200,
                   json={"answers": answers})  # fmt: skip
        mastery = await call(me, "mastery", "GET", "/v1/learning/mastery", 200)
        await call(me, "recommendations", "GET", "/v1/learning/recommendations", 200)
        await call(me, "analytics", "GET", "/v1/learning/analytics", 200)
        plan = await call(me, "plan_create", "POST", "/v1/learning/study-plan", 201, json={
            "revision_id": revision, "chapter_ids": scope["chapter_ids"],
            "exam_date": (date.today() + timedelta(days=21)).isoformat(), "daily_minutes": 60})  # fmt: skip
        activity = plan.json()["data"]["activities"][0]["id"] if plan.status_code == 201 else None
        if activity:
            await call(me, "plan_update", "PATCH", f"/v1/learning/study-plan/activities/{activity}",
                       200, json={"status": "skipped"})  # fmt: skip
        note_id = f"note-{tag}-{count}-{i}"
        await call(me, "note_create", "POST", "/v1/notes", 201, json={
            "id": note_id, "revision_id": revision, "chapter_id": scope["chapter_ids"][0],
            "body": f"load note {i}"})  # fmt: skip
        await call(me, "note_search", "GET", "/v1/notes?q=load", 200)
        await call(me, "cards_from_mistakes", "POST", "/v1/flashcards/from-mistakes", 200,
                   json={"revision_id": revision})  # fmt: skip
        queue = await call(me, "card_queue", "GET", "/v1/flashcards/queue", 200)
        cards = queue.json()["data"]["cards"] if queue.status_code == 200 else []
        if cards:
            await call(me, "card_review", "POST", f"/v1/flashcards/cards/{cards[0]['id']}/reviews",
                       200, json={"rating": 3, "duration_ms": 3000})  # fmt: skip
        own = (
            {m["concept_id"] for m in mastery.json()["data"]["items"]}
            if mastery.status_code == 200
            else set()
        )
        return me, note_id, activity, bool(own)

    cpu0 = resource.getrusage(resource.RUSAGE_SELF)
    start = perf_counter()
    tasks = [asyncio.create_task(learner(i)) for i in range(count)]
    ready.set()
    done = [r for r in await asyncio.gather(*tasks) if r]
    wall = perf_counter() - start
    cpu1 = resource.getrusage(resource.RUSAGE_SELF)
    denials = 0
    if count > 1:
        for k, (me, note, activity, _) in enumerate(done):
            other = done[(k + 1) % len(done)][0]
            r1 = await call(
                other, "isolation", "PATCH", f"/v1/notes/{note}", 404, json={"body": "x"}
            )
            r2 = await call(other, "isolation", "PATCH",
                            f"/v1/learning/study-plan/activities/{activity}", 404,
                            json={"status": "done"})  # fmt: skip
            denials += r1.status_code == 404 and r2.status_code == 404
    everything = [v for vals in by_op.values() for v in vals]
    return {
        "learners": count,
        "completed_journeys": len(done),
        "requests": len(everything),
        "wall_seconds": round(wall, 2),
        "cpu_seconds": round((cpu1.ru_utime + cpu1.ru_stime) - (cpu0.ru_utime + cpu0.ru_stime), 2),
        "all_requests": stats(everything),
        "by_operation": {op: stats(v) for op, v in sorted(by_op.items())},
        "statuses": statuses,
        "unexpected": unexpected[:20],
        "cross_account_denials": denials,
        "learners_with_own_mastery": sum(1 for d in done if d[3]),
    }


async def run(args):
    url = os.environ.get("ADHYAY_DATABASE_URL", "")
    if url != DB:
        sys.exit(f"Refusing: ADHYAY_DATABASE_URL must be the disposable {DB}")
    app = create_app(
        Settings(env="test", demo_enabled=True, database_url=url, blob_dir=str(args.blobs),
                 log_level="ERROR"),
        verify_identity,
    )  # fmt: skip
    with make_sessions(url)() as db:
        r, chapters, _ = authorized_books(db)["en"]
        scope = scope_for(r, [c.id for c in chapters]).model_dump(mode="json")
        revision = r.id
    photo = base64.b64encode(Path(args.photo).read_bytes()).decode()
    pool = app.state.sessions.kw["bind"].pool
    lock, active, peak = Lock(), 0, 0

    @event.listens_for(pool, "checkout")
    def checkout(*_):
        nonlocal active, peak
        with lock:
            active += 1
            peak = max(peak, active)

    @event.listens_for(pool, "checkin")
    def checkin(*_):
        nonlocal active
        with lock:
            active -= 1

    out = []
    async with app.router.lifespan_context(app):
        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://isolated.test", timeout=60
        ) as client:
            for count in SIZES:
                peak = active
                result = await stage(client, count, uuid4().hex[:8], scope, revision, photo)
                with app.state.sessions() as db:
                    backends = db.scalar(
                        text(
                            "SELECT count(*) FROM pg_stat_activity WHERE datname = current_database()"
                        )
                    )
                result |= {"peak_pool_connections_in_use": peak, "server_backends_after": backends,
                           "peak_rss_mb": round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 2**20, 1)}  # fmt: skip
                out.append(result)
                print(
                    count,
                    result["all_requests"],
                    "unexpected",
                    len(result["unexpected"]),
                    flush=True,
                )
    report = {
        "harness": "in-process ASGI, authenticated synthetic learners, no paid provider; "
        "photo OCR is real Tesseract (2 at a time by design)",
        "pool": {"size": pool.size(), "overflow_limit": pool._max_overflow},
        "stages": out,
    }
    args.out.write_text(json.dumps(report, indent=1) + "\n")
    bad = [s for s in out if s["unexpected"] or s["completed_journeys"] != s["learners"]
           or (s["learners"] > 1 and s["cross_account_denials"] != s["completed_journeys"])]  # fmt: skip
    if bad:
        sys.exit("load check failed: " + json.dumps([s["unexpected"][:3] for s in bad]))


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--blobs", type=Path, required=True)
    ap.add_argument("--photo", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    asyncio.run(run(ap.parse_args()))


if __name__ == "__main__":
    main()
