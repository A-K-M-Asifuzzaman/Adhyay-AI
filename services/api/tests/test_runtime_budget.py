# ruff: noqa: F811  (pytest fixtures imported from test_slice)
"""Phase E-02: the persistent runtime ledger for live AI answers, and the extractive fallback.

Amounts here are synthetic test values, expressed in multiples of one answer's worst case.
Every provider reply is a local mock; nothing leaves the machine.
"""

import asyncio
import json
import re
from concurrent.futures import ThreadPoolExecutor
from datetime import date, timedelta
from decimal import Decimal
from types import SimpleNamespace

import httpx
import pytest
from sqlalchemy import create_engine, delete, select, text, update
from sqlalchemy.orm import sessionmaker

from services.api.ai_ledger import STALE, AiSpendRow, Ledger, LedgerBudget, Limits, LimitReached
from services.api.openai_tutor import BudgetExceeded, OpenAITutor, cost
from services.api.retrieval import HashEmbedder, HybridRetriever, VectorIndex
from services.api.schemas import Answer
from services.api.settings import Settings

from test_slice import URL, create_session, engine, events, headers  # noqa: F401
from test_slice import client as slice_client  # noqa: F401
from test_slice import connection  # noqa: F401

MODEL = "gpt-5.4-mini"
CLAIM = "Evaporation changes liquid water into water vapour."


def limits(**changes) -> Limits:
    base = dict(total_usd=Decimal(100), monthly_usd=Decimal(100), session_usd=Decimal(100),
                answers_per_day=100, concurrent=100, max_input_tokens=12000,
                generation_model=MODEL, generation_output_tokens=800,
                verifier_model=MODEL, verifier_output_tokens=200)  # fmt: skip
    return Limits(**(base | changes))


W = limits().answer_worst_case()


@pytest.fixture
def sessions(engine):  # noqa: F811
    made = sessionmaker(engine, expire_on_commit=False)

    def clean():
        with made() as s, s.begin():
            s.execute(delete(AiSpendRow))

    clean()
    yield made
    clean()


def rows(sessions):
    with sessions() as s:
        return s.scalars(select(AiSpendRow).order_by(AiSpendRow.created_at)).all()


def add_row(sessions, **values):
    base = dict(id=values.pop("id", None) or str(len(rows(sessions)) + 1).rjust(8, "0"),
                owner_uid="old", session_id="s", turn_key="k", month=date.today().replace(day=1),
                reserved_usd=W, state="settled")  # fmt: skip
    with sessions() as s, s.begin():
        s.add(AiSpendRow(**(base | values)))


# --- the ledger -----------------------------------------------------------------------------


def test_one_reservation_covers_generation_and_every_verification():
    expected = cost(MODEL, 12000, 800) + 4 * cost(MODEL, 12000, 200)
    assert W >= expected and W - expected < Decimal("0.000001")
    assert limits(verifier_model=None).answer_worst_case() < W


def test_concurrent_reservations_never_pass_the_total(sessions):
    ledger = Ledger(sessions, limits(total_usd=3 * W))

    def attempt(n):
        try:
            return ledger.reserve(f"learner-{n}", f"s{n}", f"k{n}")
        except LimitReached:
            return None

    with ThreadPoolExecutor(8) as pool:
        got = [a for a in pool.map(attempt, range(12)) if a]
    assert len(got) == 3
    assert sum(r.reserved_usd for r in rows(sessions)) <= 3 * W


def test_the_total_counts_every_month_and_refuses_when_exhausted(sessions):
    add_row(sessions, month=date(2026, 1, 1), reserved_usd=W, charged_usd=W)
    ledger = Ledger(sessions, limits(total_usd=W + W / 2))
    with pytest.raises(LimitReached) as refused:
        ledger.reserve("a", "s", "k")
    assert refused.value.reason == "ai_unavailable"


def test_the_monthly_ceiling_rolls_over(sessions):
    last_month = (date.today().replace(day=1) - timedelta(days=1)).replace(day=1)
    add_row(sessions, month=last_month, reserved_usd=W, charged_usd=W)
    ledger = Ledger(sessions, limits(monthly_usd=W, total_usd=3 * W))
    ledger.reserve("a", "s", "k")  # last month's spend does not count this month
    with pytest.raises(LimitReached):
        ledger.reserve("b", "s2", "k2")  # this month is now full


def test_the_daily_learner_limit_uses_server_time(sessions):
    ledger = Ledger(sessions, limits(answers_per_day=2))
    with sessions() as s, s.begin():
        old = s.scalar(select(text("now() - interval '25 hours'")))
    add_row(sessions, owner_uid="a", created_at=old)  # outside the 24 h window
    for n in range(2):
        a = ledger.reserve("a", f"s{n}", f"k{n}")
        ledger.settle(a.row_id, Decimal(0))
    with pytest.raises(LimitReached) as refused:
        ledger.reserve("a", "s9", "k9")
    assert refused.value.reason == "usage_limit"
    ledger.reserve("b", "s", "k")  # another learner is unaffected


def test_new_client_sessions_do_not_reset_the_session_ceiling(sessions):
    ledger = Ledger(sessions, limits(session_usd=2 * W))
    ledger.reserve("a", "tutor-session-1", "k1")
    ledger.reserve("a", "tutor-session-2", "k2")
    with pytest.raises(LimitReached) as refused:
        ledger.reserve("a", "tutor-session-3", "k3")
    assert refused.value.reason == "usage_limit"


def test_concurrency_counts_answers_in_flight_and_frees_stale_slots(sessions):
    ledger = Ledger(sessions, limits(concurrent=1))
    first = ledger.reserve("a", "s", "k")
    with pytest.raises(LimitReached) as refused:
        ledger.reserve("b", "s", "k")
    assert refused.value.reason == "ai_unavailable"
    with sessions() as s, s.begin():  # a crashed answer: still charged, no longer "in flight"
        s.execute(update(AiSpendRow).where(AiSpendRow.id == first.row_id)
                  .values(created_at=AiSpendRow.created_at - STALE - timedelta(seconds=1)))  # fmt: skip
    ledger.reserve("b", "s", "k")
    unsettled = [r for r in rows(sessions) if r.id == first.row_id][0]
    assert unsettled.state == "reserved" and unsettled.reserved_usd == W


def test_unmeasured_calls_keep_their_worst_case_and_measured_calls_settle(sessions):
    ledger = Ledger(sessions, limits())
    a = ledger.reserve("a", "s", "k")
    with a.charge(MODEL, 1000, 800) as settle:
        settle(400, 50)
    with pytest.raises(httpx.ConnectError):
        with a.charge(MODEL, 1000, 200):
            raise httpx.ConnectError("down")
    assert a.committed == cost(MODEL, 400, 50).quantize(
        Decimal("0.000001"), "ROUND_CEILING"
    ) + cost(MODEL, 1000, 200).quantize(Decimal("0.000001"), "ROUND_CEILING")
    ledger.settle(a.row_id, a.committed)
    assert rows(sessions)[0].charged_usd == a.committed and rows(sessions)[0].state == "settled"


@pytest.mark.parametrize(
    "model,inp,out", [(MODEL, 12001, 800), (MODEL, 100, 801), ("gpt-5.4", 100, 800)]
)
def test_an_allowance_refuses_requests_outside_the_approved_bounds(sessions, model, inp, out):
    a = Ledger(sessions, limits()).reserve("a", "s", "k")
    with pytest.raises(BudgetExceeded):
        with a.charge(model, inp, out):
            pass


def test_a_paid_call_outside_a_reservation_is_refused():
    with pytest.raises(BudgetExceeded):
        with LedgerBudget().charge(MODEL, 100, 800):
            pass


# --- settings: off by default, every limit required ---------------------------------------


LIVE = dict(env="test", database_url=URL, demo_enabled=True, tutor="openai", retrieval="hybrid",
            openai_api_key="k", claim_verifier="hybrid", live_activation="approved",
            independent_review_ref="review-1", openai_total_cap_usd="9", openai_monthly_cap_usd="5",
            openai_session_cap_usd="1", ai_answers_per_learner_per_day=25, ai_concurrent_answers=2,
            openai_max_input_tokens=12000)  # fmt: skip


def test_live_generation_is_off_by_default():
    from services.api.app import create_app

    s = Settings(env="test", database_url=URL, demo_enabled=True)
    assert s.tutor == "demo" and s.live_activation == "off"
    app = create_app(s, lambda t: None)
    assert app.state.ai_ledger is None and not getattr(app.state.tutor_provider, "external", False)


@pytest.mark.parametrize("change", [
    dict(live_activation="off"), dict(independent_review_ref=None), dict(independent_review_ref=" "),
    dict(openai_total_cap_usd=None), dict(openai_session_cap_usd=None), dict(openai_monthly_cap_usd=None),
    dict(ai_answers_per_learner_per_day=None), dict(ai_concurrent_answers=0),
    dict(openai_max_input_tokens=None), dict(openai_total_cap_usd="-1"),
    dict(openai_session_cap_usd="6"),  # session above monthly
    dict(openai_session_cap_usd="0.0001"),  # cannot cover one answer's worst case
    dict(embedder="openai"), dict(openai_api_key=None),
])  # fmt: skip
def test_missing_or_invalid_live_configuration_disables_paid_execution(change):
    with pytest.raises(ValueError):
        Settings(**(LIVE | change))


def test_a_complete_live_configuration_builds_a_ledger_and_sends_nothing():
    from services.api.app import create_app

    app = create_app(Settings(**LIVE), lambda t: None)
    assert app.state.ai_ledger is not None
    assert isinstance(app.state.tutor_provider.budget, LedgerBudget)
    assert isinstance(app.state.claim_verifier.budget, LedgerBudget)


# --- the turn: reservation, fallback, idempotency, authorisation ---------------------------


def grounded(request):
    label = re.search(r"\[(E\d+)\] " + re.escape(CLAIM), request["input"][0]["content"]).group(1)
    return {"status": "grounded", "claims": [{"text": CLAIM, "evidence": [label]}]}


def body(payload, status="completed", usage=(420, 60)):
    return {"status": status, "usage": {"input_tokens": usage[0], "output_tokens": usage[1]},
            "output": [{"type": "message", "content": [{"type": "output_text", "text": json.dumps(payload)}]}]}  # fmt: skip


def go_live(client, sessions, handler, ledger_limits=None, ledger="real"):
    seen = []

    async def recording(request):
        seen.append(request)
        out = handler(json.loads(request.content))
        return await out if asyncio.iscoroutine(out) else out

    app = client.app
    app.state.retriever = HybridRetriever(VectorIndex(HashEmbedder()))
    app.state.tutor_provider = OpenAITutor(
        "sk-test",
        MODEL,
        LedgerBudget(),
        httpx.AsyncClient(transport=httpx.MockTransport(recording)),
    )
    app.state.claim_verifier = None
    app.state.ai_ledger = {"real": Ledger(sessions, ledger_limits or limits()), "none": None}.get(
        ledger, ledger
    )
    return seen


def ask(client, key, question="What does evaporation do?"):
    sid = create_session(client, key="session-e02-0001").json()["data"]["id"]
    r = client.post(f"/v1/tutor/sessions/{sid}/turns", json={"question": question, "language": "en"},
                    headers=headers("a", key))  # fmt: skip
    assert r.status_code == 202, r.text
    values = events(client, r.json()["data"]["events_path"])
    return Answer.model_validate(values[-1]["data"]), values


def test_a_live_answer_is_reserved_settled_and_no_amount_reaches_the_learner(
    slice_client, sessions
):  # noqa: F811
    seen = go_live(slice_client, sessions, lambda r: httpx.Response(200, json=body(grounded(r))))
    answer, values = ask(slice_client, "turn-e02-live-01")
    assert answer.claims[0].support_status == "model_cited" and answer.notice is None
    assert {e["status"] for e in values} == {"live"} and len(seen) == 1
    assert answer.usage.provider == "openai" and answer.usage.cost_usd is None
    assert '"cost_usd": null' in json.dumps(values[-1]) and 'usd": "' not in json.dumps(values)
    (row,) = rows(sessions)
    assert row.state == "settled" and row.charged_usd == cost(MODEL, 420, 60).quantize(
        Decimal("0.000001"), "ROUND_CEILING"
    )


def test_a_duplicate_request_replays_without_a_new_reservation_or_call(slice_client, sessions):  # noqa: F811
    seen = go_live(slice_client, sessions, lambda r: httpx.Response(200, json=body(grounded(r))))
    first, _ = ask(slice_client, "turn-e02-dupe-01")
    again, _ = ask(slice_client, "turn-e02-dupe-01")
    assert first == again and len(seen) == 1 and len(rows(sessions)) == 1


def excerpts_only(answer: Answer, notice):
    return (answer.notice == notice and answer.claims
            and all(c.support_status == "excerpt_only" for c in answer.claims)
            and answer.citations)  # fmt: skip


@pytest.mark.parametrize("reason,ledger_limits", [
    ("ai_unavailable", limits(total_usd=W / 2)),
    ("ai_unavailable", limits(monthly_usd=W / 2)),
    ("usage_limit", limits(session_usd=W / 2)),
    ("usage_limit", limits(answers_per_day=0)),
    ("ai_unavailable", limits(concurrent=0)),
])  # fmt: skip
def test_a_refused_reservation_shows_the_textbook_and_sends_nothing(
    slice_client, sessions, reason, ledger_limits
):  # noqa: F811
    seen = go_live(
        slice_client, sessions, lambda r: httpx.Response(200, json=body(grounded(r))), ledger_limits
    )
    answer, values = ask(slice_client, "turn-e02-refused-1")
    assert excerpts_only(answer, reason) and not seen and not rows(sessions)
    assert {e["status"] for e in values} == {"mock"}  # nothing generated: never labelled live


def broken_ledger():
    return Ledger(sessionmaker(create_engine("postgresql+psycopg://127.0.0.1:1/none")), limits())


@pytest.mark.parametrize(
    "case",
    ["no_ledger", "ledger_down", "http_500", "http_401", "truncated", "malformed", "timeout"],
)
def test_live_failures_fall_back_to_the_textbook(slice_client, sessions, case):  # noqa: F811
    async def slow(_):
        await asyncio.sleep(2)

    handler = {
        "http_500": lambda r: httpx.Response(500, json={}),
        "http_401": lambda r: httpx.Response(401, json={}),
        "truncated": lambda r: httpx.Response(200, json=body(grounded(r), status="incomplete")),
        "malformed": lambda r: httpx.Response(200, json=body({"status": "grounded", "claims": [{"text": "x", "evidence": ["E99"]}]})),
        "timeout": lambda r: slow(r),
    }.get(case, lambda r: httpx.Response(200, json=body(grounded(r))))  # fmt: skip
    ledger = {"no_ledger": None, "ledger_down": broken_ledger()}.get(case, "real")
    seen = go_live(slice_client, sessions, handler, ledger=ledger)
    if case == "timeout":
        slice_client.app.state.tutor_provider.timeout_seconds = 0.3
    answer, _ = ask(slice_client, f"turn-e02-fail-{case}"[:40])
    assert excerpts_only(answer, "ai_unavailable")
    if case in ("no_ledger", "ledger_down"):
        assert not seen  # no accounting, no paid call
    else:
        (row,) = rows(sessions)  # the attempt is charged its worst case: it may be billed
        assert row.state == "settled" and row.charged_usd > 0


def test_an_unverifiable_generated_claim_is_replaced_by_the_textbook(slice_client, sessions):  # noqa: F811
    go_live(slice_client, sessions, lambda r: httpx.Response(200, json=body(
        {"status": "grounded", "claims": [{"text": "Evaporation only happens at night.",
                                           "evidence": [grounded(r)["claims"][0]["evidence"][0]]}]})))  # fmt: skip
    answer, values = ask(slice_client, "turn-e02-unverified")
    assert excerpts_only(answer, None)  # textbook words, no notice: the check rejected it
    assert "only happens at night" not in json.dumps(values)


def test_no_matching_evidence_abstains_without_a_reservation(slice_client, sessions):  # noqa: F811
    seen = go_live(slice_client, sessions, lambda r: httpx.Response(200, json=body(grounded(r))))
    answer, _ = ask(slice_client, "turn-e02-nothing-1", "Who painted the Mona Lisa in Florence?")
    assert answer.answer_status == "not_found" and not seen and not rows(sessions)


def test_fallback_never_bypasses_authorisation(slice_client, sessions, monkeypatch):  # noqa: F811
    from services.api import tutor

    seen = go_live(slice_client, sessions, lambda r: httpx.Response(200, json=body(grounded(r))),
                   limits(answers_per_day=0))  # fmt: skip
    monkeypatch.setattr(tutor, "may_send_to_ai", lambda r, processor, fresh=False: False)
    sid = create_session(slice_client, key="session-e02-0001").json()["data"]["id"]
    r = slice_client.post(f"/v1/tutor/sessions/{sid}/turns", json={"question": "What does evaporation do?",
                          "language": "en"}, headers=headers("a", "turn-e02-forbid1"))  # fmt: skip
    assert r.status_code == 403 and not seen and not rows(sessions)
    r = slice_client.post(f"/v1/tutor/sessions/{sid}/turns", json={"question": "x", "language": "en"},
                          headers={"Idempotency-Key": "turn-e02-noauth1"})  # fmt: skip
    assert r.status_code == 401


def test_a_cancelled_answer_keeps_its_in_flight_charge(sessions):
    from services.api import tutor

    ledger = Ledger(sessions, limits())
    started = asyncio.Event()

    class Hanging:
        external, timeout_seconds = True, 30

        async def generate(self, question, language, evidence):
            with LedgerBudget().charge(MODEL, 1000, 800):
                started.set()
                await asyncio.sleep(30)

    request = SimpleNamespace(app=SimpleNamespace(state=SimpleNamespace(
        tutor_provider=Hanging(), claim_verifier=None, ai_ledger=ledger)))  # fmt: skip

    async def run():
        task = asyncio.create_task(tutor.live_answer(
            request, "a", "s", "k", SimpleNamespace(question="q", language="en"), [object()]))  # fmt: skip
        await started.wait()
        task.cancel()
        with pytest.raises(asyncio.CancelledError):
            await task

    asyncio.run(run())
    (row,) = rows(sessions)
    assert row.state == "settled" and row.charged_usd == cost(MODEL, 1000, 800).quantize(
        Decimal("0.000001"), "ROUND_CEILING"
    )
