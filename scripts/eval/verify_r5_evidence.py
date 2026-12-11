"""Offline re-verification of the saved QA-01-R5 evidence (Phase E-01). Makes no network call.

usage: PYTHONPATH=. python scripts/eval/verify_r5_evidence.py [--db adhyay_qa01r1_demo] --out report.json

Counts are re-derived here with their own tally code, not with paid_semantic_eval.analyse(); only the
frozen decision functions (assess, decide, checked, claim_content) are shared, because they are what
is being evaluated. Exits non-zero if any check fails. Prints no money figures.
"""

import argparse
import hashlib
import json
import subprocess
import sys
from collections import Counter

from scripts.eval.paid_semantic_eval import PRICING, record_key
from services.api.claim_check import Verdict, assess
from services.api.grounding import claim_content
from services.api.openai_tutor import cost
from services.api.semantic_verifier import PROMPT_VERSION, Judgment, checked, decide

EV = "docs/qa-01-r5/evidence"
FINAL = "docs/qa-01-r4/evidence/r4_final_eval.jsonl"
DEV = [f"services/api/tests/fixtures/claim_support/{n}.jsonl"
       for n in ("dev", "heldout", "r2_independent", "r3_consumed", "r4_dev")]  # fmt: skip
FREEZE = "4a2e3b1"
FROZEN = {  # FREEZE-RECORD.md, as committed at 4a2e3b1
    FINAL: "8f3499d604ed73c83bd38ecd877725881483fccc932ad975b8ddb2db3d95d8a4",
    "services/api/claim_check.py": "6f9ea4916c3a4cacf11b250e8a0867f056c99f444c2e5e98907c7102fe89714c",
    "services/api/quantities.py": "cb1c52f94537650b2d343b661fd7b23224cf451ce6f6ab47aad9a9da900a55bf",
    "services/api/numeric.py": "ec98f064d9138a5a2a8bdc9d57501dd0bfa888f7c44b548004c2a8863ed09203",
    "services/api/semantic_verifier.py": "e12fe1c9cf704457e7a5265e565b4def6182b247774898d0036369d769370cac",
    "services/api/grounding.py": "626b4417cdc02915ff48174e2276cefb12b2a609cce8d7101f6c880e283caeb6",
    "scripts/eval/paid_semantic_eval.py": "bea0397e11c247f0a338774f1f612c445e0e523f5cfec7166235127403345048",
    "uv.lock": "eafc9591e163b7c73578c03cab14391e7a881dbeeebcc76d241ac81619b8eece",
}
LABELS = ("supported", "contradicted", "insufficient")
CAPS: dict[str, str] = {}  # per-run caps, passed with --caps (never written in the repo)

checks: dict[str, bool] = {}
facts: dict = {}


def check(name: str, ok: bool, **detail):
    checks[name] = bool(ok)
    if detail:
        facts[name] = detail
    print(("PASS " if ok else "FAIL ") + name, detail if detail else "")


def git(*args) -> bytes:
    return subprocess.run(["git", *args], capture_output=True, check=True).stdout


def rows(paths):
    return [json.loads(line) for p in paths for line in open(p)]


def squash(t: str) -> str:
    return " ".join(t.split()).casefold()


def benchmark(name, model, paths, expect_records, gate=False):
    data = rows(paths)
    rec = json.load(open(f"{EV}/{name}-records.json"))
    by_key = {}
    for r in data:
        by_key.setdefault(record_key(model, r), r)
    layer_c = {
        k
        for k, r in by_key.items()
        if assess(r["claim"], r["evidence"]).reason.startswith("exact whole")
    }
    check(f"{name}: one record per claim needing a call, and nothing else",
          set(rec) == set(by_key) - layer_c and len(rec) == expect_records,
          records=len(rec), unique_claims=len(by_key), layer_c=len(layer_c))  # fmt: skip
    check(f"{name}: every record key binds model, prompt and exact claim+evidence",
          all(k.split("|")[0] == model and k.split("|")[1] == PROMPT_VERSION for k in rec))  # fmt: skip
    attempts = [a for v in rec.values() for a in v["attempts"]]
    served = Counter(a.get("model") for a in attempts if a.get("model"))
    nojud = [v for v in rec.values() if v["verdict"] is None]
    check(f"{name}: every reply came from one snapshot of the frozen model",
          len(served) == 1 and next(iter(served)).startswith(model), served=dict(served))  # fmt: skip
    check(f"{name}: each stored verdict is what the validator makes of the stored reply",
          all((checked(v["attempts"][-1]["raw"], by_key[k]["evidence"]).verdict.value
               if v["attempts"][-1].get("raw") and v["attempts"][-1].get("status") == "completed" else None)
              == v["verdict"] for k, v in rec.items()))  # fmt: skip
    check(f"{name}: every no-judgment is a completed-but-truncated reply, never retried or dropped",
          all(v["attempts"][-1].get("status") == "incomplete" and len(v["attempts"]) == 1 for v in nojud),
          no_judgment=len(nojud), retries=sum(len(v["attempts"]) > 1 for v in rec.values()))  # fmt: skip
    sup = [(k, v) for k, v in rec.items() if v["verdict"] == "supported"]
    check(f"{name}: every SUPPORTED quote is verbatim in the cited evidence",
          all(squash(v["evidence"]) in " ".join(squash(q) for q in by_key[k]["evidence"]) for k, v in sup),
          supported_verdicts=len(sup))  # fmt: skip
    usd = sum(
        cost(model, a.get("input_tokens") or 0, a.get("output_tokens") or 0) for a in attempts
    )
    from decimal import Decimal

    if name in CAPS:
        check(f"{name}: measured spend within the approved cap", usd <= Decimal(CAPS[name]))

    # Independent tally over every case (duplicates included, as in the reports' denominators).
    n, acc = Counter(), Counter()
    cm = {g: Counter() for g in LABELS}
    for r in data:
        v = rec.get(record_key(model, r))
        sem = Judgment(Verdict(v["verdict"]), v["evidence"]) if v and v["verdict"] else None
        rule = assess(r["claim"], r["evidence"])
        ok = decide(rule, sem)
        n[r["label"]] += 1
        acc[r["label"]] += ok
        if ok:
            pred = "supported"
        elif rule.verdict is Verdict.CONTRADICTED or (sem and sem.verdict is Verdict.CONTRADICTED):
            pred = "contradicted"
        else:
            pred = "insufficient"
        cm[r["label"]][pred] += 1
    analysis = json.load(open(f"{EV}/{name}-analysis.json"))["configs"]["hybrid"]["all"]
    check(f"{name}: denominators cover every case", sum(n.values()) == len(data),
          denominators=dict(n), total=len(data))  # fmt: skip
    check(f"{name}: independent acceptance counts equal the reported ones",
          all(analysis["accepted"][g][:2] == [acc[g], n[g]] for g in LABELS),
          accepted={g: f"{acc[g]}/{n[g]}" for g in LABELS})  # fmt: skip
    check(f"{name}: independent confusion matrix equals the reported one",
          all(dict(cm[g]) == {k: v for k, v in analysis["confusion"][g].items() if v} for g in LABELS),
          confusion={g: dict(cm[g]) for g in LABELS})  # fmt: skip
    for c in LABELS:
        tp = cm[c][c]
        fp = sum(cm[g][c] for g in LABELS if g != c)
        fn = sum(cm[c][p] for p in LABELS if p != c)
        p = tp / (tp + fp) if tp + fp else 0.0
        r_ = tp / (tp + fn) if tp + fn else 0.0
        f1 = 2 * p * r_ / (p + r_) if p + r_ else 0.0
        got = analysis["per_class"][c]
        check(f"{name}: {c} precision/recall/F1 recomputed",
              abs(got["precision"] - p) < 1e-9 and abs(got["recall"] - r_) < 1e-9 and abs(got["f1"] - f1) < 1e-9)  # fmt: skip
    if gate:
        check(
            "e2: contradicted accepted <= 4/83",
            n["contradicted"] == 83 and acc["contradicted"] <= 4,
        )
        check(
            "e2: insufficient accepted <= 2/25",
            n["insufficient"] == 25 and acc["insufficient"] <= 2,
        )
        check("e2: supported accepted >= 41/67", n["supported"] == 67 and acc["supported"] >= 41)
        check("e2: supported accepted >= 54/67 (usability target)", acc["supported"] >= 54)
        lost = [r for r in data if r["label"] != "supported" and decide(
            assess(r["claim"], r["evidence"]), Judgment(Verdict.SUPPORTED, r["evidence"][0]))]  # fmt: skip
        facts["e2: worst case if every no-judgment had been SUPPORTED"] = {
            "non_supported_that_would_be_accepted": [
                r["id"] for r in lost if (rec.get(record_key(model, r)) or {}).get("verdict") is None]}  # fmt: skip
    return data


def e3(db):
    import psycopg

    out = json.load(open(f"{EV}/e3-records.json"))
    cls = json.load(open(f"{EV}/e3-classification.json"))
    conn = psycopg.connect(f"dbname={db}")
    cites = exact = 0
    displayed = verified_displayed = 0
    dangling = 0
    status_by_q = {}
    for x in out:
        f = x["final"] or {}
        by_id = {c["id"]: c for c in f.get("citations", [])}
        kinds = {c["support_status"] for c in f.get("claims", [])}
        status_by_q[x["id"]] = f.get("answer_status") if not kinds else "/".join(sorted(kinds))
        for c in by_id.values():
            cites += 1
            t, sha = conn.execute("select original_text, text_sha256 from source_pages where id=%s",
                                  (c["source_page_id"],)).fetchone()  # fmt: skip
            exact += (t[c["span_start"]:c["span_end"]] == c["quote"]
                      and sha == c["page_text_sha256"] == hashlib.sha256(t.encode()).hexdigest()
                      and c["verification_status"] == "verified_excerpt")  # fmt: skip
        judged = {j["claim"]: j for j in x["trace"].get("judgments", [])}
        for cl in f.get("claims", []):
            dangling += sum(i not in by_id for i in cl["citation_ids"])
            if cl["support_status"] != "model_cited":
                continue
            displayed += 1
            quotes = [by_id[i]["quote"] for i in cl["citation_ids"]]
            content = claim_content(
                cl["text"], [by_id[i]["printed_page_label"] for i in cl["citation_ids"]]
            )
            rule = assess(content, quotes)
            j = judged.get(content)
            sem = Judgment(Verdict(j["verdict"]), j["evidence"]) if j and j["verdict"] else None
            verified_displayed += decide(rule, sem)
    check(
        "e3: every citation is an exact, hash-matched span of the stored page",
        exact == cites,
        citations=cites,
    )
    check("e3: no claim cites a citation that is not in its answer", dangling == 0)
    check("e3: every displayed generated claim passes the frozen hybrid rule when recomputed",
          verified_displayed == displayed, displayed_generated_claims=displayed)  # fmt: skip
    c = cls["classes"]
    gen = {q for q, s in status_by_q.items() if s == "model_cited"}
    ext = {q for q, s in status_by_q.items() if s == "excerpt_only"}
    ref = {q for q, s in status_by_q.items() if s == "not_found"}
    check(
        "e3: the classification covers all 30 questions once",
        sorted(sum(c.values(), [])) == sorted(status_by_q),
    )
    check("e3: classification agrees with the returned answer kinds",
          gen == set(c["correct_generated"]) | set(c["incorrect_generated"])
          and ext == set(c["correct_extractive_fallback"]) | set(c["incorrect_extractive_fallback"])
          and ref == set(c["appropriate_refusal"]) | set(c["unnecessary_refusal"]),
          generated=len(gen), extractive=len(ext), refusals=len(ref))  # fmt: skip
    books = {cc["book_id"] for x in out for cc in (x["final"] or {}).get("citations", [])}
    grants = dict(conn.execute("select book_id, processors::text from source_grants where use='third_party_ai' "
                               "and revoked_at is null and (expires_at is null or expires_at > now())").fetchall())  # fmt: skip
    kinds = {k for (k,) in conn.execute("select distinct source_kind from source_revisions")}
    check("e3: only books with an active OpenAI grant were used; the database holds no NCTB source",
          all("openai" in (grants.get(b) or "") for b in books) and kinds == {"synthetic_fixture"},
          books=sorted(books), source_kinds=sorted(kinds))  # fmt: skip
    # A turn with no retrieved evidence makes no generation call. The R5 trace copied the
    # provider's last usage into such turns (stale), so generation is counted from retrieval.
    called = [x for x in out if x["trace"].get("retrieved")]
    gen_calls = len(called)
    ver_calls = sum(len(x["trace"].get("judgments", [])) for x in out)
    check("e3: request limits respected (30 generations, 120 verifications)",
          gen_calls <= 30 and ver_calls <= 120, generations=gen_calls, verifications=ver_calls)  # fmt: skip
    usd = sum(cost("gpt-5.4-mini", u["input_tokens"], u["output_tokens"])
              for x in called for u in [x["trace"].get("generation_usage")] if u)  # fmt: skip
    usd += sum(cost("gpt-5.4-mini", j["call"].get("input_tokens") or 0, j["call"].get("output_tokens") or 0)
               for x in out for j in x["trace"].get("judgments", []))  # fmt: skip
    from decimal import Decimal

    if "e3" in CAPS:
        check("e3: measured spend within the approved cap", usd <= Decimal(CAPS["e3"]))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default="adhyay_qa01r1_demo")
    ap.add_argument("--out", required=True)
    ap.add_argument("--caps", default="", help="name=cap,... from the owner's approval; optional")
    args = ap.parse_args()
    CAPS.update(kv.split("=", 1) for kv in args.caps.split(",") if kv)
    assert "gpt-5.4-mini" in PRICING and "gpt-5-mini" in PRICING

    for path, want in FROZEN.items():
        check(f"freeze: {path} at {FREEZE} matches the freeze record",
              hashlib.sha256(git("show", f"{FREEZE}:{path}")).hexdigest() == want)  # fmt: skip
    check(
        "freeze: no code or data changed between the freeze and the E2 record",
        git(
            "diff", "--name-only", FREEZE, "9e785e1", "--", "services", "scripts", "uv.lock", FINAL
        ).strip()
        == b"",
    )
    check(
        "final set: file hash unchanged now",
        hashlib.sha256(open(FINAL, "rb").read()).hexdigest() == FROZEN[FINAL],
    )
    check(
        "final set: only ever committed once (66147d0)",
        git("log", "--format=%h", "--", FINAL).split() == [b"66147d0"],
    )
    check("final set: no script or service reads it",
          subprocess.run(["git", "grep", "-l", "r4_final_eval", FREEZE, "--", "services", "scripts"],
                         capture_output=True).stdout.strip() == b"")  # fmt: skip
    final = benchmark("e2", "gpt-5.4-mini", [FINAL], 174, gate=True)
    dev = benchmark("e1", "gpt-5.4-mini", DEV, 373)
    benchmark("e1b", "gpt-5-mini", DEV, 373)
    overlap = {r["claim"] for r in final} & {r["claim"] for r in dev}
    check("final set shares no claim with the development sets", not overlap, overlap=len(overlap))
    blob = "".join(open(f"{EV}/{f}").read() for f in
                   ("e1-records.json", "e1b-records.json", "e2-records.json", "e3-records.json"))  # fmt: skip
    check(
        "evidence holds no credential or auth header",
        not any(s in blob for s in ("sk-proj", "sk-", "Bearer ", "Authorization")),
    )
    e3(args.db)
    json.dump(
        {"checks": checks, "facts": facts},
        open(args.out, "w"),
        ensure_ascii=False,
        indent=1,
        default=str,
    )
    print(f"{sum(checks.values())}/{len(checks)} checks passed")
    sys.exit(0 if all(checks.values()) else 1)


if __name__ == "__main__":
    main()
