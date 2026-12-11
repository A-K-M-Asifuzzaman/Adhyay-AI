"""Per-call verifier records stay attached to their own claim under concurrency (Phase E-01),
and the change leaves every semantic decision as it was."""

import asyncio
import json
import re
from decimal import Decimal
from pathlib import Path

import httpx
import pytest

from scripts.eval.paid_semantic_eval import RunBudget, record_key
from services.api.claim_check import Verdict
from services.api.semantic_verifier import OpenAIClaimVerifier, digest

ROOT = Path(__file__).resolve().parents[3]
EVIDENCE = ROOT / "docs/qa-01-r5/evidence"
DEV = ROOT / "services/api/tests/fixtures/claim_support"


def reply(raw, *, status="completed", usage=(100, 10), rid="resp"):
    content = [{"type": "output_text", "text": json.dumps(raw)}] if raw is not None else []
    return httpx.Response(200, json={
        "id": rid, "status": status, "model": "gpt-5.4-mini-test",
        "usage": {"input_tokens": usage[0], "output_tokens": usage[1]},
        "output": [{"type": "message", "content": content}]})  # fmt: skip


def verifier(handler, cap="1"):
    return OpenAIClaimVerifier(
        "test-key",
        "gpt-5.4-mini",
        RunBudget(Decimal(cap)),
        client=httpx.AsyncClient(transport=httpx.MockTransport(handler)),
    )


def test_concurrent_judgments_keep_their_own_records():
    claims = [f"Claim number {n} about water." for n in range(12)]
    quote = "Water boils at one hundred degrees."

    async def handler(request):
        text = json.loads(request.content)["input"][0]["content"]
        n = int(re.search(r"Claim number (\d+)", text).group(1))
        await asyncio.sleep((12 - n) * 0.003)  # later claims finish first: completions interleave
        verdict = ["SUPPORTED", "CONTRADICTED", "NOT_ENOUGH_INFO"][n % 3]
        return reply({"verdict": verdict, "evidence": quote if n % 3 == 0 else ""},
                     usage=(100 + n, 10 + n), rid=f"resp-{n}")  # fmt: skip

    v = verifier(handler)
    gate = asyncio.Semaphore(4)  # as judge_claims

    async def one(c):
        async with gate:
            return await v.judge_traced(c, [quote])

    results = asyncio.run(_gather(one, claims))
    ids = set()
    for n, (claim, (judgment, rec)) in enumerate(zip(claims, results)):
        assert rec["claim_digest"] == digest(claim, [quote])
        assert rec["response_id"] == f"resp-{n}"
        assert (rec["input_tokens"], rec["output_tokens"]) == (100 + n, 10 + n)
        expected = [Verdict.SUPPORTED, Verdict.CONTRADICTED, Verdict.INSUFFICIENT][n % 3]
        assert judgment.verdict is expected
        ids.add(rec["request_id"])
    assert len(ids) == len(claims)  # every request has its own identifier


async def _gather(one, claims):
    return await asyncio.gather(*(one(c) for c in claims))


QUOTE = ["Evaporation changes liquid water into water vapour."]
CASES = [
    ({"verdict": "SUPPORTED", "evidence": QUOTE[0]}, {}, Verdict.SUPPORTED),
    ({"verdict": "SUPPORTED", "evidence": "Not in the excerpt at all."}, {}, Verdict.INSUFFICIENT),
    ({"verdict": "CONTRADICTED", "evidence": ""}, {}, Verdict.CONTRADICTED),
    ({"verdict": "MAYBE", "evidence": ""}, {}, Verdict.INSUFFICIENT),
    ({"verdict": "SUPPORTED", "evidence": QUOTE[0]}, {"status": "incomplete"}, None),
    (None, {}, None),
]


@pytest.mark.parametrize("raw,kw,expected", CASES)
def test_judge_and_judge_traced_agree(raw, kw, expected):
    v = verifier(lambda request: reply(raw, **kw))
    a = asyncio.run(v.judge("Liquid water turns into vapour.", QUOTE))
    b, rec = asyncio.run(v.judge_traced("Liquid water turns into vapour.", QUOTE))
    assert a == b and (a.verdict if a else None) is expected
    assert v.last["claim_digest"] == rec["claim_digest"] and "test-key" not in json.dumps(rec)


@pytest.mark.parametrize("status", [500, 401, 429])
def test_http_errors_are_no_judgment_with_their_status(status):
    v = verifier(lambda request: httpx.Response(status, json={}))
    j, rec = asyncio.run(v.judge_traced("Liquid water turns into vapour.", QUOTE))
    assert j is None and rec["http_status"] == status and rec["error"] == "HTTPStatusError"


def test_a_budget_refusal_sends_nothing():
    calls = []
    v = verifier(lambda request: calls.append(1) or reply({"verdict": "SUPPORTED"}), cap="0")
    j, rec = asyncio.run(v.judge_traced("Liquid water turns into vapour.", QUOTE))
    assert j is None and rec["sent"] is False and rec["error"] == "BudgetExceeded" and not calls


def _stored():
    sets = {
        "e1": ("gpt-5.4-mini", [DEV / f for f in
               ("dev.jsonl", "heldout.jsonl", "r2_independent.jsonl", "r3_consumed.jsonl", "r4_dev.jsonl")]),
        "e1b": ("gpt-5-mini", [DEV / f for f in
                ("dev.jsonl", "heldout.jsonl", "r2_independent.jsonl", "r3_consumed.jsonl", "r4_dev.jsonl")]),
        "e2": ("gpt-5.4-mini", [ROOT / "docs/qa-01-r4/evidence/r4_final_eval.jsonl"]),
    }  # fmt: skip
    for name, (model, paths) in sets.items():
        records = json.loads((EVIDENCE / f"{name}-records.json").read_text())
        seen = set()
        for path in paths:
            for line in path.read_text().splitlines():
                row = json.loads(line)
                key = record_key(model, row)  # duplicate claims across sets share one record
                if key in records and key not in seen:
                    seen.add(key)
                    yield name, row, records[key]


def test_replaying_every_stored_reply_reproduces_its_verdict():
    """The consumed benchmark is not re-run: each stored reply is fed back offline."""
    replayed = 0
    for name, row, rec in _stored():
        last = rec["attempts"][-1]
        raw = last.get("raw")

        def handler(request, raw=raw, last=last):
            if last.get("http_status") not in (None, 200):
                return httpx.Response(last["http_status"], json={})
            return reply(raw, status=last.get("status") or "completed")

        j, _ = asyncio.run(verifier(handler).judge_traced(row["claim"], row["evidence"]))
        assert (j.verdict.value if j else None) == rec["verdict"], (name, row["id"])
        if j:
            assert j.evidence == rec["evidence"], (name, row["id"])
        replayed += 1
    assert replayed == 373 + 373 + 174
