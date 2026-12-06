"""Shadow-only Jev evaluation against the local decisions, on identical cases (F-02).

Default is a dry run: it builds the decision cases, checks source rights, and writes a
manifest with each case's fingerprint, size and cost bound. Nothing is sent.

    python -m scripts.eval.f02_jev_shadow --rule-run A.json --local-run B.json \\
        --out manifest.json [--mock | --run --cap AMOUNT --max-requests N --key-file F \\
        --approved manifest.json]

A (`--rule-run`) and B (`--local-run`) are f02_retrieval outputs over the same questions.
`--run` needs ADHYAY_JEV_SHADOW_APPROVED=yes, a cap, a request limit, the owner-approved
manifest (fingerprints) and the key in a private file. Cases that carry textbook excerpts
also need a current third_party_ai grant naming the `typesafe` processor; otherwise they
are left out and reported. Jev never changes a learner answer: this runs offline only.
"""

import argparse
import asyncio
import json
import os
import statistics
import sys
from decimal import Decimal
from pathlib import Path

import tiktoken
from sqlalchemy import select

from services.api import rights
from services.api.db import make_sessions
from services.api.decision_shadow import (
    JEV_MAX_BILLABLE_INPUT,
    JEV_MODEL,
    PROCESSOR,
    Choice,
    DecisionCase,
    jev_price,
)
from services.api.sources import PageRow, RevisionRow

BOOKS = {"en": "demo-selfauthored-en", "bn": "demo-selfauthored-bn"}
INTENT = Choice(
    "Classify what the student's question asks for.",
    {
        "term": "the name of a concept, process or thing",
        "number": "a count, quantity or calculation",
        "multi_part": "two separate things in one question",
        "other": "an explanation, fact or anything else",
    },
)
ANSWERABLE = Choice(
    "Does the passage contain the information that answers the question, as asked? A passage "
    "that contradicts the question's assumption does not answer it.",
    {"answers": "the passage answers the question", "no": "it does not answer it"},
)
RELEVANT = Choice(
    "Is this textbook passage relevant to the student's question?",
    {"relevant": "it addresses the question's topic", "irrelevant": "it does not"},
)
INTENT_LABELS = {"terminology": "term", "numeric": "number", "multi": "multi_part"}
ENCODING = tiktoken.get_encoding("o200k_base")  # an estimate only: Jev meters its own tokens


def pages(db):
    out, revisions = {}, {}
    for book, book_id in BOOKS.items():
        r = db.scalars(select(RevisionRow).where(RevisionRow.book_id == book_id)).one()
        revisions[book] = r
        for p in db.scalars(select(PageRow).where(PageRow.revision_id == r.id)):
            out[(book, p.printed_page_label)] = " ".join(p.original_text.split())
    return out, revisions


def build_cases(rule_rows, local_rows, texts, excerpt_allowed):
    """All decision cases, with labels and the local decisions for each. A case carrying a
    textbook excerpt is marked `blocked` unless its book's grant names the Jev processor; it
    is still built (for cost estimates and A/B metrics) but never sent."""
    cases, labels, baseline, blocked = [], {}, {}, set()
    local = {r["id"]: r for r in local_rows}
    for a in rule_rows:
        b = local[a["id"]]
        q, lang, book = a["question"], a["language"], a["book"]
        label = INTENT_LABELS.get(a["category"], "other" if a["expected"] else None)
        if label is not None:
            key = f"intent:{a['id']}"
            cases.append(DecisionCase(key, lang, {"question": q}, {"intent": INTENT}))
            labels[key] = label
            baseline[key] = {}
        top = (b["ranking"] or [None])[0]
        if top is None:
            continue
        state = {"question": q, "passage": texts[(book, top)]}
        for task, choice, positive in (
            ("answerable", ANSWERABLE, top in a["expected"]),
            ("relevant", RELEVANT, top in a["expected"]),
        ):
            key = f"{task}:{a['id']}"
            cases.append(DecisionCase(key, lang, state, {task: choice}))
            labels[key] = (
                ("answers" if positive else "no")
                if task == "answerable"
                else ("relevant" if positive else "irrelevant")
            )
            baseline[key] = (
                {"A": bool(a["served"]), "B": bool(b["served"])}
                if task == "answerable"
                else {"A": top in a["served"], "B": top in b["served"]}
            )
            if not excerpt_allowed[book]:
                blocked.add(key)
    return cases, labels, baseline, blocked


def binary(pairs):
    """pairs: (predicted_positive, actually_positive)."""
    tp = sum(p and y for p, y in pairs)
    fp = sum(p and not y for p, y in pairs)
    fn = sum(y and not p for p, y in pairs)
    tn = sum(not p and not y for p, y in pairs)
    precision = tp / (tp + fp) if tp + fp else None
    recall = tp / (tp + fn) if tp + fn else None
    f1 = 2 * precision * recall / (precision + recall) if precision and recall else None
    return {
        "n": len(pairs),
        "accuracy": round((tp + tn) / len(pairs), 4) if pairs else None,
        "precision": None if precision is None else round(precision, 4),
        "recall": None if recall is None else round(recall, 4),
        "f1": None if f1 is None else round(f1, 4),
        "false_acceptance": round(fp / (fp + tn), 4) if fp + tn else None,
        "false_rejection": round(fn / (fn + tp), 4) if fn + tp else None,
    }


def compare(cases, labels, baseline, observed):
    report = {}
    for task, positive in (("answerable", "answers"), ("relevant", "relevant")):
        keys = [c.identifier for c in cases if c.identifier.startswith(task + ":")]
        report[task] = {
            system: binary([(baseline[k][system], labels[k] == positive) for k in keys])
            for system in ("A", "B")
        }
        seen = [k for k in keys if k in observed and observed[k]["available"]]
        report[task]["C"] = binary(
            [(observed[k]["labels"][task] == positive, labels[k] == positive) for k in seen]
        ) | {"unavailable": len(keys) - len(seen)}
    keys = [c.identifier for c in cases if c.identifier.startswith("intent:")]
    seen = [k for k in keys if k in observed and observed[k]["available"]]
    report["intent"] = {
        "A": "no rule-based intent classifier exists to compare",
        "C": {
            "n": len(seen),
            "accuracy": round(
                sum(observed[k]["labels"]["intent"] == labels[k] for k in seen) / len(seen), 4
            )
            if seen
            else None,
            "unavailable": len(keys) - len(seen),
        },
    }
    return report


def manifest(cases):
    rows, expected, maximum = [], Decimal(0), Decimal(0)
    for c in cases:
        payload = c.payload()
        estimate = len(ENCODING.encode(payload.decode()))
        rows.append(
            {
                "id": c.identifier,
                "fingerprint": c.fingerprint,
                "bytes": len(payload),
                "estimated_tokens": estimate,
            }
        )
        expected += jev_price(JEV_MODEL, estimate, 0)
        maximum += jev_price(JEV_MODEL, JEV_MAX_BILLABLE_INPUT, 0)
    return rows, expected, maximum


class MockProvider:
    """Pipeline check only: answers 'positive' when the passage repeats a question word."""

    async def observe(self, case):
        from services.api.decision_shadow import Observation

        words = {w.lower() for w in case.state["question"].split() if len(w) > 3}
        passage = case.state.get("passage", "").lower()
        hit = any(w in passage for w in words)
        out = {}
        for key, choice in case.choices.items():
            options = list(choice.options)
            out[key] = options[0] if hit or key == "intent" else options[-1]
        return Observation(out, {k: None for k in out}, 0.0, None, None, None, True)


async def observe_all(provider, cases, max_requests):
    observed = {}
    for case in cases[:max_requests]:
        o = await provider.observe(case)
        observed[case.identifier] = {
            "labels": o.labels,
            "available": o.available,
            "latency_ms": o.latency_ms,
            "input_tokens": o.input_tokens,
            "cost_usd": None if o.cost_usd is None else str(o.cost_usd),
        }
    return observed


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--rule-run", type=Path, required=True)
    ap.add_argument("--local-run", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--mock", action="store_true")
    mode.add_argument("--run", action="store_true")
    ap.add_argument("--cap", type=Decimal)
    ap.add_argument("--max-requests", type=int)
    ap.add_argument("--key-file", type=Path)
    ap.add_argument("--approved", type=Path)
    args = ap.parse_args()
    rule = json.loads(args.rule_run.read_text())
    local = json.loads(args.local_run.read_text())
    if rule["suite_sha256"] != local["suite_sha256"] or rule["split"] != local["split"]:
        sys.exit("The two runs must cover the same questions")
    with make_sessions(os.environ["ADHYAY_DATABASE_URL"])() as db:
        texts, revisions = pages(db)
        allowed = {
            book: rights.may_send_to_ai(r, processor=PROCESSOR, fresh=True)
            for book, r in revisions.items()
        }
    cases, labels, baseline, blocked = build_cases(rule["rows"], local["rows"], texts, allowed)
    sendable = [c for c in cases if c.identifier not in blocked]
    rows, expected, maximum = manifest(sendable)
    _, expected_all, maximum_all = manifest(cases)
    result = {
        "suite_sha256": rule["suite_sha256"],
        "split": rule["split"],
        "model": JEV_MODEL,
        "cases": len(cases),
        "sendable_cases": len(sendable),
        "excerpt_cases_blocked_by_rights": len(blocked),
        "excerpt_processor_granted": allowed,
        "estimated_input_tokens_sendable": sum(r["estimated_tokens"] for r in rows),
        "with_typesafe_grant": {"cases": len(cases)},
        "manifest": rows,
    }
    observed = {}
    if args.mock:
        observed = asyncio.run(observe_all(MockProvider(), sendable, len(sendable)))
        result["mode"] = "mock (pipeline check; C metrics are not Jev's)"
    elif args.run:
        observed = asyncio.run(run_paid(args, sendable))
        result["mode"] = "paid shadow run (approved)"
    else:
        result["mode"] = "dry run: nothing sent"
    result["comparison"] = compare(cases, labels, baseline, observed)
    if observed:
        latencies = [o["latency_ms"] for o in observed.values()]
        result["latency_ms_median"] = round(statistics.median(latencies), 2)
    # Amounts never go into files (project rule): print them for the owner only.
    print(
        "costs (console only): expected",
        expected.quantize(Decimal("0.000001")),
        "worst case",
        maximum.quantize(Decimal("0.000001")),
        "| with typesafe grant: expected",
        expected_all.quantize(Decimal("0.000001")),
        "worst case",
        maximum_all.quantize(Decimal("0.000001")),
        file=sys.stderr,
    )
    for row in observed.values():
        row.pop("cost_usd", None)
    # Keep each case's decision for later analysis (labels, latency, metered tokens).
    result["observations"] = {
        key: row | {"label": labels[key], "language": key.rsplit("-", 1)[-1]}
        for key, row in observed.items()
    }
    args.out.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n")
    print(json.dumps({k: v for k, v in result.items() if k != "manifest"}, indent=1))


def read_key(path: Path):
    from pydantic import SecretStr

    for line in path.read_text().splitlines():
        name, _, value = line.partition("=")
        if name.strip() == "ADHYAY_JEV_API_KEY" and value.strip():
            return SecretStr(value.strip())
    sys.exit("ADHYAY_JEV_API_KEY is not in the key file")


async def run_paid(args, cases):
    """Every approval must be present; each case is reserved once in the persistent ledger."""
    import httpx

    from services.api.ai_ledger import Ledger, Limits
    from services.api.decision_shadow import JevShadowProvider

    if os.environ.get("ADHYAY_JEV_SHADOW_APPROVED") != "yes":
        sys.exit("Not approved: ADHYAY_JEV_SHADOW_APPROVED=yes is required")
    if not args.cap or args.cap <= 0 or not args.max_requests or not args.approved:
        sys.exit("--cap, --max-requests and --approved (the owner-approved manifest) are required")
    if (
        not args.key_file
        or args.key_file.stat().st_mode & 0o077
        or Path.cwd() in args.key_file.resolve().parents
    ):
        sys.exit("--key-file must be a private (mode 600) file outside the repository")
    approved = {
        r["id"]: r["fingerprint"] for r in json.loads(args.approved.read_text())["manifest"]
    }
    chosen = cases[: args.max_requests]
    if any(approved.get(c.identifier) != c.fingerprint for c in chosen):
        sys.exit("The cases differ from the approved manifest")
    limits = Limits(
        total_usd=args.cap, monthly_usd=args.cap, session_usd=args.cap,
        answers_per_day=args.max_requests, concurrent=1,
        max_input_tokens=JEV_MAX_BILLABLE_INPUT, generation_model=JEV_MODEL,
        generation_output_tokens=0, verifier_model=None, verifier_output_tokens=0,
    )  # fmt: skip
    ledger = Ledger(make_sessions(os.environ["ADHYAY_DATABASE_URL"]), limits, price=jev_price)
    async with httpx.AsyncClient() as client:
        provider = JevShadowProvider(read_key(args.key_file), ledger, approved, client)
        return await observe_all(provider, chosen, args.max_requests)


if __name__ == "__main__":
    main()
