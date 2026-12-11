"""Phase A: a capped, real OpenAI experiment on SELF-AUTHORED content only (no NCTB text).

    python -m services.ingestion.phase_a --dry-run                      # free: worst-case cost
    python -m services.ingestion.phase_a --run --cap-usd AMOUNT --ledger-url URL --cache DIR [--limit N]

A paid run also needs ADHYAY_PHASE_A_APPROVED_CAP_USD, the owner's approved ceiling
(services/ingestion/spending.py): no default cap exists, and nothing is spent without both.

Compares text-embedding-3-small and -large (and the free hash baseline) for retrieval over
English, Bangla and Banglish questions, then runs up to 45 AI Teacher questions through the
real tutor (gpt-5.4-mini, Responses API). Every paid call goes through the PostgreSQL spend
ledger with a hard cap (fail closed: refused before sending if its worst case would pass the
cap) and is logged with reserved and actual cost. Embeddings and answers are cached, so a
re-run spends nothing on work already done.
"""

import argparse
import asyncio
import hashlib
import json
import os
import re
import time
from contextlib import contextmanager
from datetime import datetime, timezone
from decimal import Decimal
from pathlib import Path

from services.api.grounding import supported_by
from services.api.openai_tutor import BudgetExceeded, OpenAITutor, count_tokens, cost
from services.ingestion.spending import authorized_cap, metering_log
from services.api.retrieval import (
    BM25,
    Doc,
    HashEmbedder,
    HybridRetriever,
    OpenAIEmbedder,
    VectorIndex,
    hybrid_rank,
    tokens,
)

HERE = Path(__file__).parent / "eval" / "phase-a"
OUT = Path(__file__).parents[2] / "docs" / "rag" / "phase-a"
EMBEDDING_MODELS = ["text-embedding-3-small", "text-embedding-3-large"]
TUTOR_MODEL = "gpt-5.4-mini"
K = 3
BENGALI = re.compile(r"[ঀ-৿]")


def load_key(env_file: Path) -> str:
    if os.environ.get("ADHYAY_OPENAI_API_KEY"):
        return os.environ["ADHYAY_OPENAI_API_KEY"]
    for line in env_file.read_text().splitlines():
        if line.startswith("ADHYAY_OPENAI_API_KEY="):
            return line.split("=", 1)[1].strip()
    raise SystemExit(f"ADHYAY_OPENAI_API_KEY not found in {env_file}")


class Recorder:
    """Wraps the spend ledger and logs every paid call: model, reserved and actual cost."""

    def __init__(self, budget, log: Path):
        self.budget, self.log, self.calls = budget, log, []

    def _write(self, entry: dict) -> None:
        self.calls.append(entry)
        with self.log.open("a") as f:
            f.write(json.dumps(entry) + "\n")

    @contextmanager
    def charge(self, model: str, input_tokens: int, max_output_tokens: int):
        entry = {
            "at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "model": model,
            "estimated_input_tokens": input_tokens,
            "reserved_usd": str(cost(model, input_tokens, max_output_tokens)),
        }
        actual: list[tuple[int, int]] = []
        started = time.monotonic()
        try:
            with self.budget.charge(model, input_tokens, max_output_tokens) as settle:

                def record(i: int, o: int) -> None:
                    actual.append((i, o))
                    settle(i, o)

                yield record
        except BudgetExceeded:
            self._write({**entry, "status": "refused_by_cap", "cost_usd": "0"})
            raise
        except Exception as e:
            # The ledger keeps the reservation: a failed call may still be billed.
            self._write(
                {**entry, "status": f"error:{type(e).__name__}", "cost_usd": entry["reserved_usd"]}
            )
            raise
        i, o = actual[-1] if actual else (0, 0)
        self._write(
            {
                **entry,
                "status": "ok",
                "input_tokens": i,
                "output_tokens": o,
                "cost_usd": str(cost(model, i, o)),
                "seconds": round(time.monotonic() - started, 2),
            }
        )


class CachedEmbedder:
    """Embeddings keyed by model + text, so re-runs never pay twice."""

    def __init__(self, inner, path: Path):
        self.inner, self.model, self.path = inner, inner.model, path
        self.cache = json.loads(path.read_text()) if path.exists() else {}

    def key(self, text: str) -> str:
        return hashlib.sha256(f"{self.model}\0{text}".encode()).hexdigest()

    async def embed(self, texts):
        missing = list(dict.fromkeys(t for t in texts if self.key(t) not in self.cache))
        if missing:
            for t, v in zip(missing, await self.inner.embed(missing)):
                self.cache[self.key(t)] = v
            self.path.write_text(json.dumps(self.cache))
        return [self.cache[self.key(t)] for t in texts]


def load() -> tuple[list[dict], list[dict]]:
    corpus = json.loads((HERE / "corpus.json").read_text())["passages"]
    questions = json.loads((HERE / "questions.json").read_text())["questions"]
    return corpus, questions


def scope_docs(corpus: list[dict]) -> dict[str, list[Doc]]:
    return {s: [Doc(p["id"], p["text"]) for p in corpus if p["lang"] == s] for s in ("en", "bn")}


async def retrieval(embedder, corpus, questions) -> list[dict]:
    docs = scope_docs(corpus)
    index = VectorIndex(embedder)
    await index.ensure(docs["en"] + docs["bn"])
    rows = []
    for q in questions:
        scope = docs[q["scope"]]
        s = BM25([tokens(d.text) for d in scope]).scores(tokens(q["q"]))
        lexical = [scope[i].id for i in sorted(range(len(scope)), key=lambda i: -s[i]) if s[i] > 0]
        dense = await index.search(q["q"], scope, len(scope))
        hybrid = await hybrid_rank(q["q"], scope, index, k=K)

        def rank(ids):
            return ids.index(q["gold"]) + 1 if q["gold"] in ids else None

        rows.append(
            {
                "id": q["id"],
                "kind": q["kind"],
                "gold": q["gold"],
                "rank_bm25": rank(lexical),
                "rank_dense": rank([d for d, _ in dense]),
                "rank_hybrid": rank(hybrid.ids),
                "coverage": round(hybrid.coverage, 3),
                "best_dense": round(hybrid.best_dense, 4),
                "top_hybrid": hybrid.ids[:K],
            }
        )
    return rows


def summarise(rows: list[dict]) -> dict:
    out = {}
    for kind in ("en", "bn", "banglish"):
        mine = [r for r in rows if r["kind"] == kind]
        if not mine:
            continue
        out[kind] = {
            m: {
                "recall@1": round(sum(1 for r in mine if r[f"rank_{m}"] == 1) / len(mine), 3),
                "recall@3": round(
                    sum(1 for r in mine if r[f"rank_{m}"] and r[f"rank_{m}"] <= 3) / len(mine), 3
                ),
                "mrr": round(
                    sum(1 / r[f"rank_{m}"] for r in mine if r[f"rank_{m}"]) / len(mine), 3
                ),
            }
            for m in ("bm25", "dense", "hybrid")
        }
    pos = [r["best_dense"] for r in rows if r["gold"]]
    neg = [r["best_dense"] for r in rows if not r["gold"]]
    out["dense_similarity"] = {
        "positives_min": min(pos, default=None),
        "positives_median": sorted(pos)[len(pos) // 2] if pos else None,
        "negatives_max": max(neg, default=None),
        "negatives": neg,
    }
    return out


def calibrate(rows: list[dict], min_coverage: float = 0.5) -> float:
    """Dense floor that keeps every positive the coverage gate would drop while rejecting the
    most negatives. Fitted on this small set, so optimistic: confirm on a held-out set."""
    candidates = sorted({r["best_dense"] for r in rows})
    best, best_score = 1.0, -1
    for t in candidates:
        kept = sum(
            1 for r in rows if r["gold"] and (r["coverage"] >= min_coverage or r["best_dense"] >= t)
        )
        refused = sum(
            1
            for r in rows
            if not r["gold"] and not (r["coverage"] >= min_coverage or r["best_dense"] >= t)
        )
        if kept + refused > best_score:
            best, best_score = t, kept + refused
    return best


async def teacher(
    tutor, index, corpus, questions, min_dense: float, cache_path: Path
) -> list[dict]:
    docs = scope_docs(corpus)
    cache = json.loads(cache_path.read_text()) if cache_path.exists() else {}
    gate = HybridRetriever(index, k=K, min_dense=min_dense)
    rows = []
    for q in questions:
        ranked = await hybrid_rank(q["q"], docs[q["scope"]], index, k=K)
        ids = ranked.ids[:K] if gate.supported(ranked) else []
        quotes = {
            f"E{i + 1}": next(d.text for d in docs[q["scope"]] if d.id == pid)
            for i, pid in enumerate(ids)
        }
        label_to_id = {f"E{i + 1}": pid for i, pid in enumerate(ids)}
        row = {"id": q["id"], "kind": q["kind"], "gold": q["gold"], "retrieved": ids}
        if not ids:
            rows.append({**row, "outcome": "abstained_by_retrieval", "paid": False})
            continue
        key = hashlib.sha256(
            json.dumps([tutor.model, q["q"], q["answer_language"], quotes]).encode()
        ).hexdigest()
        if key in cache:
            reply, usage = cache[key]["reply"], cache[key]["usage"]
        else:
            reply, u = await tutor.ask(q["q"], q["answer_language"], quotes)
            usage = {**u.model_dump(), "raw": tutor.last_usage}
            cache[key] = {"reply": reply, "usage": usage}
            cache_path.write_text(json.dumps(cache, ensure_ascii=False))
        claims = reply.get("claims") or []
        cited = [e for c in claims for e in c["evidence"]]
        text = " ".join(c["text"] for c in claims)
        grounded = reply.get("status") == "grounded" and bool(claims)
        rows.append(
            {
                **row,
                "outcome": "answered" if grounded else "abstained_by_model",
                "paid": True,
                "claims": claims,
                "cites_gold": bool(q["gold"]) and q["gold"] in {label_to_id.get(e) for e in cited},
                "unknown_labels": [e for e in cited if e not in quotes],
                "supported": grounded
                and all(
                    supported_by(c["text"], [quotes[e] for e in c["evidence"] if e in quotes])
                    for c in claims
                ),
                "language_ok": (len(BENGALI.findall(text)) > len(re.findall(r"[A-Za-z]", text)))
                == (q["answer_language"] == "bn")
                if grounded
                else None,
                "usage": usage,
            }
        )
    return rows


def teacher_summary(rows: list[dict]) -> dict:
    pos = [r for r in rows if r["gold"]]
    neg = [r for r in rows if not r["gold"]]
    answered = [r for r in pos if r["outcome"] == "answered"]
    out = {
        "questions": len(rows),
        "paid_calls": sum(r["paid"] for r in rows),
        "positives": len(pos),
        "answered": len(answered),
        "answered_citing_gold": sum(r["cites_gold"] for r in answered),
        "answered_verifier_supported": sum(r["supported"] for r in answered),
        "answered_right_language": sum(bool(r["language_ok"]) for r in answered),
        "unknown_citation_labels": sum(len(r.get("unknown_labels", [])) for r in rows),
        "negatives": len(neg),
        "negatives_abstained": sum(r["outcome"] != "answered" for r in neg),
        "by_kind": {},
    }
    for kind in ("en", "bn", "banglish"):
        mine = [r for r in pos if r["kind"] == kind]
        out["by_kind"][kind] = {
            "questions": len(mine),
            "answered": sum(r["outcome"] == "answered" for r in mine),
            "citing_gold": sum(bool(r.get("cites_gold")) for r in mine),
            "supported": sum(bool(r.get("supported")) for r in mine),
        }
    return out


def dry_run(cap: Decimal | None) -> dict:
    """Token counts and worst-case estimates, printed to the terminal only (nothing is
    written to the repository); compared with [cap] when one is given."""
    corpus, questions = load()
    corpus_tokens = sum(count_tokens(p["text"], "text-embedding-3-small") for p in corpus)
    query_tokens = sum(count_tokens(q["q"], "text-embedding-3-small") for q in questions)
    embed = sum(cost(m, corpus_tokens + query_tokens, 0) for m in EMBEDDING_MODELS)
    longest = {
        s: sorted((p["text"] for p in corpus if p["lang"] == s), key=len)[-K:] for s in ("en", "bn")
    }
    worst_gen = Decimal(0)
    for q in questions:
        prompt = " ".join(longest[q["scope"]]) + q["q"]
        worst_gen += cost(TUTOR_MODEL, count_tokens(prompt, TUTOR_MODEL) + 400, 800)
    result = {
        "corpus_passages": len(corpus),
        "corpus_tokens_cl100k": corpus_tokens,
        "query_tokens_cl100k": query_tokens,
        "embedding_cost_both_models_usd": str(embed),
        "generation_worst_case_usd": str(worst_gen),
        "total_worst_case_usd": str(embed + worst_gen),
        "fits_cap": None if cap is None else embed + worst_gen <= cap,
    }
    print(json.dumps(result, indent=1))
    return result


async def run(a) -> None:
    from services.api.db import make_sessions
    from services.api.openai_tutor import Budget

    corpus, questions = load()
    if a.limit:
        questions = questions[: a.limit]
    key = load_key(a.env)
    OUT.mkdir(parents=True, exist_ok=True)
    a.cache.mkdir(parents=True, exist_ok=True)
    budget = Budget(make_sessions(a.ledger_url), a.cap_usd)
    log = metering_log("phase-a")
    rec = Recorder(budget, log)
    # Amounts stay in the ledger and the private call log, never in the committed results.
    report: dict = {"started": datetime.now(timezone.utc).isoformat(timespec="seconds")}
    embedders = {"hash-v1": HashEmbedder()}
    for m in EMBEDDING_MODELS:
        embedders[m] = CachedEmbedder(OpenAIEmbedder(key, m, rec), a.cache / f"{m}.json")
    try:
        report["retrieval"] = {}
        rows_by_model = {}
        for name, emb in embedders.items():
            rows = await retrieval(emb, corpus, questions)
            rows_by_model[name] = rows
            report["retrieval"][name] = {"summary": summarise(rows), "rows": rows}
        floor = calibrate(rows_by_model["text-embedding-3-small"])
        report["calibrated_min_dense_small"] = floor
        report["calibrated_min_dense_large"] = calibrate(rows_by_model["text-embedding-3-large"])
        index = VectorIndex(embedders["text-embedding-3-small"])
        docs = scope_docs(corpus)
        await index.ensure(docs["en"] + docs["bn"])
        tutor = OpenAITutor(key, TUTOR_MODEL, rec)
        rows = await teacher(tutor, index, corpus, questions, floor, a.cache / "answers.json")
        report["teacher"] = {"summary": teacher_summary(rows), "rows": rows}
    except BudgetExceeded as e:
        report["stopped"] = f"spend cap reached before a call to {e}"
    calls = [c for c in rec.calls]
    report["calls_this_run"] = {
        "count": len(calls),
        "ok": sum(c["status"] == "ok" for c in calls),
        "by_model": {
            m: {
                "calls": sum(c["model"] == m for c in calls),
                "input_tokens": sum(c.get("input_tokens", 0) for c in calls if c["model"] == m),
                "output_tokens": sum(c.get("output_tokens", 0) for c in calls if c["model"] == m),
            }
            for m in sorted({c["model"] for c in calls})
        },
    }
    logged = [json.loads(line) for line in log.read_text().splitlines()]
    report["calls_all_runs"] = {
        "count": len(logged),
        "statuses": {
            st: sum(c["status"] == st for c in logged) for st in {c["status"] for c in logged}
        },
    }
    (OUT / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n")
    print(
        json.dumps({k: v for k, v in report.items() if k not in ("retrieval", "teacher")}, indent=1)
    )
    if "teacher" in report:
        print(json.dumps(report["teacher"]["summary"], indent=1))
    for name in report.get("retrieval", {}):
        print(name, json.dumps(report["retrieval"][name]["summary"]))


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.phase_a")
    g = p.add_mutually_exclusive_group(required=True)
    g.add_argument("--dry-run", action="store_true")
    g.add_argument("--run", action="store_true")
    p.add_argument("--cap-usd", help="this run's cap; required for --run, no default")
    p.add_argument("--ledger-url")
    p.add_argument("--cache", type=Path)
    p.add_argument("--env", type=Path, default=Path(__file__).parents[2] / ".env")
    p.add_argument("--limit", type=int)
    a = p.parse_args(argv)
    if a.dry_run:
        dry_run(Decimal(a.cap_usd) if a.cap_usd else None)
        return
    a.cap_usd = authorized_cap(a.cap_usd, "ADHYAY_PHASE_A_APPROVED_CAP_USD", os.environ)
    if not a.ledger_url or not a.cache:
        raise SystemExit("--run needs --ledger-url and --cache")
    asyncio.run(run(a))


if __name__ == "__main__":
    main()
