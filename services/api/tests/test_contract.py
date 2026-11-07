import copy
import hashlib
import json

import pytest
from fastapi.testclient import TestClient
from jsonschema import Draft202012Validator
from openapi_spec_validator import validate
from pydantic import ValidationError

from contracts.build import OPERATIONS, ROOT, document
from contracts.seed import CITATION, OUT, REQUESTS, SCOPE, TEXT
from services.api.mock import create_app
from services.api.schemas import Answer, Citation, ErrorResponse, StreamFixture, Submission


@pytest.fixture
def client():
    with TestClient(create_app()) as value:
        yield value


def headers(user="a", key="test-key-0001", **extra):
    return {"Authorization": f"Bearer mock-student-{user}", "Idempotency-Key": key, **extra}


def create(client, name, path, user="a", key="test-key-0001", body=None, **extra):
    response = client.post(path, json=body or REQUESTS[name], headers=headers(user, key, **extra))
    assert response.status_code in {200, 201, 202}, response.text
    assert response.json()["status"] == "mock"
    return response


def session(client, user="a"):
    return create(client, "createSession", "/v1/tutor/sessions", user).json()["data"]["id"]


def turn(client, scenario="grounded"):
    sid = session(client)
    return create(
        client, "createTurn", f"/v1/tutor/sessions/{sid}/turns", **{"X-Mock-Scenario": scenario}
    ).json()["data"]


def assessment_attempt(client):
    assessment = create(client, "createAssessment", "/v1/assessments").json()["data"]
    assert "correct_option_id" not in json.dumps(assessment)
    attempt = create(
        client, "createAttempt", "/v1/attempts", body={"assessment_id": assessment["id"]}
    ).json()["data"]
    return attempt["id"]


def test_openapi_is_valid_and_matches_committed_snapshot():
    actual = document()
    validate(actual)
    assert json.loads((ROOT / "contracts/openapi.yaml").read_text()) == actual
    assert actual["x-contract-status"] == "proposed-awaiting-authoritative-inputs"
    assert len({op.name for op in OPERATIONS}) == len(OPERATIONS)


@pytest.mark.parametrize("op", OPERATIONS, ids=lambda op: op.name)
def test_examples_validate_against_wire_models_and_openapi(op):
    doc = document()
    item = doc["paths"][op.path][op.method]
    if op.body:
        body = json.loads((OUT / f"request-{op.name}.json").read_text())
        op.body.model_validate(body)
        ref = item["requestBody"]["content"]["application/json"]["schema"]["$ref"]
        Draft202012Validator({**doc, "$ref": ref}).validate(body)
    value = json.loads((OUT / f"{op.fixture}.json").read_text())
    op.response.model_validate(value)
    assert value["status"] == "mock"
    if op.name != "readTurnEvents":
        ref = item["responses"][str(op.code)]["content"]["application/json"]["schema"]["$ref"]
        Draft202012Validator({**doc, "$ref": ref}).validate(value)


@pytest.mark.parametrize("scenario", ["grounded", "abstain", "error"])
def test_stream_fixture_is_typed_and_has_exactly_one_terminal(scenario):
    fixture = StreamFixture.model_validate_json((OUT / f"stream-{scenario}.json").read_text())
    events = fixture.events
    assert [e.sequence for e in events] == list(range(1, len(events) + 1))
    assert events[0].event == "start"
    assert sum(e.event in {"complete", "error"} for e in events) == 1
    assert events[-1].event in {"complete", "error"}
    doc = document()
    event_schema = doc["paths"]["/v1/tutor/turns/{turn_id}/events"]["get"]["x-event-schema"]
    for event in events:
        Draft202012Validator({**doc, **event_schema}).validate(event.model_dump(mode="json"))


def test_synthetic_provenance_is_exact_and_never_claims_pdf():
    page = json.loads((OUT / "page.json").read_text())["data"]
    assert page["original_text"] == (OUT / "synthetic-source.txt").read_text() == TEXT
    assert (
        hashlib.sha256(TEXT.encode()).hexdigest()
        == page["text_sha256"]
        == CITATION["page_text_sha256"]
    )
    assert TEXT[CITATION["span_start"] : CITATION["span_end"]] == CITATION["quote"]
    assert page["pdf_page_index"] is None and page["origin_url"] is None
    assert page["provenance_status"] == CITATION["verification_status"] == "mock"


def test_error_examples():
    for path in OUT.glob("error-*.json"):
        assert ErrorResponse.model_validate_json(path.read_text()).status == "mock"


@pytest.mark.parametrize(
    "token", [None, "Bearer live-secret-never-echo", "mock-student-a", "Bearer mock-student-z"]
)
def test_auth_rejects_unknown_credentials_without_echo(client, token):
    response = client.get("/v1/me", headers={"Authorization": token} if token else {})
    assert response.status_code == 401
    assert "live-secret-never-echo" not in response.text
    assert response.headers["www-authenticate"] == "Bearer"
    ErrorResponse.model_validate(response.json())


def test_profile_cannot_set_uid_or_role(client):
    response = client.patch("/v1/me", json={"uid": "victim", "role": "admin"}, headers=headers())
    assert response.status_code == 422
    response = client.patch("/v1/me", json={"language": "en"}, headers=headers())
    assert response.json()["data"]["language"] == "en"
    assert client.get("/v1/me", headers=headers("b")).json()["data"]["language"] == "bn"


def test_catalog_scope_and_pagination(client):
    first = client.get("/v1/catalog/grades?limit=2", headers=headers()).json()["data"]
    second = client.get(
        f"/v1/catalog/grades?limit=2&cursor={first['next_cursor']}", headers=headers()
    ).json()["data"]
    assert [x["grade"] for x in first["items"] + second["items"]] == [6, 7, 8, 9]
    for query in ["limit=0", "limit=101", "cursor=invalid", "cursor=-1"]:
        assert client.get(f"/v1/catalog/grades?{query}", headers=headers()).status_code == 422
    assert client.get("/v1/catalog/books", headers=headers()).status_code == 422
    assert (
        client.get(
            "/v1/catalog/books?grade=6&medium=bangla&edition_id=other", headers=headers()
        ).json()["data"]["items"]
        == []
    )
    assert client.get("/v1/catalog/books/unknown/chapters", headers=headers()).status_code == 404


def test_idempotency_replay_and_conflict(client):
    one = create(client, "createSession", "/v1/tutor/sessions")
    two = create(client, "createSession", "/v1/tutor/sessions")
    assert one.json() == two.json()
    assert one.headers["x-request-id"] == two.headers["x-request-id"]
    changed = {**REQUESTS["createSession"], "mode": "hint"}
    assert client.post("/v1/tutor/sessions", json=changed, headers=headers()).status_code == 409
    assert (
        client.post(
            "/v1/tutor/sessions", json=changed, headers={"Authorization": "Bearer mock-student-a"}
        ).status_code
        == 422
    )
    other = create(client, "createSession", "/v1/tutor/sessions", "b")
    assert other.json()["data"]["id"] != one.json()["data"]["id"]


@pytest.mark.parametrize("scenario", ["grounded", "abstain", "error"])
def test_sse_replay_terminal_and_cross_user_isolation(client, scenario):
    data = turn(client, scenario)
    path = data["events_path"]
    response = client.get(path, headers=headers())
    assert response.status_code == 200
    assert response.headers["content-type"].startswith("text/event-stream")
    events = [
        json.loads(line[6:]) for line in response.text.splitlines() if line.startswith("data: ")
    ]
    assert events[0]["sequence"] == 1
    assert events[-1]["event"] == ("error" if scenario == "error" else "complete")
    assert client.get(path, headers=headers("b")).status_code == 404
    resumed = client.get(path, headers=headers(**{"Last-Event-ID": "1"}))
    assert "id: 1\n" not in resumed.text
    assert (
        client.get(path, headers=headers(**{"Last-Event-ID": str(events[-1]["sequence"])})).text
        == ""
    )
    assert client.get(path, headers=headers(**{"Last-Event-ID": "999"})).status_code == 409
    assert client.get(path, headers=headers(**{"Last-Event-ID": "-1"})).status_code == 422
    if scenario == "grounded":
        aid = next(e["data"]["assessment_id"] for e in events if e["event"] == "quiz_prompt")
        assert client.get(f"/v1/assessments/{aid}", headers=headers()).status_code == 200


def test_other_user_cannot_submit_turn(client):
    sid = session(client)
    response = client.post(
        f"/v1/tutor/sessions/{sid}/turns", json=REQUESTS["createTurn"], headers=headers("b")
    )
    assert response.status_code == 404


@pytest.mark.parametrize("option,score", [("blue", 1), ("red", 0)])
def test_formative_mock_scoring_is_persisted_once_and_scoped(client, option, score):
    aid = assessment_attempt(client)
    path = f"/v1/attempts/{aid}/submit"
    assert client.get(f"/v1/attempts/{aid}/result", headers=headers()).status_code == 409
    body = {"answers": [{"question_id": "mock-question", "option_id": option}]}
    result = create(client, "submitAttempt", path, body=body)
    assert result.json()["data"]["correct_count"] == score
    assert create(client, "submitAttempt", path, body=body).json() == result.json()
    assert client.post(path, json=body, headers=headers(key="another-key")).status_code == 409
    assert client.get(f"/v1/attempts/{aid}/result", headers=headers("b")).status_code == 404
    mastery = client.get("/v1/learning/mastery", headers=headers()).json()["data"]["items"][0]
    assert mastery["evidence_status"] == "mock"
    assert mastery["observed_attempts"] == 1 and mastery["estimate"] == (1 + score) / 3
    assert mastery["evidence_attempt_ids"] == [aid]
    other = client.get("/v1/learning/mastery", headers=headers("b")).json()["data"]["items"][0]
    assert other["estimate"] is None and other["evidence_status"] == "no_evidence"


def test_bad_option_does_not_score(client):
    aid = assessment_attempt(client)
    body = {"answers": [{"question_id": "mock-question", "option_id": "unknown"}]}
    assert (
        client.post(f"/v1/attempts/{aid}/submit", json=body, headers=headers()).status_code == 422
    )
    assert (
        client.get(f"/v1/attempts/{aid}", headers=headers()).json()["data"]["state"]
        == "in_progress"
    )


def test_upload_is_disabled_and_consent_size_are_validated(client):
    assert (
        client.post("/v1/uploads", json=REQUESTS["requestUpload"], headers=headers()).status_code
        == 503
    )
    for changes in [{"consent": False}, {"size_bytes": 5242881}, {"content_type": "text/html"}]:
        assert (
            client.post(
                "/v1/uploads", json={**REQUESTS["requestUpload"], **changes}, headers=headers()
            ).status_code
            == 422
        )


def test_large_or_malformed_payloads_are_rejected(client):
    for content in ["{", json.dumps({"question": "x" * 20000})]:
        assert (
            client.post("/v1/tutor/sessions", content=content, headers=headers()).status_code == 422
        )


def test_semantic_schema_guards():
    bad = copy.deepcopy(CITATION)
    bad["span_end"] = bad["span_start"]
    with pytest.raises(ValidationError):
        Citation.model_validate(bad)
    with pytest.raises(ValidationError):
        Answer(
            answer_status="grounded", text="unsupported", claims=[], citations=[], limitations=[]
        )
    with pytest.raises(ValidationError):
        Submission(answers=[{"question_id": "q", "option_id": "a"}] * 2)


def test_unknown_scope_does_not_produce_fake_curriculum(client):
    body = {**REQUESTS["createSession"], "scope": {**SCOPE, "book_id": "invented-nctb-book"}}
    assert client.post("/v1/tutor/sessions", json=body, headers=headers()).status_code == 404


def test_contract_documents_cite_only_existing_artifacts():
    """F08: the integration contract once cited a nonexistent contracts/openapi.json."""
    import re

    for doc in ("contracts/INTEGRATION-CONTRACT.md", "contracts/README.md"):
        text = (ROOT / doc).read_text()
        for cited in re.findall(r"`(contracts/[\w./-]+)`", text):
            assert (ROOT / cited).exists(), f"{doc} cites missing {cited}"


def test_er_diagram_document_matches_the_models():
    from contracts.er_diagram import diagram

    text = (ROOT / "docs/data-model.md").read_text()
    assert "```mermaid\n" + diagram() + "\n```" in text
