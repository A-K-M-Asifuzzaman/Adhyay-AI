"""Local generative AI Teacher: Qwen3.5 through Ollama on the Adhyay server's own machine.

Off by default. Enabled only with ADHYAY_TUTOR=local. The textbook excerpts go to an Ollama
server on a loopback address and nowhere else: a non-loopback URL is refused at start-up, so
no NCTB text reaches a hosted AI service. No key, no spend, no third-party grant.

Each answer tries the larger model first (Qwen3.5 9B), then the smaller one (Qwen3.5 2B) if
the first times out, is unreachable or replies with something unusable. If neither gives a
usable reply, the learner gets the textbook's own words with the `ai_unavailable` notice,
never an error. Whatever a model writes is still checked claim by claim against its cited
excerpts by `grounding.verify_answer` before it is shown (QA-01-R4): an unsupported sentence
makes the whole answer fall back to the excerpts.
"""

import asyncio
import json
import logging
from collections.abc import Sequence
from urllib.parse import urlsplit

import httpx

from services.api.grounding import Evidence, extractive_answer, make_citation
from services.api.openai_tutor import INSTRUCTIONS, LANGUAGES, SCHEMA, render
from services.api.schemas import Answer, Usage

LOOPBACK_HOSTS = {"127.0.0.1", "localhost", "::1"}
DEFAULT_URL = "http://127.0.0.1:11434"
DEFAULT_MODELS = ("qwen3.5:9b", "qwen3.5:2b")
PRICING_VERSION = "local-zero-v1"
# What one attempt may fail with; anything else is a bug and propagates.
FIRST_SHARE = 0.65  # of the generation budget for the first (larger) model
MIN_ATTEMPT_SECONDS = 3.0  # a model is not started with less time than this left
ATTEMPT_FAILURES = (httpx.HTTPError, ValueError, KeyError, TypeError, TimeoutError)

log = logging.getLogger("adhyay.local_tutor")


def loopback(url: str) -> str:
    """The URL, if it is http(s) on a loopback host; ValueError otherwise."""
    parts = urlsplit(url)
    if parts.scheme not in ("http", "https") or (parts.hostname or "") not in LOOPBACK_HOSTS:
        raise ValueError("The local tutor talks only to Ollama on a loopback address")
    return url.rstrip("/")


def parse_models(value: str | Sequence[str]) -> tuple[str, ...]:
    models = tuple(
        m.strip() for m in (value.split(",") if isinstance(value, str) else value) if m.strip()
    )
    if not models or len(models) > 3 or len(set(models)) != len(models):
        raise ValueError("Name one to three distinct local models, best first")
    return models


class LocalQwenTutor:
    # Text stays on this machine: no third-party processor, so no AI-processing grant is needed
    # beyond the learner's own copy (content_policy: local processing of a held copy).
    external = False
    processor = "local"

    def __init__(
        self,
        url: str = DEFAULT_URL,
        models: str | Sequence[str] = DEFAULT_MODELS,
        client: httpx.AsyncClient | None = None,
        generation_seconds: float = 25.0,
        max_output_tokens: int = 600,
        source_note: str | None = None,
        turn_seconds: float = 15.0,
    ):
        self.url = loopback(url)
        self.models = parse_models(models)
        # All models share one generation budget: the first gets most of it, a fallback the rest.
        self.generation_seconds = generation_seconds
        # The turn's overall bound (tutor.create_turn): retrieval and checks, plus generation.
        self.timeout_seconds = turn_seconds + generation_seconds
        self.client = client or httpx.AsyncClient(timeout=generation_seconds, trust_env=False)
        self.max_output_tokens = max_output_tokens
        self.source_note = source_note

    def limitations(self, model: str) -> list[str]:
        note = [self.source_note] if self.source_note else []
        return note + [
            f"AI-generated wording ({model}, running on the Adhyay server, not a cloud service) "
            "based only on the cited textbook excerpts. Each sentence was checked against its "
            "excerpts before being shown; it was not reviewed by a teacher, and the check can "
            "still miss mistakes."
        ]

    @staticmethod
    def usage(model: str, body: dict) -> Usage:
        return Usage(
            provider="local",
            model=model,
            input_tokens=int(body.get("prompt_eval_count") or 0),
            output_tokens=int(body.get("eval_count") or 0),
            cost_usd="0",
            pricing_version=PRICING_VERSION,
        )

    def abstain(self, language: str, usage: Usage | None = None) -> Answer:
        bangla = language == "bn"
        return Answer(
            usage=usage,
            answer_status="not_found",
            text=(
                "নির্বাচিত অধ্যায়ে এই প্রশ্নের উত্তর পাওয়া যায়নি।"
                if bangla
                else "The selected chapters do not answer this question."
            ),
            claims=[],
            citations=[],
            limitations=(
                self.limitations(usage.model)
                if usage is not None
                else ([self.source_note] if self.source_note else [])
                + [
                    "প্রাসঙ্গিক উৎস পাওয়া যায়নি; কোনো এআই মডেলকে প্রশ্নটি পাঠানো হয়নি।"
                    if bangla
                    else "No matching evidence; no AI model request was made."
                ]
            ),
        )

    async def ask(self, model, question, language, quotes, locations, seconds: float):
        """One structured, non-streamed chat call. Returns (parsed reply, raw body)."""
        request = {
            "model": model,
            "messages": [
                {"role": "system", "content": INSTRUCTIONS.format(language=LANGUAGES[language])},
                {"role": "user", "content": render("", question, quotes, locations)},
            ],
            "stream": False,
            "format": SCHEMA,
            # Qwen3.5's thinking trace is slow and never shown: answer directly.
            "think": False,
            "keep_alive": "30m",
            "options": {"temperature": 0, "seed": 0, "num_predict": self.max_output_tokens},
        }
        async with asyncio.timeout(seconds):
            r = await self.client.post(f"{self.url}/api/chat", json=request)
        r.raise_for_status()
        body = r.json()
        if body.get("done") is not True:
            raise ValueError("incomplete local reply")
        parsed = json.loads(body["message"]["content"])
        if not isinstance(parsed, dict) or parsed.get("status") not in ("grounded", "not_found"):
            raise ValueError("reply outside the schema")
        return parsed, body

    @staticmethod
    def claims_of(parsed: dict, labelled: dict) -> list[tuple[str, list[str]]]:
        """[(text, evidence ids)]; ValueError if a claim is empty or cites unknown evidence."""
        claims = parsed.get("claims")
        if not isinstance(claims, list) or len(claims) > 4:
            raise ValueError("claims outside the schema")
        out = []
        for claim in claims:
            text = claim["text"].strip() if isinstance(claim.get("text"), str) else ""
            refs = list(dict.fromkeys(claim.get("evidence") or []))
            if not text or not refs or any(k not in labelled for k in refs):
                raise ValueError("claim cites unknown or no evidence")
            out.append((text, refs))
        return out

    async def generate(self, question: str, language: str, evidence: Sequence[Evidence]) -> Answer:
        if not evidence or language not in LANGUAGES:
            return self.abstain(language)
        labelled = {f"E{i + 1}": e for i, e in enumerate(evidence)}
        quotes = {k: make_citation(e).quote for k, e in labelled.items()}
        locations = {
            k: f"printed page {e.page.printed_page_label or e.page.pdf_page_index + 1}"
            for k, e in labelled.items()
        }
        loop = asyncio.get_running_loop()
        deadline = loop.time() + self.generation_seconds
        for i, model in enumerate(self.models):
            left = deadline - loop.time()
            if left < MIN_ATTEMPT_SECONDS:
                break
            last = i == len(self.models) - 1
            seconds = left if last else min(left, self.generation_seconds * FIRST_SHARE)
            try:
                parsed, body = await self.ask(model, question, language, quotes, locations, seconds)
                usage = self.usage(model, body)
                if parsed["status"] != "grounded":
                    return self.abstain(language, usage)
                claims = self.claims_of(parsed, labelled)
                if not claims:
                    return self.abstain(language, usage)
            except ATTEMPT_FAILURES as exc:
                log.warning("local model %s gave no usable answer: %s", model, type(exc).__name__)
                continue
            order: list[str] = []
            for _, refs in claims:
                order += [k for k in refs if k not in order]
            citations = {k: make_citation(labelled[k]) for k in order}
            return Answer(
                usage=usage,
                answer_status="grounded",
                text="\n\n".join(t for t, _ in claims),
                claims=[
                    {
                        "text": t,
                        "citation_ids": [citations[k].id for k in refs],
                        "support_status": "model_cited",
                    }
                    for t, refs in claims
                ],
                citations=list(citations.values()),
                limitations=self.limitations(model),
            )
        return extractive_answer(evidence, language, notice="ai_unavailable")
