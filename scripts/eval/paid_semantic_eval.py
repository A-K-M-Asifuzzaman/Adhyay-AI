"""Paid semantic-verifier evaluation (QA-01-R4/R5). REFUSES TO RUN WITHOUT EXPLICIT APPROVAL.

usage (only for experiments the owner has approved):
  ADHYAY_PAID_EVAL_APPROVED=yes OPENAI_API_KEY=... PYTHONPATH=. python scripts/eval/paid_semantic_eval.py \
      --model gpt-5.4-mini --cap <USD> --max-requests <N> --out <records.json> SET.jsonl [...]
  PYTHONPATH=. python scripts/eval/paid_semantic_eval.py --analyse <records.json> SET.jsonl [...]

- Self-authored sets only (test fixtures and docs/qa-01-r4/evidence); never textbook material.
- Spend: every request reserves its worst case (max output tokens, which include reasoning tokens)
  against the run cap before it is sent and settles at measured usage; the run stops at the cap.
- Requests: every attempt, retries included, counts against --max-requests. At most one retry per
  claim. If the request limit or cap is reached before every claim that needs a call has a
  judgment, the run is INCOMPLETE and no verdict may be drawn from it.
- Records: one per claim (raw reply, validated verdict, quote validity, tokens, latency, served
  model). A claim is skipped on a rerun only if it already has a successful judgment, so nothing
  is paid for twice and nothing failed is silently dropped. The key is read from the environment
  and never written anywhere.
- Every case stays in every denominator: a failed or malformed reply means "no judgment", and
  the hybrid rule then keeps the rule-based verdict.
"""

import argparse
import asyncio
import json
import math
import os
import sys
from collections import Counter
from contextlib import contextmanager
from decimal import Decimal

from services.api.claim_check import Verdict, assess
from services.api.openai_tutor import PRICING, BudgetExceeded, cost
from services.api.semantic_verifier import PROMPT_VERSION, Judgment, decide, digest

LABELS = ("supported", "contradicted", "insufficient")
# Retry only transport-level, transient failures. A completed response (even malformed or cut
# off) is the model's answer and is never regenerated; permanent errors abort the run.
TRANSIENT_ERRORS = {"ReadTimeout", "ConnectTimeout", "WriteTimeout", "PoolTimeout", "ConnectError",
                    "ReadError", "RemoteProtocolError", "TimeoutException"}  # fmt: skip
TRANSIENT_STATUS = {408, 409, 429, 500, 502, 503, 504}
PERMANENT_STATUS = {400, 401, 403, 404, 422}


class PermanentError(Exception):
    pass


def transient(last: dict) -> bool:
    return last.get("error") in TRANSIENT_ERRORS or last.get("http_status") in TRANSIENT_STATUS


class RunBudget:
    """The reserve-then-settle contract of openai_tutor.Budget, for one run, in memory."""

    def __init__(self, cap: Decimal):
        self.cap, self.spent, self.reserved_max = cap, Decimal(0), Decimal(0)

    @contextmanager
    def charge(self, model, input_tokens, max_output_tokens):
        worst = cost(model, input_tokens, max_output_tokens)
        if self.spent + worst > self.cap:
            raise BudgetExceeded(model)
        self.spent += worst
        self.reserved_max = max(self.reserved_max, worst)
        actual = []
        yield lambda i, o: actual.append(cost(model, i, o))
        if actual:
            self.spent += actual[-1] - worst


def record_key(model: str, row: dict) -> str:
    return f"{model}|{PROMPT_VERSION}|{digest(row['claim'], row['evidence'])}"


async def evaluate(
    rows, verifier, budget, max_requests: int, records: dict, model: str, sleep=asyncio.sleep
):
    """Judge every row that needs a call. Returns (requests used, complete?)."""
    requests = 0
    complete = True
    for r in rows:
        if assess(r["claim"], r["evidence"]).reason.startswith("exact whole sentences"):
            continue  # Layer C: no call; still in every metric
        key = record_key(model, r)
        if (records.get(key) or {}).get("verdict"):
            continue  # already judged successfully
        attempts, judgment, last = [], None, {}
        for attempt in range(2):  # one retry at most
            if requests >= max_requests:
                break
            requests += 1
            judgment = await verifier.judge(r["claim"], r["evidence"])
            last = dict(getattr(verifier, "last", {}) or {})
            attempts.append(last)
            if last.get("http_status") in PERMANENT_STATUS:
                records[key] = {
                    "id": r["id"],
                    "verdict": None,
                    "evidence": "",
                    "attempts": attempts,
                }
                raise PermanentError(f"HTTP {last['http_status']}: stopping the run")
            if judgment is not None or not transient(last):
                break  # success, budget refusal, or a completed (if unusable) reply: no retry
            await sleep(20 if last.get("http_status") == 429 else 5)  # bounded backoff
        records[key] = {
            "id": r["id"],
            "verdict": judgment.verdict.value if judgment else None,
            "evidence": judgment.evidence if judgment else "",
            "attempts": attempts,
        }
        if judgment is None:
            complete = False
        if requests >= max_requests and judgment is None:
            break
    return requests, complete


def wilson(k: int, n: int, z: float = 1.96) -> tuple[float, float]:
    if n == 0:
        return (0.0, 0.0)
    p, d = k / n, 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (max(0.0, c - h), min(1.0, c + h))


def system_class(rule, semantic, accepted: bool) -> str:
    """Three-class output: accepted -> supported; else contradicted if either layer said so."""
    if accepted:
        return "supported"
    if rule.verdict is Verdict.CONTRADICTED or (
        semantic and semantic.verdict is Verdict.CONTRADICTED
    ):
        return "contradicted"
    return "insufficient"


def analyse(rows, records: dict, model: str) -> dict:
    out = {"model": model, "prompt": PROMPT_VERSION, "n": len(rows), "configs": {}}
    attempts = [
        a for r in rows for a in (records.get(record_key(model, r)) or {}).get("attempts", [])
    ]
    out["requests"] = len(attempts)
    out["failed_requests"] = sum(1 for a in attempts if a.get("error"))
    out["served_models"] = dict(Counter(a.get("model") for a in attempts if a.get("model")))
    lat = sorted(a["latency_ms"] for a in attempts if "latency_ms" in a)
    out["latency_ms"] = {
        "median": lat[len(lat) // 2] if lat else None,
        "p95": lat[int(0.95 * (len(lat) - 1))] if lat else None,
    }
    for k in ("input_tokens", "output_tokens", "reasoning_tokens"):
        out[k] = sum(a.get(k) or 0 for a in attempts)
    for r in rows:
        rec = records.get(record_key(model, r)) or {}
        r["_rule"] = assess(r["claim"], r["evidence"])
        r["_sem"] = (
            Judgment(Verdict(rec["verdict"]), rec.get("evidence", ""))
            if rec.get("verdict")
            else None
        )
        raw = next((a.get("raw") for a in reversed(rec.get("attempts", [])) if a.get("raw")), None)
        r["_quote_claimed"] = bool(raw and str(raw.get("verdict", "")).upper() == "SUPPORTED")
        r["_quote_valid"] = (
            r["_quote_claimed"] and r["_sem"] is not None and r["_sem"].verdict is Verdict.SUPPORTED
        )
    configs = {
        "rules_only": lambda r: r["_rule"].verdict is Verdict.SUPPORTED,
        "semantic_only": lambda r: r["_sem"] is not None and r["_sem"].verdict is Verdict.SUPPORTED,
        "hybrid": lambda r: decide(r["_rule"], r["_sem"]),
    }
    for name, accept in configs.items():
        res = {}
        for lang in ("all", "en", "bn", "banglish"):
            sub = [r for r in rows if lang == "all" or r["lang"] == lang]
            if not sub:
                continue
            cm = {g: Counter() for g in LABELS}
            for r in sub:
                ok = accept(r)
                pred = (
                    system_class(r["_rule"], r["_sem"] if name != "rules_only" else None, ok)
                    if name != "semantic_only"
                    else (
                        "supported"
                        if ok
                        else (r["_sem"].verdict.value if r["_sem"] else "insufficient")
                    )
                )
                cm[r["label"]][pred] += 1
            stats = {}
            for c in LABELS:
                tp = cm[c][c]
                fp = sum(cm[g][c] for g in LABELS if g != c)
                fn = sum(cm[c][p] for p in LABELS if p != c)
                prec = tp / (tp + fp) if tp + fp else 0.0
                rec_ = tp / (tp + fn) if tp + fn else 0.0
                f1 = 2 * prec * rec_ / (prec + rec_) if prec + rec_ else 0.0
                stats[c] = {
                    "precision": prec,
                    "recall": rec_,
                    "f1": f1,
                    "support": sum(cm[c].values()),
                }
            total = sum(s["support"] for s in stats.values())
            acc = {g: sum(1 for r in sub if r["label"] == g and accept(r)) for g in LABELS}
            n = {g: sum(1 for r in sub if r["label"] == g) for g in LABELS}
            res[lang] = {
                "confusion": {g: dict(cm[g]) for g in LABELS},
                "per_class": stats,
                "macro_f1": sum(s["f1"] for s in stats.values()) / 3,
                "weighted_f1": sum(s["f1"] * s["support"] for s in stats.values()) / total
                if total
                else 0.0,
                "accepted": {g: [acc[g], n[g], wilson(acc[g], n[g])] for g in LABELS},
            }
        out["configs"][name] = res
    claimed = [r for r in rows if r["_quote_claimed"]]
    out["quote_validity"] = [sum(r["_quote_valid"] for r in claimed), len(claimed)]
    out["no_judgment"] = sum(
        1 for r in rows if r["_sem"] is None and not r["_rule"].reason.startswith("exact whole")
    )
    return out


def gates(result: dict) -> dict:
    a = result["configs"]["hybrid"]["all"]["accepted"]
    return {
        "contradicted_accepted_le_4_of_83": a["contradicted"][0] <= 4,
        "insufficient_accepted_le_2_of_25": a["insufficient"][0] <= 2,
        "supported_accepted_ge_41_of_67": a["supported"][0] >= 41,
        "usability_supported_ge_54_of_67": a["supported"][0] >= 54,
    }


async def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("sets", nargs="+")
    ap.add_argument("--model")
    ap.add_argument("--cap", type=Decimal)
    ap.add_argument("--max-requests", type=int)
    ap.add_argument("--out")
    ap.add_argument("--analyse")
    args = ap.parse_args()
    rows = [json.loads(line) for path in args.sets for line in open(path)]
    if args.analyse:
        records = json.load(open(args.analyse))
        model = args.model or next(iter(records)).split("|")[0]
        print(json.dumps(analyse(rows, records, model), indent=1, default=str))
        return
    if os.environ.get("ADHYAY_PAID_EVAL_APPROVED") != "yes":
        sys.exit(
            "Not approved: set ADHYAY_PAID_EVAL_APPROVED=yes only for an owner-approved experiment."
        )
    if args.model not in PRICING or args.cap is None or not args.max_requests or not args.out:
        sys.exit("--model (priced), --cap, --max-requests and --out are required")
    key = os.environ.get("OPENAI_API_KEY") or sys.exit("OPENAI_API_KEY is not set")
    from services.api.semantic_verifier import OpenAIClaimVerifier

    budget = RunBudget(args.cap)
    verifier = OpenAIClaimVerifier(key, args.model, budget)
    records = json.load(open(args.out)) if os.path.exists(args.out) else {}
    try:
        requests, complete = await evaluate(
            rows, verifier, budget, args.max_requests, records, args.model
        )
    except PermanentError as exc:
        json.dump(records, open(args.out, "w"), ensure_ascii=False, indent=0)
        sys.exit(f"STOPPED: {exc}; spend {budget.spent:.6f}")
    json.dump(records, open(args.out, "w"), ensure_ascii=False, indent=0)
    print(f"model {args.model}; prompt {PROMPT_VERSION}; requests this run {requests}; "
          f"complete {complete}")  # fmt: skip
    print(f"SPEND (report in chat only): {budget.spent:.6f} of cap {args.cap}")


if __name__ == "__main__":
    asyncio.run(main())
