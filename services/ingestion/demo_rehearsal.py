"""Rehearse the instructor demo through the real FastAPI routes (free fallback mode).

    python -m services.ingestion.demo_rehearsal --database-url URL --blob-dir DIR [--out FILE]

Runs every question in docs/demo/demo-questions.json through session and turn creation and
the event stream, with hybrid retrieval (free hash embedder) and the deterministic tutor,
which only quotes excerpts and is labelled "Prepared demonstration answer, not generated
live" in the app. No OpenAI call is possible: the tutor and embedder are local.
Each answer is checked against the expected page or a refusal.
"""

import argparse
import json
import uuid
from pathlib import Path

from fastapi.testclient import TestClient

from services.api.identity import InvalidToken, Principal
from services.ingestion.demo_books import BOOK, EDITION, pages_for

QUESTIONS = Path(__file__).parents[2] / "docs/demo/demo-questions.json"


RUN = uuid.uuid4().hex[:12]  # a fresh learner per run: the per-learner rate limit stays on


def verifier(token):
    if token == "rehearsal":
        return Principal(f"demo-rehearsal-{RUN}")
    raise InvalidToken


def run(database_url: str, blob_dir: Path, k: int = 4) -> dict:
    from services.api.app import create_app
    from services.api.settings import Settings

    settings = Settings(
        env="test",  # an automated harness: the only mode that accepts an injected verifier
        database_url=database_url,
        demo_enabled=True,
        retrieval="hybrid",
        embedder="hash",
        tutor="demo",
        blob_dir=str(blob_dir),
        retrieval_k=k,
    )
    page_of = {
        lang: {p["topic"]: str(p["index"] + 1) for p in pages_for(lang)} for lang in ("en", "bn")
    }
    rows = []
    with TestClient(create_app(settings, verifier)) as c:
        auth = {"Authorization": "Bearer rehearsal"}
        sessions = {}
        for lang, (book_id, medium, _) in BOOK.items():
            items = c.get(
                f"/v1/catalog/books?grade=6&medium={medium}&edition_id={EDITION}", headers=auth
            ).json()["data"]["items"]
            book = next(b for b in items if b["id"] == book_id)
            chapters = [
                ch["id"]
                for ch in c.get(
                    f"/v1/catalog/books/{book_id}/chapters?revision_id={book['revision_id']}",
                    headers=auth,
                ).json()["data"]["items"]
            ]
            scope = dict(
                grade=6,
                medium=medium,
                track="general_secondary",
                edition_id=EDITION,
                book_id=book_id,
                revision_id=book["revision_id"],
                chapter_ids=chapters,
            )
            r = c.post(
                "/v1/tutor/sessions",
                json={"scope": scope, "mode": "explain"},
                headers={
                    **auth,
                    "Idempotency-Key": f"rehearsal-session-{lang}-{book['revision_id']}",
                },
            )
            sessions[lang] = r.json()["data"]["id"]
        for q in json.loads(QUESTIONS.read_text())["questions"]:
            r = c.post(
                f"/v1/tutor/sessions/{sessions[q['lang']]}/turns",
                json={"question": q["q"], "language": q["lang"]},
                headers={**auth, "Idempotency-Key": f"rehearsal-turn-{q['n']}-{abs(hash(q['q']))}"},
            )
            if r.status_code != 202:
                rows.append({**q, "status": r.status_code, "ok": False})
                continue
            stream = c.get(r.json()["data"]["events_path"], headers=auth).text
            events = [
                json.loads(line[6:]) for line in stream.splitlines() if line.startswith("data: ")
            ]
            answer = events[-1]["data"]
            pages = sorted({x["printed_page_label"] for x in answer["citations"]}, key=int)
            if q["expect"] == "refuse":
                ok = answer["answer_status"] in ("unsupported", "not_found")
            else:
                want = (
                    q["expect"].split()[1]
                    if q["expect"].startswith("page")
                    else page_of[q["lang"]][q["expect"]]
                )
                ok = answer["answer_status"] == "grounded" and want in pages
            rows.append(
                {
                    **q,
                    "answer_status": answer["answer_status"],
                    "cited_pages": pages,
                    "event_status": events[-1]["status"],
                    "ok": ok,
                }
            )
    return {
        "mode": "fallback (hybrid retrieval with hash embedder + deterministic excerpt tutor)",
        "passed": sum(r["ok"] for r in rows),
        "questions": len(rows),
        "rows": rows,
    }


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.demo_rehearsal")
    p.add_argument("--database-url", required=True)
    p.add_argument("--blob-dir", type=Path, required=True)
    p.add_argument("--out", type=Path)
    p.add_argument("--k", type=int, default=4, help="evidence passages per question")
    a = p.parse_args(argv)
    report = run(a.database_url, a.blob_dir, a.k)
    if a.out:
        a.out.write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n")
    for r in report["rows"]:
        print(
            f"{'PASS' if r['ok'] else 'FAIL'} {r['n']:>2} {r['kind']:28} {r.get('answer_status', r.get('status'))} pages {r.get('cited_pages')}"
        )
    print(f"{report['passed']}/{report['questions']} as expected")


if __name__ == "__main__":
    main()
