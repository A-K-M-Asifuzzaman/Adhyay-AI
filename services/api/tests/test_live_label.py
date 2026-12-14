"""An answer from the local model is labelled live, like a hosted one; demo answers stay mock."""

from services.api.tutor import live_status


def test_local_and_hosted_answers_are_live():
    for provider in ("local", "openai"):
        assert live_status({"usage": {"provider": provider, "model": "m"}}) == "live"


def test_demo_and_unlabelled_answers_stay_mock():
    assert live_status({"usage": {"provider": "deterministic_demo"}}) == "mock"
    assert live_status({"usage": None}) == "mock"
    assert live_status(None) == "mock"
