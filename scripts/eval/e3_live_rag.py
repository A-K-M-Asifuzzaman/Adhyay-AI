"""E3: live end-to-end AI Teacher evaluation on the self-authored books (QA-01-R5).
REFUSES TO RUN WITHOUT EXPLICIT APPROVAL. Never point it at the instructor database.

usage: ADHYAY_PAID_EVAL_APPROVED=yes OPENAI_API_KEY=... PYTHONPATH=. python scripts/eval/e3_live_rag.py \
           --db adhyay_qa01r1_demo --out docs/qa-01-r5/evidence/e3-records.json

The real tutor API runs in process (session -> turn -> events): hybrid retrieval with the free
hash embedder, OpenAI generation and the hybrid claim verifier, against a disposable database
whose only books are the three self-authored ones (each with a recorded third-party-AI grant for
OpenAI). One in-memory budget is shared by generation and verification: worst case reserved
before every request, a combined cap, and separate request limits for generation and
verification. Turns are not retried; a failure is recorded as an operational failure.
"""

import argparse
import json
import os
import sys
import time
from contextlib import contextmanager
from decimal import Decimal

from fastapi.testclient import TestClient

from services.api.openai_tutor import BudgetExceeded, cost

QUESTIONS = "docs/qa-01-r4/evidence/e3_live_questions.jsonl"
BOOKS = {
    "en": ("demo-selfauthored-en", "demo-selfauthored-en-3f64bce79624", "english"),
    "bn": ("demo-selfauthored-bn", "demo-selfauthored-bn-e3c08b58a5d0", "bangla"),
}


class SharedBudget:
    """Reserve-then-settle with a combined cap and per-kind request limits."""

    def __init__(self, cap: Decimal, limits: dict[str, int]):
        self.cap, self.spent, self.limits = cap, Decimal(0), limits
        self.requests = {k: 0 for k in limits}
        self.cost = {k: Decimal(0) for k in limits}

    def for_kind(self, kind: str):
        budget = self

        class View:
            @contextmanager
            def charge(self, model, input_tokens, max_output_tokens):
                worst = cost(model, input_tokens, max_output_tokens)
                if (
                    budget.requests[kind] >= budget.limits[kind]
                    or budget.spent + worst > budget.cap
                ):
                    raise BudgetExceeded(model)
                budget.requests[kind] += 1
                budget.spent += worst
                actual = []
                yield lambda i, o: actual.append(cost(model, i, o))
                if actual:
                    budget.spent += actual[-1] - worst
                    budget.cost[kind] += actual[-1]

        return View()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--blobs", required=True, help="the disposable stack's PDF blob directory")
    ap.add_argument("--cap", type=Decimal, required=True, help="the owner-approved cap")
    ap.add_argument(
        "--mock", action="store_true", help="local mock transport: no request leaves the machine"
    )
    args = ap.parse_args()
    if not args.mock and os.environ.get("ADHYAY_PAID_EVAL_APPROVED") != "yes":
        sys.exit("Not approved.")
    if "instructor" in args.db:
        sys.exit("Refusing the instructor database.")
    key = (
        "mock-key"
        if args.mock
        else (os.environ.get("OPENAI_API_KEY") or sys.exit("OPENAI_API_KEY is not set"))
    )

    from services.api.app import create_app
    from services.api.identity import Principal
    from services.api.settings import Settings

    settings = Settings(
        env="test", database_url=f"postgresql+psycopg:///{args.db}", demo_enabled=True,
        tutor="openai", retrieval="hybrid", embedder="hash", retrieval_k=4,
        claim_verifier="hybrid", openai_api_key=key, openai_monthly_cap_usd=args.cap,
        openai_model="gpt-5.4-mini", openai_verifier_model="gpt-5.4-mini", blob_dir=args.blobs,
        # Evaluation only: the runner's own SharedBudget does the accounting (below).
        live_activation="approved", independent_review_ref="evaluation-runner",
        openai_total_cap_usd=args.cap, openai_session_cap_usd=args.cap,
        ai_answers_per_learner_per_day=30, ai_concurrent_answers=1, openai_max_input_tokens=12000,
    )  # fmt: skip
    app = create_app(settings, lambda token: Principal(token))
    budget = SharedBudget(args.cap, {"generation": 30, "verification": 120})
    app.state.tutor_provider.budget = budget.for_kind("generation")
    app.state.claim_verifier.budget = budget.for_kind("verification")

    class RunnerLedger:  # the runtime ledger is bypassed: SharedBudget enforces this run's caps
        def reserve(self, *_):
            from types import SimpleNamespace

            return SimpleNamespace(row_id="", committed=Decimal(0))

        def settle(self, *_):
            pass

    app.state.ai_ledger = RunnerLedger()

    if args.mock:  # wiring check only: canned replies from a local transport
        import httpx

        def fake(request):
            body = json.loads(request.content)
            if body["text"]["format"]["name"] == "claim_verdict":
                text = {"verdict": "NOT_ENOUGH_INFO", "evidence": ""}
            else:
                text = {
                    "status": "grounded",
                    "claims": [{"text": "A mock generated claim.", "evidence": ["E1"]}],
                }
            return httpx.Response(200, json={"status": "completed", "model": "mock",
                                             "usage": {"input_tokens": 100, "output_tokens": 10},
                                             "output": [{"type": "message", "content": [
                                                 {"type": "output_text", "text": json.dumps(text)}]}]})  # fmt: skip

        for target in (app.state.tutor_provider, app.state.claim_verifier):
            target.client = httpx.AsyncClient(transport=httpx.MockTransport(fake))
    trace: dict = {}
    retriever, provider, verifier = (
        app.state.retriever,
        app.state.tutor_provider,
        app.state.claim_verifier,
    )
    original_retrieve, original_generate, original_judge = (
        retriever.retrieve,
        provider.generate,
        verifier.judge_traced,
    )

    async def retrieve(question, evidence):
        got = await original_retrieve(question, evidence)
        trace["retrieved"] = [{"page": e.page.printed_page_label, "block": e.block.id} for e in got]
        return got

    async def generate(question, language, evidence):
        t = time.perf_counter()
        try:
            answer = await original_generate(question, language, evidence)
        finally:
            trace["generation_ms"] = round((time.perf_counter() - t) * 1000)
        # This answer's own usage: None when no call was made (provider.last_usage would be stale).
        trace["generation_usage"] = answer.usage.model_dump() if answer.usage else None
        trace["candidate"] = {
            "status": answer.answer_status,
            "claims": [{"text": c.text, "cites": c.citation_ids} for c in answer.claims],
            "citations": {
                c.id: {"page": c.printed_page_label, "quote": c.quote} for c in answer.citations
            },
        }
        return answer

    async def judge(claim, quotes):
        # judge_traced returns this call's own record: safe under judge_claims' concurrency.
        j, call = await original_judge(claim, quotes)
        cites = (trace.get("candidate") or {}).get("citations", {})
        trace.setdefault("judgments", []).append(
            {"question_id": trace.get("question_id"), "claim_digest": call["claim_digest"],
             "evidence_ids": sorted(k for k, c in cites.items() if c["quote"] in quotes),
             "claim": claim, "verdict": j.verdict.value if j else None,
             "evidence": j.evidence if j else "", "call": call}
        )  # fmt: skip
        return j

    retriever.retrieve, provider.generate, verifier.judge = retrieve, generate, judge
    questions = [json.loads(line) for line in open(QUESTIONS)]
    out, run = [], f"{'mock' if args.mock else 'live'}{int(time.time())}"
    with TestClient(app, raise_server_exceptions=False) as c:
        for q in questions:
            trace.clear()
            trace["question_id"] = q["id"]
            book, revision, medium = BOOKS[q["lang"]]
            scope = {"revision_id": revision, "grade": 6, "medium": medium, "track": "general_secondary",
                     "edition_id": "demo-original-2026", "book_id": book,
                     "chapter_ids": [f"{revision}-science", f"{revision}-maths"]}  # fmt: skip
            h = {"Authorization": f"Bearer e3-{run}-{q['id']}"}
            t = time.perf_counter()
            s = c.post("/v1/tutor/sessions", json={"scope": scope, "mode": "explain"},
                       headers={**h, "Idempotency-Key": f"e3-session-{run}-{q['id']}"})  # fmt: skip
            final, status = None, s.status_code
            if s.status_code == 201:
                r = c.post(f"/v1/tutor/sessions/{s.json()['data']['id']}/turns",
                           json={"question": q["question"], "language": q["lang"]},
                           headers={**h, "Idempotency-Key": f"e3-turn-{run}-{q['id']}"})  # fmt: skip
                status = r.status_code
                if r.status_code == 202:
                    trace["turn_id"] = r.json()["data"]["id"]
                    ev = c.get(r.json()["data"]["events_path"], headers=h)
                    data = [
                        json.loads(x[5:]) for x in ev.text.splitlines() if x.startswith("data:")
                    ]
                    final = data[-1]["data"] if data else None
                else:
                    final = {"error": r.json().get("error")}
            out.append({**q, "http_status": status, "latency_ms": round((time.perf_counter() - t) * 1000),
                        "trace": dict(trace), "final": final})  # fmt: skip
            print(q["id"], status, (final or {}).get("answer_status"), flush=True)
            json.dump(out, open(args.out, "w"), ensure_ascii=False, indent=1)
    print("requests", budget.requests)
    print(
        "SPEND (report in chat only):",
        {k: f"{v:.6f}" for k, v in budget.cost.items()},
        f"total {budget.spent:.6f}",
    )


if __name__ == "__main__":
    main()
