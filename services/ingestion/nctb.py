"""NCTB 2026 secondary textbooks: manifest -> download -> local OCR -> chunks -> exact token count.

Everything is local and free: the official nctb.gov.bd class pages, the government cloud
(egovcloud) files they link to, Tesseract OCR and tiktoken. Nothing here calls a paid API,
and nothing produced here is published to learners: OCR output is `unreviewed_ocr` until a
person reviews it (see README).

    python -m services.ingestion.nctb manifest --data DIR
    python -m services.ingestion.nctb fetch    --data DIR [--only TOKEN ...]
    python -m services.ingestion.nctb ocr      --data DIR [--only TOKEN ...] [--jobs N]
    python -m services.ingestion.nctb count    --data DIR
"""

import argparse
import concurrent.futures
import hashlib
import html
import json
import re
import subprocess
import tempfile
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

SITE = "https://nctb.gov.bd"
# Official 2026 general-secondary class pages (linked from the 2026 textbook page).
CLASS_PAGES = {
    "6": "/pages/static-pages/695b987ac4774958d7b7040b",
    "7": "/pages/static-pages/695b9aeec4774958d7b70908",
    "8": "/pages/static-pages/695b9858c4774958d7b703d8",
    "9-10": "/pages/static-pages/695b99afc4774958d7b70612",
}
EGOV = re.compile(r"https://drive\.egovcloud\.gov\.bd/index\.php/s/([A-Za-z0-9]+)")
DRIVE = re.compile(r"https://drive\.google\.com/file/d/[^\"']+")
OCR_DPI = 300
LANGS = {"bangla": "ben+eng", "english": "eng"}
# text-embedding-3-small/large tokenise with cl100k_base.
ENCODING = "cl100k_base"
CHUNK_TOKENS = 400
CHUNK_OVERLAP = 64
# The class pages read are the 2026 textbook pages (linked from the NCTB "2026" textbook page).
EDITION = "2026"
UA = {"User-Agent": "adhyay-ingestion/0.1"}


def book_id(token: str) -> str:
    """The catalogue's book ID for an official file (rights are granted per book and file)."""
    return f"nctb-{EDITION}-{token}"


def now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def get(url: str) -> bytes:
    # nctb.gov.bd omits its intermediate certificate; the system curl completes the chain.
    # Verification stays on (no -k).
    return subprocess.run(
        ["curl", "-fsSL", "--max-time", "600", "-A", UA["User-Agent"], url],
        check=True,
        capture_output=True,
    ).stdout


def text_of(cell: str) -> str:
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", cell))).strip()


def parse_class_page(page: str, grade: str, url: str) -> list[dict]:
    """Rows are: serial | name (Bangla version) | links | name (English version) | links."""
    out = []
    for row in re.findall(r"<tr.*?</tr>", page, re.S):
        cells = re.findall(r"<td.*?</td>", row, re.S)
        if len(cells) < 5:
            continue
        for version, name_cell, link_cell in (
            ("bangla", cells[1], cells[2]),
            ("english", cells[3], cells[4]),
        ):
            egov = EGOV.search(link_cell)
            if not egov:
                continue
            drive = DRIVE.search(link_cell)
            out.append(
                {
                    "grade": grade,
                    "version": version,
                    "title": text_of(name_cell),
                    "serial": text_of(cells[0]),
                    "source_page": url,
                    "egov_url": egov.group(0),
                    "drive_url": drive.group(0) if drive else None,
                    "token": egov.group(1),
                }
            )
    return out


def medium_of(f: dict) -> str:
    """The language of a file's text. A file listed only under English is English. A file
    listed under both versions is Bangla text unless its title is in Latin script: English For
    Today and English Grammar and Composition are one English-language file for both."""
    english = f["versions"] == ["english"] or not re.search(r"[\u0980-\u09ff]", f["title"])
    return "english" if english else "bangla"


def manifest(data: Path) -> None:
    entries, retrieved = [], now()
    for grade, path in CLASS_PAGES.items():
        url = SITE + path
        entries += parse_class_page(get(url).decode("utf-8"), grade, url)
    # One file can serve both versions (e.g. Bangla literature); keep each file once.
    files: dict[str, dict] = {}
    for e in entries:
        f = files.setdefault(e["token"], {**e, "versions": []})
        f["versions"].append(e["version"])
    for f in files.values():
        # A file listed under both versions is OCRed for both scripts.
        f["ocr_lang"] = LANGS["english" if f["versions"] == ["english"] else "bangla"]
        del f["version"]
    doc = {
        "retrieved_at": retrieved,
        "site": SITE,
        "rows": len(entries),
        "files": list(files.values()),
    }
    data.mkdir(parents=True, exist_ok=True)
    (data / "manifest.json").write_text(json.dumps(doc, ensure_ascii=False, indent=1))
    print(f"manifest: {len(entries)} rows, {len(files)} distinct files")


def load(data: Path) -> dict:
    return json.loads((data / "manifest.json").read_text())


def selected(doc: dict, only: list[str] | None) -> list[dict]:
    return [f for f in doc["files"] if not only or f["token"] in only]


def fetch(data: Path, only: list[str] | None) -> None:
    from pypdf import PdfReader

    doc = load(data)
    pdfs = data / "pdf"
    pdfs.mkdir(exist_ok=True)
    for f in selected(doc, only):
        target = pdfs / f"{f['token']}.pdf"
        if not target.exists():
            try:
                body = get(f["egov_url"] + "/download")
            except subprocess.CalledProcessError as e:
                print(f"skip {f['token']}: download failed ({e.returncode})")
                continue
            if not body.startswith(b"%PDF"):
                print(f"skip {f['token']}: not a PDF ({len(body)} bytes)")
                continue
            target.write_bytes(body)
            f["retrieved_at"] = now()
        body = target.read_bytes()
        f.update(
            sha256=hashlib.sha256(body).hexdigest(),
            bytes=len(body),
            page_count=len(PdfReader(target).pages),
        )
        print(f"{f['token']} {f['grade']} {f['title']}: {f['page_count']} pages", flush=True)
        (data / "manifest.json").write_text(json.dumps(doc, ensure_ascii=False, indent=1))


def ocr_page(pdf: Path, index: int, lang: str) -> dict:
    """One PDF page (0-based index) -> text plus mean word confidence from Tesseract."""
    with tempfile.TemporaryDirectory() as tmp:
        img = Path(tmp) / "p"
        n = str(index + 1)
        subprocess.run(
            [
                "pdftoppm",
                "-r",
                str(OCR_DPI),
                "-gray",
                "-png",
                "-singlefile",
                "-f",
                n,
                "-l",
                n,
                str(pdf),
                str(img),
            ],
            check=True,
            capture_output=True,
        )
        out = Path(tmp) / "o"
        subprocess.run(
            ["tesseract", f"{img}.png", str(out), "-l", lang, "--psm", "3", "txt", "tsv"],
            check=True,
            capture_output=True,
        )
        text = (out.with_suffix(".txt")).read_text(encoding="utf-8")
        confs = [
            float(c[10])
            for c in (
                line.split("\t") for line in out.with_suffix(".tsv").read_text().splitlines()[1:]
            )
            if len(c) == 12 and c[11].strip() and float(c[10]) >= 0
        ]
    return {
        "pdf_page_index": index,
        "text": text,
        "mean_confidence": round(sum(confs) / len(confs), 1) if confs else None,
        "words": len(confs),
    }


def ocr(data: Path, only: list[str] | None, jobs: int, lang: str | None = None) -> None:
    """OCR metadata goes to a sidecar (ocr/<token>.meta.json), never the manifest, so this can
    run while `fetch` is still writing manifest.json."""
    from pypdf import PdfReader

    doc = load(data)
    version = subprocess.run(["tesseract", "--version"], capture_output=True, text=True)
    engine = version.stdout.splitlines()[0]
    out = data / "ocr"
    out.mkdir(exist_ok=True)
    for f in selected(doc, only):
        pdf, target = data / "pdf" / f"{f['token']}.pdf", out / f"{f['token']}.jsonl"
        if not pdf.exists():
            continue
        if target.exists():
            if not lang:
                continue
            # Re-OCR with another language model: keep the previous result, never overwrite it.
            old = json.loads((out / f"{f['token']}.meta.json").read_text())
            keep = out / "superseded"
            keep.mkdir(exist_ok=True)
            for suffix in (".jsonl", ".meta.json"):
                (out / f"{f['token']}{suffix}").rename(keep / f"{f['token']}.{old['lang']}{suffix}")
        use = lang or f["ocr_lang"]
        count = len(PdfReader(pdf).pages)
        with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
            pages = list(pool.map(lambda i: ocr_page(pdf, i, use), range(count)))
        tmp = target.with_suffix(".part")
        tmp.write_text("".join(json.dumps(p, ensure_ascii=False) + "\n" for p in pages))
        tmp.rename(target)
        confs = [p["mean_confidence"] for p in pages if p["mean_confidence"] is not None]
        meta = {
            "engine": engine,
            "lang": use,
            "dpi": OCR_DPI,
            "at": now(),
            "pages": count,
            "mean_confidence": round(sum(confs) / len(confs), 1) if confs else None,
            "empty_pages": sum(1 for p in pages if not p["text"].strip()),
            "state": "unreviewed_ocr",
        }
        (out / f"{f['token']}.meta.json").write_text(json.dumps(meta, indent=1))
        print(
            f"ocr {f['token']} {f['title']}: {count} pages, conf {meta['mean_confidence']}",
            flush=True,
        )


OCR_POST = "danda"  # recorded with every chunk and imported page


def post_ocr(text: str) -> str:
    """Deterministic clean-up applied whenever OCR text is read (raw OCR files stay as they are):
    Tesseract reads the Bangla full stop "।" as "|". Same length, so spans are unchanged.
    Measured on the reference sample: CER 6.41% -> 5.63% with Bangla+English OCR."""
    return re.sub(r"([\u0980-\u09FF])([ \t]*)\|", r"\1\2।", text)


BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
PAGE_NUMBER = re.compile(r"^[0-9০-৯]{1,3}$")
LABEL_WINDOW = 8


def number_candidates(text: str) -> set[int]:
    """Standalone 1-3 digit numbers in a page's first and last three lines (header or footer).

    Years printed in the margin (2025, ২০২৬) have four digits and never qualify.
    """
    lines = [line for line in text.splitlines() if line.strip()]
    found = set()
    for line in lines[:3] + lines[-3:]:
        for word in line.split():
            word = word.strip(".,:;|-–—()[]'\"`’")
            if PAGE_NUMBER.match(word) and 1 <= (n := int(word.translate(BN_DIGITS))) <= 999:
                found.add(n)
    return found


def printed_pages(texts: list[str]) -> list[tuple[int | None, str | None]]:
    """The number printed on each PDF page, as students cite it: (number, "read" | "inferred").

    NCTB books print it in the running header (top right/left) or at the foot. OCR misses or
    misreads some, and chapter openers carry none, so each page takes the PDF-index offset most
    pages around it agree on. "read" means the page's own OCR shows that number. Covers, front
    matter and back pages outside the numbered run get (None, None).
    """
    cands = [number_candidates(t) for t in texts]
    votes = Counter(i - c for i, cs in enumerate(cands) for c in cs)
    if not votes or votes.most_common(1)[0][1] < 3:
        return [(None, None)] * len(texts)
    main = votes.most_common(1)[0][0]
    last = max(i for i, cs in enumerate(cands) if i - main in cs)
    out: list[tuple[int | None, str | None]] = []
    for i, cs in enumerate(cands):
        near = Counter(
            j - c
            for j in range(max(0, i - LABEL_WINDOW), min(len(cands), i + LABEL_WINDOW + 1))
            for c in cands[j]
        ).most_common(1)
        offset = near[0][0] if near and near[0][1] >= 3 else main
        n = i - offset
        if n < 1 or i > last:
            out.append((None, None))
        else:
            out.append((n, "read" if n in cs else "inferred"))
    return out


PARAGRAPH = re.compile(r"\S(?:.*?\S)?(?=\s*\n\s*\n|\s*\Z)", re.S)
WORDS = re.compile(r"\S+")


def chunk_page(text: str, max_tokens: int, enc, overlap: int = 0) -> list[tuple[int, int]]:
    """Paragraph-packed spans (code-point offsets into the page text), each <= max_tokens.

    A paragraph longer than the limit is packed word by word instead. With `overlap`, each
    chunk after the first also repeats up to that many tokens (whole words) from the end of
    the previous one. Overlap never crosses a page, so every chunk cites exactly one page.
    """

    def fits(start: int, end: int) -> bool:
        return len(enc.encode(text[start:end])) <= max_tokens

    def pack(spans) -> list[tuple[int, int]]:
        out, start, end = [], None, None
        for s, e in spans:
            if start is not None and not fits(start, e):
                out.append((start, end))
                start = None
            if start is None:
                start = s
            end = e
        if start is not None:
            out.append((start, end))
        return out

    units = []
    for p in PARAGRAPH.finditer(text):
        if fits(*p.span()):
            units.append(p.span())
        else:
            units += pack(w.span() for w in WORDS.finditer(text, p.start(), p.end()))
    spans = pack(units)
    if not overlap:
        return spans
    out = spans[:1]
    for (ps, pe), (s, e) in zip(spans, spans[1:]):
        start = s
        for w in reversed(list(WORDS.finditer(text, ps, pe))):
            if len(enc.encode(text[w.start() : pe])) > overlap:
                break
            start = w.start()
        out.append((start, e))
    return out


def review_pending(data: Path) -> set[tuple[str, int]]:
    """Pages excluded from verified evidence until a person reviews them (review/excluded-pages.json:
    the pages below 60 confidence in the original OCR). Later OCR never re-admits them."""
    path = data / "review" / "excluded-pages.json"
    if not path.exists():
        return set()
    return {(t, i) for t, i in json.loads(path.read_text())["pages"]}


def pending(quality: dict, under_review: bool) -> dict:
    if not under_review:
        return quality
    return {
        "quality_flags": quality["quality_flags"] + ["pending_review"],
        "verified_eligible": False,
    }


def chunks(data: Path, max_tokens: int = CHUNK_TOKENS, overlap: int = 0, only=None):
    """Every chunk of every OCR'd file, with its source identity and page-accurate citation."""
    import tiktoken

    enc = tiktoken.get_encoding(ENCODING)
    review = review_pending(data)
    for f in load(data)["files"]:
        path = data / "ocr" / f"{f['token']}.jsonl"
        if not path.exists() or (only is not None and f["token"] not in only):
            continue
        from services.ingestion.quality import gate

        pages = [json.loads(line) for line in path.read_text().splitlines()]
        for p in pages:
            p["text"] = post_ocr(p["text"])
        labels = printed_pages([p["text"] for p in pages])
        lang = json.loads((data / "ocr" / f"{f['token']}.meta.json").read_text())["lang"]
        for page, (printed, status) in zip(pages, labels):
            for i, (s, e) in enumerate(chunk_page(page["text"], max_tokens, enc, overlap)):
                yield {
                    "id": f"{f['token']}-p{page['pdf_page_index']}-c{i}",
                    "edition": EDITION,
                    "token": f["token"],
                    "source_sha256": f.get("sha256"),
                    "egov_url": f["egov_url"],
                    "source_page": f["source_page"],
                    "grade": f["grade"],
                    "title": f["title"],
                    "versions": f["versions"],
                    "page_text_sha256": hashlib.sha256(page["text"].encode()).hexdigest(),
                    "ocr_confidence": page["mean_confidence"],
                    "review_state": "unreviewed_ocr",
                    "pdf_page_index": page["pdf_page_index"],
                    "printed_page": printed,
                    "printed_page_status": status,
                    "span_start": s,
                    "span_end": e,
                    "text": page["text"][s:e],
                    "ocr_lang": lang,
                    "ocr_post": OCR_POST,
                    **pending(
                        gate(
                            f["token"], page["mean_confidence"], lang, page["text"][s:e], f["title"]
                        ),
                        (f["token"], page["pdf_page_index"]) in review,
                    ),
                    "tokens": len(enc.encode(page["text"][s:e])),
                }


def count(data: Path, overlap: int = 0, write: bool = False, only=None) -> dict:
    """Chunks and exact cl100k_base tokens (what an embedding call bills), optionally saved."""
    metas = [json.loads(p.read_text()) for p in sorted((data / "ocr").glob("*.meta.json"))]
    files = [f for f in load(data)["files"] if (data / "ocr" / f"{f['token']}.jsonl").exists()]
    n = tokens = 0
    per: dict[str, int] = {}
    status: Counter = Counter()
    # A run limited to authorised books writes its own file and never replaces the full one.
    name = f"chunks-o{overlap}" + ("-authorised" if only is not None else "") + ".jsonl"
    out = (data / name).open("w") if write else None
    for c in chunks(data, overlap=overlap, only=only):
        status[c["printed_page_status"]] += 1
        n += 1
        tokens += c["tokens"]
        per[c["token"]] = per.get(c["token"], 0) + c["tokens"]
        if out:
            out.write(json.dumps(c, ensure_ascii=False) + "\n")
    if out:
        out.close()
    result = {
        "encoding": ENCODING,
        "chunk_tokens": CHUNK_TOKENS,
        "overlap_tokens": overlap,
        "files": len(files),
        "pages": sum(m["pages"] for m in metas),
        "chunks": n,
        "tokens": tokens,
        "chunks_by_printed_page_status": {str(k): v for k, v in status.items()},
        "per_file": per,
    }
    print(
        json.dumps(
            {k: v for k, v in result.items() if k != "per_file"}, ensure_ascii=False, indent=1
        )
    )
    return result


def ink(pdf: Path, index: int) -> float:
    """Share of dark pixels on a page rendered at 20 dpi: ~0 for a blank page."""
    raw = subprocess.run(
        [
            "pdftoppm",
            "-r",
            "20",
            "-gray",
            "-singlefile",
            "-f",
            str(index + 1),
            "-l",
            str(index + 1),
            str(pdf),
        ],
        check=True,
        capture_output=True,
    ).stdout
    # P5 header: magic, width, height, maxval, then one byte per pixel.
    parts = raw.split(maxsplit=4)
    pixels = parts[4]
    return round(sum(1 for b in pixels if b < 128) / max(len(pixels), 1), 4)


def audit(data: Path) -> dict:
    """Re-verify every PDF and OCR result; never downloads or re-OCRs anything."""
    from pypdf import PdfReader

    doc = load(data)
    rows, by_sha = [], {}
    for f in doc["files"]:
        pdf = data / "pdf" / f"{f['token']}.pdf"
        row = {k: f[k] for k in ("token", "grade", "title", "versions", "egov_url", "source_page")}
        if not pdf.exists():
            rows.append({**row, "status": "missing_pdf"})
            continue
        body = pdf.read_bytes()
        sha = hashlib.sha256(body).hexdigest()
        by_sha.setdefault(sha, []).append(f["token"])
        try:
            reader = PdfReader(pdf)
            pages = len(reader.pages)
            text_layer = sum(
                len(reader.pages[i].extract_text() or "") for i in range(min(pages, 12))
            )
        except Exception as e:  # noqa: BLE001  (an unreadable PDF is a finding, not a crash)
            rows.append({**row, "status": f"unreadable_pdf: {type(e).__name__}"})
            continue
        row.update(
            bytes=len(body),
            sha256=sha,
            sha_matches_manifest=sha == f.get("sha256"),
            pdf_header=body.startswith(b"%PDF"),
            pdf_eof=b"%%EOF" in body[-4096:],
            pages=pages,
            pages_match_manifest=pages == f.get("page_count"),
            text_layer_chars_first_12_pages=text_layer,
        )
        ocr_path = data / "ocr" / f"{f['token']}.jsonl"
        if not ocr_path.exists():
            rows.append({**row, "status": "not_ocred"})
            continue
        ocr_pages = [json.loads(line) for line in ocr_path.read_text().splitlines()]
        no_text = [p["pdf_page_index"] for p in ocr_pages if not p["words"]]
        confs = [p["mean_confidence"] for p in ocr_pages if p["mean_confidence"] is not None]
        row.update(
            status="ok" if len(ocr_pages) == pages else "ocr_page_count_mismatch",
            ocr_pages=len(ocr_pages),
            ocr_lang=json.loads((data / "ocr" / f"{f['token']}.meta.json").read_text())["lang"],
            mean_confidence=round(sum(confs) / len(confs), 1) if confs else None,
            pages_below_60=sum(1 for c in confs if c < 60),
            no_text_pages=[(i, ink(pdf, i)) for i in no_text],
        )
        rows.append(row)
    ok = [r for r in rows if r.get("status") == "ok"]
    no_text = [(r["token"], i, k) for r in ok for i, k in r["no_text_pages"]]
    titles = Counter((r["grade"], r["title"]) for r in rows)
    result = {
        "edition": EDITION,
        "manifest_retrieved_at": doc["retrieved_at"],
        "official_rows": doc["rows"],
        "files": len(rows),
        "status": dict(Counter(r.get("status") for r in rows)),
        "sha_mismatch": [r["token"] for r in rows if r.get("sha_matches_manifest") is False],
        "bad_pdf_structure": [
            r["token"] for r in rows if r.get("pdf_header") is False or r.get("pdf_eof") is False
        ],
        "identical_files_under_different_links": [v for v in by_sha.values() if len(v) > 1],
        "files_serving_both_versions": sum(1 for r in rows if len(r["versions"]) == 2),
        "same_title_same_class_more_than_once": [list(k) for k, v in titles.items() if v > 1],
        "files_with_text_layer": [
            r["token"] for r in rows if r.get("text_layer_chars_first_12_pages", 0) > 500
        ],
        "pages": sum(r.get("pages", 0) for r in rows),
        "ocr_pages": sum(r.get("ocr_pages", 0) for r in ok),
        "pages_below_60_confidence": sum(r["pages_below_60"] for r in ok),
        "no_text_pages_blank": sum(1 for _, _, k in no_text if k < 0.005),
        "no_text_pages_with_content": [(t, i, k) for t, i, k in no_text if k >= 0.005],
        "rows": rows,
    }
    (data / "audit.json").write_text(json.dumps(result, ensure_ascii=False, indent=1))
    print(
        json.dumps({k: v for k, v in result.items() if k != "rows"}, ensure_ascii=False, indent=1)
    )
    return result


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.nctb")
    p.add_argument("command", choices=["manifest", "fetch", "ocr", "count", "chunk", "audit"])
    p.add_argument("--overlap", type=int, default=CHUNK_OVERLAP)
    p.add_argument("--data", type=Path, required=True)
    p.add_argument("--only", nargs="*")
    p.add_argument("--jobs", type=int, default=8)
    p.add_argument(
        "--lang", help="re-OCR --only files with this Tesseract language (keeps the old result)"
    )
    p.add_argument(
        "--database-url",
        help="rights database: ocr and chunk process only books with a current local-processing "
        "grant for their exact file",
    )
    a = p.parse_args(argv)
    if a.command in ("ocr", "chunk"):
        # Making new OCR text or chunks is local processing: only granted files are processed.
        if not a.database_url:
            raise SystemExit(f"{a.command} needs --database-url to check local-processing grants")
        from services.ingestion.index import authorized_tokens

        files = {(f["token"], f.get("sha256")) for f in load(a.data)["files"]}
        allowed = {token for token, _ in authorized_tokens(a.database_url, "local", files)}
        if a.only:
            allowed &= set(a.only)
        if not allowed:
            raise SystemExit("no selected book has a current local-processing grant")
        a.only = sorted(allowed)
    if a.command == "manifest":
        manifest(a.data)
    elif a.command == "fetch":
        fetch(a.data, a.only)
    elif a.command == "ocr":
        if a.lang and not a.only:
            raise SystemExit("--lang re-OCRs specific files: pass --only TOKEN ...")
        ocr(a.data, a.only, a.jobs, a.lang)
    elif a.command == "audit":
        audit(a.data)
    else:
        only = set(a.only) if a.command == "chunk" else None
        count(a.data, overlap=a.overlap, write=a.command == "chunk", only=only)


if __name__ == "__main__":
    main()
