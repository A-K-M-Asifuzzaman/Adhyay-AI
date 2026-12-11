"""Run the authenticated performance fixture with a canonical demo question order."""

import os
from types import SimpleNamespace
from urllib.parse import parse_qs, urlsplit

import uvicorn

from services.api import practice
from services.api.app import create_app


class OrderedDemoSampler:
    def sample(self, bank, count):
        ids = tuple(question.id for question in bank)
        expected = (
            "demo-q-condensation-result",
            "demo-q-evaporation-result",
            "demo-q-name-condensation",
            "demo-q-name-evaporation",
            "demo-q-surface",
            "demo-q-tray",
        )
        if ids != expected or count != len(expected):
            raise ValueError("The benchmark requires the complete six-question demo fixture")
        return bank


if __name__ == "__main__":
    database = urlsplit(os.environ["ADHYAY_DATABASE_URL"])
    socket = parse_qs(database.query).get("host", [""])[0]
    if (
        database.netloc
        or database.path != "/adhyay_ui06r2_matched"
        or not socket.startswith("/private/tmp/adhyay-ui06r2.")
        or os.environ.get("ADHYAY_AUTH_MODE") != "firebase_emulator"
        or os.environ.get("FIREBASE_AUTH_EMULATOR_HOST") != "127.0.0.1:9099"
        or os.environ.get("ADHYAY_DEMO_ENABLED") != "true"
        or os.environ.get("ADHYAY_TUTOR") != "demo"
        or os.environ.get("ADHYAY_RETRIEVAL") != "demo"
        or os.environ.get("ADHYAY_EMBEDDER") != "hash"
    ):
        raise ValueError("The benchmark requires audit-only loopback services")
    practice.random = SimpleNamespace(SystemRandom=OrderedDemoSampler)
    uvicorn.run(create_app(), host="127.0.0.1", port=8019)
