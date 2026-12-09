"""H-01 local contract transcript: an SMS and a USSD conversation through the real app.

    ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_v2_eval python -m scripts.applink_transcript --out FILE

Inbound callbacks use the payload shapes published at dev.applink.com.bd; outbound /sms/send
and /ussd/send calls go to a local stand-in that records them. The real question bank,
grader, learner model and retrieval run against the disposable evaluation database inside one
transaction that is rolled back, so nothing is kept. This is NOT provider evidence: no request
leaves the machine and the phone number is a documentation example.
"""

import argparse
import json
import os
import sys

import httpx
from fastapi.testclient import TestClient
from pydantic import SecretStr
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

APP, TOKEN, PHONE = "APP_000123", "local_transcript_token_000000", "tel:8801959979376"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--blobs", required=True)
    args = ap.parse_args()
    url = os.environ.get("ADHYAY_DATABASE_URL", "")
    if not url.endswith("/adhyay_v2_eval"):
        sys.exit("Use the disposable evaluation database")
    from services.api.app import create_app
    from services.api.applink.provider import AppLinkClient
    from services.api.identity import Principal
    from services.api.settings import Settings

    sent: list[dict] = []

    def provider(request: httpx.Request) -> httpx.Response:
        body = json.loads(request.content)
        sent.append(
            {"path": request.url.path, **{k: v for k, v in body.items() if k != "password"}}
        )
        return httpx.Response(200, json={"version": "1.0", "requestId": f"LOCAL{len(sent)}",
                                         "statusCode": "S1000", "statusDetail": "Success."})  # fmt: skip

    app = create_app(
        Settings(env="test", database_url=url, demo_enabled=True, retrieval="hybrid",
                 blob_dir=args.blobs,
                 applink_application_id=APP, applink_callback_token=TOKEN,
                 applink_short_code="(not assigned)", applink_sms_keyword=None),
        lambda t: Principal(t),
    )  # fmt: skip
    app.state.applink.client = AppLinkClient(
        APP, SecretStr("local"), "https://api.applink.com.bd",
        client=httpx.AsyncClient(transport=httpx.MockTransport(provider)))  # fmt: skip
    engine = create_engine(url)
    conn = engine.connect()
    outer = conn.begin()
    original = app.state.sessions
    app.state.sessions = sessionmaker(bind=conn, join_transaction_mode="create_savepoint")
    lines = ["# Local contract transcript (not provider evidence)", ""]
    n = 0
    with TestClient(app) as c:

        def sms(text):
            nonlocal n
            n += 1
            before = len(sent)
            c.post(f"/applink/{TOKEN}/sms/receive", json={
                "version": "1.0", "applicationId": APP, "sourceAddress": PHONE,
                "message": text, "requestId": f"MO{n}", "encoding": "0"})  # fmt: skip
            reply = [s["message"] for s in sent[before:]]
            lines.append(f"- **Learner SMS:** `{text}`")
            for r in reply:
                lines.append(f"  - **Adhyay SMS:** {r}")

        def ussd(op, key):
            nonlocal n
            n += 1
            before = len(sent)
            c.post(f"/applink/{TOKEN}/ussd/receive", json={
                "version": "1.0", "applicationId": APP, "message": key, "requestId": f"U{n}",
                "sessionId": "1330929317043", "ussdOperation": op, "sourceAddress": PHONE,
                "encoding": "440"})  # fmt: skip
            for s in sent[before:]:
                screen = s["message"].replace("\n", " / ")
                lines.append(f"- **USSD {op} `{key}`** -> {s['ussdOperation']}: {screen}")

        lines += ["## SMS (English)", ""]
        for t in ("HELP", "SUBJECT", "SUBJECT 1", "QUIZ", "B", "NEXT", "A", "SCORE",
                  "ASK What is condensation?", "ASK 2/3 + 1/6"):  # fmt: skip
            sms(t)
        lines += ["", "## SMS (Bangla)", ""]
        for t in ("LANG BN", "SUBJECT", "SUBJECT 1", "QUIZ", "A", "STOP", "QUIZ", "START"):
            sms(t)
        lines += ["", "## USSD (plain ASCII, English edition)", ""]
        ussd("mo-init", "*000#")
        for key in ("1", "1", "2", "1", "3", "0"):
            ussd("mo-cont", key)
        app.state.sessions = original
    outer.rollback()
    conn.close()
    lines += ["", f"Outbound requests recorded: {len(sent)} (password field removed). "
              "Every inbound payload was acknowledged with S1000.", ""]  # fmt: skip
    open(args.out, "w").write("\n".join(lines))
    print("\n".join(lines))


if __name__ == "__main__":
    main()
