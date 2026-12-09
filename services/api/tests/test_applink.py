# ruff: noqa: F811  (pytest fixtures imported from test_slice)
"""H-01 Adhyay Connect over AppLink. Payloads are the provider's documented examples
(https://dev.applink.com.bd/docs/sms, /docs/ussd, read 10 Dec 2026); outbound requests go to a
mock transport that checks them against the same documentation. These tests prove the contract
handling and the learning flow - NOT a live AppLink integration (no credentials exist yet)."""

import json

import httpx
import pytest
from fastapi.testclient import TestClient
from pydantic import SecretStr
from sqlalchemy import select
from sqlalchemy.orm import sessionmaker

from services.api.app import create_app
from services.api.applink.channel import (
    ChannelEventRow,
    SubscriberRow,
    ascii_screen,
    fit_sms,
    subscriber_id,
)
from services.api.applink.provider import AppLinkClient
from services.api.learning import KnowledgeEventRow
from services.api.settings import Settings

from services.api.tests.test_slice import URL, connection, edit, engine, headers, verifier  # noqa: F401

APP = "APP_000123"
TOKEN = "cb_" + "x" * 29
PHONE = "tel:8801959979376"


class Provider:
    """Stands in for https://api.applink.com.bd; every body is checked against the docs."""

    def __init__(self):
        self.calls: list[dict] = []
        self.reply = {"statusCode": "S1000", "statusDetail": "Success."}
        self.fail: Exception | None = None

    def __call__(self, request: httpx.Request) -> httpx.Response:
        body = json.loads(request.content)
        assert request.headers["content-type"].startswith("application/json")
        assert body["applicationId"] == APP and body["password"] == "secret-key"
        assert body["version"] == "1.0"
        if request.url.path == "/sms/send":
            assert isinstance(body["destinationAddresses"], list)  # always an array
            assert body["destinationAddresses"][0].startswith("tel:880")
            assert body["deliveryStatusRequest"] in ("0", "1")
        else:
            assert request.url.path == "/ussd/send"
            assert body["ussdOperation"] in ("mt-cont", "mt-fin") and body["encoding"] == "440"
            assert body["message"].isascii() and len(body["message"]) <= 160
        self.calls.append({"path": request.url.path, **body})
        if self.fail:
            raise self.fail
        n = len(self.calls)
        return httpx.Response(200, json={
            "version": "1.0", "requestId": f"REQ{n:06d}", "statusCode": self.reply["statusCode"],
            "statusDetail": self.reply["statusDetail"], "timeStamp": "20261210120000",
            "destinationResponses": [{"timeStamp": "20261210120000", "address": PHONE,
                                      "messageId": f"MSG{n:06d}", "statusCode": "S1000",
                                      "statusDetail": "Success"}]})  # fmt: skip

    def texts(self):
        return [c["message"] for c in self.calls]


@pytest.fixture
def provider():
    return Provider()


@pytest.fixture
def app_client(connection, provider):
    app = create_app(
        Settings(env="test", database_url=URL, demo_enabled=True, applink_application_id=APP,
                 applink_callback_token=TOKEN, applink_short_code="21213",
                 applink_sms_keyword="ADHYAY"),
        verifier,
    )  # fmt: skip
    app.state.applink.client = AppLinkClient(
        APP, SecretStr("secret-key"), "https://api.applink.com.bd",
        client=httpx.AsyncClient(transport=httpx.MockTransport(provider)),
    )  # fmt: skip
    original = app.state.sessions
    app.state.sessions = sessionmaker(bind=connection, join_transaction_mode="create_savepoint")
    from services.api.db import get_db

    def transactional_db():
        with app.state.sessions() as db, db.begin():
            yield db

    app.dependency_overrides[get_db] = transactional_db
    with TestClient(app, raise_server_exceptions=False) as c:
        yield c
        app.state.sessions = original  # shutdown disposes the real engine, not the connection


def mo(client, message, request_id, phone=PHONE):
    # The documented MO body, verbatim in shape (docs/sms "Receive").
    body = {"version": "1.0", "applicationId": APP, "sourceAddress": phone, "message": message,
            "requestId": request_id, "encoding": "0"}  # fmt: skip
    r = client.post(f"/applink/{TOKEN}/sms/receive", json=body)
    assert r.status_code == 200 and r.json() == {"statusCode": "S1000", "statusDetail": "Success"}
    return r


def events(connection, kind):
    with edit(connection) as db:
        return db.scalars(select(ChannelEventRow).where(ChannelEventRow.kind == kind)).all()


def test_callbacks_need_the_token_and_acknowledge_bad_payloads(app_client, provider):
    assert (
        app_client.post("/applink/wrong-token-wrong-token-wrong/sms/receive", json={}).status_code
        == 404
    )
    # Malformed or foreign payloads are acknowledged (contract) and discarded.
    assert (
        app_client.post(f"/applink/{TOKEN}/sms/receive", content=b"{nope").json()["statusCode"]
        == "S1000"
    )
    foreign = {"version": "1.0", "applicationId": "APP_999999", "sourceAddress": PHONE,
               "message": "HELP", "requestId": "1", "encoding": "0"}  # fmt: skip
    assert (
        app_client.post(f"/applink/{TOKEN}/sms/receive", json=foreign).json()["statusCode"]
        == "S1000"
    )
    assert provider.calls == []


def test_without_a_callback_token_the_routes_do_not_exist(connection):
    app = create_app(Settings(env="test", database_url=URL, demo_enabled=True), verifier)
    with TestClient(app) as c:
        assert c.post(f"/applink/{TOKEN}/sms/receive", json={}).status_code == 404


def test_sms_learning_loop_uses_the_real_bank_and_records_progress(
    app_client, provider, connection
):
    mo(app_client, "ADHYAY HELP", "R1")
    assert "QUIZ" in provider.texts()[-1]
    mo(app_client, "ADHYAY SUBJECT", "R2")
    assert "1 " in provider.texts()[-1]
    mo(app_client, "ADHYAY SUBJECT 1", "R3")
    mo(app_client, "ADHYAY QUIZ", "R4")
    question = provider.texts()[-1]
    assert "A)" in question and "Reply A-D" in question
    mo(app_client, "ADHYAY D", "R5")  # graded by the app's own grader
    feedback = provider.texts()[-1]
    assert feedback.startswith(("Correct!", "Not quite.")) and "Book p." in feedback
    uid = "phone:" + subscriber_id(PHONE)
    with edit(connection) as db:
        learned = db.scalars(
            select(KnowledgeEventRow).where(KnowledgeEventRow.owner_uid == uid)
        ).all()
    assert len(learned) == 1  # the answer reached the learner model
    mo(app_client, "ADHYAY SCORE", "R6")
    assert "of 1 right" in provider.texts()[-1]
    mo(app_client, "ADHYAY ASK 2/3 + 1/6", "R7")
    assert "5/6" in provider.texts()[-1]  # the safe solver, not a model
    # Every reply was accepted by the (mock) platform and recorded without its content.
    sent = events(connection, "sms_mt")
    assert len(sent) == 7 and all(e.outcome == "accepted" and e.provider_request_id for e in sent)


def test_duplicate_callbacks_are_processed_once(app_client, provider):
    mo(app_client, "ADHYAY HELP", "DUP-1")
    mo(app_client, "ADHYAY HELP", "DUP-1")
    assert len(provider.calls) == 1


def test_stop_is_honoured_and_start_comes_back(app_client, provider):
    mo(app_client, "STOP", "S1")
    assert "no more" in provider.texts()[-1]
    mo(app_client, "QUIZ", "S2")
    assert len(provider.calls) == 1  # silence after STOP
    mo(app_client, "START", "S3")
    assert "Welcome" in provider.texts()[-1]


def test_delivery_reports_update_the_sent_message_not_acceptance(app_client, provider, connection):
    mo(app_client, "HELP", "D1")
    sent = events(connection, "sms_mt")[-1]
    assert sent.outcome == "accepted" and sent.delivery_status is None  # accepted != delivered
    report = {"destinationAddress": PHONE, "timeStamp": "20261210120500",
              "requestId": sent.provider_request_id, "deliveryStatus": "DELIVRD"}  # fmt: skip
    r = app_client.post(f"/applink/{TOKEN}/sms/report", json=report)
    assert r.json()["statusCode"] == "S1000"
    assert events(connection, "sms_mt")[-1].delivery_status == "DELIVERED"
    unknown = report | {"requestId": "NOT-OURS"}
    assert (
        app_client.post(f"/applink/{TOKEN}/sms/report", json=unknown).json()["statusCode"]
        == "S1000"
    )


def test_provider_errors_are_recorded_and_never_retried(app_client, provider, connection):
    provider.reply = {"statusCode": "E1603", "statusDetail": "Temporary system error."}
    mo(app_client, "HELP", "F1")
    assert (
        len(provider.calls) == 1 and events(connection, "sms_mt")[-1].outcome == "transient_error"
    )
    provider.reply = {"statusCode": "E1343", "statusDetail": "MSISDN is not white listed."}
    mo(app_client, "HELP", "F2")
    assert events(connection, "sms_mt")[-1].outcome == "rejected"
    provider.fail = httpx.ReadTimeout("slow")
    mo(app_client, "HELP", "F3")
    assert len(provider.calls) == 3 and events(connection, "sms_mt")[-1].outcome == "unknown"


def test_without_sending_enabled_replies_are_recorded_as_not_sent(app_client, provider, connection):
    app_client.app.state.applink.client = None
    mo(app_client, "HELP", "N1")
    assert provider.calls == [] and events(connection, "sms_mt")[-1].outcome == "not_sent"


def test_linking_needs_a_code_from_the_signed_in_account(app_client, provider):
    status = app_client.get("/v1/connect/status", headers=headers()).json()["data"]
    assert status["receiving_configured"] and status["phones"] == []
    code = app_client.post("/v1/connect/link-code", headers=headers()).json()["data"]["code"]
    mo(app_client, "ADHYAY LINK 000000" if code != "000000" else "ADHYAY LINK 111111", "L0")
    assert "not valid" in provider.texts()[-1]
    mo(app_client, f"ADHYAY LINK {code}", "L1")
    assert "linked" in provider.texts()[-1]
    mine = app_client.get("/v1/connect/status", headers=headers()).json()["data"]["phones"]
    assert mine == [
        {"phone": "…376", "linked_at": mine[0]["linked_at"], "opted_in": True, "daily_quiz": False}
    ]
    assert app_client.get("/v1/connect/status", headers=headers("b")).json()["data"]["phones"] == []
    assert app_client.get("/v1/connect/history", headers=headers("b")).json()["data"]["items"] == []
    history = app_client.get("/v1/connect/history", headers=headers()).json()["data"]["items"]
    assert any(e["command"] == "LINK" for e in history)
    mo(app_client, f"ADHYAY LINK {code}", "L2")  # a used code never links again
    assert "not valid" in provider.texts()[-1]
    prefs = app_client.patch(
        "/v1/connect/preferences", json={"daily_quiz": True}, headers=headers()
    )
    assert prefs.json()["data"]["phones"][0]["daily_quiz"] is True
    assert (
        app_client.patch(
            "/v1/connect/preferences", json={"daily_quiz": True}, headers=headers("b")
        ).status_code
        == 404
    )
    out = app_client.patch("/v1/connect/preferences", json={"opted_in": False}, headers=headers())
    assert out.json()["data"]["phones"][0]["opted_in"] is False


def ussd(client, op, message, request_id, session="1330929317043"):
    # The documented USSD receive body (docs/ussd).
    body = {"version": "1.0", "applicationId": APP, "message": message, "requestId": request_id,
            "sessionId": session, "ussdOperation": op, "sourceAddress": PHONE,
            "vlrAddress": PHONE, "encoding": "440"}  # fmt: skip
    r = client.post(f"/applink/{TOKEN}/ussd/receive", json=body)
    assert r.json() == {"statusCode": "S1000", "statusDetail": "Success"}


def test_ussd_menu_quiz_and_exit(app_client, provider):
    ussd(app_client, "mo-init", "*213#", "U1")
    first = provider.calls[-1]
    assert first["ussdOperation"] == "mt-cont" and first["sessionId"] == "1330929317043"
    assert "1 Daily quiz" in first["message"]
    ussd(app_client, "mo-cont", "1", "U2")  # no subject yet: choose one first
    assert "Choose subject" in provider.calls[-1]["message"]
    ussd(app_client, "mo-cont", "1", "U3")
    question = provider.calls[-1]["message"]
    assert provider.calls[-1]["ussdOperation"] == "mt-cont" and "\n1 " in question
    ussd(app_client, "mo-cont", "2", "U4")
    assert provider.calls[-1]["message"].startswith(("Correct!", "Not quite."))
    ussd(app_client, "mo-cont", "0", "U5")
    assert provider.calls[-1]["ussdOperation"] == "mt-fin"
    ussd(app_client, "mo-cont", "0", "U5")  # redelivered keypress: nothing more is sent
    assert len(provider.calls) == 5


def test_encoding_limits():
    text, parts = fit_sms("ক" * 500)
    assert len(text) <= 201 and parts == 3  # Bangla is UCS-2: 67 per part
    text, parts = fit_sms("a" * 1000)
    assert len(text) <= 459 and parts == 3
    assert fit_sms("Hello")[1] == 1
    assert ascii_screen("বিজ্ঞান Science").strip() == "Science"


def test_only_telecom_safe_books_are_used(app_client, provider, connection):
    from services.api.sources import RevisionRow

    with edit(connection) as db:
        for r in db.scalars(select(RevisionRow)):
            # e.g. an NCTB book without an applink grant
            r.source_kind, r.origin_url = "official_pdf", "https://nctb.gov.bd/example"
    mo(app_client, "SUBJECT", "B1")
    assert "Only Class 6" in provider.texts()[-1]  # nothing offered
    with edit(connection) as db:
        assert db.scalar(select(SubscriberRow)) is not None


def test_a_processing_failure_gets_one_apology_not_silence(app_client, provider, monkeypatch):
    from services.api.applink import channel

    async def broken(*_):
        raise RuntimeError("boom")

    monkeypatch.setattr(channel, "handle_sms", broken)
    mo(app_client, "QUIZ", "ERR1")
    assert provider.texts() == [channel.SORRY]


def test_subscription_notices_mirror_registration_and_never_keep_the_password(
    app_client, provider, connection
):
    app_client.app.state.applink.password = "secret-key"
    base = {"timeStamp": "20261210120000", "version": "1.0", "applicationId": APP,
            "password": "secret-key", "subscriberId": PHONE, "frequency": "monthly"}  # fmt: skip
    url = f"/applink/{TOKEN}/subscription/notify"
    assert (
        app_client.post(url, json=base | {"status": "UNREGISTERED"}).json()["statusCode"] == "S1000"
    )
    with edit(connection) as db:
        assert db.get(SubscriberRow, subscriber_id(PHONE)).opted_in is False
    forged = base | {"status": "REGISTERED", "password": "guess", "timeStamp": "20261210120100"}
    app_client.post(url, json=forged)  # wrong key: acknowledged, ignored
    with edit(connection) as db:
        assert db.get(SubscriberRow, subscriber_id(PHONE)).opted_in is False
    app_client.post(url, json=base | {"status": "REGISTERED", "timeStamp": "20261210120200"})
    with edit(connection) as db:
        assert db.get(SubscriberRow, subscriber_id(PHONE)).opted_in is True
