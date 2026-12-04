"""Classroom concurrency rehearsal with authenticated synthetic users and no paid providers."""

import argparse
import asyncio
import json
import math
import os
import re
import resource
from dataclasses import replace
from decimal import Decimal
from pathlib import Path
from threading import Lock
from time import perf_counter
from uuid import uuid4

import httpx
from sqlalchemy import event

from scripts.eval.f02_retrieval import authorized_books
from services.api.ai_ledger import Ledger, LimitReached, Limits
from services.api.app import create_app
from services.api.db import make_sessions
from services.api.grounding import DeterministicTutor
from services.api.identity import InvalidToken, Principal
from services.api.reader import scope_for
from services.api.settings import Settings

SIZES = (1, 5, 10, 20)
DELAY = 0.055


class MockTutor(DeterministicTutor):
    async def generate(self, question, language, evidence):
        await asyncio.sleep(DELAY)
        return await super().generate(question, language, evidence)


def verify_identity(token):
    if not re.fullmatch(r"f02-load-[a-f0-9]{8}-\d{1,2}-\d{1,2}", token):
        raise InvalidToken()
    return Principal(token)


def statistics(values):
    ordered = sorted(values)
    return (
        {
            f"p{p}_ms": round(ordered[math.ceil(len(ordered) * (p / 100)) - 1], 2)
            for p in (50, 95, 99)
        }
        if ordered
        else {f"p{p}_ms": None for p in (50, 95, 99)}
    )


async def load_stage(client, count, tag, scope, expected_page):
    ready = asyncio.Event()
    requests, turn_ms, queue_ms, rag_ms = [], [], [], []

    async def call(user, method, path, expected, **kwargs):
        headers = {"Authorization": f"Bearer {user}", "Idempotency-Key": uuid4().hex}
        start = perf_counter()
        response = await client.request(method, path, headers=headers, **kwargs)
        elapsed = (perf_counter() - start) * 1000
        requests.append((elapsed, response.status_code == expected))
        return response, elapsed

    async def learner(index):
        identity = f"f02-load-{tag}-{count}-{index}"
        await ready.wait()
        await call(identity, "GET", "/v1/catalog/editions", 200)
        session, _ = await call(
            identity, "POST", "/v1/tutor/sessions", 201, json={"scope": scope, "mode": "explain"}
        )
        if session.status_code != 201:
            return None
        sid = session.json()["data"]["id"]
        event_id = uuid4().hex
        await call(
            identity,
            "POST",
            "/v1/learning/events",
            201,
            json={
                "id": event_id,
                "kind": "chapter_opened",
                "book_id": scope["book_id"],
                "revision_id": scope["revision_id"],
                "chapter_id": scope["chapter_ids"][0],
            },
        )
        response, elapsed = await call(
            identity,
            "POST",
            f"/v1/tutor/sessions/{sid}/turns",
            202,
            json={"question": "What is photosynthesis?", "language": "en"},
        )
        turn_ms.append(elapsed)
        timings = dict(
            re.findall(r"([a-z-]+);dur=([0-9.]+)", response.headers.get("Server-Timing", ""))
        )
        if "tutor-queue" in timings:
            queue_ms.append(float(timings["tutor-queue"]))
        if "retrieval" in timings:
            rag_ms.append(float(timings["retrieval"]))
        if response.status_code != 202:
            return None
        path = response.json()["data"]["events_path"]
        answer, _ = await call(identity, "GET", path, 200)
        frames = [
            json.loads(line[6:]) for line in answer.text.splitlines() if line.startswith("data: ")
        ]
        citations = frames[-1]["data"].get("citations", []) if frames else []
        progress, _ = await call(identity, "GET", "/v1/learning/progress", 200)
        history = progress.json()["data"]["history"] if progress.status_code == 200 else []
        return (
            identity,
            path,
            [row["id"] for row in history] == [event_id],
            bool(citations) and all(c["source_page_id"] == expected_page for c in citations),
        )

    start = perf_counter()
    cpu = resource.getrusage(resource.RUSAGE_SELF)
    pending = [asyncio.create_task(learner(i)) for i in range(count)]
    ready.set()
    results = await asyncio.gather(*pending)
    workload_wall = perf_counter() - start
    proven = [item for item in results if item is not None]
    cross_denials = 0
    if count > 1:
        for index, (owner, path, _, _) in enumerate(proven):
            other = proven[(index + 1) % len(proven)][0]
            if owner != other:
                denied, _ = await call(other, "GET", path, 404)
                cross_denials += denied.status_code == 404
    usage = resource.getrusage(resource.RUSAGE_SELF)
    elapsed = perf_counter() - start
    return {
        "learners": count,
        "requests": len(requests),
        "elapsed_s": round(elapsed, 3),
        "turns_per_second": round(len(proven) / workload_wall, 2),
        "requests_per_second_including_probe": round(len(requests) / elapsed, 2),
        "unexpected_statuses": sum(not ok for _, ok in requests),
        "request_latency": statistics([ms for ms, _ in requests]),
        "turn_latency": statistics(turn_ms),
        "queue_wait": statistics(queue_ms),
        "retrieval_latency": statistics(rag_ms),
        "isolated_progress": sum(x[2] for x in proven),
        "exact_scoped_answers": sum(x[3] for x in proven),
        "cross_account_denials": cross_denials,
        "process_cpu_pct_of_one_core": round(
            (usage.ru_utime + usage.ru_stime - cpu.ru_utime - cpu.ru_stime) / elapsed * 100, 2
        ),
        "process_peak_rss_bytes": usage.ru_maxrss,
    }


async def test_ledger(sessions):
    """Exercise the same atomic reservation with independent UIDs and zero provider calls."""
    config = Limits(
        total_usd=Decimal("1"),
        monthly_usd=Decimal("1"),
        session_usd=Decimal("1"),
        answers_per_day=1,
        concurrent=2,
        max_input_tokens=512,
        generation_model="gpt-5.4-mini",
        generation_output_tokens=80,
        verifier_model=None,
        verifier_output_tokens=0,
    )
    amount = config.answer_worst_case()
    ledger = Ledger(
        sessions,
        replace(
            config,
            total_usd=2 * amount,
            monthly_usd=2 * amount,
            session_usd=amount,
        ),
    )

    def reserve(i):
        try:
            ledger.reserve(f"f02-ledger-{i}", "load-ledger", f"turn-{i}")
        except LimitReached:
            return False
        return True

    outcome = await asyncio.gather(*(asyncio.to_thread(reserve, i) for i in range(20)))
    return {
        "attempts": len(outcome),
        "accepted": sum(outcome),
        "refused": len(outcome) - sum(outcome),
    }


async def run(args):
    url = os.environ["ADHYAY_DATABASE_URL"]
    # Separate load DB plus supplied self-authored blobs; the URL must be explicit and local.
    if url != "postgresql+psycopg:///adhyay_f02_load" or not re.fullmatch(
        r"/(?:private/)?tmp/adhyay-f02\.[A-Za-z0-9]+|.+/Application Support/Adhyay/v2-f02",
        os.environ.get("PGHOST", ""),
    ):
        raise SystemExit("Refusing to write load data outside the disposable F-02 local database")
    app = create_app(
        Settings(
            env="test",
            demo_enabled=True,
            retrieval="multilingual",
            database_url=url,
            blob_dir=str(args.blobs),
            log_level="ERROR",
            local_embedding_snapshot=args.embedding_snapshot,
            local_reranker_snapshot=args.reranker_snapshot,
        ),
        verify_identity,
        MockTutor(),
    )
    with make_sessions(url)() as db:
        r, chapters, records = authorized_books(db)["en"]
        page = next(e.page.id for e in records if e.page.printed_page_label == "2")
        scope = scope_for(r, [chapters[0].id])
        if not args.chapter_scope:  # page scope: one passage to score; chapter: the full shortlist
            scope = scope.model_copy(update={"page_id": page})
        scope = scope.model_dump()
    active = peak = 0
    lock = Lock()
    pool = app.state.sessions.kw["bind"].pool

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
            transport=httpx.ASGITransport(app=app), base_url="http://isolated.test"
        ) as cli:
            for count in SIZES:
                peak = active
                results = await load_stage(cli, count, uuid4().hex[:8], scope, page)
                out.append(results | {"peak_db_connections_in_use": peak})
        ledger = await test_ledger(app.state.sessions)
    result = {"workload": out, "ledger": ledger}
    args.out.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))
    if ledger["accepted"] != 2 or ledger["refused"] != 18:
        raise SystemExit("Parallel spend reservation did not enforce the expected ceiling")
    if any(
        r["unexpected_statuses"]
        or r["exact_scoped_answers"] != r["learners"]
        or r["isolated_progress"] != r["learners"]
        or r["cross_account_denials"] != (r["learners"] if r["learners"] > 1 else 0)
        for r in out
    ):
        raise SystemExit(1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blobs", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    # Optional real local models; without them the hash embedder keeps the run model-free.
    parser.add_argument("--embedding-snapshot")
    parser.add_argument("--reranker-snapshot")
    parser.add_argument("--chapter-scope", action="store_true")
    asyncio.run(run(parser.parse_args()))


if __name__ == "__main__":
    main()
