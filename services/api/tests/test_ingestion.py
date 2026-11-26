"""NCTB manifest parsing and chunking, offline (row markup copied from the official class page)."""

import tiktoken

from services.ingestion.nctb import chunk_page, parse_class_page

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
