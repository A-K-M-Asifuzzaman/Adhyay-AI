"""NCTB manifest parsing and chunking, offline (row markup copied from the official class page)."""

import tiktoken

from services.ingestion.nctb import chunk_page, medium_of, parse_class_page

ROW = """<table><tr><td><p>ক্রমিক</p></td><td><p>পাঠ্যপুস্তকের নাম (বাংলা ভার্সন)</p></td>
<td><p>ডাউনলোড লিংক</p></td><td><p>পাঠ্যপুস্তকের নাম (ইংরেজি ভার্সন)</p></td><td><p>ডাউনলোড লিংক</p></td></tr>
<tr> <td><p>৫</p></td> <td><p>বিজ্ঞান</p></td>
<td><p><a href="https://drive.google.com/file/d/AAA/view?usp=drive_link"><strong>ডাউনলোড লিংক-১</strong></a></p>
<p><a href="https://drive.egovcloud.gov.bd/index.php/s/5JjvBBFtHh0inIe"><strong>ডাউনলোড লিংক-২</strong></a></p></td>
<td><p>Science</p></td>
<td><p><a href="https://drive.google.com/file/d/BBB/view?usp=drive_link"><strong>ডাউনলোড লিংক-১</strong></a></p>
<p><a href="https://drive.egovcloud.gov.bd/index.php/s/ojRXlXHmXP5JifY"><strong>ডাউনলোড লিংক-২</strong></a></p></td></tr></table>"""


def test_class_page_rows_become_one_entry_per_version_with_official_links():
    rows = parse_class_page(ROW, "6", "https://nctb.gov.bd/pages/static-pages/x")
    assert [(r["version"], r["title"], r["token"]) for r in rows] == [
        ("bangla", "বিজ্ঞান", "5JjvBBFtHh0inIe"),
        ("english", "Science", "ojRXlXHmXP5JifY"),
    ]
    assert rows[0]["drive_url"].startswith("https://drive.google.com/file/d/AAA")
    assert rows[1]["source_page"] == "https://nctb.gov.bd/pages/static-pages/x"


def test_chunks_are_exact_page_spans_under_the_token_limit():
    enc = tiktoken.get_encoding("cl100k_base")
    page = "Lesson 1\n\n" + "\n\n".join(f"Paragraph {i}: " + "water vapour " * 30 for i in range(8))
    spans = chunk_page(page, 120, enc)
    assert len(spans) > 1
    assert all(len(enc.encode(page[s:e])) <= 120 for s, e in spans)
    assert page[spans[0][0] :].startswith("Lesson 1")
    assert all(page[s:e] == page[s:e].strip() for s, e in spans)
    joined = " ".join(page[s:e] for s, e in spans).split()
    assert joined == page.split()  # nothing dropped or duplicated


def test_printed_page_numbers_come_from_headers_and_footers_not_the_pdf_index():
    from services.ingestion.nctb import printed_pages

    texts = ["Cover", "Front matter", "Preface", "Contents"]  # PDF 0-3: no printed numbers
    for n in range(1, 21):  # PDF 4.. carry printed 1..20
        header = {1: "Chapter One", 7: "Lesson 3"}.get(n)  # openers print no number
        if header is None:
            header = f"{n} Science" if n % 2 == 0 else f"Science {n}"
        if n == 12:
            header = "Science 1Z"  # OCR misread
        if n == 15:
            header = "Science"
            footer = "২০২৬"  # year in the margin is not a page number
        else:
            footer = "Science - Class-6, Forma-4" if n == 9 else ""
        if n == 18:
            header, footer = "Mathematics", "১৮"  # Bangla digits at the foot
        texts.append(f"{header}\n\nBody text with 3 states and 45 marks.\n\n{footer}")
    texts.append("Back cover")
    labels = printed_pages(texts)
    assert labels[:4] == [(None, None)] * 4 and labels[-1] == (None, None)
    assert [n for n, _ in labels[4:-1]] == list(range(1, 21))
    assert labels[4 + 12 - 1] == (12, "inferred") and labels[4 + 15 - 1] == (15, "inferred")
    assert labels[4 + 7 - 1] == (7, "inferred") and labels[4 + 18 - 1] == (18, "read")
    assert labels[4 + 10 - 1] == (10, "read")


def test_a_book_without_readable_numbers_gets_no_labels():
    from services.ingestion.nctb import printed_pages

    assert printed_pages(["No numbers here", "Nor here", "Plain text"]) == [(None, None)] * 3


def test_overlap_repeats_at_most_n_tokens_on_word_boundaries_within_the_page():
    enc = tiktoken.get_encoding("cl100k_base")
    page = "\n\n".join(f"Paragraph {i}: " + "evaporation of water " * 20 for i in range(6))
    plain = chunk_page(page, 120, enc)
    over = chunk_page(page, 120, enc, overlap=24)
    assert len(over) == len(plain) and over[0] == plain[0]
    for (s, e), (ps, pe), (os_, oe) in zip(plain[1:], plain, over[1:]):
        assert oe == e and ps <= os_ <= s  # starts inside the previous chunk, ends the same
        assert 0 < len(enc.encode(page[os_:pe])) <= 24  # repeated part
        assert os_ == 0 or page[os_ - 1].isspace()  # whole words only


def test_post_ocr_restores_the_bangla_full_stop_only_after_bangla_text():
    from services.ingestion.nctb import post_ocr

    assert post_ocr("করে থাকে | যেমন") == "করে থাকে । যেমন"
    assert post_ocr("থাকে|") == "থাকে।"
    assert post_ocr("Page 3 | Science") == "Page 3 | Science"
    assert len(post_ocr("ক | খ | C | D")) == len("ক | খ | C | D")  # spans stay valid


def test_pages_under_review_are_never_verified_whatever_later_ocr_scores(tmp_path):
    import json

    from services.ingestion.nctb import chunks

    (tmp_path / "ocr").mkdir()
    (tmp_path / "review").mkdir()
    (tmp_path / "manifest.json").write_text(
        json.dumps(
            {
                "files": [
                    {
                        "token": "tok",
                        "grade": "6",
                        "title": "T",
                        "versions": ["english"],
                        "sha256": "x",
                        "egov_url": "https://e",
                        "source_page": "https://p",
                        "ocr_lang": "eng",
                    }
                ]
            }
        )
    )
    page = "Evaporation changes liquid water into water vapour."
    (tmp_path / "ocr" / "tok.jsonl").write_text(
        "".join(
            json.dumps({"pdf_page_index": i, "text": page, "mean_confidence": 95.0, "words": 7})
            + "\n"
            for i in range(2)
        )
    )
    (tmp_path / "ocr" / "tok.meta.json").write_text(json.dumps({"lang": "eng", "pages": 2}))
    (tmp_path / "review" / "excluded-pages.json").write_text(json.dumps({"pages": [["tok", 1]]}))
    got = {
        c["pdf_page_index"]: (c["verified_eligible"], c["quality_flags"]) for c in chunks(tmp_path)
    }
    assert got == {0: (True, []), 1: (False, ["pending_review"])}


def test_a_file_shared_by_both_versions_is_english_only_when_its_title_is():
    assert medium_of({"versions": ["bangla", "english"], "title": "English For Today"}) == "english"
    assert medium_of({"versions": ["bangla", "english"], "title": "সংগীত"}) == "bangla"
    assert medium_of({"versions": ["english"], "title": "Mathematics"}) == "english"
    assert medium_of({"versions": ["bangla"], "title": "গণিত"}) == "bangla"
