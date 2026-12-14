"""Per-book answerable probes with structural gold (docs/v2/flagship/COVERAGE.md).

    # 1. questions: a local model writes one question per sampled block (heavy: Ollama)
    python -m scripts.eval.flagship.book_probe generate --out QUESTIONS.jsonl
    # 2. ask them through a running API, book-wide scope (heavy: live API)
    python -m scripts.eval.flagship.book_probe ask --questions QUESTIONS.jsonl --api URL \
        --out docs/v2/flagship/eval/book-probe

For every book with quotable text, up to three well-formed quotable blocks are sampled
deterministically from different chapters. The local model (Ollama qwen3.5:2b, thinking off)
writes one question per block in the book's language; the block's page is the gold. Block and
question text stay in this process and the QUESTIONS file (kept outside the repository); this
script prints and commits only ids, pages, statuses, counts and timings.
"""

import argparse
import asyncio
import hashlib
import json
import re
import time
from collections import Counter, defaultdict
from pathlib import Path

import httpx

from scripts.eval.flagship.run import Learner, data, pct

OLLAMA = "http://127.0.0.1:11434/api/generate"
PROMPT = {
    "bangla": ("নিচের অনুচ্ছেদ থেকে {grade} শ্রেণির একজন শিক্ষার্থী উত্তর দিতে পারে এমন একটি প্রশ্ন "
               "বাংলায় লেখো। শুধু প্রশ্নটি লেখো।\n\nঅনুচ্ছেদ:\n{text}"),
    "english": ("Write one question that a Class {grade} student can answer from the passage below. "
                "Write it in English. Reply with the question only.\n\nPassage:\n{text}"),
}  # fmt: skip
SQL = """
select r.book_id, r.id, r.medium, r.grade_id, c.id, c.ordinal, p.id, p.pdf_page_index, b.id,
       substr(p.original_text, b.span_start + 1, b.span_end - b.span_start)
from source_blocks b join source_pages p on p.id = b.page_id
join source_chapters c on c.id = p.chapter_id join source_revisions r on r.id = p.revision_id
where r.source_kind = 'official_pdf' and b.kind = 'paragraph'
  and b.span_end - b.span_start between 200 and 900
"""


def sample(database_url: str, per_book: int) -> list[dict]:
    from sqlalchemy import create_engine, text

    by_book = defaultdict(list)
    with create_engine(database_url).connect() as db:
        db.execute(text("SET TRANSACTION READ ONLY"))
        for book, rid, medium, grade, ch, ordinal, pid, idx, bid, block in db.execute(text(SQL)):
            letters = sum(c.isalpha() or "ঀ" <= c <= "৿" for c in block)  # vowel signs are not isalpha
            bangla = sum("ঀ" <= c <= "৿" for c in block)
            # Well-formed prose in the book's script: mostly letters, ends a sentence.
            if letters < 0.6 * len(block) or not re.search(r"[.।?!]\s*$", block.strip()):
                continue
            if (medium == "bangla") != (bangla > 0.5 * letters):
                continue
            by_book[book].append(dict(book_id=book, revision_id=rid, medium=medium,
                                      grade=grade.split("-")[1], chapter_id=ch, ordinal=ordinal,
                                      page_id=pid, pdf_page_index=idx, block_id=bid, text=block))  # fmt: skip
    picks = []
    for book, blocks in sorted(by_book.items()):
        # Hash order within each chapter; one block per chapter in turn, content chapters first.
        chapters = defaultdict(list)
        for b in sorted(blocks, key=lambda b: hashlib.sha256(b["block_id"].encode()).hexdigest()):
            chapters[(b["ordinal"] == 0, b["chapter_id"])].append(b)
        queues = [chapters[k] for k in sorted(chapters, key=lambda k: (k[0], hashlib.sha256(k[1].encode()).hexdigest()))]
        chosen = []
        while len(chosen) < per_book and any(queues):
            for q in queues:
                if q and len(chosen) < per_book:
                    chosen.append(q.pop(0))
        picks += chosen
    return picks


def generate(a):
    picks = [q for q in sample(a.database_url, a.per_book) if not a.books or q["book_id"] in a.books]
    out = open(a.out, "w")
    kept = Counter()
    for n, b in enumerate(picks, 1):
        body = {"model": "qwen3.5:2b", "think": False, "stream": False, "keep_alive": "30s",
                "options": {"temperature": 0, "seed": 7, "num_predict": 96},
                "prompt": PROMPT[b["medium"]].format(grade=b["grade"], text=b.pop("text"))}  # fmt: skip
        r = httpx.post(OLLAMA, json=body, timeout=120)
        q = r.json().get("response", "").strip().splitlines()[0].strip() if r.status_code == 200 else ""
        q = re.sub(r"^(প্রশ্ন|Question)\s*[:：]\s*", "", q).strip(" *\"'")
        bangla = sum("ঀ" <= c <= "৿" for c in q) > 0.3 * max(1, sum(c.isalpha() or "ঀ" <= c <= "৿" for c in q))
        ok = 8 <= len(q) <= 300 and bangla == (b["medium"] == "bangla")
        kept[ok] += 1
        if ok:
            out.write(json.dumps(b | {"question": q}, ensure_ascii=False) + "\n")
        print(n, b["book_id"], "kept" if ok else "dropped", flush=True)
    out.close()
    print(f"questions kept {kept[True]}, dropped {kept[False]}; sha256 "
          f"{hashlib.sha256(Path(a.out).read_bytes()).hexdigest()}")


async def ask(a):
    qs = [q for line in open(a.questions) if (q := json.loads(line))
          and (not a.books or q["book_id"] in a.books)]  # fmt: skip
    me, learners, recs = None, [], []
    books = sorted({q["book_id"] for q in qs})

    async def fresh():
        m = Learner(a.api, 90)
        listed = {}
        for grade in (6, 7, 8, 9):
            for medium in ("bangla", "english"):
                _, body = await m.call("GET", "/v1/nctb/official-books", grade=grade, medium=medium)
                listed |= {b["book_id"]: b for b in (data(body) or {}).get("items", [])}
        for book in books:
            await m.call("POST", "/v1/library", {"book_id": book,
                                                  "source_sha256": listed[book]["source_sha256"]})  # fmt: skip
        learners.append(m)
        return m

    for n, q in enumerate(qs, 1):
        if me is None or me.sessions >= 95:
            me = await fresh()
        grade = int(q["grade"])
        scope = {"grade": grade, "medium": q["medium"], "track": "general_secondary",
                 "edition_id": "nctb-2026", "book_id": q["book_id"], "revision_id": q["revision_id"]}  # fmt: skip
        rec = {k: q[k] for k in ("book_id", "block_id", "page_id", "pdf_page_index", "chapter_id")}
        code, body = await me.call("POST", "/v1/tutor/sessions", {"scope": scope, "mode": "explain"})
        me.sessions += 1
        rec["session_http"] = code
        sid = (data(body) or {}).get("id")
        if sid:
            for attempt in range(13):
                t0 = time.perf_counter()
                code, body = await me.call("POST", f"/v1/tutor/sessions/{sid}/turns",
                                           {"question": q["question"],
                                            "language": "en" if q["medium"] == "english" else "bn"})  # fmt: skip
                if code != 429:
                    break
                await asyncio.sleep(5)
            rec["turn_http"] = code
            path = (data(body) or {}).get("events_path")
            answer, events = await me.events(path) if path else (None, [])
            rec["ms"] = round((time.perf_counter() - t0) * 1000)
            cites = (answer or {}).get("citations") or []
            ranked = list(dict.fromkeys(c.get("source_page_id") for c in cites))
            rec |= {
                "answer_status": (answer or {}).get("answer_status"),
                "citations": len(cites),
                "verified": sum(c.get("verification_status") == "verified_excerpt" for c in cites),
                "gold_rank": ranked.index(q["page_id"]) + 1 if q["page_id"] in ranked else None,
                "in_book": all(c.get("book_id") == q["book_id"] for c in cites) if cites else None,
                "gold_block_cited": any(c.get("source_chunk_id") == q["block_id"] for c in cites),
            }  # fmt: skip
        recs.append(rec)
        print(n, q["book_id"], rec.get("answer_status"), rec.get("gold_rank"), rec.get("ms"), flush=True)
    for m in learners:
        await m.http.aclose()
    answered = [r for r in recs if r.get("answer_status") in ("grounded", "partial")]
    summary = {
        "api": a.api, "questions": len(recs), "books": len(books),
        "questions_sha256": hashlib.sha256(Path(a.questions).read_bytes()).hexdigest(),
        "answer_status": dict(Counter(str(r.get("answer_status")) for r in recs)),
        "recall@1": sum(r.get("gold_rank") == 1 for r in recs),
        "recall@3": sum((r.get("gold_rank") or 99) <= 3 for r in recs),
        "recall@5": sum((r.get("gold_rank") or 99) <= 5 for r in recs),
        "gold_block_cited": sum(bool(r.get("gold_block_cited")) for r in recs),
        "answered_all_citations_verified": sum(r["verified"] == r["citations"] > 0 for r in answered),
        "answered_citations_in_book": sum(bool(r.get("in_book")) for r in answered),
        "ms_p50": pct([r["ms"] for r in recs if "ms" in r], 50),
        "ms_p95": pct([r["ms"] for r in recs if "ms" in r], 95),
    }  # fmt: skip
    out = Path(a.out)
    out.with_suffix(".json").write_text(json.dumps({"summary": summary, "items": recs}, indent=1))
    print(json.dumps(summary, indent=1))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("phase", choices=["generate", "ask"])
    p.add_argument("--database-url", default="postgresql+psycopg:///adhyay_flagship")
    p.add_argument("--per-book", type=int, default=3)
    p.add_argument("--out", required=True)
    p.add_argument("--questions")
    p.add_argument("--api", default="http://127.0.0.1:8305")
    p.add_argument("--books", type=lambda v: set(v.split(",")), default=set(), help="book ids")
    a = p.parse_args()
    generate(a) if a.phase == "generate" else asyncio.run(ask(a))


if __name__ == "__main__":
    main()
