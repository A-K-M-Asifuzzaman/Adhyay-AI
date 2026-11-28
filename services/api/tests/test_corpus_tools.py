"""Corpus integrity and page-mapping checks, on self-made data (no NCTB text)."""

import hashlib
import json

from services.ingestion import integrity, mapping
from services.ingestion.nctb import post_ocr

from test_real_books import ocr_pages


def corpus(tmp_path, pages):
    (tmp_path / "ocr").mkdir()
    (tmp_path / "ocr" / "tok.jsonl").write_text("".join(json.dumps(p) + "\n" for p in pages))
    return {"tok": {"token": "tok", "sha256": "a" * 64}}


def chunk(page, i=0, **extra):
    text = post_ocr(page["text"])
    return {
        "id": f"tok-p{page['pdf_page_index']}-c{i}",
        "token": "tok",
        "source_sha256": "a" * 64,
        "pdf_page_index": page["pdf_page_index"],
        "page_text_sha256": hashlib.sha256(text.encode()).hexdigest(),
        "span_start": 0,
        "span_end": len(text),
        **extra,
    }


def test_chunk_lineage_catches_every_kind_of_drift(tmp_path):
    pages = ocr_pages()
    manifest = corpus(tmp_path, pages)
    good = [chunk(pages[3]), chunk(pages[4])]
    bad = [
        chunk(pages[3]),  # duplicate id
        chunk(pages[5], 1, source_sha256="b" * 64),
        chunk(pages[6], 1, page_text_sha256="0" * 64),
        chunk(pages[7], 1, span_end=10**6),
        chunk(pages[8], 1, pdf_page_index=999),
        chunk(pages[9], 1, token="other"),
    ]
    (tmp_path / "chunks.jsonl").write_text("".join(json.dumps(c) + "\n" for c in good + bad))
    hashes = {"tok": integrity.page_hashes(tmp_path, "tok")}
    result = integrity.chunk_lineage(tmp_path, "chunks.jsonl", hashes, manifest)
    assert result["chunks"] == 8
    assert result["problems"] == {
        "tok": {
            "duplicate_chunk_id": 1,
            "source_sha256_mismatch": 1,
            "page_text_hash_mismatch": 1,
            "span_outside_page": 1,
            "page_out_of_range": 1,
        },
        "other": {"unknown_source": 1},
    }


def test_page_mapping_keeps_pdf_index_and_reports_breaks():
    texts = [post_ocr(p["text"]) for p in ocr_pages()]
    ok = mapping.book(texts)
    assert ok["front_matter_pages"] == 2 and ok["first_printed"] == 1
    assert ok["chapter_numbers"] == [1, 2] and ok["chapter_start_pages"] == [2, 22]
    assert ok["number_gaps_at"] == [] and ok["state"] != "needs_review"
    broken = list(texts)
    broken[22] = broken[22].replace("Chapter 2 Energy", "Chapter 5 Energy")
    bad = mapping.book(broken)
    assert "chapter_numbers_skip_or_repeat" in bad["reasons"] and bad["state"] == "needs_review"
    # No heading is invented for a book without recognisable ones.
    plain = mapping.book(["Some text " * 50] * 12)
    assert plain["chapters_detected"] == 0 and "no_chapter_headings" in plain["reasons"]
