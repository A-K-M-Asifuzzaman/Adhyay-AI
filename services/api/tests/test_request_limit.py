"""The 16 KiB request-body limit (QA-01-R1, finding L07) and bearer-token hygiene (M21).

Measured in bytes as received, whatever Content-Length says. Mutant M26 (removing the
check) passed the whole suite; these tests fail on it."""

import asyncio
import json

import pytest
from fastapi.testclient import TestClient

from services.api.app import create_app
from services.api.identity import InvalidToken, Principal, current_principal
from services.api.responses import ApiError
from services.api.settings import Settings
from test_slice import URL

LIMIT = 16384
PATH = "/v1/tutor/sessions/s-none/turns"
AUTH = {
    "Authorization": "Bearer ok",
    "Idempotency-Key": "limit-key-0001",
    "Content-Type": "application/json",
}


def verifier(token):
    if token == "ok":
        return Principal("uid-limit")
    raise InvalidToken


@pytest.fixture(scope="module")
def app():
    return create_app(Settings(env="test", database_url=URL, learning_routes=True), verifier)


def body(size: int, filler: str = " ") -> bytes:
    """Valid JSON of exactly `size` bytes: a small object padded with whitespace."""
    core = json.dumps({"question": "Why?", "language": "en"})
    pad = (size - len(core.encode())) // len(filler.encode())
    raw = (core[:-1] + filler * pad + "}").encode()
    return raw + b" " * (size - len(raw))


def post(app, content, headers=AUTH):
    with TestClient(app, raise_server_exceptions=False) as c:
        return c.post(PATH, content=content, headers=headers)


def too_large(r):
    return r.status_code == 422 and "16 KiB" in r.json()["error"]["message"]


@pytest.mark.parametrize(
    ("size", "rejected"), [(LIMIT - 1, False), (LIMIT, False), (LIMIT + 1, True)]
)
def test_the_boundary_is_exactly_16_kib(app, size, rejected):
    data = body(size)
    assert len(data) == size
    assert too_large(post(app, data)) is rejected


def test_multibyte_text_is_counted_in_bytes(app):
    text = "ক" * 6000  # 6,000 characters, 18,000 UTF-8 bytes
    data = json.dumps({"question": text, "language": "bn"}, ensure_ascii=False).encode()
    assert len(text) < LIMIT < len(data)
    assert too_large(post(app, data))


def test_chunked_bodies_are_counted_as_they_arrive(app):
    def chunks():
        for _ in range(20):
            yield b" " * 1024

    assert too_large(post(app, chunks()))


def test_a_misleading_content_length_does_not_bypass_the_limit(app):
    sent = []

    async def run():
        big = body(LIMIT + 4096)
        parts = [big[i : i + 4096] for i in range(0, len(big), 4096)]
        scope = {
            "type": "http", "asgi": {"version": "3.0"}, "http_version": "1.1", "method": "POST",
            "scheme": "http", "path": PATH, "raw_path": PATH.encode(), "query_string": b"",
            "root_path": "", "client": ("127.0.0.1", 5000), "server": ("testserver", 80),
            "headers": [(b"content-length", b"20"), (b"content-type", b"application/json"),
                        (b"authorization", b"Bearer ok"), (b"idempotency-key", b"limit-key-0002")],
        }  # fmt: skip
        queue = [
            {"type": "http.request", "body": p, "more_body": i < len(parts) - 1}
            for i, p in enumerate(parts)
        ]

        async def receive():
            return queue.pop(0) if queue else {"type": "http.disconnect"}

        async def send(message):
            sent.append(message)

        await app(scope, receive, send)

    asyncio.run(run())
    start = next(m for m in sent if m["type"] == "http.response.start")
    payload = json.loads(
        b"".join(m.get("body", b"") for m in sent if m["type"] == "http.response.body")
    )
    assert start["status"] == 422 and "16 KiB" in payload["error"]["message"]


def test_malformed_json_under_the_limit_is_a_validation_error_not_a_crash(app):
    r = post(app, b'{"question": "Why?", "language": ')
    assert r.status_code == 422 and not too_large(r)


@pytest.mark.parametrize("value", ["Bearer ok extra", "Bearer o\tk", "Bearer ok ", "Bearer "])
def test_bearer_tokens_with_whitespace_are_refused_before_verification(value):
    class Request:
        headers = {"authorization": value}

        class app:
            class state:
                @staticmethod
                def verifier(token):  # must never be reached
                    raise AssertionError(f"verifier called with {token!r}")

    with pytest.raises(ApiError) as e:
        current_principal(Request())
    assert e.value.status == 401
