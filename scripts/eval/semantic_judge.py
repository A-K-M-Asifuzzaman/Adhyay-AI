"""Semantic claim verification with a local model (QA-01-R3, M02).

A natural-language-inference judgment of one claim against the excerpts it cites, made by a
model served on this machine (Ollama on loopback). No paid API and no external service is
involved: the URL must be a loopback address, so textbook text never leaves the computer.

`judge` returns None whenever no trustworthy judgment is available (server down, timeout,
malformed output). Callers must then fall back to the conservative rule-based check; a missing
judgment is never treated as support."""

import json
from collections.abc import Sequence
from urllib.parse import urlparse

import httpx

from services.api.claim_check import Verdict

LOOPBACK = {"127.0.0.1", "localhost", "::1"}

PROMPT = """You verify one CLAIM against EVIDENCE quoted from a school textbook. Use only the
evidence, not your own knowledge. The text may be English, Bangla or Banglish (Bangla in Latin
letters).

Decide:
- SUPPORTED: every part of the claim is stated or directly implied by the evidence. Paraphrases,
  synonyms, translations, active/passive voice, reordered lists and equivalent number formats
  (for example "four", "4" and "৪") count as support.
- CONTRADICTED: some part of the claim is incompatible with the evidence: it negates it, swaps
  who does what to whom, reverses a comparison, order in time or cause and effect, or changes a
  number, unit, date, name or other entity.
- NOT_ENOUGH_INFO: some part of the claim is not in the evidence, or the claim is broader or
  more certain than the evidence (for example "all" where the evidence says "most", "only",
  "always", "exactly", or a condition restated as a fact).

EVIDENCE:
{evidence}

CLAIM:
{claim}

Answer with JSON only: {{"verdict": "SUPPORTED" | "CONTRADICTED" | "NOT_ENOUGH_INFO"}}"""

VERDICTS = {
    "SUPPORTED": Verdict.SUPPORTED,
    "CONTRADICTED": Verdict.CONTRADICTED,
    "NOT_ENOUGH_INFO": Verdict.INSUFFICIENT,
}


class LocalVerifier:
    def __init__(self, url: str = "http://127.0.0.1:11434", model: str = "qwen3.5:9b",
                 timeout: float = 20.0):  # fmt: skip
        host = urlparse(url).hostname or ""
        if host not in LOOPBACK:
            raise ValueError("The semantic verifier must run on this machine (loopback URL only)")
        self.url, self.model, self.timeout = url.rstrip("/"), model, timeout

    def judge(self, claim: str, quotes: Sequence[str]) -> Verdict | None:
        if not quotes or not claim.strip():
            return None
        body = {
            "model": self.model,
            "prompt": PROMPT.format(evidence="\n".join(f"- {q}" for q in quotes), claim=claim),
            "stream": False,
            "format": "json",
            "think": False,
            "options": {"temperature": 0, "seed": 7, "num_predict": 24},
        }
        try:
            r = httpx.post(f"{self.url}/api/generate", json=body, timeout=self.timeout)
            r.raise_for_status()
            verdict = json.loads(r.json()["response"])["verdict"]
            return VERDICTS.get(str(verdict).strip().upper())
        except (httpx.HTTPError, KeyError, ValueError, TypeError):
            return None
