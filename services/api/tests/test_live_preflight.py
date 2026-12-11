"""Phase E-02: the operator's live-mode preflight. Offline; never prints a key or an amount."""

from services.api import live_preflight

from live_helpers import LIVE_FIELDS
from test_slice import URL, engine  # noqa: F401  (migrated, seeded database)

SECRET = "test-secret-never-printed-0123456789"


def env(**changes):
    values = {"ADHYAY_ENV": "test", "ADHYAY_DATABASE_URL": URL, "ADHYAY_DEMO_ENABLED": "true",
              "ADHYAY_TUTOR": "openai", "ADHYAY_RETRIEVAL": "hybrid", "ADHYAY_CLAIM_VERIFIER": "hybrid",
              "ADHYAY_OPENAI_API_KEY": SECRET, "ADHYAY_OPENAI_MONTHLY_CAP_USD": "5",
              **{f"ADHYAY_{k.upper()}": str(v) for k, v in LIVE_FIELDS.items()}}  # fmt: skip
    values.update({k: v for k, v in changes.items() if v is not None})
    return {k: v for k, v in values.items() if changes.get(k, "") is not None}


def run(capsys, monkeypatch, **changes):
    live_preflight.CHECKS.clear()
    for k in list(__import__("os").environ):
        if k.startswith("ADHYAY_"):
            monkeypatch.delenv(k)
    for k, v in env(**changes).items():
        monkeypatch.setenv(k, v)
    code = live_preflight.main()
    out = capsys.readouterr().out
    assert SECRET not in out and "$" not in out
    return code, out


def test_a_complete_configuration_passes_on_a_migrated_database(engine, capsys, monkeypatch):  # noqa: F811
    code, out = run(capsys, monkeypatch)
    assert code == 0 and "LIVE PREFLIGHT PASSED" in out, out


def test_extractive_mode_is_the_default_and_never_passes_as_live(engine, capsys, monkeypatch):  # noqa: F811
    code, out = run(capsys, monkeypatch, ADHYAY_TUTOR=None, ADHYAY_CLAIM_VERIFIER=None,
                    ADHYAY_RETRIEVAL=None, ADHYAY_OPENAI_API_KEY=None)  # fmt: skip
    assert code == 1 and "extractive-only" in out


def test_missing_activation_fails_without_echoing_the_key(engine, capsys, monkeypatch):  # noqa: F811
    code, out = run(capsys, monkeypatch, ADHYAY_LIVE_ACTIVATION="off")
    assert code == 1 and "LIVE_ACTIVATION" in out


def test_an_unreachable_database_fails(capsys, monkeypatch):
    code, out = run(capsys, monkeypatch,
                    ADHYAY_DATABASE_URL="postgresql+psycopg://127.0.0.1:1/none")  # fmt: skip
    assert code == 1 and "FAIL  database checks" in out
