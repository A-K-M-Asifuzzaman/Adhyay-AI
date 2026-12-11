"""Frozen, authenticated B2 rehearsal. Free by default; --run spends only within --cap-usd,
which must not exceed ADHYAY_PHASE_B2_APPROVED_CAP_USD (services/ingestion/spending.py).

Uses only the hash-pinned self-authored demo books. No paid embeddings or NCTB transmission.
A dedicated PostgreSQL ledger and fixed period survive restarts and concurrent workers.
"""

import argparse
import hashlib
import json
import os
import re
import threading
import time
from contextlib import asynccontextmanager
from datetime import date
from decimal import Decimal, ROUND_CEILING
from pathlib import Path

import httpx
import uvicorn
from sqlalchemy import select

from services.api import sources
from services.api.app import create_app
from services.api.db import make_sessions
from services.api.grounding import DeterministicTutor, claim_content
from services.api.numeric import check
from services.api.openai_tutor import Budget, OpenAITutor
from services.api.reader import scope_for
from services.api.retrieval import hybrid_rank, page_reference, retrieval_documents
from services.api.settings import Settings
from services.api.sources import ChapterRow, PageRow, RevisionRow
from services.ingestion.demo_books import BOOK, pages_for
from services.ingestion.phase_a import Recorder
from services.ingestion.spending import authorized_cap, metering_log

ROOT = Path(__file__).parents[2]
MANIFEST = ROOT / "docs/rag/phase-b2/evaluation-manifest.json"
DATABASE = "postgresql+psycopg:///adhyay_b2_live"
LEDGER = "postgresql+psycopg:///adhyay_openai_phase_b2"
MODEL = "gpt-5.4-mini"
PERIOD = date(2026, 11, 1)  # Authorization's fixed experiment period, not a new monthly allowance.
AUTH = "127.0.0.1:19299"
BLOBS = Path(os.environ.get("ADHYAY_DEMO_BLOBS", ".demo-run/blobs"))


def frozen_manifest() -> dict:
    manifest = json.loads(MANIFEST.read_text())
    for item in manifest["files"].values():
        if hashlib.sha256((ROOT / item["path"]).read_bytes()).hexdigest() != item["sha256"]:
            raise ValueError(f"Frozen input changed: {item['path']}")
    return manifest


def append(path: Path, row: dict) -> None:
    with path.open("a", encoding="utf-8") as f:
        f.write(json.dumps(row, ensure_ascii=False) + "\n")
        f.flush()
        os.fsync(f.fileno())


class Meter(Recorder):
    question_id = ""

    def _write(self, entry):
        entry = {**entry, "question_id": self.question_id}
        entry["reserved_usd"] = str(
            Decimal(entry["reserved_usd"]).quantize(Decimal("0.000001"), rounding=ROUND_CEILING)
        )
        self.calls.append(entry)
        append(self.log, entry)


class RecordedClient:
    """No retry, tools, alternate endpoint, redirect or proxy. Responses are saved sans headers."""

    def __init__(self, out: Path, meter: Meter):
        self.client = httpx.AsyncClient(timeout=28, follow_redirects=False, trust_env=False)
        self.out, self.meter, self.calls = out, meter, []
        self.halt = False

    async def post(self, url, *, headers, json):
        if self.halt or url != OpenAITutor.URL or json["model"] != MODEL:
            raise ValueError("Paid transport halted or outside approved endpoint/model")
        if json.get("store") is not False or json.get("service_tier") != "default":
            raise ValueError("Unexpected storage/service tier")
        if not 1 <= json["max_output_tokens"] <= 800 or "tools" in json:
            raise ValueError("Unbounded or tool-enabled request")
        row = {"question_id": self.meter.question_id, "state": "dispatch", "model": MODEL}
        self.calls.append(row)
        append(
            self.out / "dispatch.jsonl", row
        )  # Budget.charge has already reserved in PostgreSQL.
        try:
            response = await self.client.post(url, headers=headers, json=json)
            body = response.json()
            row.update(
                http_status=response.status_code,
                body=body
                if response.status_code == 200
                else {"error": {"code": body.get("error", {}).get("code")}},
            )
            append(self.out / "provider-responses.jsonl", row)
            if response.status_code != 200 or not isinstance(body.get("usage"), dict):
                self.halt = True  # Unknown usage: retain reservation and do not risk another call.
            return response
        except Exception:
            self.halt = True
            raise


class AuthoredTutor(OpenAITutor):
    async def generate(self, question, language, records):
        if any(
            e.revision.book_id not in {b[0] for b in BOOK.values()}
            or e.revision.source_kind != "synthetic_fixture"
            or e.revision.text_source != "authored"
            or not e.revision.approved
            for e in records
        ):
            raise ValueError("Only approved self-authored demo evidence may reach OpenAI")
        return await super().generate(question, language, records)


class TraceRetrieval:
    def __init__(self, inner):
        self.inner, self.last = inner, {}

    async def retrieve(self, question, records):
        ranked = await hybrid_rank(
            question,
            retrieval_documents(records),
            self.inner.index,
            k=self.inner.k,
        )
        found = await self.inner.retrieve(question, records)
        self.last = {
            "selected_ids": [e.block.id for e in found],
            "selected_pages": sorted({e.page.printed_page_label for e in found}, key=int),
            "coverage": ranked.coverage,
            "best_dense": ranked.best_dense,
            "requires_lexical": ranked.requires_lexical,
            "printed_page_route": page_reference(question)[0],
            "sufficient": bool(found),
        }
        return found


def validate_sources(sessions):
    """Validate the exact allowlisted book texts before a model client is even constructed."""
    metadata = []
    with sessions() as db:
        for lang, (book_id, _, _) in BOOK.items():
            revisions = db.scalars(select(RevisionRow).where(RevisionRow.book_id == book_id)).all()
            if len(revisions) != 1:
                raise ValueError("Expected one exact self-authored revision")
            r = revisions[0]
            if (
                not r.approved
                or r.text_source != "authored"
                or r.source_kind != "synthetic_fixture"
            ):
                raise ValueError("Unauthorized source")
            pages = db.scalars(
                select(PageRow).where(PageRow.revision_id == r.id).order_by(PageRow.pdf_page_index)
            ).all()
            if [p.original_text for p in pages] != [p["text"] for p in pages_for(lang)]:
                raise ValueError("Self-authored content differs from frozen corpus")
            sources.checked_pdf(r)
            metadata.append({"book_id": book_id, "revision_id": r.id, "sha256": r.source_sha256})
    return metadata


def api_key() -> str:
    # Only read the backend key; never evaluate/source arbitrary .env shell text or log it.
    for name in ("ADHYAY_OPENAI_API_KEY", "OPENAI_API_KEY"):
        if value := os.environ.get(name):
            return value
    for line in (ROOT / ".env").read_text().splitlines():
        name, sep, value = line.partition("=")
        if sep and name.strip() in {"ADHYAY_OPENAI_API_KEY", "OPENAI_API_KEY"}:
            return value.strip().strip("\"'")
    raise ValueError("No backend OpenAI key configured")


def citations_valid(client, headers, answer) -> bool:
    for citation in answer["citations"]:
        revision = citation["revision_id"]
        canonical = client.get(
            f"/v1/catalog/citations/{citation['id']}",
            params={"revision_id": revision},
            headers=headers,
        )
        page = client.get(
            f"/v1/catalog/pages/{citation['source_page_id']}",
            params={"revision_id": revision},
            headers=headers,
        )
        if canonical.status_code != 200 or page.status_code != 200:
            return False
        canonical, page = canonical.json()["data"], page.json()["data"]
        fields = (
            "id",
            "source_page_id",
            "source_chunk_id",
            "book_id",
            "edition_id",
            "revision_id",
            "source_sha256",
            "page_text_sha256",
            "pdf_page_index",
            "printed_page_label",
            "span_start",
            "span_end",
            "quote",
        )
        if any(citation[k] != canonical[k] for k in fields):
            return False
        if (
            page["original_text"][citation["span_start"] : citation["span_end"]]
            != citation["quote"]
        ):
            return False
    by_id = {c["id"]: c["quote"] for c in answer["citations"]}
    return all(
        check(
            claim_content(
                c["text"],
                [
                    next(x["printed_page_label"] for x in answer["citations"] if x["id"] == k)
                    for k in c["citation_ids"]
                ],
            ),
            [by_id[k] for k in c["citation_ids"]],
        ).ok
        for c in answer["claims"]
    )


def without_amounts(value):
    """[value] with every money field removed: results are committed, amounts never are."""
    if isinstance(value, dict):
        return {
            k: without_amounts(v)
            for k, v in value.items()
            if not re.search(r"usd|cost|spent|budget", k)
        }
    if isinstance(value, list):
        return [without_amounts(v) for v in value]
    return value


def write_results(out: Path, report: dict) -> None:
    (out / "results.json").write_text(
        json.dumps(without_amounts(report), ensure_ascii=False, indent=2) + "\n"
    )


def run(
    out: Path,
    paid: bool = False,
    selected: set[str] | None = None,
    cap: Decimal | None = None,
) -> dict:
    """Free unless [paid]; a paid run is limited to [cap], authorized by the caller
    (main: spending.authorized_cap). A free run has a zero cap: any paid call is refused."""
    if paid and cap is None:
        raise SystemExit("A paid run needs an authorized cap")
    manifest = frozen_manifest()
    out.mkdir(parents=True, exist_ok=True)
    if (out / "results.json").exists():
        raise ValueError("Choose a new results directory; the shared spend ledger is never reset")
    os.environ["FIREBASE_AUTH_EMULATOR_HOST"] = AUTH
    sources.BLOB_DIR = BLOBS
    sessions = make_sessions(DATABASE)
    source_metadata = validate_sources(sessions)
    budget = Budget(make_sessions(LEDGER), cap if paid else Decimal(0), period=PERIOD)
    meter = Meter(budget, metering_log("phase-b2"))
    spent_before = budget.spent()
    recorded = RecordedClient(out, meter) if paid else None
    provider = (
        AuthoredTutor(
            api_key(),
            MODEL,
            meter,
            client=recorded,
            max_output_tokens=800,
            source_note="DEMONSTRATION CONTENT - self-authored, not NCTB.",
        )
        if paid
        else DeterministicTutor()
    )
    settings = Settings(
        env="development",
        database_url=DATABASE,
        demo_enabled=True,
        auth_mode="firebase_emulator",
        firebase_project_id="demo-adhyay-local",
        auth_emulator_host=AUTH,
        retrieval="hybrid",
        embedder="hash",
        tutor="demo",
        retrieval_k=2,
        blob_dir=str(BLOBS),
    )
    app = create_app(settings, provider=provider)
    original_lifespan = app.router.lifespan_context

    @asynccontextmanager
    async def lifespan(application):
        async with original_lifespan(application):
            try:
                yield
            finally:
                if recorded:
                    await recorded.client.aclose()

    app.router.lifespan_context = lifespan
    tracer = TraceRetrieval(app.state.retriever)
    app.state.retriever = tracer
    app.state.budget = budget
    # Real loopback HTTP + Firebase Admin, no injected principal/token verifier.
    server = uvicorn.Server(
        uvicorn.Config(app, host="127.0.0.1", port=18228, log_level="critical", access_log=False)
    )
    thread = threading.Thread(target=server.run, daemon=True)
    thread.start()
    for _ in range(100):
        if server.started:
            break
        if not thread.is_alive():
            raise RuntimeError("Audit API failed to start")
        time.sleep(0.05)
    if not server.started:
        raise RuntimeError("Audit API startup timeout")
    report = {
        "paid": paid,
        "model": MODEL if paid else "deterministic_demo",
        "sources": source_metadata,
        "manifest_sha256": hashlib.sha256(MANIFEST.read_bytes()).hexdigest(),
        "rows": [],
    }
    cases = [
        {**q, "id": f"demo-{q['n']:02}", "suite": "instructor"}
        for q in manifest["instructor_questions"]
    ]
    cases += [
        {**q, "lang": "bn", "expect": "refuse", "suite": "off_topic"}
        for q in manifest["off_topic_banglish"]
    ]
    if selected:
        if selected - {q["id"] for q in cases}:
            raise ValueError("Unknown frozen question IDs")
        cases = [q for q in cases if q["id"] in selected]
    page_of = {lang: {p["topic"]: str(p["index"] + 1) for p in pages_for(lang)} for lang in BOOK}
    try:
        with httpx.Client(base_url="http://127.0.0.1:18228", timeout=45, trust_env=False) as client:
            auths = {}
            for role in ("instructor", "off_topic"):
                response = httpx.post(
                    f"http://{AUTH}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=emulator-only",
                    json={"returnSecureToken": True},
                )
                response.raise_for_status()
                auths[role] = {"Authorization": "Bearer " + response.json()["idToken"]}
            owned_sessions = {}
            for suite, headers in auths.items():
                for lang, (book_id, _, _) in BOOK.items():
                    with sessions() as db:
                        r = db.scalar(select(RevisionRow).where(RevisionRow.book_id == book_id))
                        chapters = db.scalars(
                            select(ChapterRow.id).where(ChapterRow.revision_id == r.id)
                        ).all()
                        scope = scope_for(r, chapters).model_dump(mode="json")
                    response = client.post(
                        "/v1/tutor/sessions",
                        json={"scope": scope, "mode": "explain"},
                        headers={**headers, "Idempotency-Key": f"b2-session-{suite}-{lang}"},
                    )
                    response.raise_for_status()
                    owned_sessions[suite, lang] = response.json()["data"]["id"]
            for q in cases:
                if recorded and recorded.halt:
                    report["halted"] = (
                        "Provider usage unavailable or transport failure; no further paid calls"
                    )
                    break
                meter.question_id = q["id"]
                prior = len(recorded.calls) if recorded else 0
                prior_meter = len(meter.calls)
                start = time.monotonic()
                headers = auths[q["suite"]]
                path = f"/v1/tutor/sessions/{owned_sessions[q['suite'], q['lang']]}/turns"
                request = {"question": q["q"], "language": q["lang"]}
                key = "b2-turn-" + q["id"]
                response = client.post(
                    path, json=request, headers={**headers, "Idempotency-Key": key}
                )
                row = {
                    **q,
                    "http_status": response.status_code,
                    "retrieval": tracer.last,
                    "openai_called": bool(recorded and len(recorded.calls) > prior),
                    "calls": meter.calls[prior_meter:],
                    "latency_ms": round((time.monotonic() - start) * 1000),
                    "expected_behavior": False,
                    "citation_valid": None,
                }
                if response.status_code == 202:
                    accepted = response.json()["data"]
                    stream = client.get(accepted["events_path"], headers=headers)
                    stream.raise_for_status()
                    events = [
                        json.loads(line[6:])
                        for line in stream.text.splitlines()
                        if line.startswith("data: ")
                    ]
                    answer = events[-1]["data"]
                    pages = sorted({c["printed_page_label"] for c in answer["citations"]}, key=int)
                    valid = citations_valid(client, headers, answer)
                    expected = q["expect"]
                    want = (
                        expected.split()[1]
                        if expected.startswith("page ")
                        else page_of[q["lang"]].get(expected)
                    )
                    ok = (
                        answer["answer_status"] in {"not_found", "unsupported"}
                        and not answer["citations"]
                        if expected == "refuse"
                        else answer["answer_status"] == "grounded" and want in pages
                    )
                    row.update(
                        answer=answer,
                        cited_pages=pages,
                        citation_valid=valid,
                        event_status=events[-1]["status"],
                        expected_behavior=bool(ok and valid),
                        refusal_stage=("pre_generation" if not row["openai_called"] else "model")
                        if answer["answer_status"] != "grounded"
                        else None,
                    )
                    # Same-key POST + SSE resume must never regenerate or spend again.
                    spent = budget.spent()
                    replay = client.post(
                        path, json=request, headers={**headers, "Idempotency-Key": key}
                    )
                    resume = client.get(
                        accepted["events_path"],
                        headers={**headers, "Last-Event-ID": str(events[-2]["sequence"])},
                    )
                    wrong = auths["off_topic" if q["suite"] == "instructor" else "instructor"]
                    denial = client.get(accepted["events_path"], headers=wrong)
                    assert (
                        replay.json()["data"]["id"] == accepted["id"] and resume.status_code == 200
                    )
                    assert denial.status_code == 404 and budget.spent() == spent
                    row["idempotency_sse_owner_checks"] = "pass"
                else:
                    row["error"] = response.json().get("error", {}).get("code", "http_error")
                    row["refusal_stage"] = (
                        "post_generation_verification" if row["openai_called"] else "request_error"
                    )
                if recorded and any(
                    c["status"].startswith("error") or c["status"] == "refused_by_cap"
                    for c in row["calls"]
                ):
                    recorded.halt = True
                report["rows"].append(row)
                write_results(out, report)
                print(
                    q["id"],
                    response.status_code,
                    "PASS" if row["expected_behavior"] else "FAIL",
                    "paid" if row["openai_called"] else "free",
                    flush=True,
                )
    finally:
        server.should_exit = True
        thread.join(timeout=10)
    write_results(out, report)
    # Shown to the operator only; never written to the results.
    print("Ledger: spent this run", budget.spent() - spent_before, flush=True)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--run", action="store_true", help="Paid run, within --cap-usd (otherwise free)"
    )
    parser.add_argument("--cap-usd", help="this run's cap; required with --run, no default")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument(
        "--ids", help="Only these comma-separated frozen IDs; same cumulative ledger"
    )
    args = parser.parse_args()
    cap = (
        authorized_cap(args.cap_usd, "ADHYAY_PHASE_B2_APPROVED_CAP_USD", os.environ)
        if args.run
        else None
    )
    report = run(args.out, args.run, set(args.ids.split(",")) if args.ids else None, cap)
    print(
        f"Expected behavior: {sum(r['expected_behavior'] for r in report['rows'])}/{len(report['rows'])}"
    )


if __name__ == "__main__":
    main()
