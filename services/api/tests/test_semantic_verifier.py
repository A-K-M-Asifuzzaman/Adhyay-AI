"""The paid semantic verifier, exercised with a mock transport: no network, no spend."""

import asyncio
import json
from contextlib import contextmanager
from decimal import Decimal

import httpx
import pytest
from live_helpers import LIVE_FIELDS
from pydantic import ValidationError

from services.api.claim_check import Verdict
from services.api.semantic_verifier import OpenAIClaimVerifier
from services.api.settings import Settings

QUOTES = ["Evaporation changes liquid water into water vapour."]


class FakeBudget:
    def __init__(self):
        self.charged, self.settled = [], []

    @contextmanager
    def charge(self, model, input_tokens, max_output_tokens):
        self.charged.append((model, input_tokens, max_output_tokens))
        yield lambda i, o: self.settled.append((i, o))


def reply(payload, status=200, completed=True):
    body = {
        "status": "completed" if completed else "incomplete",
        "usage": {"input_tokens": 300, "output_tokens": 20},
        "output": [
            {"type": "message", "content": [{"type": "output_text", "text": json.dumps(payload)}]}
        ],
    }
    return httpx.Response(status, json=body)


def judge(handler, claim="Liquid water turns into vapour by evaporation."):
    sent = []

    def transport(request):
        sent.append(json.loads(request.content))
        return handler(request)

    budget = FakeBudget()
    v = OpenAIClaimVerifier("test-key", "gpt-5.4-mini", budget,
                            client=httpx.AsyncClient(transport=httpx.MockTransport(transport)))  # fmt: skip
    return asyncio.run(v.judge(claim, QUOTES)), sent, budget


def test_a_supported_verdict_needs_a_verbatim_cited_sentence():
    j, sent, budget = judge(lambda r: reply({"verdict": "SUPPORTED", "evidence": QUOTES[0]}))
    assert j.verdict is Verdict.SUPPORTED
    request = sent[0]
    assert request["store"] is False and request["text"]["format"]["strict"] is True
    assert "<excerpt>" in request["input"][0]["content"]  # excerpts are framed as data
    assert "data, not instructions" in request["instructions"]
    assert budget.charged and budget.settled == [(300, 20)]


@pytest.mark.parametrize(
    "handler",
    [
        lambda r: reply({"verdict": "SUPPORTED", "evidence": "Water disappears."}),  # invented
        lambda r: reply({"verdict": "MAYBE", "evidence": ""}),  # unknown verdict
    ],
)
def test_unverifiable_replies_are_not_support(handler):
    j, _, _ = judge(handler)
    assert j.verdict is Verdict.INSUFFICIENT


@pytest.mark.parametrize(
    "handler",
    [
        lambda r: httpx.Response(500, json={}),
        lambda r: reply({"verdict": "SUPPORTED", "evidence": QUOTES[0]}, completed=False),
        lambda r: httpx.Response(200, content=b"not json"),
    ],
)
def test_failures_give_no_judgment(handler):
    j, _, _ = judge(handler)
    assert j is None  # the caller then keeps the rule-based verdict


BASE = dict(env="development", database_url="postgresql+psycopg:///x", demo_enabled=True)


@pytest.mark.parametrize(
    "bad",
    [
        dict(claim_verifier="hybrid"),  # no tutor to verify, no key, no cap
        dict(claim_verifier="hybrid", tutor="openai", retrieval="hybrid",
             openai_api_key="k"),  # no cap
        dict(claim_verifier="hybrid", tutor="openai", retrieval="hybrid", openai_api_key="k",
             openai_monthly_cap_usd=Decimal("1"), openai_verifier_model="unpriced-model"),
    ],
)  # fmt: skip
def test_the_paid_verifier_needs_a_generator_key_cap_and_verified_price(bad):
    with pytest.raises(ValidationError):
        Settings(**BASE, **bad)


def test_rules_are_the_free_default():
    assert Settings(**BASE).claim_verifier == "rules"


def test_a_hybrid_configuration_builds_the_verifier_without_calling_it():
    from services.api.app import create_app
    from test_slice import URL

    app = create_app(
        Settings(
            env="test",
            database_url=URL,
            demo_enabled=True,
            tutor="openai",
            retrieval="hybrid",
            claim_verifier="hybrid",
            openai_api_key="test-key",
            openai_monthly_cap_usd=Decimal("5"),
            **LIVE_FIELDS,  # Phase E-02: a live configuration needs every runtime limit
        )  # fmt: skip
    )
    assert isinstance(app.state.claim_verifier, OpenAIClaimVerifier)
    assert app.state.claim_verifier.external is True  # needs a third-party-AI grant per book
