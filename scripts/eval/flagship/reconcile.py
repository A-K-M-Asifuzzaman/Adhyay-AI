"""Reconcile the official NCTB catalogue (Classes 6-10, Bangla and English versions) with the
database, Qdrant and a live API, book by book. Structural only: ids, counts, statuses, timings.

    # the live probe, one class per heavy-lock acquisition (saved as <out>-probe-<grade>.json):
    python -m scripts.eval.flagship.reconcile --out docs/v2/flagship/reconciliation --probe-grade 6
    # then the table: database + Qdrant for every book, merged with the saved probes
    python -m scripts.eval.flagship.reconcile --out docs/v2/flagship/reconciliation

Per unique book id: catalogue rows, availability, revision, pages, numeric printed labels,
chapters (and the API's mapping_status), blocks, Qdrant points (payload filter on
`source_sha256`, the collection's indexed tenant key), and a live probe as a throwaway learner
who adds the book: one content-neutral question scoped to the first content chapter. Only
answer_status, citation count, whether every cited page belongs to the book, and timing are kept.
"""

import argparse
import asyncio
import csv
import json
import subprocess
import time
from collections import Counter
from pathlib import Path

import httpx

from scripts.eval.flagship.run import Learner, data, pct

QDRANT = "http://127.0.0.1:6333/collections/n01-corpus-ccc82a76d4030aee2d9f8ed88f99946b"
QUESTION = {"english": "What are the main ideas of this chapter?",
            "bangla": "এই অধ্যায়ের মূল বিষয়গুলো কী কী?"}  # fmt: skip
SQL = """
select r.book_id, r.id, r.source_sha256, r.medium, r.grade_id, r.approved, r.technical_status,
  r.pdf_page_count,
  (select count(*) from source_pages p where p.revision_id = r.id),
  (select count(*) from source_pages p where p.revision_id = r.id and p.printed_page_label ~ '^[0-9]+$'),
  (select count(*) from source_chapters c where c.revision_id = r.id),
  (select count(*) from source_blocks b join source_pages p on p.id = b.page_id where p.revision_id = r.id),
  (select count(*) from source_blocks b join source_pages p on p.id = b.page_id
     where p.revision_id = r.id and b.kind = 'paragraph'),
  (select c.id from source_chapters c where c.revision_id = r.id
     order by (c.ordinal = 0), c.ordinal limit 1)
from source_revisions r where r.source_kind = 'official_pdf'
"""


def db_rows(database):
    out = subprocess.run(["psql", "-X", "-At", "-F", "\t", "-d", database, "-c", SQL],
                         capture_output=True, text=True, check=True, timeout=300).stdout  # fmt: skip
    rows = {}
    for line in out.splitlines():
        f = line.split("\t")
        rows[f[0]] = dict(revision_id=f[1], sha=f[2], medium=f[3], grade_id=f[4],
                          approved=f[5] == "t", technical_status=f[6], pdf_pages=int(f[7]),
                          pages=int(f[8]), numeric_labels=int(f[9]), chapters=int(f[10]),
                          blocks=int(f[11]), quotable_blocks=int(f[12]), first_chapter=f[13])  # fmt: skip
    return rows


def qdrant_count(sha):
    body = {"exact": True, "filter": {"must": [{"key": "source_sha256", "match": {"value": sha}}]}}
    r = httpx.post(f"{QDRANT}/points/count", json=body, timeout=30)
    r.raise_for_status()
    return r.json()["result"]["count"]


async def probe(me, book, row):
    rec = {}
    code, _ = await me.call("POST", "/v1/library", {"book_id": book["book_id"],
                                                     "source_sha256": book["source_sha256"]})  # fmt: skip
    rec["library_http"] = code
    code, body = await me.call("GET", f"/v1/catalog/books/{book['book_id']}/chapters",
                               revision_id=row["revision_id"], limit=100)  # fmt: skip
    chapters = (data(body) or {}).get("items", [])
    rec["chapters_http"] = code
    rec["mapping_status"] = dict(Counter(c.get("mapping_status") for c in chapters))
    grade = int(row["grade_id"].split("-")[1])
    scope = {"grade": grade, "medium": row["medium"], "track": "general_secondary",
             "edition_id": "nctb-2026", "book_id": book["book_id"],
             "revision_id": row["revision_id"], "chapter_ids": [row["first_chapter"]]}  # fmt: skip
    t0 = time.perf_counter()
    code, body = await me.call("POST", "/v1/tutor/sessions", {"scope": scope, "mode": "explain"})
    rec["session_http"] = code
    sid = (data(body) or {}).get("id")
    me.sessions += 1
    if sid:
        for attempt in range(13):  # 30 turns a minute per learner: wait out a 429, bounded
            t0 = time.perf_counter()
            code, body = await me.call("POST", f"/v1/tutor/sessions/{sid}/turns",
                                       {"question": QUESTION[row["medium"]],
                                        "language": "en" if row["medium"] == "english" else "bn"})  # fmt: skip
            if code != 429:
                break
            rec["turn_429_retries"] = attempt + 1
            await asyncio.sleep(5)
        rec["turn_http"] = code
        path = (data(body) or {}).get("events_path")
        answer, events = await me.events(path) if path else (None, [])
        cites = (answer or {}).get("citations") or []
        rec["answer_status"] = (answer or {}).get("answer_status")
        rec["terminal_event"] = events[-1] if events else None
        rec["citations"] = len(cites)
        rec["cited_pages_in_book"] = (all(c.get("book_id") == book["book_id"] and
                                          str(c.get("source_page_id", "")).startswith(row["revision_id"])
                                          for c in cites) if cites else None)  # fmt: skip
    rec["probe_ms"] = round((time.perf_counter() - t0) * 1000)
    return rec


LINK_ONLY_REASON = ("no revision in the database: the file was refused by the importer's PDF "
                    "safety check (/AcroForm), docs/v2/PROGRESS-CHECKPOINT.md N-01B")  # fmt: skip


async def main_async(a):
    me = Learner(a.api, 120)
    listing = []
    for grade in (6, 7, 8, 9, 10):
        for medium in ("bangla", "english"):
            code, body = await me.call("GET", "/v1/nctb/official-books", grade=grade, medium=medium)
            for b in (data(body) or {}).get("items", []):
                listing.append(b | {"_query": f"{grade}/{medium}"})
    if len(listing) < 100:
        raise SystemExit(f"catalogue listing returned {len(listing)} rows: is the API up?")
    db = db_rows(a.database)
    out = Path(a.out)
    probes = {}
    for f in sorted(out.parent.glob(f"{out.name}-probe-*.json")):
        probes |= json.loads(f.read_text())
    books = {}
    for b in listing:
        e = books.setdefault(b["book_id"], {"book": b, "queries": set(), "versions": set()})
        e["queries"].add(b["_query"])
        e["versions"].add(b["version"])
    rows = []
    for n, (book_id, e) in enumerate(sorted(books.items()), 1):
        b, r = e["book"], db.get(book_id)
        row = dict(book_id=book_id, grade=b["grade"], versions="+".join(sorted(e["versions"])),
                   title=b["title"], subject_family=b.get("subject_family"),
                   listed_in=" ".join(sorted(e["queries"])), availability=b["availability"],
                   catalogue_sha256=b.get("source_sha256"))  # fmt: skip
        if r is None:
            row["reason"] = LINK_ONLY_REASON
        else:
            row |= {k: r[k] for k in ("revision_id", "medium", "approved", "technical_status",
                                      "pdf_pages", "pages", "numeric_labels", "chapters", "blocks",
                                      "quotable_blocks")}  # fmt: skip
            row["sha_matches_catalogue"] = r["sha"] == b.get("source_sha256")
            row["qdrant_points"] = qdrant_count(r["sha"])
            if a.probe_grade and b["grade"] == a.probe_grade and b.get("source_sha256"):
                if me.sessions >= 95:  # 100 sessions a day per learner: rotate
                    await me.http.aclose()
                    me = Learner(a.api, 120)
                probes[book_id] = await probe(me, b, r)
            row |= probes.get(book_id, {})
        rows.append(row)
        print(f"[{n}/{len(books)}] {book_id} {row.get('availability')} "
              f"{row.get('answer_status')} {row.get('probe_ms')}ms", flush=True)  # fmt: skip
    await me.http.aclose()
    if a.probe_grade:
        done = {k: v for k, v in probes.items() if books[k]["book"]["grade"] == a.probe_grade}
        Path(f"{out}-probe-{a.probe_grade}.json").write_text(json.dumps(done, indent=1))
        print(f"probed {len(done)} books of grade {a.probe_grade}")
        return
    cols = list(dict.fromkeys(k for r in rows for k in r))
    with out.with_suffix(".csv").open("w", newline="") as f:
        w = csv.DictWriter(f, cols)
        w.writeheader()
        for r in rows:
            w.writerow({k: json.dumps(v, ensure_ascii=False) if isinstance(v, dict) else v
                        for k, v in r.items()})  # fmt: skip
    probed = [r for r in rows if "probe_ms" in r]
    summary = {
        "catalogue_rows_returned": len(listing),
        "unique_book_ids": len(books),
        "availability": dict(Counter(r["availability"] for r in rows)),
        "in_database": sum("revision_id" in r for r in rows),
        "sha_matches_catalogue": sum(bool(r.get("sha_matches_catalogue")) for r in rows),
        "pages": sum(r.get("pages", 0) for r in rows),
        "numeric_labels": sum(r.get("numeric_labels", 0) for r in rows),
        "chapters": sum(r.get("chapters", 0) for r in rows),
        "single_chapter_books": sum(r.get("chapters") == 1 for r in rows),
        "blocks": sum(r.get("blocks", 0) for r in rows),
        "quotable_blocks": sum(r.get("quotable_blocks", 0) for r in rows),
        "qdrant_points": sum(r.get("qdrant_points", 0) for r in rows),
        "books_qdrant_eq_quotable": sum(r.get("qdrant_points") == r.get("quotable_blocks")
                                        for r in rows if "revision_id" in r),  # fmt: skip
        "probed": len(probed),
        "probe_answer_status": dict(Counter(str(r.get("answer_status")) for r in probed)),
        "probe_with_citations": sum((r.get("citations") or 0) > 0 for r in probed),
        "probe_cited_pages_in_book": sum(r.get("cited_pages_in_book") is True for r in probed),
        "probe_cited_pages_outside_book": sum(r.get("cited_pages_in_book") is False for r in probed),
        "probe_ms_p50": pct([r["probe_ms"] for r in probed], 50),
        "probe_ms_p95": pct([r["probe_ms"] for r in probed], 95),
        "mapping_status": dict(sum((Counter(r.get("mapping_status") or {}) for r in probed), Counter())),
    }
    out.with_suffix(".json").write_text(json.dumps({"api": a.api, "database": a.database,
                                                    "summary": summary}, ensure_ascii=False, indent=1))  # fmt: skip
    print(json.dumps(summary, ensure_ascii=False, indent=1))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--api", default="http://127.0.0.1:8303")
    p.add_argument("--database", default="adhyay_flagship")
    p.add_argument("--out", required=True)
    p.add_argument("--probe-grade", choices=["6", "7", "8", "9-10"],
                   help="probe this catalogue class only and save it; omit to build the table")
    asyncio.run(main_async(p.parse_args()))


if __name__ == "__main__":
    main()
