"""F-03 study tools: step-by-step school mathematics and reading a question from a photo.

Both run entirely on the Adhyay server: no third-party service, nothing stored. The photo is
written to a private temporary file for Tesseract (Bangla + English) and deleted at once;
neither the image nor its text is logged.
"""

import asyncio
import base64
import binascii
import os
import shutil
import subprocess
import tempfile
from fastapi import Request
from fastapi.concurrency import run_in_threadpool

from services.api import visualization
from services.api.math_solver import MathInputError, solve
from services.api.requests import User
from services.api.responses import ApiError, envelope
from services.api.schemas import ErrorCode, MathSolveRequest, PhotoTextRequest, PhotoVisionRequest

MAX_IMAGE_BYTES = 5 * 1024 * 1024
OCR_LANGUAGES = {"bn+en": "ben+eng", "bn": "ben", "en": "eng"}
MAGIC = {"image/png": b"\x89PNG\r\n\x1a\n", "image/jpeg": b"\xff\xd8\xff"}
_ocr_slots = asyncio.Semaphore(2)  # Tesseract is CPU-bound: bound it per process


async def solve_math(request: Request, user: User, body: MathSolveRequest):
    try:
        async with asyncio.timeout(3):
            result = await run_in_threadpool(solve, body.problem, body.language)
    except MathInputError as exc:
        raise ApiError(422, ErrorCode.validation_error, f"Cannot solve this: {exc}.") from None
    except TimeoutError:
        raise ApiError(504, ErrorCode.timeout, "That problem took too long to solve.") from None
    keep = ("kind", "problem", "steps", "answer")
    data = {k: getattr(result, k) for k in keep}
    if picture := visualization.for_math(result.problem, result):
        data["visualization"] = picture
    return envelope(request, data)


def _tesseract_lines(binary: str, path: str, languages: str):
    """One OCR pass: [(top, bottom, mean confidence, text)] per line, in reading order."""
    out = subprocess.run(
        [binary, path, "stdout", "-l", languages, "--psm", "6", "tsv"],
        capture_output=True,
        timeout=20,
        check=True,
        env={"OMP_THREAD_LIMIT": "1", "PATH": "/usr/bin:/bin"},
    ).stdout.decode("utf-8", "replace")
    lines: dict[tuple[str, str, str], list] = {}
    for row in out.splitlines()[1:]:
        cells = row.split("\t")
        if len(cells) != 12 or not cells[11].strip():
            continue
        top, height, conf = int(cells[7]), int(cells[9]), float(cells[10])
        words = lines.setdefault((cells[2], cells[3], cells[4]), [])
        words.append((top, top + height, conf, cells[11].strip()))
    result = []
    for words in lines.values():
        confs = [w[2] for w in words if w[2] >= 0]
        result.append(
            (
                min(w[0] for w in words),
                max(w[1] for w in words),
                sum(confs) / len(confs) if confs else -1.0,
                " ".join(w[3] for w in words),
            )
        )
    return result


def _overlap(a, b) -> float:
    shared = min(a[1], b[1]) - max(a[0], b[0])
    return shared / max(1, min(a[1] - a[0], b[1] - b[0]))


def tesseract_text(image: bytes, languages: str) -> tuple[list[str], float | None]:
    """Read a photo. For mixed Bangla/English, read it twice (Bangla+English, English-only)
    and keep each line's more confident reading: the Bangla model tends to misread
    Latin-script maths, and the English model cannot read Bangla."""
    binary = shutil.which("tesseract")
    if binary is None:
        raise FileNotFoundError("tesseract")
    with tempfile.TemporaryDirectory(prefix="adhyay-ocr-") as folder:
        path = os.path.join(folder, "photo")
        with open(path, "wb") as handle:
            handle.write(image)
        primary = _tesseract_lines(binary, path, languages)
        latin = _tesseract_lines(binary, path, "eng") if languages == "ben+eng" else []
    chosen = []
    for line in primary:
        rivals = [r for r in latin if _overlap(line, r) >= 0.5]
        best = max([line, *rivals], key=lambda candidate: candidate[2])
        chosen.append(best)
    confidences = [c[2] for c in chosen if c[2] >= 0]
    mean = round(sum(confidences) / len(confidences), 1) if confidences else None
    return [c[3] for c in chosen], mean


async def read_photo_text(request: Request, user: User, body: PhotoTextRequest):
    try:
        image = base64.b64decode(body.image_base64, validate=True)
    except (binascii.Error, ValueError):
        raise ApiError(422, ErrorCode.validation_error, "The photo could not be read.") from None
    if not image.startswith(MAGIC[body.content_type]) or len(image) > MAX_IMAGE_BYTES:
        raise ApiError(422, ErrorCode.validation_error, "Send a PNG or JPEG photo up to 5 MB.")
    try:
        async with asyncio.timeout(10):
            await _ocr_slots.acquire()
    except TimeoutError:
        raise ApiError(429, ErrorCode.quota_exceeded, "Photo reading is busy. Try again.") from None
    try:
        lines, confidence = await run_in_threadpool(
            tesseract_text, image, OCR_LANGUAGES[body.languages]
        )
    except FileNotFoundError:
        raise ApiError(
            503, ErrorCode.capability_disabled, "Photo reading is not installed here."
        ) from None
    except (subprocess.SubprocessError, OSError):
        raise ApiError(
            503, ErrorCode.dependency_unavailable, "The photo could not be read."
        ) from None
    finally:
        _ocr_slots.release()
    return envelope(
        request,
        {
            "text": "\n".join(lines),
            "lines": lines,
            "languages": body.languages,
            "mean_confidence": confidence,
            "engine": "local_ocr",
            # The F-03 vision study's frozen fallback rule (docs/v2/f03/vision-acceptance.json).
            "low_confidence": confidence is None or confidence < 80 or not lines,
        },
    )


VISION_PROMPT = (
    "Transcribe the question in this photo exactly as written: keep Bangla and English "
    "script, digits, mathematical symbols and line breaks. Include table cells row by row, "
    "separated by ' | '. Ignore partly cut-off lines at the edges. Do not answer, solve or "
    "explain. Output only the transcription."
)
VISION_PER_LEARNER_PER_DAY = 10


class PhotoVision:
    """OpenAI vision transcription of one learner photo, only after weak local OCR and only
    with the learner's consent (route below). Disabled unless the deployment activates it.
    The study's settings (reasoning "low"), with more output room: in the F-03 study 2 of 60
    replies were cut off at 400 output tokens by reasoning."""

    URL = "https://api.openai.com/v1/responses"

    def __init__(self, key: str, model: str, budget, client=None):
        import httpx

        self.key, self.model, self.budget = key, model, budget
        self.client = client or httpx.AsyncClient(timeout=30)
        self.used: dict[tuple[str, str], int] = {}  # ponytail: per process; shared store at scale

    async def transcribe(self, uid: str, image: bytes, content_type: str) -> str:
        from datetime import date

        from services.api.openai_tutor import output_text

        key = (uid, date.today().isoformat())
        if self.used.get(key, 0) >= VISION_PER_LEARNER_PER_DAY:
            raise ApiError(429, ErrorCode.quota_exceeded, "Daily photo limit reached.")
        self.used[key] = self.used.get(key, 0) + 1
        data = base64.b64encode(image).decode()
        request = {
            "model": self.model, "store": False, "max_output_tokens": 1000,
            "reasoning": {"effort": "low"},
            "input": [{"role": "user", "content": [
                {"type": "input_text", "text": VISION_PROMPT},
                {"type": "input_image", "image_url": f"data:{content_type};base64,{data}",
                 "detail": "high"}]}],
        }  # fmt: skip
        # Worst case for a 2048 px photo at detail=high: 2,500 patches x 1.2, plus the prompt.
        with self.budget.charge(self.model, 3000 + 400, 1000) as settle:
            r = await self.client.post(
                self.URL, headers={"Authorization": f"Bearer {self.key}"}, json=request
            )
            r.raise_for_status()
            body = r.json()
            settle(body["usage"]["input_tokens"], body["usage"]["output_tokens"])
        return output_text(body).strip()


async def read_photo_vision(request: Request, user: User, body: PhotoVisionRequest):
    vision = getattr(request.app.state, "photo_vision", None)
    if vision is None:
        raise ApiError(
            503, ErrorCode.capability_disabled, "Sending photos to an AI service is not enabled."
        )
    try:
        image = base64.b64decode(body.image_base64, validate=True)
    except (binascii.Error, ValueError):
        raise ApiError(422, ErrorCode.validation_error, "The photo could not be read.") from None
    if not image.startswith(MAGIC[body.content_type]) or len(image) > MAX_IMAGE_BYTES:
        raise ApiError(422, ErrorCode.validation_error, "Send a PNG or JPEG photo up to 5 MB.")
    import httpx

    from services.api.openai_tutor import BudgetExceeded

    try:
        text = await vision.transcribe(user.uid, image, body.content_type)
    except BudgetExceeded:
        raise ApiError(429, ErrorCode.quota_exceeded, "Photo reading budget reached.") from None
    except (httpx.HTTPError, KeyError, ValueError):
        raise ApiError(
            503, ErrorCode.dependency_unavailable, "The photo could not be read."
        ) from None
    lines = [x for x in text.splitlines() if x.strip()]
    return envelope(
        request,
        {"text": "\n".join(lines), "lines": lines, "languages": "bn+en", "mean_confidence": None,
         "engine": "openai_vision", "low_confidence": not lines},
    )  # fmt: skip


HANDLERS = dict(
    solveMath=solve_math, readPhotoText=read_photo_text, readPhotoVision=read_photo_vision
)
