"""Compare OCR configurations against reference transcriptions (local, free).

    python -m services.ingestion.ocr_eval --data DIR --truth FILE [--out FILE]

Each sample is a page region (fractional box) with a reference transcription. Every
configuration OCRs the same crop; scores are character, word and digit error rates against
the reference (edit distance / reference length). Digit errors keep script: "৪০" read as "80"
is two errors. Only measured text is compared, never Tesseract's own confidence.

The reference file holds NCTB text and stays outside the repository.
"""

import argparse
import json
import re
import subprocess
import tempfile
import unicodedata
from pathlib import Path

from services.ingestion.quality import BANGLA_LETTERS, LATIN_CAPS, is_noise

DANDA = re.compile(r"(?<=[ঀ-৿\s])\|")


def normalize(text: str) -> str:
    text = unicodedata.normalize("NFC", text)
    for a, b in (("–", "-"), ("—", "-"), ("‘", "'"), ("’", "'"), ("“", '"'), ("”", '"')):
        text = text.replace(a, b)
    text = re.sub(r"\s+", " ", text).strip()
    return re.sub(r"\s+(?=[।,;:!?)])", "", text)


def distance(a, b) -> int:
    prev = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        cur = [i]
        for j, y in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x != y)))
        prev = cur
    return prev[-1]


def digits(text: str) -> str:
    return "".join(re.findall(r"[0-9০-৯]", text))


def otsu(image):
    """Binarise a greyscale image at Otsu's threshold."""
    hist = image.histogram()[:256]
    total = sum(hist)
    sum_all = sum(i * h for i, h in enumerate(hist))
    best, threshold, w_b, sum_b = 0.0, 128, 0, 0
    for t in range(256):
        w_b += hist[t]
        if w_b == 0 or w_b == total:
            continue
        sum_b += t * hist[t]
        m_b, m_f = sum_b / w_b, (sum_all - sum_b) / (total - w_b)
        between = w_b * (total - w_b) * (m_b - m_f) ** 2
        if between > best:
            best, threshold = between, t
    return image.point(lambda p: 255 if p > threshold else 0)


def crop(pdf: Path, page: int, box: list[float], dpi: int, binarize: bool, tmp: Path) -> Path:
    from PIL import Image

    stem = tmp / f"{pdf.stem}-{page}-{dpi}"
    if not stem.with_suffix(".png").exists():
        subprocess.run(
            [
                "pdftoppm",
                "-r",
                str(dpi),
                "-gray",
                "-png",
                "-singlefile",
                "-f",
                str(page + 1),
                "-l",
                str(page + 1),
                str(pdf),
                str(stem),
            ],
            check=True,
            capture_output=True,
        )
    image = Image.open(stem.with_suffix(".png"))
    w, h = image.size
    region = image.crop((int(box[0] * w), int(box[1] * h), int(box[2] * w), int(box[3] * h)))
    if binarize:
        region = otsu(region)
    out = tmp / f"{pdf.stem}-{page}-{dpi}-{int(binarize)}-{abs(hash(tuple(box)))}.png"
    region.save(out)
    return out


def tesseract(image: Path, lang: str) -> str:
    return subprocess.run(
        ["tesseract", str(image), "stdout", "-l", lang, "--psm", "3"],
        capture_output=True,
        text=True,
        check=True,
    ).stdout


def fix_danda(text: str) -> str:
    """The production clean-up (nctb.post_ocr), so the evaluation measures what ships."""
    from services.ingestion.nctb import post_ocr

    return post_ocr(text)


def script_aware(mixed: str, bangla: str) -> str:
    """Keep Bangla+English output (it preserves English words) except on lines where English
    garbage replaced Bangla words; take those lines from the Bangla-only reading."""
    a = [line for line in mixed.splitlines() if line.strip()]
    b = [line for line in bangla.splitlines() if line.strip()]
    if len(a) != len(b):
        return bangla
    return "\n".join(
        y if BANGLA_LETTERS.search(x) and any(map(is_noise, LATIN_CAPS.findall(x))) else x
        for x, y in zip(a, b)
    )


CONFIGS = {
    "ben+eng 300 (current)": dict(lang="ben+eng", dpi=300),
    "ben 300": dict(lang="ben", dpi=300),
    "ben+eng 400": dict(lang="ben+eng", dpi=400),
    "ben 400": dict(lang="ben", dpi=400),
    "ben 300 binarized": dict(lang="ben", dpi=300, binarize=True),
    "ben+eng 300 + danda fix": dict(lang="ben+eng", dpi=300, post=fix_danda),
    "ben 300 + danda fix": dict(lang="ben", dpi=300, post=fix_danda),
    "script-aware 300 + danda fix": dict(dpi=300, merge=True, post=fix_danda),
    "script/Bengali 300 + danda fix": dict(lang="script/Bengali", dpi=300, post=fix_danda),
}


def run(data: Path, truth: dict) -> dict:
    rows, totals = [], {}
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        for key, s in truth["samples"].items():
            pdf = data / "pdf" / f"{s['token']}.pdf"
            ref = normalize(s["text"])
            cache = {}
            for name, cfg in CONFIGS.items():
                img = crop(pdf, s["page"], s["box"], cfg["dpi"], cfg.get("binarize", False), tmp)
                if cfg.get("merge"):
                    for lang in ("ben+eng", "ben"):
                        cache.setdefault((lang, img), tesseract(img, lang))
                    raw = script_aware(cache[("ben+eng", img)], cache[("ben", img)])
                else:
                    raw = cache.setdefault((cfg["lang"], img), tesseract(img, cfg["lang"]))
                hyp = normalize(cfg.get("post", lambda x: x)(raw))
                c, w, d = (
                    distance(ref, hyp),
                    distance(ref.split(), hyp.split()),
                    distance(digits(ref), digits(hyp)),
                )
                rows.append(
                    {
                        "sample": key,
                        "config": name,
                        "cer": round(c / len(ref), 4),
                        "wer": round(w / len(ref.split()), 4),
                        "digit_errors": d,
                        "digits": len(digits(ref)),
                    }
                )
                tot = totals.setdefault(name, [0, 0, 0, 0, 0, 0])
                for i, v in enumerate((c, len(ref), w, len(ref.split()), d, len(digits(ref)))):
                    tot[i] += v
    summary = {
        name: {
            "cer": round(c / n, 4),
            "wer": round(w / m, 4),
            "digit_error_rate": round(d / k, 4) if k else None,
        }
        for name, (c, n, w, m, d, k) in totals.items()
    }
    return {
        "samples": len(truth["samples"]),
        "reference_chars": sum(len(normalize(s["text"])) for s in truth["samples"].values()),
        "summary": summary,
        "rows": rows,
    }


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.ocr_eval")
    p.add_argument("--data", type=Path, required=True)
    p.add_argument("--truth", type=Path, required=True)
    p.add_argument("--out", type=Path)
    a = p.parse_args(argv)
    report = run(a.data, json.loads(a.truth.read_text()))
    if a.out:
        a.out.write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n")
    for name, v in report["summary"].items():
        print(
            f"{name:32} CER {v['cer']:.4f}  WER {v['wer']:.4f}  digit errors {v['digit_error_rate']}"
        )


if __name__ == "__main__":
    main()
