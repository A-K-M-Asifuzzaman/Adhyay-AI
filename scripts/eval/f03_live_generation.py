"""F-03: controlled live AI Teacher evaluation over the selected V2 retrieval (owner-approved).

    python -m scripts.eval.f03_live_generation --mode baseline|mock|live --out FILE \
        --blobs DIR --embedding Q --reranker R --entailment N [--cap C --key-file F]

The real tutor API runs in process (session -> turn -> events) against the disposable
evaluation database, whose only books are the two self-authored editions (their
third_party_ai grants name openai). Retrieval is the selected F-02 pipeline (Qwen + BM25,
bge cross-encoder, mDeBERTa premise check). Questions come from the frozen
docs/v2/f03/live-generation-questions.jsonl (90 = 30 intents x en/bn/banglish); follow-ups
reuse their parent's session.

- baseline: the free extractive tutor on the same retrieval (no network).
- mock: OpenAI provider and verifier wired to a local transport (no network).
- live: needs ADHYAY_PAID_EVAL_APPROVED=yes, an approved --cap, and a private key file.
  One shared budget reserves each request's worst case before it is sent; request limits
  90 generation / 360 verification (the preflight's 450). No retries. The run stops at the
  first displayed citation that is not on its cited page. This is an evaluation runner:
  it never enables learner-facing live answers (the learner live gate is unchanged).
Costs are printed to the console only (no money figures in the repository).
"""

import argparse
import json
import os
import re
import stat
import sys
import time
from decimal import Decimal
from pathlib import Path

from fastapi.testclient import TestClient

from scripts.eval.e3_live_rag import SharedBudget

QUESTIONS = Path("docs/v2/f03/live-generation-questions.jsonl")
DB = "adhyay_v2_eval"
APPROVED_CEILING = Decimal("4.70")  # the owner's approval for this experiment (chat, 9 Dec)
LIMITS = {"generation": 90, "verification": 360}


def read_key(path: str) -> str:
    p = Path(path)
    if p.stat().st_mode & (stat.S_IRWXG | stat.S_IRWXO) or "Adhyay-AI-v2" in str(p.resolve()):
        sys.exit("key-file must be a private (mode 600) file outside the repository")
    for line in p.read_text().splitlines():
        m = re.fullmatch(
            r"\s*(?:export\s+)?(?:ADHYAY_)?OPENAI_API_KEY\s*=\s*['\"]?([^'\"\s]+)", line
        )
        if m:
            return m.group(1)
    sys.exit("no OPENAI_API_KEY line in the key file")


def mock_transport():
    import httpx

    def fake(request):
        body = json.loads(request.content)
        if body["text"]["format"]["name"] == "claim_verdict":
            text = {"verdict": "NOT_ENOUGH_INFO", "evidence": ""}
        else:
            text = {"status": "grounded", "claims": [{"text": "A mock claim.", "evidence": ["E1"]}]}
        return httpx.Response(200, json={"status": "completed", "model": "mock",
                                         "usage": {"input_tokens": 100, "output_tokens": 10},
                                         "output": [{"type": "message", "content": [
                                             {"type": "output_text", "text": json.dumps(text)}]}]})  # fmt: skip

    return httpx.AsyncClient(transport=httpx.MockTransport(fake))


def citation_problems(final: dict, pages: dict[str, str]) -> list[str]:
    """Each displayed citation's quote must be printed on the page it names."""
    bad = []
    for c in (final or {}).get("citations", []):
        text = pages.get(c.get("printed_page_label"), "")
        if not c.get("quote") or " ".join(c["quote"].split()) not in " ".join(text.split()):
            bad.append(c.get("id", "?"))
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=["baseline", "mock", "live"], required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--blobs", required=True)
    ap.add_argument("--embedding", required=True)
    ap.add_argument("--reranker", required=True)
    ap.add_argument("--entailment", required=True)
    ap.add_argument("--cap", type=Decimal, default=Decimal(0))
    ap.add_argument("--key-file")
    ap.add_argument("--only", nargs="*", help="question ids (wiring checks only)")
    args = ap.parse_args()
    live = args.mode == "live"
    if live:
        if os.environ.get("ADHYAY_PAID_EVAL_APPROVED") != "yes":
            sys.exit("Not approved.")
        if not Decimal(0) < args.cap <= APPROVED_CEILING:
            sys.exit("The cap must be positive and within the owner's approved ceiling.")
        key = read_key(args.key_file or sys.exit("--key-file is required"))
    else:
        key = "mock-key"
    if os.environ.get("ADHYAY_DATABASE_URL", "") != f"postgresql+psycopg:///{DB}":
        sys.exit(f"Refusing: ADHYAY_DATABASE_URL must be the disposable {DB}")

    from services.api.app import create_app
    from services.api.identity import Principal
    from services.api.settings import Settings

    paid = args.mode != "baseline"
    cap = args.cap if live else Decimal(1)
    settings = Settings(
        env="test", database_url=os.environ["ADHYAY_DATABASE_URL"], demo_enabled=True,
        retrieval="multilingual", local_embedding_snapshot=args.embedding,
        local_reranker_snapshot=args.reranker, local_entailment_snapshot=args.entailment,
        blob_dir=args.blobs, log_level="WARNING",
        **(dict(
            tutor="openai", claim_verifier="hybrid", openai_api_key=key,
            openai_model="gpt-5.4-mini", openai_verifier_model="gpt-5.4-mini",
            openai_monthly_cap_usd=cap, openai_total_cap_usd=cap, openai_session_cap_usd=cap,
            # Evaluation runner only; SharedBudget below does this run's accounting.
            live_activation="approved", independent_review_ref="f03-owner-approved-evaluation",
            ai_answers_per_learner_per_day=90, ai_concurrent_answers=1,
            openai_max_input_tokens=12000,
        ) if paid else {}),
    )  # fmt: skip
    app = create_app(settings, lambda token: Principal(token))
    budget = SharedBudget(cap, dict(LIMITS))
    if paid:
        app.state.tutor_provider.budget = budget.for_kind("generation")
        app.state.claim_verifier.budget = budget.for_kind("verification")

        class RunnerLedger:  # bypassed: SharedBudget enforces this run's caps and limits
            def reserve(self, *_):
                from types import SimpleNamespace

                return SimpleNamespace(row_id="", committed=Decimal(0))

            def settle(self, *_):
                pass

        app.state.ai_ledger = RunnerLedger()
        if not live:
            for target in (app.state.tutor_provider, app.state.claim_verifier):
                target.client = mock_transport()

    calls: dict = {}
    provider, verifier = app.state.tutor_provider, app.state.claim_verifier
    if paid:
        gen0, judge0 = provider.generate, verifier.judge_traced

        async def generate(question, language, evidence):
            t = time.perf_counter()
            try:
                answer = await gen0(question, language, evidence)
            finally:
                calls["generation_ms"] = round((time.perf_counter() - t) * 1000)
            calls["generation_usage"] = answer.usage.model_dump() if answer.usage else None
            calls["candidate_claims"] = [c.text for c in answer.claims]
            return answer

        async def judge(claim, quotes):
            j, call = await judge0(claim, quotes)
            calls.setdefault("judgments", []).append(
                {
                    "claim": claim,
                    "verdict": j.verdict.value if j else None,
                    "usage": call.get("usage"),
                }
            )
            return j

        provider.generate, verifier.judge = generate, judge

    from services.api.db import make_sessions
    from services.api.reader import scope_for
    from scripts.eval.f02_retrieval import authorized_books

    with make_sessions(os.environ["ADHYAY_DATABASE_URL"])() as db:
        books = authorized_books(db)
        scopes, pages = {}, {}
        for lang, (r, chapters, records) in books.items():
            scopes[lang] = scope_for(r, [c.id for c in chapters]).model_dump(mode="json")
            pages[lang] = {e.page.printed_page_label: e.page.original_text for e in records}

    questions = [json.loads(line) for line in QUESTIONS.open()]
    if args.only:
        questions = [q for q in questions if q["id"] in args.only]
    run = f"{args.mode}{int(time.time())}"
    sessions, turns, out, stopped = {}, {}, [], None
    with TestClient(app, raise_server_exceptions=False) as c:
        for q in questions:
            calls.clear()
            parent = q["follow_up_of"]
            h = {"Authorization": f"Bearer f03-{run}-{(parent or q['id'])}"}
            t = time.perf_counter()
            if parent and parent in sessions:
                session = sessions[parent]
            else:
                s = c.post("/v1/tutor/sessions", json={"scope": scopes[q["book"]], "mode": "explain"},
                           headers={**h, "Idempotency-Key": f"s-{run}-{q['id']}"})  # fmt: skip
                session = s.json()["data"]["id"] if s.status_code == 201 else None
            sessions[q["id"]] = session
            final, status = None, None
            if session:
                body = {"question": q["question"], "language": q["answer_language"]}
                if parent and parent in turns:
                    body["follow_up_to"] = turns[parent]
                r = c.post(f"/v1/tutor/sessions/{session}/turns", json=body,
                           headers={**h, "Idempotency-Key": f"t-{run}-{q['id']}"})  # fmt: skip
                status = r.status_code
                if r.status_code == 202:
                    turns[q["id"]] = r.json()["data"]["id"]
                    ev = c.get(r.json()["data"]["events_path"], headers=h)
                    data = [
                        json.loads(x[5:]) for x in ev.text.splitlines() if x.startswith("data:")
                    ]
                    final = data[-1]["data"] if data else None
                else:
                    final = {"error": r.json().get("error")}
            bad = citation_problems(final, pages[q["book"]])
            out.append({**q, "http_status": status,
                        "latency_ms": round((time.perf_counter() - t) * 1000),
                        "calls": dict(calls), "citation_problems": bad, "final": final})  # fmt: skip
            print(q["id"], status, (final or {}).get("answer_status"), (final or {}).get("notice"),
                  "gen" if calls.get("generation_usage") else "-", flush=True)  # fmt: skip
            Path(args.out).write_text(json.dumps(out, ensure_ascii=False, indent=1))
            if bad:
                stopped = f"stopped: {q['id']} displayed a citation not on its page {bad}"
                print(stopped)
                break
    Path(args.out).write_text(
        json.dumps(
            {"mode": args.mode, "stopped": stopped, "requests": budget.requests, "records": out},
            ensure_ascii=False,
            indent=1,
        )  # fmt: skip
    )
    print("requests", budget.requests)
    if paid:
        print("SPEND (chat only):", {k: f"{v:.6f}" for k, v in budget.cost.items()},
              f"total {budget.spent:.6f}")  # fmt: skip


if __name__ == "__main__":
    main()
