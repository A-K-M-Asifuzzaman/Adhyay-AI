"""Advisory classifiers for offline evaluation only. No dependency from learner routes."""

import asyncio
import hashlib
import json
import math
from dataclasses import dataclass
from decimal import Decimal
from time import perf_counter
from typing import Protocol

import httpx
from pydantic import SecretStr

from services.api.ai_ledger import Ledger
from services.api.openai_tutor import BudgetExceeded

# Verified against docs.typesafe.ai (models, api/system-one, api/errors) on 4 Dec 2026:
# POST /v1/systemone with a bearer key; jev-1.14.0 is the current release (alias jev-latest);
# input is billed at USD 0.042 per million tokens, output is free; default context 64k tokens.
PROCESSOR = "typesafe"  # the processor a third_party_ai grant must name before excerpts are sent
JEV_ENDPOINT = "https://api.typesafe.ai/v1/systemone"
JEV_MODELS_URL = "https://api.typesafe.ai/v1/models"
JEV_MODEL = "jev-1.14.0"
JEV_MAX_BILLABLE_INPUT = 65_536  # use the published default-context bound, not an OpenAI tokenizer
JEV_STANDARD_INPUT_MTOKEN_USD = Decimal("0.042")
MAX_PAYLOAD_BYTES = 12_000
RETRYABLE = {429, 529}  # documented as not processed: retry once after a short, bounded delay
MAX_RETRY_DELAY_S = 2.0


def jev_price(model, input_tokens, _output_tokens):
    if model != JEV_MODEL:
        raise ValueError("Unknown Jev price or snapshot")
    return JEV_STANDARD_INPUT_MTOKEN_USD * input_tokens / 1_000_000


@dataclass(frozen=True)
class Choice:
    instruction: str
    options: dict[str, str]


@dataclass(frozen=True)
class DecisionCase:
    identifier: str
    language: str
    state: dict[str, str]
    choices: dict[str, Choice]

    def wire(self):
        return {
            "model": JEV_MODEL,
            "state": self.state,
            "questions": {
                key: {
                    "type": "choice",
                    "instructions": choice.instruction,
                    "criteria": choice.options,
                }
                for key, choice in self.choices.items()
            },
        }

    def payload(self) -> bytes:
        return json.dumps(
            self.wire(), sort_keys=True, ensure_ascii=False, separators=(",", ":")
        ).encode()

    @property
    def fingerprint(self) -> str:
        return hashlib.sha256(self.payload()).hexdigest()


@dataclass(frozen=True)
class Observation:
    labels: dict[str, str]
    confidence: dict[str, float | None]
    latency_ms: float
    input_tokens: int | None
    output_tokens: int | None
    cost_usd: Decimal | None
    available: bool


class DecisionProvider(Protocol):
    async def observe(self, case: DecisionCase) -> Observation: ...


def retry_delay(response: httpx.Response) -> float:
    """The server's retry-after, bounded; a short default when absent or unreadable."""
    try:
        return min(max(float(response.headers.get("retry-after", "1")), 0.0), MAX_RETRY_DELAY_S)
    except ValueError:
        return 1.0


def probability(value) -> bool:
    return type(value) in (int, float) and math.isfinite(value) and 0 <= value <= 1


def read_labels(body, criteria: dict[str, Choice]):
    answers = body["answers"]
    if body["model"] != JEV_MODEL or set(answers) != set(criteria):
        raise ValueError("Unexpected Jev snapshot or answer keys")
    labels, confidences = {}, {}
    for key, choice in criteria.items():
        answer = answers[key]
        outcome, confidence, scores = (
            answer["choice"],
            answer["confidence"],
            answer["probabilities"],
        )
        if (
            answer["type"] != "choice"
            or outcome not in choice.options
            or set(scores) != set(choice.options)
            or any(not probability(p) for p in scores.values())
            or abs(sum(scores.values()) - 1) > 0.02
            or (confidence is not None and not probability(confidence))
        ):
            raise ValueError("Invalid Jev choice")
        labels[key], confidences[key] = outcome, confidence
    return labels, confidences


class JevShadowProvider:
    def __init__(
        self,
        key: SecretStr,
        ledger: Ledger,
        approved_cases: dict[str, str],
        client: httpx.AsyncClient,
    ):
        self.key, self.ledger = key, ledger
        self.approved_cases, self.client = dict(approved_cases), client

    async def observe(self, case: DecisionCase) -> Observation:
        start = perf_counter()
        payload = case.payload()
        if (
            self.approved_cases.get(case.identifier) != hashlib.sha256(payload).hexdigest()
            or not 1 <= len(case.choices) <= 8
            or len(payload) > MAX_PAYLOAD_BYTES
        ):
            return Observation({}, {}, 0.0, None, None, None, False)
        allowance = None
        measured_input = output = None
        try:
            allowance = await asyncio.to_thread(
                self.ledger.reserve,
                "jev-shadow-f02",
                JEV_MODEL,
                case.identifier,
                once=True,
            )
            with allowance.charge(JEV_MODEL, JEV_MAX_BILLABLE_INPUT, 0) as settle:
                async with asyncio.timeout(5 + MAX_RETRY_DELAY_S + 5):
                    for attempt in (1, 2):
                        response = await self.client.post(
                            JEV_ENDPOINT,
                            content=payload,
                            follow_redirects=False,
                            headers={
                                "Authorization": f"Bearer {self.key.get_secret_value()}",
                                "Content-Type": "application/json",
                            },
                            timeout=5,
                        )
                        if response.status_code not in RETRYABLE or attempt == 2:
                            break
                        await asyncio.sleep(retry_delay(response))
                    response.raise_for_status()
                    if len(response.content) > 128_000:
                        raise ValueError("Oversized decision response")
                    body = response.json()
                labels, confidence = read_labels(body, case.choices)
                usage = body["usage"]
                i, o = usage["input_tokens"], usage["output_tokens"]
                if type(i) is not int or type(o) is not int or o < 0:
                    raise ValueError("Invalid Jev metering")
                settle(i, 0)  # output is observed but billed at zero
                measured_input, output = i, o
            return Observation(
                labels, confidence, (perf_counter() - start) * 1000, i, o, allowance.committed, True
            )
        except (httpx.HTTPError, TimeoutError, BudgetExceeded, KeyError, TypeError, ValueError):
            return Observation(
                {},
                {},
                (perf_counter() - start) * 1000,
                measured_input,
                output,
                allowance.committed if allowance else None,
                False,
            )
        finally:
            if allowance is not None:
                # Failed, unmeasured or cancelled calls retain their reserved amount.
                self.ledger.settle(allowance.row_id, allowance.committed)


async def list_account_models(key: SecretStr, client: httpx.AsyncClient) -> list[str]:
    """Read-only model discovery. Do not expose balances, responses or credentials."""
    async with asyncio.timeout(5):
        response = await client.get(
            JEV_MODELS_URL,
            follow_redirects=False,
            headers={"Authorization": f"Bearer {key.get_secret_value()}"},
        )
        response.raise_for_status()
        return sorted(row["name"] for row in response.json()["models"])
