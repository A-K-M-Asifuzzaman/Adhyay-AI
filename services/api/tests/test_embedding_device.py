"""Where the question embedder runs: CPU by default, the Apple GPU only when asked for."""

import sys
from types import SimpleNamespace

import pytest
from pydantic import ValidationError

from services.api.multilingual_index import GPU, on_gpu, resolve_device
from services.api.settings import Settings

ENV = {"ADHYAY_DATABASE_URL": "postgresql+psycopg:///x"}


def mps(monkeypatch, available):
    backends = SimpleNamespace(mps=SimpleNamespace(is_available=lambda: available))
    monkeypatch.setitem(sys.modules, "torch", SimpleNamespace(backends=backends))


def test_the_environment_variable_selects_the_device_and_cpu_is_the_default():
    assert Settings.from_env(ENV).local_embedding_device == "cpu"
    for value in ("cpu", "mps", "auto"):
        env = ENV | {"ADHYAY_LOCAL_EMBEDDING_DEVICE": value}
        assert Settings.from_env(env).local_embedding_device == value
    with pytest.raises(ValidationError):
        Settings.from_env(ENV | {"ADHYAY_LOCAL_EMBEDDING_DEVICE": "cuda"})


def test_cpu_needs_no_torch_and_no_lock(monkeypatch):
    monkeypatch.setitem(sys.modules, "torch", None)  # importing it would fail
    assert resolve_device("cpu") == "cpu"
    assert on_gpu("cpu") is not GPU and on_gpu("mps") is GPU


def test_the_gpu_is_used_only_where_there_is_one(monkeypatch):
    mps(monkeypatch, True)
    assert resolve_device("auto") == resolve_device("mps") == "mps"
    mps(monkeypatch, False)
    assert resolve_device("auto") == "cpu"
    with pytest.raises(ValueError, match="ADHYAY_LOCAL_EMBEDDING_DEVICE=cpu"):
        resolve_device("mps")
    with pytest.raises(ValueError, match="Unknown device"):
        resolve_device("cuda")


@pytest.mark.parametrize("requested,expected", [("cpu", "cpu"), ("mps", "mps"), ("auto", "mps")])
def test_the_app_loads_the_embedder_on_the_configured_device(
    monkeypatch, tmp_path, requested, expected
):
    from fastapi import FastAPI

    from services.api.app import configure_ai

    mps(monkeypatch, True)
    snapshot = tmp_path / ("a" * 40)
    snapshot.mkdir()
    (snapshot / "model.safetensors").touch()  # never loaded: only start-up wiring is tested
    app = FastAPI()
    app.state.sessions = None
    settings = Settings(
        env="test", database_url="postgresql+psycopg:///x", retrieval="multilingual",
        local_embedding_snapshot=str(snapshot), local_embedding_device=requested,
    )  # fmt: skip
    configure_ai(app, settings)
    assert app.state.retriever.index.embedder.device == expected
