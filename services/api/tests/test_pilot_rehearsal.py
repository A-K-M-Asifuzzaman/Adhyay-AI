"""Pilot rehearsal: the exact path an authorised NCTB book will take, run on self-authored books.

Rendered PDF -> Tesseract OCR -> page-bounded chunks and quality gate -> import as an official
book -> rights gate -> review package and page decisions -> authorisation -> OpenAI embedding
adapter -> Qdrant -> BM25 + dense hybrid -> evidence gate -> OpenAI answer adapter -> citation
verification -> AI Teacher response -> rights revocation -> deletion. OpenAI is an
httpx.MockTransport (no network); the spend ledger is the real one in the test database.
"""

import json
import re
import shutil
from datetime import UTC, datetime
from decimal import ROUND_CEILING, Decimal

import httpx
import pytest
from live_helpers import generous_ledger
from qdrant_client import QdrantClient
from sqlalchemy import func, select

from services.api.openai_tutor import OpenAITutor, cost, count_tokens
from services.api.retrieval import HashEmbedder, HybridRetriever, OpenAIEmbedder, VectorIndex
from services.api import rights
from services.api.sources import ChapterRow, RevisionRow, TutorSessionRow, digest
from services.ingestion import review
from services.ingestion.demo_books import pages_for
from services.ingestion.importer import import_book
from services.ingestion.nctb import ocr_page

from test_rag import budget, responses_body  # noqa: F401
from test_real_books import blob_dir, client_for, session  # noqa: F401
from test_slice import connection, engine, events, headers  # noqa: F401

pytestmark = pytest.mark.skipif(
    not (shutil.which("tesseract") and shutil.which("pdftoppm")), reason="needs Tesseract"
)
PAGES = 4
BN_DIGITS = str.maketrans("0123456789", "০১২৩৪৫৬৭৮৯")
REVIEWER = "rehearsal (automated test, self-authored content)"


def render(lang: str, pages: list[dict]) -> bytes:
    """Self-authored pages laid out like a textbook scan: running header with the page number,
    title and body."""
    import io

    from PIL import Image, ImageDraw, ImageFont

    from services.ingestion.demo_books import FONTS

    font = ImageFont.truetype(
        str(FONTS / ("Inter.ttf" if lang == "en" else "NotoSansBengali.ttf")), 30
    )
    images = []
    for p in pages:
        image = Image.new("RGB", (1240, 1754), "white")
        draw = ImageDraw.Draw(image)
        title, body = p["text"].split("\n\n", 1)
        draw.text((80, 120), title, font=font, fill="black")
        y, line = 220, ""
        for word in body.split():
            if draw.textlength(f"{line} {word}", font=font) > 1080:
                draw.text((80, y), line, font=font, fill="black")
                y, line = y + 52, word
            else:
                line = f"{line} {word}".strip()
        draw.text((80, y), line, font=font, fill="black")
        n = str(p["index"] + 1)
        header = f"Science {n}" if lang == "en" else "বিজ্ঞান " + n.translate(BN_DIGITS)
        draw.text((80, 50), header, font=font, fill="black")  # running header, as NCTB prints
        images.append(image)
    out = io.BytesIO()
    images[0].save(out, "PDF", save_all=True, append_images=images[1:], resolution=150)
    return out.getvalue()


def rehearsal_grant(db, book_id, sha, use, **terms):
    return rights.record(
        db, book_id=book_id, source_sha256=sha, use=use,
        rights_holder="Adhyay project team (self-authored rehearsal book)",
        evidence_reference="self-authored test content; no third-party material",
        effective_from=terms.pop("effective_from", datetime(2026, 1, 1, tzinfo=UTC)),
        recorded_by=REVIEWER, **terms,
    )  # fmt: skip


def rehearsal_book(tmp_path, lang: str) -> tuple[dict, bytes, list[dict], dict]:
    pdf = render(lang, pages_for(lang)[:PAGES])
    path = tmp_path / f"{lang}.pdf"
    path.write_bytes(pdf)
    ocr = [ocr_page(path, i, "eng" if lang == "en" else "ben") for i in range(PAGES)]
    meta = {
        "token": f"rehearsal{lang}00001",
        "grade": "6",
        "title": "Rehearsal science (self-authored)",
        "versions": ["english" if lang == "en" else "bangla"],
        "egov_url": f"https://example.invalid/rehearsal-{lang}",
    }
    return (
        meta,
        pdf,
        ocr,
        {"engine": "tesseract", "lang": "eng" if lang == "en" else "ben", "dpi": 300},
    )


class OpenAI:
    """Embeddings and Responses endpoints. Answers cite the top excerpt's first sentence."""

    def __init__(self):
        self.requests: list[tuple[str, dict]] = []
        self.hash = HashEmbedder()

    def handler(self, request: httpx.Request) -> httpx.Response:
        body = json.loads(request.content)
        self.requests.append((request.url.path, body))
        if request.url.path == "/v1/embeddings":
            data = [
                {"index": i, "embedding": self.hash.one(t)} for i, t in enumerate(body["input"])
            ]
            used = sum(count_tokens(t, body["model"]) for t in body["input"])
            return httpx.Response(200, json={"data": data, "usage": {"prompt_tokens": used}})
        label, text = re.search(r"\[(E\d+)\] ([^\n]+)", body["input"][0]["content"]).groups()
        sentence = re.split(r"(?<=[.।;])\s", text)[0]
        payload = {"status": "grounded", "claims": [{"text": sentence, "evidence": [label]}]}
        return httpx.Response(200, json=responses_body(payload))

    def client(self) -> httpx.AsyncClient:
        return httpx.AsyncClient(transport=httpx.MockTransport(self.handler))

    def calls(self, path: str) -> int:
        return sum(1 for p, _ in self.requests if p == path)


def scope(r) -> dict:
    return dict(
        grade=6,
        medium=r["medium"],
        track="general_secondary",
        edition_id="nctb-2026",
        book_id=r["book_id"],
        revision_id=r["revision_id"],
        chapter_ids=[r["chapter_id"]],
    )


def ask(c, book, question, language, key):
    s = c.post(
        "/v1/tutor/sessions",
        json={"scope": scope(book), "mode": "explain"},
        headers=headers("a", f"rehearsal-s-{key:0>4}"),
    )
    if s.status_code != 201:
        return s.status_code, None
    t = c.post(
        f"/v1/tutor/sessions/{s.json()['data']['id']}/turns",
        json={"question": question, "language": language},
        headers=headers("a", f"rehearsal-t-{key:0>4}"),
    )
    if t.status_code != 202:
        return t.status_code, None
    return 202, events(c, t.json()["data"]["events_path"])[-1]["data"]


def test_the_pilot_path_end_to_end_on_self_authored_books(connection, blob_dir, budget, tmp_path):  # noqa: F811
    books = {}
    with session(connection) as db, db.begin():
        for lang in ("en", "bn"):
            meta, pdf, pages, ocr = rehearsal_book(tmp_path, lang)
            with pytest.raises(ValueError, match="no current local-processing grant"):
                import_book(db, meta=meta, pdf=pdf, pages=pages, ocr=ocr)
            rehearsal_grant(db, f"nctb-2026-{meta['token']}", digest(pdf), "local_processing")
            result = import_book(db, meta=meta, pdf=pdf, pages=pages, ocr=ocr)
            r = db.get(RevisionRow, result["revision_id"])
            assert r.source_kind == "official_pdf" and rights.grant_of(r, "third_party_ai") is None
            chapter = db.scalar(
                select(ChapterRow.id)
                .where(ChapterRow.revision_id == r.id)
                .order_by(ChapterRow.ordinal)
            )
            books[lang] = result | {"medium": r.medium, "chapter_id": chapter}

    openai = OpenAI()
    budget.cap = Decimal("1")
    # In-memory Qdrant (the on-disk store is covered by test_index; its SQLite handle is
    # bound to one thread, and the test client runs requests on another).
    qdrant = QdrantClient(location=":memory:")
    index = VectorIndex(
        OpenAIEmbedder("sk-test", "text-embedding-3-small", budget, openai.client()), qdrant
    )
    with client_for(connection, blob_dir) as c:
        c.app.state.retriever = HybridRetriever(index)
        c.app.state.tutor_provider = OpenAITutor("sk-test", "gpt-5.4-mini", budget, openai.client())
        c.app.state.ai_ledger = generous_ledger(c.app.state.sessions)  # Phase E-02

        # 1. Imported but not reviewed or authorised: invisible, and nothing is sent.
        assert ask(c, books["en"], "What is evaporation?", "en", "0")[0] == 404
        assert openai.requests == []

        # 2. Review: a person decides each page from the package.
        with session(connection) as db, db.begin():
            for lang, b in books.items():
                rev = b["revision_id"]
                n = review.package(db, rev, tmp_path / f"pkg-{lang}", images=lang == "en")
                assert n == PAGES
                for f in (tmp_path / f"pkg-{lang}").glob("page-*.json"):
                    item = json.loads(f.read_text())
                    f.write_text(json.dumps(item | {"decision": "accept"}))
                assert (
                    review.import_package(db, tmp_path / f"pkg-{lang}", REVIEWER)["recorded"] == 4
                )
                review.authorize(
                    db, rev, REVIEWER, "self-authored", technical_status="technically_validated",
                    approved=True,
                )  # fmt: skip
                r = db.get(RevisionRow, rev)
                b["grants"] = {
                    use: rehearsal_grant(db, r.book_id, r.source_sha256, use, **terms).id
                    for use, terms in {
                        "student_display": dict(
                            audience="all_learners",
                            full_page_display=True,
                            attribution="Self-authored rehearsal text, Adhyay project team.",
                        ),  # fmt: skip
                        "third_party_ai": dict(processors=["openai"]),
                    }.items()
                }
        assert (tmp_path / "pkg-en" / "page-0000.png").exists()

        # 3. Answers in English, Bangla and Banglish, each verified against its printed page.
        answers = {}
        for key, (lang, question, language) in {
            "1": ("en", "What is evaporation?", "en"),
            "2": ("bn", "ঘনীভবন কী?", "bn"),
            "3": ("bn", "salokshongshleshon kivabe hoy?", "bn"),
        }.items():
            status, answer = ask(c, books[lang], question, language, key)
            assert status == 202 and answer["answer_status"] == "grounded", answer
            assert answer["usage"]["provider"] == "openai"
            for cite in answer["citations"]:
                assert cite["verification_status"] == "verified_excerpt"
                assert cite["revision_id"] == books[lang]["revision_id"]
            answers[key] = answer
        assert {x["printed_page_label"] for x in answers["1"]["citations"]} == {"1"}
        assert {x["printed_page_label"] for x in answers["2"]["citations"]} == {"1"}
        assert {x["printed_page_label"] for x in answers["3"]["citations"]} == {"2"}
        # Tesseract reads বাষ্প as বাম্প on this clean page, so the right word is not in the
        # text: the tutor says so instead of guessing, and the model is not called.
        before = openai.calls("/v1/responses")
        status, answer = ask(c, books["bn"], "বাষ্পীভবন কী?", "bn", "8")
        assert status == 202 and answer["answer_status"] == "not_found"
        assert openai.calls("/v1/responses") == before
        assert index.count(books["en"]["revision_id"]) > 0
        assert all(b["store"] is False for p, b in openai.requests if p == "/v1/responses")

        # 4. Already-embedded passages are never paid for twice: a repeat sends only the query.
        before = len(openai.requests)
        assert ask(c, books["en"], "What is evaporation?", "en", "4")[0] == 202
        new = [b for p, b in openai.requests[before:] if p == "/v1/embeddings"]
        assert [len(b["input"]) for b in new] == [1]

        # 5. The ledger holds what the provider reported, each call rounded up to $0.000001.
        def ceil(x):
            return x.quantize(Decimal("0.000001"), rounding=ROUND_CEILING)

        spent = sum(
            ceil(cost(b["model"], sum(count_tokens(t, b["model"]) for t in b["input"]), 0))
            for p, b in openai.requests
            if p == "/v1/embeddings"
        ) + openai.calls("/v1/responses") * ceil(cost("gpt-5.4-mini", 420, 60))
        assert budget.spent() == spent

        # 6. A question the book does not answer is refused without calling the model.
        before = openai.calls("/v1/responses")
        status, answer = ask(c, books["en"], "Who won the 1998 football world cup?", "en", "5")
        assert status == 202 and answer["answer_status"] == "not_found"
        assert answer["citations"] == [] and openai.calls("/v1/responses") == before

        # 7. Revoking third-party AI processing stops every call before any text leaves.
        sent = len(openai.requests)
        with session(connection) as db, db.begin():
            rights.revoke(db, books["en"]["grants"]["third_party_ai"], REVIEWER, "rehearsal")
        assert ask(c, books["en"], "What is evaporation?", "en", "6")[0] == 403
        assert len(openai.requests) == sent

        # 8. Revoking display hides the book everywhere.
        with session(connection) as db, db.begin():
            rights.revoke(db, books["en"]["grants"]["student_display"], REVIEWER, "rehearsal")
        assert ask(c, books["en"], "What is evaporation?", "en", "7")[0] == 404

    # 9. A deletion request removes the source, what quotes it, its PDF and its vectors.
    rev = books["en"]["revision_id"]
    with session(connection) as db, db.begin():
        receipt = review.purge(db, rev, REVIEWER, "deletion drill", qdrant)
        assert db.get(RevisionRow, rev) is None
        assert db.scalar(select(func.count()).where(TutorSessionRow.revision_id == rev)) == 0
    assert receipt["rows_deleted"]["tutor_sessions"] >= 3 and receipt["pdf_deleted"]
    assert receipt["vectors_remaining"] == 0 and index.count(rev) == 0
    assert index.count(books["bn"]["revision_id"]) > 0  # other sources untouched
