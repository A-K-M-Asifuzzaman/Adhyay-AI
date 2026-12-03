"""Paid semantic-verifier evaluation (QA-01-R4). REFUSES TO RUN WITHOUT EXPLICIT APPROVAL.

usage (only after the owner approves the preflight in docs/qa-01-r4/PAID-EVALUATION-PREFLIGHT.md):
  ADHYAY_PAID_EVAL_APPROVED=yes OPENAI_API_KEY=... PYTHONPATH=. python scripts/eval/paid_semantic_eval.py \
      --model gpt-5.4-mini --cap <USD for this run> --max-requests <N> --out <cache.json> SET.jsonl [...]

- Self-authored sets only (the fixtures and docs/qa-01-r4/evidence); never textbook material.
- Spend is reserved at the worst case (max output tokens) before every call against the run cap,
  and settled at measured usage; the run stops at the cap or at --max-requests.
- At most one retry per claim, after 5 s, on a failed call. Results are cached by claim digest,
  so a rerun never pays twice for the same claim. The key is read from the environment only.
- Reports rules-only, semantic-only and hybrid acceptance with 95% Wilson intervals, per language.
"""

import argparse
import asyncio
import json
import math
import os
import sys
import time
from contextlib import contextmanager
from decimal import Decimal

from services.api.claim_check import Verdict, assess
from services.api.openai_tutor import PRICING, BudgetExceeded, cost
from services.api.semantic_verifier import (
    PROMPT_VERSION,
    Judgment,
    OpenAIClaimVerifier,
    decide,
    digest,
)


class RunBudget:
    """The same reserve-then-settle contract as openai_tutor.Budget, for one run, in memory."""

    def __init__(self, cap: Decimal):
        self.cap, self.spent = cap, Decimal(0)

    @contextmanager
    def charge(self, model, input_tokens, max_output_tokens):
        worst = cost(model, input_tokens, max_output_tokens)
        if self.spent + worst > self.cap:
            raise BudgetExceeded(model)
        self.spent += worst
        actual = []
        yield lambda i, o: actual.append(cost(model, i, o))
        if actual:
            self.spent += actual[-1] - worst


def wilson(k: int, n: int, z: float = 1.96) -> tuple[float, float]:
    if n == 0:
        return (0.0, 0.0)
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (max(0.0, c - h), min(1.0, c + h))


def report(rows, accept, title):
    print(f"== {title}")
    for lang in ("all", "en", "bn", "banglish"):
        sub = [r for r in rows if lang == "all" or r["lang"] == lang]
        if not sub:
            continue
        parts = []
        for label in ("contradicted", "insufficient", "supported"):
            group = [r for r in sub if r["label"] == label]
            k = sum(accept(r) for r in group)
            lo, hi = wilson(k, len(group))
            parts.append(f"{label[:5]} accepted {k}/{len(group)} [{lo:.0%}-{hi:.0%}]")
        print(f"   {lang:9s} " + "  ".join(parts))


async def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("sets", nargs="+")
    ap.add_argument("--model", required=True)
    ap.add_argument("--cap", required=True, type=Decimal)
    ap.add_argument("--max-requests", required=True, type=int)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    if os.environ.get("ADHYAY_PAID_EVAL_APPROVED") != "yes":
        sys.exit(
            "Not approved: set ADHYAY_PAID_EVAL_APPROVED=yes only after the owner approves the preflight."
        )
    if args.model not in PRICING:
        sys.exit(f"No verified price for {args.model}")
    key = os.environ.get("OPENAI_API_KEY") or sys.exit("OPENAI_API_KEY is not set")
    budget = RunBudget(args.cap)
    verifier = OpenAIClaimVerifier(key, args.model, budget)
    cache = json.load(open(args.out)) if os.path.exists(args.out) else {}
    rows = [json.loads(line) for path in args.sets for line in open(path)]
    requests = 0
    for r in rows:
        rule = assess(r["claim"], r["evidence"])
        r["rule"] = rule
        key_ = f"{args.model}|{PROMPT_VERSION}|{digest(r['claim'], r['evidence'])}"
        if rule.reason.startswith("exact whole sentences") or key_ in cache:
            continue
        judgment = None
        for attempt in range(2):  # one retry at most
            if requests >= args.max_requests:
                break
            requests += 1
            judgment = await verifier.judge(r["claim"], r["evidence"])
            if judgment is not None or budget.spent + Decimal("0.01") > budget.cap:
                break
            time.sleep(5)
        cache[key_] = (
            None
            if judgment is None
            else {"verdict": judgment.verdict.value, "evidence": judgment.evidence}
        )
        json.dump(cache, open(args.out, "w"), ensure_ascii=False, indent=0)
    for r in rows:
        raw = cache.get(f"{args.model}|{PROMPT_VERSION}|{digest(r['claim'], r['evidence'])}")
        r["semantic"] = None if raw is None else Judgment(Verdict(raw["verdict"]), raw["evidence"])
    print(f"model {args.model}, prompt {PROMPT_VERSION}, requests this run {requests}")
    report(rows, lambda r: r["rule"].verdict is Verdict.SUPPORTED, "rules only (Layers B and C)")
    report(rows, lambda r: r["semantic"] is not None and r["semantic"].verdict is Verdict.SUPPORTED,
           "semantic only")  # fmt: skip
    report(rows, lambda r: decide(r["rule"], r["semantic"]), "hybrid (production rule)")
    print("run spend recorded in memory only; report it in chat, never in tracked files")


if __name__ == "__main__":
    asyncio.run(main())
