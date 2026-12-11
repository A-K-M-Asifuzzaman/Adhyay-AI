"""The callback-only edge: only the AppLink callback paths reach the API, and every request it
rejects is logged without the callback token, so a provider calling a wrong path or method is
visible instead of indistinguishable from no call at all."""

import logging

import pytest
from fastapi.testclient import TestClient

TOKEN = "t" * 43


@pytest.fixture
def edge(monkeypatch):
    monkeypatch.setenv("ADHYAY_ENV", "test")
    monkeypatch.setenv("ADHYAY_DATABASE_URL", "postgresql+psycopg:///adhyay_h01b_test")
    import scripts.applink_edge as edge

    return edge


def test_only_callback_posts_pass_and_rejections_are_logged_without_the_token(edge, caplog):
    client = TestClient(edge.app, raise_server_exceptions=False)
    with caplog.at_level(logging.WARNING, logger="adhyay.edge"):
        assert client.get(f"/applink/{TOKEN}/subscription/notify").status_code == 404
        assert client.post(f"/applink/{TOKEN}/subscription/notification").status_code == 404
        assert client.post("/v1/me").status_code == 404
    lines = [r.getMessage() for r in caplog.records if r.name == "adhyay.edge"]
    assert len(lines) == 3 and all("edge_rejected" in line for line in lines)
    assert '"method": "GET"' in lines[0] and "/applink/<token>/subscription/notify" in lines[0]
    assert "/applink/<token>/subscription/notification" in lines[1]
    assert not any(TOKEN in line for line in lines)


def test_redaction_keeps_short_segments_and_hides_long_ones(edge):
    assert edge.shown(f"/applink/{TOKEN}/sms/receive") == "/applink/<token>/sms/receive"
    assert edge.shown("/x" * 200).startswith("/x/x") and len(edge.shown("/x" * 200)) == 200
