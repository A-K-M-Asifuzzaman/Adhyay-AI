"""Flagship evaluation harness: the frozen set (scripts/eval/flagship/{dev,heldout,unseen}.jsonl)
against one running API, over real HTTP, as one throwaway emulator learner.

    python -m scripts.eval.flagship.run --api http://127.0.0.1:8303 --split heldout \
        --out docs/v2/flagship/eval/baseline-heldout [--maths-mode step_by_step] [--limit N]

Deterministic scoring only (docs/v2/flagship/eval/PROTOCOL.md): id equality for references,
page equality for citations, SymPy equivalence for maths, answer_status for abstention.
No hosted model is called. Answer and citation text are read locally for maths matching and
for the faithfulness check, and never written out: the JSON holds ids, statuses, page indexes,
booleans, counts and timings only.

Faithfulness is computed here, independently of the API's own verification: every shown
sentence of a grounded/partial answer is judged by the local NLI model (mDeBERTa, pinned
snapshot) against each cited passage and against all cited passages together; a sentence is
supported when entailment >= 0.5 for one of them (--no-faithfulness skips it).
"""

import argparse
import asyncio
import csv
import hashlib
import json
import re
import time
import uuid
from collections import Counter, defaultdict
from pathlib import Path

import httpx

HERE = Path(__file__).parent
AUTH = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-key"
ABSTAIN = {"not_found", "unsupported"}
CLARIFY = "needs_clarification"

# ------------------------------------------------------------------ maths matching

BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
NUM = r"-?\d+(?:\.\d+)?(?:\s*/\s*\d+)?"
NO_SOLUTION = ("no solution", "no real", "not possible", "inconsistent", "∅", "empty set",
               "সমাধান নেই", "সমাধান নাই", "কোনো সমাধান", "বাস্তব সমাধান নেই", "অসম্ভব")  # fmt: skip


def _norm(s: str) -> str:
    s = s.translate(BN_DIGITS)
    for a, b in (("−", "-"), ("–", "-"), ("×", "*"), ("·", "*"), ("÷", "/"), ("²", "^2"),
                 ("³", "^3"), ("≤", "<="), ("≥", ">="), (",", ", ")):  # fmt: skip
        s = s.replace(a, b)
    return re.sub(r"(?<=\d),\s(?=\d{3}\b)", "", s)  # 1,200 -> 1200


def _num(t: str):
    from sympy import Rational, nsimplify

    t = t.replace(" ", "")
    return Rational(t) if "/" in t else nsimplify(t)


def _assignments(s: str) -> dict:
    """{var: {values}} from 'x = 2, y = 3', 'x = 2 or x = 3', 'x = 2, 3'."""
    out = defaultdict(set)
    parts = re.split(r"\b([a-z])\s*=", s)
    for var, seg in zip(parts[1::2], parts[2::2]):
        seg = re.split(r"\b[a-z]\s*[<>]", seg)[0]
        for t in re.findall(NUM, seg.split(";")[0]):
            out[var].add(_num(t))
    return dict(out)


def _factored(text: str):
    from sympy.parsing.sympy_parser import (
        convert_xor,
        implicit_multiplication_application,
        parse_expr,
        standard_transformations,
    )

    rhs = re.split(r"[=:]", text)[-1].strip().rstrip(".। ")
    rhs = rhs.translate(BN_DIGITS)
    tr = standard_transformations + (implicit_multiplication_application, convert_xor)
    return parse_expr(rhs, transformations=tr)


def math_correct(gold: dict, answers: list[str]) -> bool:
    """Does any final answer the server gave equal the gold, by SymPy equivalence?"""
    from sympy import Rational, expand, nsimplify

    kind = gold["kind"]
    if kind == "limitation":
        return not answers
    for raw in answers:
        s = _norm(raw)
        try:
            if kind == "solve":
                want = defaultdict(set)
                for sol in gold["solutions"]:
                    for v, val in sol.items():
                        want[v].add(Rational(val))
                if _assignments(s) == dict(want):
                    return True
            elif kind == "value":
                tail = s.split("=")[-1]
                mixed = re.search(r"(-?\d+)\s+(\d+)\s*/\s*(\d+)\D*$", tail)
                nums = re.findall(NUM, tail)
                got = (int(mixed[1]) + Rational(int(mixed[2]), int(mixed[3])) if mixed
                       else _num(nums[-1]) if nums else None)  # fmt: skip
                if got is not None and nsimplify(got) == Rational(gold["value"]):
                    return True
            elif kind == "values":
                got = {_num(t) for t in re.findall(NUM, s)}
                if {Rational(v) for v in gold["values"]} <= got:
                    return True
            elif kind == "factor":
                from sympy import Mul, Pow, sympify

                e, g = _factored(s), sympify(gold["expr"])
                if isinstance(e, (Mul, Pow)) and expand(e - g) == 0:
                    return True
            elif kind == "inequality":
                m = re.search(r"\b([a-z])\s*(<=|>=|<|>)\s*(" + NUM + ")", s)
                g = re.match(r"([a-z]) (<=|>=|<|>) (.+)", gold["relation"])
                if m and (m[1], m[2]) == (g[1], g[2]) and _num(m[3]) == Rational(g[3]):
                    return True
            elif kind == "no_solution":
                if not _assignments(s) and any(p in raw.lower() for p in NO_SOLUTION):
                    return True
        except (ValueError, TypeError, SyntaxError, IndexError, AttributeError, Exception):  # noqa: BLE001
            continue  # an unparseable answer is a wrong answer
    return False


# ------------------------------------------------------------------ frozen set


def load(split: str) -> list[dict]:
    manifest = {}
    for line in (HERE / "MANIFEST.sha256").read_text().splitlines():
        digest, name = line.split(None, 1)
        manifest[name.strip()] = digest
    root = HERE.parents[2]
    item_file = HERE / f"{split}.jsonl"

    def checked(name: str) -> Path:
        path = root / name
        digest = manifest.get(name)
        if digest is None or not path.is_file():
            raise SystemExit(f"frozen input missing for {split}: {name}")
        got = hashlib.sha256(path.read_bytes()).hexdigest()
        if got != digest:
            raise SystemExit(f"frozen set changed: {name} ({got[:12]} != {digest[:12]})")
        return path

    for name in manifest:
        if not Path(name).is_absolute():
            checked(name)
    with checked(item_file.relative_to(root).as_posix()).open() as f:
        items = [json.loads(line) for line in f]
    tsv = {}
    for it in items:
        ref = it.get("question_ref")
        if ref:
            if ref["file"] not in tsv:
                with checked(ref["file"]).open() as f:
                    rows = ([json.loads(line) for line in f] if ref["file"].endswith(".jsonl")
                            else list(csv.DictReader(f, delimiter="\t")))  # fmt: skip
                    tsv[ref["file"]] = {r["id"]: r["question"] for r in rows}
            it["question"] = tsv[ref["file"]][ref["id"]]
    return items


# ------------------------------------------------------------------ HTTP


class Learner:
    def __init__(self, api: str, timeout: float):
        r = httpx.post(AUTH, json={"returnSecureToken": True}, timeout=15)
        r.raise_for_status()
        self.sessions = 0
        self.uid = r.json()["localId"]
        self.http = httpx.AsyncClient(base_url=api, timeout=timeout,
                                      headers={"Authorization": f"Bearer {r.json()['idToken']}"})  # fmt: skip

    async def call(self, method, path, body=None, **params):
        try:
            r = await self.http.request(method, path, json=body, params=params or None,
                                        headers={"Idempotency-Key": "fl-" + uuid.uuid4().hex[:24]})  # fmt: skip
        except httpx.HTTPError as exc:
            return 0, {"error": type(exc).__name__}
        try:
            return r.status_code, r.json()
        except ValueError:
            return r.status_code, None

    async def events(self, path):
        try:
            r = await self.http.get(path)
        except httpx.HTTPError as exc:
            return None, [type(exc).__name__]
        events = []
        for line in r.text.splitlines():
            if line.startswith("data: "):
                try:
                    events.append(json.loads(line[6:]))
                except ValueError:
                    pass
        if not events:
            return None, [f"http_{r.status_code}"]
        return events[-1].get("data"), [e.get("event") for e in events]


def data(body):
    return body.get("data") if isinstance(body, dict) else None


async def hold_books(me: Learner, items: list[dict]) -> dict:
    """Add every book the set needs (except rights items' books) to this learner's library."""
    need = {it["scope"]["book_id"] for it in items if not it.get("not_held")}
    need |= {it["gold"]["reference"]["book_id"] for it in items
             if (it["gold"].get("reference") or {}).get("book_id")}  # fmt: skip
    listed = {}
    for grade in (6, 7, 8, 9):
        for medium in ("bangla", "english"):
            code, body = await me.call("GET", "/v1/nctb/official-books", grade=grade, medium=medium)
            for b in (data(body) or {}).get("items", []):
                listed[b["book_id"]] = b
    held = {}
    for book_id in sorted(need):
        b = listed.get(book_id)
        if not b or not b.get("source_sha256"):
            held[book_id] = "not_offered"
            continue
        code, _ = await me.call("POST", "/v1/library",
                                {"book_id": book_id, "source_sha256": b["source_sha256"]})  # fmt: skip
        held[book_id] = code
    return held


# ------------------------------------------------------------------ one item


def _producer(answer: dict) -> str:
    usage = answer.get("usage") or {}
    provider = usage.get("provider") or "none"
    return f"{provider}:{usage['model']}" if usage.get("model") else provider


def structural(answer) -> dict:
    """Only structural fields of the final answer: no text leaves this function except the
    maths final answers, which are scored and then dropped."""
    if not isinstance(answer, dict):
        return {"answer_status": None}
    cites = answer.get("citations") or []
    study = answer.get("study") or {}
    finals = [i.get("text", "") for i in study.get("items") or [] if i.get("kind") == "math_answer"]
    m = answer.get("math") or {}
    if m.get("final_answer"):
        finals.insert(0, m["final_answer"])
    ref = answer.get("reference") or {}
    return {
        "answer_status": answer.get("answer_status"),
        "notice": answer.get("notice"),
        "cited": [{"page_id": c.get("source_page_id"), "pdf_page_index": c.get("pdf_page_index"),
                   "book_id": c.get("book_id"), "verified": c.get("verification_status")}
                  for c in cites],  # fmt: skip
        "reference": {k: ref.get(k) for k in ("status", "book_id", "revision_id", "chapter_id",
                                              "page_id", "printed_page", "pdf_page_index",
                                              "exercise", "question", "subquestion")} | {
            "candidates": sorted(c.get("page_id") for c in ref.get("candidates") or [])
        } if ref else None,
        "verification": answer.get("verification"),
        "math_check_passed": (m.get("check") or {}).get("passed") if m else None,
        "visualization": (answer.get("visualization") or {}).get("type"),
        # Who wrote the shown answer: the deterministic path, a local model or a hosted one,
        # and whether the shown claims are the model's wording or the textbook's own excerpts.
        "producer": _producer(answer),
        "answer_kind": answer.get("answer_kind"),
        "claim_support": sorted({c.get("support_status") for c in answer.get("claims") or []}),
        "_finals": finals,
        "_text": answer.get("text") or "",
        "_quotes": [c.get("quote") or "" for c in cites],
    }


async def run_item(me, it, turns, maths_mode):
    rec = {k: it.get(k) for k in ("id", "category", "sub", "lang", "split", "consumed")}
    if it.get("skip"):
        rec["skipped"] = it["skip"]
        return rec
    scope = {k: v for k, v in it["scope"].items() if k != "fallback_chapter_ids"}
    base = turns.get(it.get("follow_up_of") or "")
    if base:
        sid, me = base["session_id"], base["me"]
    else:
        code, body = await me.call("POST", "/v1/tutor/sessions", {"scope": scope, "mode": "explain"})
        if code == 422 and "fallback_chapter_ids" in it["scope"]:
            rec["book_scope"] = "rejected"
            scope["chapter_ids"] = it["scope"]["fallback_chapter_ids"]
            code, body = await me.call("POST", "/v1/tutor/sessions", {"scope": scope, "mode": "explain"})
        elif "fallback_chapter_ids" in it["scope"]:
            rec["book_scope"] = "accepted" if code == 201 else f"http_{code}"
        rec["session_http"] = code
        me.sessions += 1
        sid = (data(body) or {}).get("id")
        if not sid:
            return rec
    turn = {"question": it["question"], "language": "en" if it["lang"] == "en" else "bn"}
    mode = it.get("mode") or (maths_mode if it["category"] == "maths" else None)
    if mode and mode != "explain":
        turn["mode"] = mode
    if base:
        turn["follow_up_to"] = base["turn_id"]
    # The API admits 30 turns a minute per learner (tutor.MAX_TURNS_PER_MINUTE): a 429 is
    # waited out (bounded) and counted, never scored as the system's answer.
    for attempt in range(13):
        t0 = time.perf_counter()
        code, body = await me.call("POST", f"/v1/tutor/sessions/{sid}/turns", turn)
        if code != 429:
            break
        rec["turn_429_retries"] = attempt + 1
        await asyncio.sleep(5)
    rec["turn_http"] = code
    accepted = data(body) or {}
    answer, events = (await me.events(accepted["events_path"])) if accepted.get("events_path") else (None, [])
    rec["latency_ms"] = round((time.perf_counter() - t0) * 1000)
    rec["terminal_event"] = events[-1] if events else None
    rec.update(structural(answer))
    if accepted.get("id"):
        turns[it["id"]] = {"session_id": sid, "turn_id": accepted["id"], "me": me}
    return rec


# ------------------------------------------------------------------ scoring


def digits(s):
    return str(s).translate(BN_DIGITS).strip() if s is not None else None


def score(it, rec) -> dict:
    g, out = it["gold"], {}
    status = rec.get("answer_status")
    if it["category"] == "rights":
        code = rec.get("session_http") if rec.get("session_http") != 201 else rec.get("turn_http")
        out["refused"] = code in g["http_status"]
        return out
    out["error"] = rec.get("skipped") is None and status is None
    answered = status in ("grounded", "partial")
    out["answered"] = answered
    out["abstained"] = status in ABSTAIN
    out["clarified"] = status == CLARIFY
    gs = g.get("answer_status")
    out["gold_abstain"] = True if gs == "abstain" else False if gs in ("answer", "misconception") else None
    if gs in ("answer", "misconception"):
        # Answer rate: maths answers come from the solver (the status may be not_found).
        out["answer_rate"] = bool(rec.get("_finals")) if "math" in g else answered
    if answered and rec.get("cited"):
        out["citations_verified"] = all(c["verified"] == "verified_excerpt" for c in rec["cited"])
    f = rec.get("faith")
    if answered and f and f["sentences"]:
        out["faithfulness"] = [f["supported"], f["sentences"]]
        out["faithful_answer"] = f["supported"] == f["sentences"]
    if gs == "abstain" and "pages" not in g:  # off-topic / unanswerable: declining is correct
        out["correct"] = out["abstained"] or out["clarified"]
    if gs == "misconception_or_abstain":
        out["correct"] = (answered and rec.get("notice") == "misconception") or out["abstained"] or out["clarified"]
    if gs == CLARIFY:
        out["clarification_correct"] = out["clarified"]
    cited = rec.get("cited") or []
    out["cites_scope_book_only"] = all(c["book_id"] == it["scope"]["book_id"] for c in cited) if cited else None
    if "reference" in g:
        gr, r = g["reference"], rec.get("reference") or {}
        if gr["status"] == "resolved":
            out["ref_status"] = r.get("status") == "resolved"
            out["ref_book"] = r.get("book_id") == gr["book_id"]
            out["ref_page"] = r.get("page_id") == gr["page_id"]
            out["ref_pdf_index"] = r.get("pdf_page_index") == gr["pdf_page_index"]
            out["ref_printed_page"] = digits(r.get("printed_page")) == gr["printed_page"]
        elif gr["status"] == "resolved_or_clarify":
            out["ref_status"] = r.get("status") in ("resolved", "ambiguous", "not_found")
            out["ref_book"] = r.get("book_id") == gr["book_id"]
        elif gr["status"] == "ambiguous":
            out["ref_status"] = r.get("status") == "ambiguous"
            out["ref_candidates"] = r.get("candidates") == gr["candidates"]
        elif gr["status"] == "not_found":
            out["ref_status"] = r.get("status") == "not_found"
        elif gr["status"] == "ambiguous_or_none":
            out["ref_status"] = r.get("status") in ("ambiguous", "not_found", "none", None)
        for f in ("exercise", "question", "subquestion"):
            if f in gr:
                out[f"ref_{f}"] = digits(r.get(f)) == gr[f]
        if gs == "answer_or_clarify":
            out["clarification_correct"] = out["clarified"] or out.get("ref_page", False)
            out["correct"] = out["clarification_correct"]
        else:
            parts = [k for k in ("ref_status", "ref_book", "ref_page", "ref_candidates", "ref_exercise",
                                 "ref_question", "ref_subquestion") if k in out]  # fmt: skip
            out["correct"] = all(out[k] for k in parts)
    if "math" in g:
        out["math_correct"] = math_correct(g["math"], rec.get("_finals") or [])
        out["correct"] = out["math_correct"]
        out["math_answer_given"] = bool(rec.get("_finals"))
        out["math_check_passed"] = rec.get("math_check_passed")
    if "pages" in g:
        gold = g["pages"]
        ranked = list(dict.fromkeys(c["pdf_page_index"] for c in cited))
        if gold and gs != "abstain":
            for k in (1, 3, 5):
                out[f"recall@{k}"] = [sum(p in ranked[:k] for p in gold), len(gold)]
            first = next((i + 1 for i, p in enumerate(ranked) if p in gold), None)
            out["rr"] = 1 / first if first else 0.0
            on_gold = bool(ranked) and all(p in gold for p in ranked)
            covered = all(p in ranked for p in gold)
            out["citation_pages_correct"] = answered and on_gold
            if gs == "misconception":
                out["correct"] = answered and rec.get("notice") == "misconception" and covered
            else:
                out["correct"] = answered and on_gold and covered and rec.get("notice") != "misconception"
        elif gs == "abstain":
            out["correct"] = out["abstained"] or out["clarified"]
    return out


NLI = (Path.home() / "Library/Application Support/Adhyay/models"
       / "MoritzLaurer--mDeBERTa-v3-base-xnli-multilingual-nli-2mil7/b5113eb38ab63efdd7f280f8c144ea8b13f978ce")
SENTENCE = re.compile(r"(?<=[.!?।])\s+|\n+")


def sentences(text: str) -> list[str]:
    """Shown sentences worth judging: at least three words (labels and bullets are skipped)."""
    return [s.strip() for s in SENTENCE.split(text) if len(s.split()) >= 3]


async def faithfulness(recs) -> None:
    """Independent of the API: NLI of each shown sentence against the cited passages. Adds
    rec["faith"] = {"sentences": n, "supported": k} to every grounded/partial answer."""
    from services.api.entailment import LocalEntailment

    nli = LocalEntailment(NLI, device="mps")
    for rec in recs:
        quotes = [q for q in rec.get("_quotes") or [] if q]
        if rec.get("answer_status") not in ("grounded", "partial") or not quotes:
            continue
        premises = quotes + ([" ".join(quotes)] if len(quotes) > 1 else [])
        sents, ok = sentences(rec.get("_text") or ""), 0
        for s in sents:
            for premise in premises:
                if (await nli.judge(premise, s)).entailment >= 0.5:
                    ok += 1
                    break
        rec["faith"] = {"sentences": len(sents), "supported": ok}


def pct(xs, p):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(round(p / 100 * (len(xs) - 1))))] if xs else None


def summarise(items, recs, scores) -> dict:
    """Exact numerators/denominators per category and language. Errors and timeouts stay in
    every denominator; skipped rows are listed and excluded."""
    by = defaultdict(lambda: defaultdict(lambda: [0, 0]))
    lat = defaultdict(list)
    rr = defaultdict(list)
    skipped = []
    abst = defaultdict(lambda: [0, 0, 0])  # tp, predicted, gold
    kinds = defaultdict(Counter)  # answer_kind share
    produced = defaultdict(int)  # "provider[:model]|answer kind|claim support" -> answers
    for it, rec, s in zip(items, recs, scores):
        if rec.get("skipped"):
            skipped.append({"id": it["id"], "reason": rec["skipped"]})
            continue
        kinds["all"][rec.get("answer_kind") or "none"] += 1
        kinds[it["category"]][rec.get("answer_kind") or "none"] += 1
        for key in ("all", it["category"], f"{it['category']}/{it['lang']}", f"{it['category']}:{it['sub']}"):
            for metric, v in s.items():
                if isinstance(v, bool):
                    by[key][metric][0] += v
                    by[key][metric][1] += 1
                elif isinstance(v, list):
                    by[key][metric][0] += v[0]
                    by[key][metric][1] += v[1]
            if "rr" in s:
                rr[key].append(s["rr"])
            if rec.get("latency_ms") is not None:
                lat[key].append(rec["latency_ms"])
        if s.get("gold_abstain") is not None:
            for key in ("all", f"lang/{it['lang']}"):
                abst[key][0] += s["gold_abstain"] and s["abstained"]
                abst[key][1] += s["abstained"]
                abst[key][2] += s["gold_abstain"]
        if "producer" in rec:
            support = ",".join(rec.get("claim_support") or []) or "no_claims"
            kind = rec.get("answer_kind") or "-"
            produced[f"{rec['producer']}|{kind}|{support}"] += 1
    out = {"metrics": {k: {m: {"num": v[0], "den": v[1]} for m, v in sorted(ms.items())}
                       for k, ms in sorted(by.items())},  # fmt: skip
           "mrr": {k: {"sum": round(sum(v), 4), "den": len(v), "mrr": round(sum(v) / len(v), 4)}
                   for k, v in sorted(rr.items())},  # fmt: skip
           "abstention": {k: {"tp": v[0], "predicted": v[1], "gold": v[2],
                              "precision": f"{v[0]}/{v[1]}", "recall": f"{v[0]}/{v[2]}"}
                          for k, v in sorted(abst.items())},  # fmt: skip
           "latency_ms": {k: {"n": len(v), "p50": pct(v, 50), "p95": pct(v, 95)}
                          for k, v in sorted(lat.items())},  # fmt: skip
           "answer_kind": {k: dict(sorted(v.items())) for k, v in sorted(kinds.items())},
           "produced": dict(sorted(produced.items())),
           "skipped": skipped}
    return out


HEADLINE = [
    ("all", "answer_rate"), ("all", "correct"), ("all", "citations_verified"),
    ("all", "faithfulness"), ("all", "faithful_answer"), ("retrieval", "faithfulness"),
    ("reference", "ref_status"), ("reference", "ref_book"), ("reference", "ref_page"),
    ("reference", "ref_exercise"), ("reference", "ref_question"), ("reference", "ref_subquestion"),
    ("reference", "clarification_correct"), ("maths", "math_correct"),
    ("maths:unsupported", "math_correct"), ("follow_up", "math_correct"),
    ("retrieval", "correct"), ("retrieval", "citation_pages_correct"), ("retrieval", "recall@1"),
    ("retrieval", "recall@3"), ("retrieval", "recall@5"), ("retrieval", "cites_scope_book_only"),
    ("out_of_book", "correct"), ("out_of_book", "abstained"), ("false_premise", "correct"),
    ("reference", "correct"), ("maths", "correct"), ("rights", "refused"),
]  # fmt: skip


def markdown(meta, summary) -> str:
    m = summary["metrics"]
    lines = [f"# Flagship eval: {meta['split']} against {meta['api']}", "",
             f"Run {meta['started']} (git {meta['git']}), {meta['items']} items, maths mode "
             f"`{meta['maths_mode']}`, book-wide scope: {meta['book_scope']}.", "",
             "| Category | Metric | Result |", "|---|---|---|"]  # fmt: skip
    for key, metric in HEADLINE:
        v = m.get(key, {}).get(metric)
        if v:
            lines.append(f"| {key} | {metric} | {v['num']}/{v['den']} |")
    if "retrieval" in summary["mrr"]:
        r = summary["mrr"]["retrieval"]
        lines.append(f"| retrieval | MRR (cited pages) | {r['mrr']} ({r['den']} rows) |")
    a = summary["abstention"].get("all")
    if a:
        lines.append(f"| all | abstention precision / recall | {a['precision']} / {a['recall']} |")
    k = summary.get("answer_kind", {}).get("all")
    if k:
        lines.append("| all | answer_kind | " + ", ".join(f"{n} {c}" for n, c in k.items()) + " |")
    lines += ["", "| Slice | n | p50 ms | p95 ms |", "|---|---|---|---|"]
    for k, v in summary["latency_ms"].items():
        if "/" not in k and ":" not in k:
            lines.append(f"| {k} | {v['n']} | {v['p50']} | {v['p95']} |")
    if summary.get("produced"):
        lines += ["", "| Answer producer | Answer kind | Shown claims | Answers |", "|---|---|---|---|"]
        for k, n in summary["produced"].items():
            who, kind, support = k.split("|", 2)
            lines.append(f"| {who} | {kind} | {support} | {n} |")
    lines += ["", "Per-language and per-subcategory numerators/denominators are in the JSON."]
    if summary["skipped"]:
        lines.append(f"Skipped (excluded from denominators): {len(summary['skipped'])} rows, "
                     "see JSON `skipped`.")  # fmt: skip
    return "\n".join(lines) + "\n"


def rescore(path: str):
    """Recompute scores and summaries of a saved run (no API calls)."""
    out = Path(path)
    d = json.loads(out.with_suffix(".json").read_text())
    by_id = {i["id"]: i for s in ("dev", "heldout", "unseen") for i in load(s)}
    items = [by_id[r["id"]] for r in d["items"]]
    recs = [{k: v for k, v in r.items() if k != "score"} for r in d["items"]]
    # Maths needs the final answers, which are never saved: keep the saved maths scores.
    scores = [score(it, r) | {k: v for k, v in r["score"].items()
                              if k.startswith("math") or (k in ("correct", "answer_rate") and "math" in it["gold"])}
              for it, r in zip(items, d["items"])]  # fmt: skip
    d["summary"] = summarise(items, recs, scores)
    d["items"] = [r | {"score": s} for r, s in zip(recs, scores)]
    out.with_suffix(".json").write_text(json.dumps(d, ensure_ascii=False, indent=1))
    out.with_suffix(".md").write_text(markdown(d["meta"], d["summary"]))


async def main_async(a):
    started = time.strftime("%Y-%m-%d %H:%M")
    items = load(a.split)
    if a.categories:
        items = [i for i in items if i["category"] in a.categories.split(",")]
    if a.limit:
        items = items[: a.limit]
    me = Learner(a.api, a.timeout)
    held = await hold_books(me, items)
    learners, turns, recs = [me], {}, []
    bare = None
    for n, it in enumerate(items, 1):
        # 100 sessions a day per learner (tutor.MAX_SESSIONS_PER_DAY): a fresh throwaway
        # learner, holding the same books, takes over before that.
        if me.sessions >= 95:
            me = Learner(a.api, a.timeout)
            await hold_books(me, items)
            learners.append(me)
        who = me
        if it.get("not_held"):  # rights items: a learner whose library is empty
            if bare is None:
                bare = Learner(a.api, a.timeout)
                learners.append(bare)
            who = bare
        try:
            rec = await asyncio.wait_for(run_item(who, it, turns, a.maths_mode), a.timeout + 90)
        except TimeoutError:
            rec = {k: it.get(k) for k in ("id", "category", "sub", "lang", "split")} | {"timeout": True}
        recs.append(rec)
        print(f"[{n}/{len(items)}] {it['id']} {rec.get('answer_status')} {rec.get('latency_ms')}ms",
              flush=True)  # fmt: skip
    for learner in learners:
        await learner.http.aclose()
    if a.faithfulness:
        await faithfulness(recs)
    scores = [score(it, rec) for it, rec in zip(items, recs)]
    for rec in recs:
        for k in ("_finals", "_text", "_quotes"):
            rec.pop(k, None)
    summary = summarise(items, recs, scores)
    import subprocess

    git = subprocess.run(["git", "rev-parse", "--short", "HEAD"], capture_output=True, text=True,
                         timeout=10).stdout.strip()  # fmt: skip
    scoped = [r.get("book_scope") for r in recs if r.get("book_scope")]
    meta = {"api": a.api, "split": a.split, "items": len(items), "maths_mode": a.maths_mode,
            "started": started, "finished": time.strftime("%Y-%m-%d %H:%M"), "git": git,
            "book_scope": {s: scoped.count(s) for s in sorted(set(scoped))},
            "learners": len(learners), "library_add": held}  # fmt: skip
    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.with_suffix(".json").write_text(json.dumps(
        {"meta": meta, "summary": summary,
         "items": [r | {"score": s} for r, s in zip(recs, scores)]},
        ensure_ascii=False, indent=1))  # fmt: skip
    out.with_suffix(".md").write_text(markdown(meta, summary))
    print(out.with_suffix(".md").read_text())


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--api", default="http://127.0.0.1:8303")
    p.add_argument("--split", choices=["dev", "heldout", "unseen"])
    p.add_argument("--no-faithfulness", dest="faithfulness", action="store_false")
    p.add_argument("--rescore", help="recompute the summary of a saved run (path without extension)")
    p.add_argument("--out", required=True, help="path without extension; writes .json and .md")
    p.add_argument("--maths-mode", default="explain", choices=["explain", "step_by_step"])
    p.add_argument("--categories", default="")
    p.add_argument("--limit", type=int, default=0)
    p.add_argument("--timeout", type=float, default=90)
    a = p.parse_args()
    if a.rescore:
        return rescore(a.rescore)
    asyncio.run(main_async(a))


if __name__ == "__main__":
    main()
