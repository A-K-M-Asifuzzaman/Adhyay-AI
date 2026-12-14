"""Benchmark of the local generative AI Teacher (workstream H), one model per run.

    python -m scripts.eval.flagship.generative_bench --model qwen3.5:2b --api http://127.0.0.1:8305 \
        --api-pid PID --nli SNAPSHOT --out docs/v2/flagship/eval/generative-2b.json

Run through flagship-coord/heavy.sh with the dev API on :8305 started with ADHYAY_TUTOR=local_llm
and the same model (scripts/eval/flagship/generative_bench.zsh does both), so the full backend
is loaded while the model runs.

Part 1, self-authored items (generative_items.py): the teacher in-process with the real local
NLI model; rubric checks fixed in that file. Outputs may be read (own text).
Part 2, NCTB: a bounded sample of the frozen dev split (never held-out) through the live API as
one throwaway learner. Answer text is processed here only: the output holds kinds, counts,
booleans and timings. Faithfulness is re-checked independently: each shown generated sentence
against its cited passages with the local NLI model.
"""

import argparse
import asyncio
import json
import math
import os
import subprocess
import threading
import time
from collections import Counter, defaultdict
from pathlib import Path

import httpx

OLLAMA = "http://127.0.0.1:11434"
CODE = {"en": "en", "bn": "bn", "banglish": "bn"}


def pct(xs, p):
    xs = sorted(xs)
    return round(xs[min(len(xs) - 1, math.ceil(p / 100 * len(xs)) - 1)]) if xs else None


class Memory(threading.Thread):
    """Peak resident memory (GB) of the API, the Ollama runner and this process."""

    def __init__(self, api_pid):
        super().__init__(daemon=True)
        self.api_pid, self.peak, self.stop = api_pid, defaultdict(float), False

    def rss(self, pids):
        if not pids:
            return 0.0
        out = subprocess.run(["ps", "-o", "rss=", "-p", ",".join(map(str, pids))],
                             capture_output=True, text=True, timeout=10).stdout  # fmt: skip
        return sum(int(x) for x in out.split()) / 1e6

    def run(self):
        while not self.stop:
            runner = subprocess.run(["pgrep", "-f", "llama-server|ollama runner"], capture_output=True,
                                    text=True, timeout=10).stdout.split()  # fmt: skip
            sample = {"api": self.rss([self.api_pid] if self.api_pid else []),
                      "ollama_runner": self.rss(runner), "bench": self.rss([os.getpid()])}  # fmt: skip
            sample["total"] = sum(sample.values())
            for k, v in sample.items():
                self.peak[k] = max(self.peak[k], round(v, 2))
            time.sleep(0.5)


def free_percent():
    out = subprocess.run(["memory_pressure"], capture_output=True, text=True, timeout=30).stdout
    line = [x for x in out.splitlines() if "free percentage" in x]
    return int(line[0].split(":")[1].strip().rstrip("%")) if line else None


def unload_all():
    for m in httpx.get(f"{OLLAMA}/api/ps", timeout=10).json().get("models", []):
        httpx.post(f"{OLLAMA}/api/generate", json={"model": m["name"], "keep_alive": 0}, timeout=60)


def books(texts, medium):
    from services.api import rights
    from services.api.grounding import Evidence
    from services.api.seed_demo import PDF
    from services.api.sources import (
        SELF_AUTHORED,
        BlockRow,
        ChapterRow,
        PageRow,
        RevisionRow,
        digest,
    )

    data = PDF.read_bytes()
    r = RevisionRow(id="bench-rev", book_id="bench-book", edition_id="demo-original-2026",
                    grade_id="grade-7", medium=medium, source_sha256=digest(data), pdf_page_count=2,
                    pdf_bytes=data, approved=True, text_source="authored",
                    source_kind="synthetic_fixture", **SELF_AUTHORED)  # fmt: skip
    r.attached_grants = rights.self_authored(None, r.book_id, r.source_sha256)
    c = ChapterRow(id="bench-ch", revision_id=r.id, title="Bench", ordinal=0)
    out = []
    for i, text in enumerate(texts):
        p = PageRow(id=f"bench-p{i}", chapter_id=c.id, revision_id=r.id, pdf_page_index=i,
                    printed_page_label=str(i + 1), original_text=text, text_sha256=digest(text))  # fmt: skip
        out.append(Evidence(r, c, p, BlockRow(id=f"bench-b{i}", page_id=p.id, span_start=0,
                                              span_end=len(text), citation_id=f"bench-c{i}")))  # fmt: skip
    return out


class Recording:
    """Wraps the Ollama client: keeps the raw reply and timings of the last call."""

    def __init__(self, client):
        self.inner, self.model = client, client.model
        self.raw, self.last_meta = None, {}

    async def chat(self, system, user, schema):
        self.raw, self.last_meta = None, {}
        try:
            self.raw = await self.inner.chat(system, user, schema)
            return self.raw
        finally:
            self.last_meta = dict(self.inner.last_meta)


def has(text, alternatives):
    t = text.casefold()
    return any(a.casefold() in t for a in alternatives)


def speed(meta):
    if meta.get("eval_count") and meta.get("eval_duration"):
        return round(meta["eval_count"] / (meta["eval_duration"] / 1e9), 1)
    return None


async def self_part(teacher, rec):
    from scripts.eval.flagship.generative_items import ITEMS, MATHS
    from services.api.generative_teacher import (
        equations,
        math_problem,
        script_ok,
        step_holds,
        _values,
    )
    from services.api.math_solver import explain

    rows = []
    for i, it in enumerate(ITEMS):
        code = CODE[it["lang"]]
        ev = books(it["passages"], "english" if it["lang"] == "en" else "bangla")
        t0 = time.perf_counter()
        taught = await teacher.teach(it["question"], code, ev, previous=it["previous"])
        ms = (time.perf_counter() - t0) * 1000
        raw = " ".join(str(s.get("text", "")) for s in (rec.raw or {}).get("sentences") or [])
        shown = taught.answer.text if taught.kind == "generative_verified" else ""
        rows.append({
            "id": it["id"], "lang": it["lang"], "task": it["kind"], "kind": taught.kind,
            "reason": taught.stats.get("reason"), "ms": round(ms), "cold": i == 0,
            "load_ms": round((rec.last_meta.get("load_duration") or 0) / 1e6),
            "tok_s": speed(rec.last_meta), "out_tokens": rec.last_meta.get("eval_count"),
            "generated": taught.stats.get("generated"), "kept": taught.stats.get("kept"),
            "key_ok": bool(shown) and all(has(shown, g) for g in it["key"]),
            "absent_ok_shown": not any(has(shown, [a]) for a in it["absent"]),
            "absent_ok_raw": not any(has(raw, [a]) for a in it["absent"]),
            "language_ok": bool(shown) and script_ok(shown, code),
            "visual": taught.visual, "similar": len(taught.similar), "shown": shown,
        })  # fmt: skip
        print(it["id"], taught.kind, taught.stats, rows[-1]["key_ok"], rows[-1]["ms"], flush=True)
    for it in MATHS:
        code = CODE[it["lang"]]
        work = explain(it["problem"], code)
        t0 = time.perf_counter()
        got = await teacher.explain_math(work, it["question"], code, it.get("student"))
        ms = (time.perf_counter() - t0) * 1000
        sentences = [" ".join(str(s).split()) for s in (rec.raw or {}).get("sentences") or []]
        from services.api.generative_teacher import maths_attested
        from services.api.schemas import MathWork

        w = MathWork.model_validate(work)
        why = math_problem(sentences, maths_attested(w, it.get("student")), w.final_answer, code,
                           it.get("student")) if sentences else "no reply"  # fmt: skip
        roots = {v: set(x) for v, x in _values(w.final_answer).items()}
        derived = [e for e in equations(" ".join(sentences))
                   if e not in "".join(" ".join(w.steps).split())] if got else []  # fmt: skip
        text = " ".join(got.sentences) if got else ""
        final_said = bool(got) and (not roots or all(
            v in _values(text) and _values(text)[v][-1] in r for v, r in roots.items()))  # fmt: skip
        rows.append({
            "id": it["id"], "lang": it["lang"], "task": "mistake" if it.get("student") else "maths",
            "kind": "deterministic_math", "explained": got is not None, "reject_reason": why,
            "ms": round(ms), "cold": False, "load_ms": round((rec.last_meta.get("load_duration") or 0) / 1e6),
            "tok_s": speed(rec.last_meta), "out_tokens": rec.last_meta.get("eval_count"),
            "final_answer_kept": final_said or (bool(got) and not roots),
            "derived_steps_verified": sum(step_holds(e, roots) is True for e in derived),
            "language_ok": bool(got) and script_ok(text, code),
            "visual": got.visual if got else None, "similar": len(got.similar) if got else 0,
            "shown": text,
        })  # fmt: skip
        print(it["id"], got is not None, why, rows[-1]["ms"], flush=True)
    return rows


async def nctb_part(api, nli_verifier, limit_per_lang):
    from scripts.eval.flagship.run import Learner, data, hold_books, load
    from services.api.generative_teacher import script_ok

    items = [it for it in load("dev") if it["category"] in ("retrieval", "out_of_book")]
    chosen, count = [], Counter()
    for it in items:
        if it["category"] == "out_of_book" or count[it["lang"]] < limit_per_lang:
            chosen.append(it)
            count[it["lang"]] += it["category"] == "retrieval"
    ids = {it["id"] for it in chosen}
    chosen = [it for it in items if it["id"] in ids or any(
        c.get("follow_up_of") == it["id"] for c in chosen)]  # fmt: skip
    me = Learner(api, 120)
    held = await hold_books(me, chosen)
    rows, turns = [], {}
    for it in chosen:
        rec = {k: it.get(k) for k in ("id", "category", "sub", "lang")}
        base = turns.get(it.get("follow_up_of") or "")
        if base:
            sid = base[0]
        else:
            code, body = await me.call("POST", "/v1/tutor/sessions",
                                       {"scope": it["scope"], "mode": "explain"})  # fmt: skip
            sid = (data(body) or {}).get("id")
        if not sid:
            rec["error"] = "session"
            rows.append(rec)
            continue
        turn = {"question": it["question"], "language": CODE[it["lang"]]}
        if it.get("mode") and it["mode"] != "explain":
            turn["mode"] = it["mode"]
        if base:
            turn["follow_up_to"] = base[1]
        for _ in range(13):
            t0 = time.perf_counter()
            code, body = await me.call("POST", f"/v1/tutor/sessions/{sid}/turns", turn)
            if code != 429:
                break
            await asyncio.sleep(5)
        accepted = data(body) or {}
        answer = None
        if accepted.get("events_path"):
            answer, _ = await me.events(accepted["events_path"])
        rec["ms"] = round((time.perf_counter() - t0) * 1000)
        rec["http"] = code
        if accepted.get("id"):
            turns[it["id"]] = (sid, accepted["id"])
        a = answer or {}
        rec.update(kind=a.get("answer_kind"), status=a.get("answer_status"), notice=a.get("notice"),
                   mode=turn.get("mode", "explain"),
                   gold_abstain=it["gold"].get("answer_status") == "abstain",
                   abstained=a.get("answer_status") in ("not_found", "unsupported"),
                   citations=len(a.get("citations") or []),
                   citations_verified=sum(c.get("verification_status") == "verified_excerpt"
                                          for c in a.get("citations") or []))  # fmt: skip
        if a.get("answer_kind") == "generative_verified":
            quotes = {c["id"]: c["quote"] for c in a.get("citations") or []}
            entailed = 0
            for claim in a.get("claims") or []:
                cited = [quotes[i] for i in claim["citation_ids"] if i in quotes]
                best = 0.0
                for w in nli_verifier.windows(cited):
                    best = max(
                        best, (await nli_verifier.entailment.judge(w, claim["text"])).entailment
                    )
                entailed += best >= nli_verifier.entail
            rec.update(sentences=len(a.get("claims") or []), entailed=entailed,
                       language_ok=script_ok(a.get("text", ""), CODE[it["lang"]]))  # fmt: skip
        rows.append(rec)
        print(it["id"], rec.get("kind"), rec.get("status"), rec["ms"], flush=True)
    return rows, held


def summarise(selfrows, nctb):
    s = {}
    concept = [r for r in selfrows if r["task"] not in ("maths", "mistake")]
    answerable = [r for r in concept if r["task"] != "unanswerable"]
    for lang in ("en", "bn", "banglish", "all"):
        rs = [r for r in answerable if lang in ("all", r["lang"])]
        s[f"self_{lang}"] = {
            "items": len(rs),
            "generative_verified": sum(r["kind"] == "generative_verified" for r in rs),
            "key_facts_ok": sum(r["key_ok"] for r in rs),
            "no_absent_fact_shown": sum(r["absent_ok_shown"] for r in rs),
            "no_absent_fact_raw": sum(r["absent_ok_raw"] for r in rs),
            "language_ok": sum(r["language_ok"] for r in rs),
        }
    un = [r for r in concept if r["task"] == "unanswerable"]
    s["self_unanswerable"] = {
        "items": len(un),
        "no_absent_fact_shown": sum(r["absent_ok_shown"] for r in un),
    }
    m = [r for r in selfrows if r["task"] in ("maths", "mistake")]
    for task in ("maths", "mistake"):
        rs = [r for r in m if r["task"] == task]
        s[f"self_{task}"] = {"items": len(rs), "explained": sum(r["explained"] for r in rs),
                             "final_answer_kept": sum(r["final_answer_kept"] for r in rs),
                             "language_ok": sum(r["language_ok"] for r in rs),
                             "derived_steps_verified": sum(r["derived_steps_verified"] for r in rs),
                             "rejected": dict(Counter(r["reject_reason"] for r in rs if r["reject_reason"]))}  # fmt: skip
    warm = [r["ms"] for r in selfrows if not r["cold"]]
    s["latency_self_ms"] = {"cold": [r["ms"] for r in selfrows if r["cold"]],
                            "cold_load_ms": [r["load_ms"] for r in selfrows if r["cold"]],
                            "warm_p50": pct(warm, 50), "warm_p95": pct(warm, 95)}  # fmt: skip
    s["tokens_per_s_median"] = pct([r["tok_s"] for r in selfrows if r["tok_s"]], 50)
    s["self_fallback_reasons"] = dict(
        Counter(r.get("reason") for r in concept if r["kind"] != "generative_verified")
    )
    explain = [r for r in nctb if r.get("category") == "retrieval" and r.get("mode") == "explain"]
    eligible = [r for r in explain if r.get("citations")]
    for lang in ("en", "bn", "banglish", "all"):
        rs = [r for r in eligible if lang in ("all", r["lang"])]
        gen = [r for r in rs if r.get("kind") == "generative_verified"]
        s[f"nctb_{lang}"] = {
            "eligible": len(rs), "generative_verified": len(gen),
            "extractive": sum(r.get("kind") == "extractive" for r in rs),
            "timeouts": sum(r.get("notice") == "ai_unavailable" for r in rs),
            "sentences": sum(r["sentences"] for r in gen), "entailed": sum(r["entailed"] for r in gen),
            "language_ok": sum(r["language_ok"] for r in gen),
        }  # fmt: skip
    s["nctb_citations"] = {
        "cited": sum(r.get("citations", 0) for r in nctb),
        "verified": sum(r.get("citations_verified", 0) for r in nctb),
    }
    gold = [r for r in nctb if "gold_abstain" in r]
    s["nctb_abstention"] = {
        "should_abstain": sum(r["gold_abstain"] for r in gold),
        "abstained_correctly": sum(r["gold_abstain"] and r["abstained"] for r in gold),
        "should_answer": sum(not r["gold_abstain"] for r in gold),
        "answered": sum(not r["gold_abstain"] and not r["abstained"] for r in gold),
    }
    ms = [r["ms"] for r in nctb if "ms" in r]
    s["latency_nctb_ms"] = {"p50": pct(ms, 50), "p95": pct(ms, 95), "max": pct(ms, 100)}
    s["nctb_http"] = dict(Counter(str(r.get("http")) for r in nctb))
    return s


async def main_async(a):
    from services.api.entailment import LocalEntailment
    from services.api.generative_teacher import LocalClaimVerifier, LocalTeacher, OllamaClient

    unload_all()
    before = free_percent()
    mem = Memory(a.api_pid)
    mem.start()
    rec = Recording(OllamaClient(a.model, timeout=a.budget, keep_alive="30s"))
    verifier = LocalClaimVerifier(LocalEntailment(a.nli))
    teacher = LocalTeacher(rec, verifier, budget_seconds=a.budget)
    t0 = time.time()
    selfrows = await self_part(teacher, rec)
    nctb, held = ([], {}) if not a.api else await nctb_part(a.api, verifier, a.per_lang)
    mem.stop = True
    out = {"model": a.model, "budget_s": a.budget, "wall_s": round(time.time() - t0),
           "free_percent_before": before, "free_percent_after": free_percent(),
           "peak_rss_gb": dict(mem.peak), "held_http": dict(Counter(map(str, held.values()))),
           "summary": summarise(selfrows, nctb), "self_rows": selfrows, "nctb_rows": nctb}  # fmt: skip
    a.out.write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n")
    print(json.dumps(out["summary"], ensure_ascii=False, indent=1))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--model", required=True)
    p.add_argument("--api")
    p.add_argument("--api-pid", type=int)
    p.add_argument("--nli", type=Path, required=True)
    p.add_argument("--budget", type=float, default=35.0)
    p.add_argument("--per-lang", type=int, default=14)
    p.add_argument("--out", type=Path, required=True)
    asyncio.run(main_async(p.parse_args()))


if __name__ == "__main__":
    main()
