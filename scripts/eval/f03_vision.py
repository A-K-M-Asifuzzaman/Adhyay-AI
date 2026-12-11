"""F-03: photo question transcription - local OCR vs OpenAI vision vs hybrid (owner-approved).

    python -m scripts.eval.f03_vision local  --images DIR --out FILE
    python -m scripts.eval.f03_vision vision --images DIR --out FILE --cap C --key-file F
    python -m scripts.eval.f03_vision score  --local FILE --vision FILE --out FILE [--downstream ...]

`vision` needs ADHYAY_PAID_EVAL_APPROVED=yes; one request per image (gpt-5.4-mini, detail
"high", images at most 2048 px), at most 60 requests, no retries, worst case reserved before
each request. The hybrid is computed offline from the two runs with the rule frozen in
docs/v2/f03/vision-acceptance.json: keep local OCR unless its mean line confidence is below
HYBRID_CONFIDENCE (or it read nothing), then use vision. Costs go to the console only.
"""

import argparse
import base64
import json
import math
import os
import re
import sys
import time
import unicodedata
from decimal import Decimal
from pathlib import Path

MANIFEST = Path("docs/v2/f03/vision-set.jsonl")
MODEL = "gpt-5.4-mini"
APPROVED_CEILING = Decimal("0.40")  # owner approval for this experiment (chat, 9 Dec)
MAX_REQUESTS = 60
MAX_OUTPUT = 400
HYBRID_CONFIDENCE = 80.0
PROMPT = (
    "Transcribe the question in this photo exactly as written: keep Bangla and English "
    "script, digits (Bangla or English, as printed), mathematical symbols and line breaks. "
    "Include table cells row by row, separated by ' | ', and diagram labels joined with ' → '. "
    "Ignore partly cut-off lines at the edges. Do not answer, solve or explain. "
    "Output only the transcription."
)
BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")


def image_tokens(width: int, height: int, multiplier: float = 1.2) -> int:
    """Patch accounting for the gpt-5.4 family at detail=high (OpenAI vision guide)."""
    scale = min(1.0, 2048 / max(width, height))
    w, h = int(width * scale), int(height * scale)
    patches = math.ceil(w / 32) * math.ceil(h / 32)
    if patches > 2500:
        shrink = math.sqrt(2500 / patches)
        while math.ceil(int(w * shrink) / 32) * math.ceil(int(h * shrink) / 32) > 2500:
            shrink *= 0.99
        w, h = int(w * shrink), int(h * shrink)
        patches = math.ceil(w / 32) * math.ceil(h / 32)
    return math.ceil(patches * multiplier)


def rows():
    return [json.loads(line) for line in MANIFEST.open()]


def run_local(args):
    from services.api.study_tools import tesseract_text

    out = []
    for r in rows():
        data = (Path(args.images) / r["file"]).read_bytes()
        t = time.perf_counter()
        lines, confidence = tesseract_text(data, "ben+eng")
        out.append({"id": r["id"], "text": "\n".join(lines), "confidence": confidence,
                    "latency_ms": round((time.perf_counter() - t) * 1000)})  # fmt: skip
        print(r["id"], confidence, flush=True)
    Path(args.out).write_text(json.dumps(out, ensure_ascii=False, indent=1))


def run_vision(args):
    import httpx
    from PIL import Image

    from scripts.eval.f03_live_generation import read_key
    from services.api.openai_tutor import cost

    if os.environ.get("ADHYAY_PAID_EVAL_APPROVED") != "yes":
        sys.exit("Not approved.")
    if not Decimal(0) < args.cap <= APPROVED_CEILING:
        sys.exit("The cap must be positive and within the owner's approved ceiling.")
    key = read_key(args.key_file)
    spent, requests, out = Decimal(0), 0, []
    with httpx.Client(timeout=60) as client:
        for r in rows():
            path = Path(args.images) / r["file"]
            with Image.open(path) as im:
                tokens = image_tokens(*im.size)
            worst = cost(MODEL, tokens + 600, MAX_OUTPUT)
            if requests >= MAX_REQUESTS or spent + worst > args.cap:
                print("stopped: ceiling or request limit")
                break
            requests += 1
            spent += worst
            b64 = base64.b64encode(path.read_bytes()).decode()
            body = {
                "model": MODEL, "store": False, "max_output_tokens": MAX_OUTPUT,
                "reasoning": {"effort": "low"},
                "input": [{"role": "user", "content": [
                    {"type": "input_text", "text": PROMPT},
                    {"type": "input_image", "image_url": f"data:image/jpeg;base64,{b64}",
                     "detail": "high"}]}],
            }  # fmt: skip
            t = time.perf_counter()
            record = {"id": r["id"], "estimated_image_tokens": tokens}
            try:
                resp = client.post("https://api.openai.com/v1/responses",
                                   headers={"Authorization": f"Bearer {key}"}, json=body)  # fmt: skip
                record["latency_ms"] = round((time.perf_counter() - t) * 1000)
                resp.raise_for_status()
                data = resp.json()
                used = data["usage"]
                actual = cost(MODEL, used["input_tokens"], used["output_tokens"])
                spent += actual - worst
                record.update(
                    usage={k: used[k] for k in ("input_tokens", "output_tokens")},
                    status=data.get("status"),
                    text="".join(
                        c.get("text", "") for o in data.get("output", []) if o.get("type") == "message"
                        for c in o.get("content", []) if c.get("type") == "output_text"
                    ).strip(),
                )  # fmt: skip
                record["_cost"] = str(actual)
            except httpx.HTTPError as exc:  # no retry: recorded as a failure (worst case kept)
                record.update(error=type(exc).__name__, text="")
            out.append(record)
            print(r["id"], record.get("usage"), record.get("latency_ms"), flush=True)
            Path(args.out).write_text(json.dumps(out, ensure_ascii=False, indent=1))
    costs = [Decimal(x.pop("_cost")) for x in out if "_cost" in x]
    Path(args.out).write_text(json.dumps(out, ensure_ascii=False, indent=1))
    print("requests", requests, "SPEND (chat only):", f"{sum(costs):.6f}", "bound", f"{spent:.6f}")


def norm(text: str) -> str:
    text = unicodedata.normalize("NFC", text).replace("−", "-").replace("–", "-")
    return " ".join(text.split())


def distance(a, b) -> int:
    prev = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        cur = [i]
        for j, y in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x != y)))
        prev = cur
    return prev[-1]


def maths_line(text: str) -> str | None:
    """The line holding the maths, without an instruction prefix such as 'Solve:'."""
    for line in reversed(text.splitlines()):
        line = re.sub(r"^.*?[:：]\s*", "", line.strip()) if ":" in line else line.strip()
        if re.search(r"[0-9০-৯]", line) and re.search(r"[=+\-−×÷*/%]", line):
            return line
    return None


def canon(expr: str | None) -> str:
    if not expr:
        return ""
    expr = norm(expr).translate(BN_DIGITS)
    for a, b in (("×", "*"), ("÷", "/"), ("²", "^2"), ("−", "-"), (" ", "")):
        expr = expr.replace(a, b)
    return expr.lower()


def solved(text: str):
    from services.api.math_solver import MathInputError, solve

    line = maths_line(text)
    if line is None:
        return None
    try:
        return solve(line).answer
    except (MathInputError, Exception):
        return None


def score(args):
    manifest = {r["id"]: r for r in rows()}
    local = {r["id"]: r for r in json.loads(Path(args.local).read_text())}
    vision = {r["id"]: r for r in json.loads(Path(args.vision).read_text())} if args.vision else {}
    downstream = {}
    if args.downstream:
        downstream = json.loads(Path(args.downstream).read_text())
    methods = {"local": {}, "vision": {}, "hybrid": {}}
    for i, m in manifest.items():
        lo = local[i]
        methods["local"][i] = lo["text"]
        if i in vision:
            methods["vision"][i] = vision[i]["text"]
            weak = (
                lo["confidence"] is None
                or lo["confidence"] < HYBRID_CONFIDENCE
                or not lo["text"].strip()
            )
            methods["hybrid"][i] = vision[i]["text"] if weak else lo["text"]
    report = {"hybrid_rule": f"local unless mean confidence < {HYBRID_CONFIDENCE} or empty",
              "hybrid_vision_share": sum(1 for i in methods["hybrid"] if methods["hybrid"][i] != local[i]["text"]),
              "by_method": {}, "items": []}  # fmt: skip
    for name, texts in methods.items():
        if not texts:
            continue
        agg: dict = {}
        for i, text in texts.items():
            m = manifest[i]
            ref, hyp = norm(m["reference"]), norm(text)
            cer = distance(ref, hyp) / max(1, len(ref))
            wer = distance(ref.split(), hyp.split()) / max(1, len(ref.split()))
            row = {"method": name, "id": i, "category": m["category"], "cer": round(cer, 4),
                   "wer": round(wer, 4)}  # fmt: skip
            if m["maths_answer"]:
                row["maths_exact"] = canon(maths_line(text)) == canon(maths_line(m["reference"]))
                ref_answer = solved(m["reference"])
                if ref_answer is not None:
                    row["solver_same_answer"] = solved(text) == ref_answer
            if i in downstream.get(name, {}):
                row["retrieval_hit"] = downstream[name][i]
            report["items"].append(row)
            for key in ("all", m["category"], m["script"]):
                bucket = agg.setdefault(
                    key,
                    {"n": 0, "cer": 0.0, "wer": 0.0, "maths": [], "solver": [], "retrieval": []},
                )
                bucket["n"] += 1
                bucket["cer"] += cer
                bucket["wer"] += wer
                for k, b in (
                    ("maths_exact", "maths"),
                    ("solver_same_answer", "solver"),
                    ("retrieval_hit", "retrieval"),
                ):
                    if k in row:
                        bucket[b].append(row[k])
        report["by_method"][name] = {
            k: {"n": v["n"], "cer": round(v["cer"] / v["n"], 4), "wer": round(v["wer"] / v["n"], 4),
                **({"maths_exact": f"{sum(v['maths'])}/{len(v['maths'])}"} if v["maths"] else {}),
                **({"solver_same_answer": f"{sum(v['solver'])}/{len(v['solver'])}"} if v["solver"] else {}),
                **({"retrieval_hit": f"{sum(v['retrieval'])}/{len(v['retrieval'])}"} if v["retrieval"] else {})}
            for k, v in agg.items()
        }  # fmt: skip
    lat = {"local": [r["latency_ms"] for r in local.values()],
           "vision": [r["latency_ms"] for r in vision.values() if "latency_ms" in r]}  # fmt: skip
    report["latency_ms"] = {k: {"p50": sorted(v)[len(v) // 2], "p95": sorted(v)[int(len(v) * 0.95) - 1]}
                            for k, v in lat.items() if v}  # fmt: skip
    if vision:
        report["vision_tokens"] = {
            "input": sum(r["usage"]["input_tokens"] for r in vision.values() if "usage" in r),
            "output": sum(r["usage"]["output_tokens"] for r in vision.values() if "usage" in r),
            "estimated_image_tokens": sum(r["estimated_image_tokens"] for r in vision.values()),
            "failures": sum(1 for r in vision.values() if "error" in r),
        }
    Path(args.out).write_text(json.dumps(report, ensure_ascii=False, indent=1))
    for name, v in report["by_method"].items():
        print(name, v["all"])


def run_downstream(args):
    """Free and local: does each method's transcription retrieve the expected page with the
    selected F-02 retrieval (the same path as 'Ask the AI Teacher')?"""
    import asyncio

    from services.api.app import create_app
    from services.api.db import make_sessions
    from services.api.identity import Principal
    from services.api.settings import Settings
    from scripts.eval.f02_retrieval import authorized_books

    app = create_app(
        Settings(env="test", database_url=os.environ["ADHYAY_DATABASE_URL"], demo_enabled=True,
                 retrieval="multilingual", local_embedding_snapshot=args.embedding,
                 local_reranker_snapshot=args.reranker, local_entailment_snapshot=args.entailment,
                 blob_dir=args.blobs, log_level="WARNING"),
        lambda token: Principal(token),
    )  # fmt: skip
    db = make_sessions(os.environ["ADHYAY_DATABASE_URL"])()  # open while retrieval checks rights
    books = {k: v[2] for k, v in authorized_books(db).items()}
    local = {r["id"]: r for r in json.loads(Path(args.local).read_text())}
    vision = {r["id"]: r for r in json.loads(Path(args.vision).read_text())}
    texts = {"reference": {}, "local": {}, "vision": {}, "hybrid": {}}
    for m in rows():
        if not m["expected_page"]:
            continue
        i, lo = m["id"], local[m["id"]]
        texts["reference"][i] = m["reference"]
        texts["local"][i] = lo["text"]
        texts["vision"][i] = vision[i]["text"]
        weak = (
            lo["confidence"] is None
            or lo["confidence"] < HYBRID_CONFIDENCE
            or not lo["text"].strip()
        )
        texts["hybrid"][i] = vision[i]["text"] if weak else lo["text"]
    script = {m["id"]: m["script"] for m in rows()}
    expected = {m["id"]: m["expected_page"] for m in rows()}

    async def go():
        out = {}
        for name, items in texts.items():
            out[name] = {}
            for i, text in items.items():
                records = books["en" if script[i] == "en" else "bn"]
                if not text.strip():
                    out[name][i] = False
                    continue
                plan = await app.state.retriever.plan(" ".join(text.split()), records)
                pages = [e.page.printed_page_label for e in plan.context.evidence]
                out[name][i] = expected[i] in pages and not plan.misconception
        return out

    result = asyncio.run(go())
    Path(args.out).write_text(json.dumps(result, ensure_ascii=False, indent=1))
    for k, v in result.items():
        print(k, sum(v.values()), "/", len(v))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("mode", choices=["local", "vision", "score", "downstream"])
    ap.add_argument("--images")
    ap.add_argument("--out", required=True)
    ap.add_argument("--cap", type=Decimal, default=Decimal(0))
    ap.add_argument("--key-file")
    ap.add_argument("--local")
    ap.add_argument("--vision")
    ap.add_argument("--downstream")
    for flag in ("--embedding", "--reranker", "--entailment", "--blobs"):
        ap.add_argument(flag)
    args = ap.parse_args()
    {"local": run_local, "vision": run_vision, "score": score, "downstream": run_downstream}[
        args.mode
    ](args)


if __name__ == "__main__":
    main()
