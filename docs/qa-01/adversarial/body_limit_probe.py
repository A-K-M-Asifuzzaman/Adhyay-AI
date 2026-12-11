import json, sys
from fastapi.testclient import TestClient
from services.api.app import create_app
from services.api.identity import InvalidToken, Principal
from services.api.settings import Settings
def verifier(t):
    if t == "tok": return Principal("uid-body")
    raise InvalidToken
app = create_app(Settings(env="test", demo_enabled=True, database_url="postgresql+psycopg:///adhyay_qa01_live"), verifier)
c = TestClient(app, raise_server_exceptions=False)
small = json.dumps({"question": "Why?", "language": "en"})
padded = small[:-1] + " " * 20000 + "}"          # schema-valid JSON, 20 KiB of whitespace
assert json.loads(padded) == json.loads(small) and len(padded) > 16384
r = c.post("/v1/tutor/sessions/no-such-session/turns", content=padded,
           headers={"Authorization": "Bearer tok", "Idempotency-Key": "qa01-body-0001", "Content-Type": "application/json"})
print(sys.argv[1], len(padded), "bytes ->", r.status_code, r.json().get("error", {}).get("message"))
