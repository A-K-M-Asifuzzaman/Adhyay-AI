"""The paid evaluation runner's limits, checked offline with a fake verifier (QA-01-R5)."""

import asyncio
from decimal import Decimal

import pytest

from scripts.eval.paid_semantic_eval import RunBudget, analyse, evaluate, gates
from services.api.claim_check import Verdict
from services.api.openai_tutor import BudgetExceeded
from services.api.semantic_verifier import Judgment

EVAP = "Evaporation changes liquid water into water vapour."


def row(i, claim, label="supported", lang="en"):
    return {"id": f"t{i}", "lang": lang, "label": label, "claim": claim, "evidence": [EVAP]}


class Fake:
    def __init__(self, outcomes, budget=None, failure=None):
        self.outcomes, self.calls, self.budget = list(outcomes), 0, budget
        self.failure = failure or {"error": "ReadTimeout"}  # transient by default

    async def judge(self, claim, quotes):
        self.calls += 1
        if self.budget is not None:
            try:
                with self.budget.charge("gpt-5.4-mini", 400, 200) as settle:
                    settle(380, 30)
            except BudgetExceeded:
                self.last = {"sent": False, "error": "BudgetExceeded", "latency_ms": 0}
                return None
        out = self.outcomes.pop(0) if self.outcomes else None
        self.last = {"sent": True, "model": "gpt-5.4-mini-test", "input_tokens": 380, "output_tokens": 30,
                     "latency_ms": 900, **({"raw": {"verdict": "SUPPORTED", "evidence": EVAP}} if out else self.failure)}  # fmt: skip
        return out


async def nosleep(_):
    return None


def run(rows, fake, max_requests, records=None, budget=None):
    records = {} if records is None else records
    used, complete = asyncio.run(
        evaluate(
            rows, fake, budget or RunBudget(Decimal("1")), max_requests, records, "m", sleep=nosleep
        )
    )
    return used, complete, records


OK = Judgment(Verdict.SUPPORTED, EVAP)
ROWS = [
    row(1, "Liquid water turns into vapour by evaporation."),
    row(2, "Evaporation makes vapour from liquid water."),
]


def test_retries_count_against_the_request_limit_and_an_unfinished_run_is_incomplete():
    used, complete, records = run(ROWS, Fake([None, None, OK]), max_requests=3)
    assert used == 3 and complete is False  # row 1: 2 attempts (both failed); row 2: 1 attempt
    assert (
        records[next(iter(records))]["verdict"] is None
        and len(records[next(iter(records))]["attempts"]) == 2
    )


def test_the_limit_stops_before_every_claim_is_judged():
    used, complete, _ = run(ROWS, Fake([OK, OK]), max_requests=1)
    assert used == 1 and complete is False


def test_a_budget_refusal_is_not_retried():
    budget = RunBudget(Decimal("0.0001"))  # below one worst-case reservation
    fake = Fake([OK, OK], budget)
    used, complete, _ = run(ROWS, fake, max_requests=10, budget=budget)
    assert complete is False and budget.spent == 0
    assert used == 2  # one attempt per claim, no retry after a budget refusal


def test_reruns_pay_only_for_claims_without_a_successful_judgment():
    used, _, records = run(ROWS, Fake([OK, None, None]), max_requests=10)
    assert used == 3
    used2, complete2, _ = run(ROWS, Fake([OK]), max_requests=10, records=records)
    assert used2 == 1 and complete2 is True


def test_exact_sentences_need_no_request_but_stay_in_the_metrics_and_failures_are_counted():
    rows = [row(1, EVAP), row(2, "Liquid water turns into vapour by evaporation."),
            row(3, "Evaporation only happens at night.", "insufficient")]  # fmt: skip
    used, complete, records = run(rows, Fake([OK, None, None]), max_requests=10)
    assert used == 3  # rows 2 and 3 (row 3 failed twice); row 1 needed none
    result = analyse(rows, records, "m")
    hybrid = result["configs"]["hybrid"]["all"]["accepted"]
    assert hybrid["supported"][:2] == [2, 2] and hybrid["insufficient"][:2] == [0, 1]
    assert result["no_judgment"] == 1 and result["requests"] == 3 and result["failed_requests"] == 2
    assert set(gates(result)) == {"contradicted_accepted_le_4_of_83", "insufficient_accepted_le_2_of_25",
                                  "supported_accepted_ge_41_of_67", "usability_supported_ge_54_of_67"}  # fmt: skip


def test_the_budget_never_reserves_past_its_cap():
    b = RunBudget(Decimal("0.0020"))
    for _ in range(10):
        try:
            with b.charge("gpt-5.4-mini", 400, 200) as settle:
                settle(400, 200)  # worst case actually used
        except BudgetExceeded:
            break
    assert b.spent <= Decimal("0.0020")


@pytest.mark.parametrize("model", ["gpt-5.4-mini", "gpt-5-mini"])
def test_both_approved_models_have_a_verified_price(model):
    from services.api.openai_tutor import PRICING

    assert model in PRICING


def test_a_completed_but_unusable_reply_is_not_regenerated():
    fake = Fake([None, OK], failure={"error": "ValueError", "http_status": 200})
    used, complete, _ = run(ROWS[:1], fake, 10)
    assert used == 1 and complete is False  # malformed model output counts; no second request


def test_a_permanent_error_stops_the_run():
    from scripts.eval.paid_semantic_eval import PermanentError

    with pytest.raises(PermanentError):
        run(ROWS, Fake([None], failure={"error": "HTTPStatusError", "http_status": 401}), 10)


def test_a_rate_limit_is_retried_once():
    fake = Fake([None, OK], failure={"error": "HTTPStatusError", "http_status": 429})
    used, complete, _ = run(ROWS[:1], fake, 10)
    assert used == 2 and complete is True
