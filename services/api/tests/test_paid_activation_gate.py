# ruff: noqa: F811  (pytest fixtures imported from test_slice and test_runtime_budget)
"""RC3: one fail-closed activation gate in front of every paid AI path.

Generation, semantic claim verification and embeddings each need the full live gate
(`Settings.live_limits`: activation, an independent review reference, every spending limit and
a key from the environment). Every provider here is a local mock; nothing leaves the machine.
"""

import httpx
import pytest

from services.api.ai_ledger import LedgerBudget
from services.api.semantic_verifier import OpenAIClaimVerifier
from services.api.settings import Settings

from test_runtime_budget import LIVE, MODEL, body, go_live, grounded, limits, rows, sessions  # noqa: F401
from test_slice import URL, create_session, engine, events, headers  # noqa: F401
from test_slice import client as slice_client  # noqa: F401
from test_slice import connection  # noqa: F401

FREE = dict(env="test", database_url=URL, demo_enabled=True)
# Each paid path on its own, with everything else it could ask for already granted.
PATHS = {
    "generation": dict(tutor="openai", retrieval="hybrid"),
    "verification": dict(claim_verifier="hybrid"),
    "embeddings": dict(embedder="openai", retrieval="hybrid"),
}
GRANTED = {k: v for k, v in LIVE.items() if k not in ("tutor", "retrieval", "claim_verifier")}


def test_tutor_disabled_does_not_permit_an_independently_configured_paid_verifier():
    with pytest.raises(ValueError, match="ADHYAY_TUTOR=openai"):
        Settings(**(GRANTED | PATHS["verification"]))


@pytest.mark.parametrize("tutor", ["demo", "openai"])
def test_paid_embeddings_are_never_permitted_in_the_app(tutor):
    with pytest.raises(ValueError):
        Settings(**(GRANTED | PATHS["embeddings"] | dict(tutor=tutor)))


@pytest.mark.parametrize("path", PATHS)
@pytest.mark.parametrize("missing", [
    dict(live_activation="off"),  # no activation
    dict(independent_review_ref=None), dict(independent_review_ref="  "),  # no review reference
    dict(openai_api_key=None), dict(openai_api_key=""),  # no credential
    dict(openai_monthly_cap_usd=None), dict(openai_total_cap_usd=None),  # no spending authority
    dict(openai_session_cap_usd=None), dict(ai_answers_per_learner_per_day=None),
    dict(ai_concurrent_answers=None), dict(openai_max_input_tokens=None),
])  # fmt: skip
def test_every_paid_path_fails_closed_without_its_activation(path, missing):
    with pytest.raises(ValueError):
        Settings(**(GRANTED | PATHS[path] | missing))


def test_paid_generation_with_verification_needs_and_accepts_the_full_gate():
    s = Settings(**LIVE)
    assert s.tutor == "openai" and s.claim_verifier == "hybrid" and s.live_limits()


def test_a_key_without_a_paid_feature_is_refused():
    with pytest.raises(ValueError, match="no OpenAI feature"):
        Settings(**(FREE | dict(openai_api_key="k")))


def test_an_unauthorised_source_is_never_sent_to_the_verifier_or_the_generator(
    slice_client, sessions, monkeypatch
):
    from services.api import tutor

    seen = go_live(slice_client, sessions, lambda r: httpx.Response(200, json=body(grounded(r))))

    async def verifier_call(request):
        seen.append(request)
        return httpx.Response(500)

    slice_client.app.state.claim_verifier = OpenAIClaimVerifier(
        "sk-test",
        MODEL,
        LedgerBudget(),
        httpx.AsyncClient(transport=httpx.MockTransport(verifier_call)),
    )
    monkeypatch.setattr(tutor, "may_send_to_ai", lambda r, processor, fresh=False: False)
    sid = create_session(slice_client, key="session-rc3-0001").json()["data"]["id"]
    r = slice_client.post(f"/v1/tutor/sessions/{sid}/turns", json={"question": "What does evaporation do?",
                          "language": "en"}, headers=headers("a", "turn-rc3-forbid01"))  # fmt: skip
    assert r.status_code == 403 and not seen and not rows(sessions)


def test_the_extractive_demo_answers_without_any_external_call(slice_client, monkeypatch):
    def refuse(*_, **__):
        raise AssertionError("no request may leave the machine")

    # The real network transports (the test client uses its own in-process transport).
    monkeypatch.setattr(httpx.HTTPTransport, "handle_request", refuse)
    monkeypatch.setattr(httpx.AsyncHTTPTransport, "handle_async_request", refuse)
    assert slice_client.app.state.ai_ledger is None
    sid = create_session(slice_client, key="session-rc3-0002").json()["data"]["id"]
    r = slice_client.post(f"/v1/tutor/sessions/{sid}/turns", json={"question": "What does evaporation do?",
                          "language": "en"}, headers=headers("a", "turn-rc3-extract1"))  # fmt: skip
    assert r.status_code == 202, r.text
    answer = events(slice_client, r.json()["data"]["events_path"])[-1]["data"]
    assert answer["answer_status"] == "grounded" and answer["citations"]
    assert answer["usage"]["provider"] != "openai"


# --- owner-run tools ------------------------------------------------------------------------


def test_the_nctb_evaluation_tool_has_no_paid_mode():
    from services.ingestion import evaluate

    for flag in (["--tutor", "openai"], ["--embedder", "openai"], ["--cap-usd", "1"]):
        with pytest.raises(SystemExit):
            evaluate.main(["--data", "unused", *flag])


def test_paid_indexing_needs_the_owners_approved_ceiling(tmp_path, monkeypatch):
    from services.ingestion import index, phase_a

    monkeypatch.delenv("ADHYAY_INDEX_APPROVED_CAP_USD", raising=False)
    monkeypatch.setattr(phase_a, "load_key", lambda *_: pytest.fail("the key must not be read"))
    with pytest.raises(SystemExit, match="ADHYAY_INDEX_APPROVED_CAP_USD"):
        index.main(["--chunks", str(tmp_path), "--qdrant-path", str(tmp_path), "--embedder", "openai",
                    "--ledger-url", URL, "--cap-usd", "1", "--database-url", URL])  # fmt: skip
