# ruff: noqa: F811  (pytest fixtures imported from test_slice and test_runtime_budget)
"""F-02 Jev shadow adapter: offline only, approved cases only, every call reserved first.
All provider replies are local mocks; nothing leaves the machine."""

import asyncio
import json
from decimal import Decimal

import httpx
import pytest
from pydantic import SecretStr
from sqlalchemy import select

from services.api.ai_ledger import AiSpendRow, Ledger, Limits
from services.api.decision_shadow import (
    JEV_MAX_BILLABLE_INPUT,
    JEV_MODEL,
    Choice,
    DecisionCase,
    JevShadowProvider,
    jev_price,
)

from test_runtime_budget import sessions  # noqa: F401
from test_slice import engine  # noqa: F401

CHOICE = Choice("Does the passage answer it?", {"answers": "yes", "no": "no"})
CASE = DecisionCase("answerable:001-en", "en", {"question": "q", "passage": "p"}, {"a": CHOICE})


def limits(cap="1"):
    return Limits(
        total_usd=Decimal(cap), monthly_usd=Decimal(cap), session_usd=Decimal(cap),
        answers_per_day=100, concurrent=5, max_input_tokens=JEV_MAX_BILLABLE_INPUT,
        generation_model=JEV_MODEL, generation_output_tokens=0, verifier_model=None,
        verifier_output_tokens=0,
    )  # fmt: skip


def reply(choice="answers", model=JEV_MODEL, total=1.0, tokens=300):
    probs = {
        "answers": total if choice == "answers" else 0.0,
        "no": 0.0 if choice == "answers" else total,
    }
    return {
        "model": model,
        "answers": {"a": {"type": "choice", "choice": choice, "confidence": 0.9, "probabilities": probs}},
        "usage": {"input_tokens": tokens, "output_tokens": 3},
    }  # fmt: skip


def provider(sessions, handler, approved=None):
    calls = []

    async def transport(request):
        calls.append(request)
        return handler(len(calls))

    client = httpx.AsyncClient(transport=httpx.MockTransport(transport))
    ledger = Ledger(sessions, limits(), price=jev_price)
    approved = {CASE.identifier: CASE.fingerprint} if approved is None else approved
    return JevShadowProvider(SecretStr("test-key"), ledger, approved, client), calls


def rows(sessions):
    with sessions() as s:
        return list(s.scalars(select(AiSpendRow)))


def test_an_unapproved_case_is_never_sent_or_reserved(sessions):
    jev, calls = provider(sessions, lambda n: httpx.Response(200, json=reply()), approved={})
    o = asyncio.run(jev.observe(CASE))
    assert not o.available and not calls and not rows(sessions)


def test_a_valid_reply_is_parsed_and_settled_at_measured_input(sessions):
    jev, calls = provider(sessions, lambda n: httpx.Response(200, json=reply(tokens=300)))
    o = asyncio.run(jev.observe(CASE))
    assert o.available and o.labels == {"a": "answers"} and len(calls) == 1
    assert calls[0].headers["authorization"] == "Bearer test-key"
    [row] = rows(sessions)
    assert row.state == "settled" and row.charged_usd == jev_price(JEV_MODEL, 300, 0).quantize(
        Decimal("0.000001"), rounding="ROUND_CEILING"
    )


@pytest.mark.parametrize("bad", [reply(total=0.5), reply(model="jev-other"), {"answers": {}}])
def test_an_invalid_reply_is_unavailable_and_keeps_its_reservation(sessions, bad):
    jev, _ = provider(sessions, lambda n: httpx.Response(200, json=bad))
    o = asyncio.run(jev.observe(CASE))
    [row] = rows(sessions)
    assert not o.available and row.charged_usd == row.reserved_usd > 0


def test_one_bounded_retry_on_overload(sessions):
    statuses = iter([529, 200])
    jev, calls = provider(
        sessions,
        lambda n: httpx.Response(next(statuses), headers={"retry-after": "0"}, json=reply()),
    )
    assert asyncio.run(jev.observe(CASE)).available and len(calls) == 2


def test_repeated_overload_gives_up_after_one_retry(sessions):
    jev, calls = provider(sessions, lambda n: httpx.Response(429, headers={"retry-after": "0"}))
    assert not asyncio.run(jev.observe(CASE)).available and len(calls) == 2


def test_a_case_is_reserved_and_sent_at_most_once(sessions):
    jev, calls = provider(sessions, lambda n: httpx.Response(200, json=reply()))
    assert asyncio.run(jev.observe(CASE)).available
    assert not asyncio.run(jev.observe(CASE)).available and len(calls) == 1


def test_excerpts_are_withheld_without_a_typesafe_grant():
    from scripts.eval.f02_jev_shadow import build_cases

    row = {"id": "001-en", "question": "q", "language": "en", "book": "en", "category": "fact",
           "expected": ["1"], "served": ["1"], "ranking": ["1"]}  # fmt: skip
    cases, labels, baseline, blocked = build_cases(
        [row], [row], {("en", "1"): "page text"}, {"en": False, "bn": False}
    )
    assert blocked == {"answerable:001-en", "relevant:001-en"}
    sendable = [c for c in cases if c.identifier not in blocked]
    assert all("passage" not in json.dumps(c.state) for c in sendable)
    assert baseline["answerable:001-en"] == {"A": True, "B": True}  # local metrics regardless
    cases, _, _, blocked = build_cases(
        [row], [row], {("en", "1"): "page text"}, {"en": True, "bn": True}
    )
    assert not blocked
    assert {c.identifier.split(":")[0] for c in cases} == {"intent", "answerable", "relevant"}


def test_the_paid_runner_refuses_without_explicit_approval(monkeypatch, tmp_path):
    from types import SimpleNamespace

    from scripts.eval.f02_jev_shadow import run_paid

    monkeypatch.delenv("ADHYAY_JEV_SHADOW_APPROVED", raising=False)
    args = SimpleNamespace(
        cap=Decimal("0.01"), max_requests=1, approved=tmp_path, key_file=tmp_path
    )
    with pytest.raises(SystemExit, match="Not approved"):
        asyncio.run(run_paid(args, [CASE]))
