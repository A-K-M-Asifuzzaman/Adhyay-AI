"""AppLink (Banglalink) provider contract: typed request/response models and the HTTP client.

Contract source: https://dev.applink.com.bd/docs/sms, /docs/ussd, /docs/authentication and
/docs/status-codes (read 10 Dec 2026). Every call is a POST to https://api.applink.com.bd with
`applicationId` and `password` in the JSON body (no auth header); success and failure are both
HTTP 200 and are told apart by `statusCode` ("S1000" = success; E... = error; P... = partial).
The provider publishes no callback signature: callbacks are checked by an unguessable URL
token, the applicationId they carry, an optional source-IP allowlist and requestId matching.

The password never appears in a repr, a log line or an exception message.
"""

import logging
from typing import Literal

import httpx
from pydantic import BaseModel, ConfigDict, Field, SecretStr

log = logging.getLogger("adhyay.applink")
TIMEOUT = httpx.Timeout(10.0, connect=5.0)
ACK = {"statusCode": "S1000", "statusDetail": "Success"}
# Transient platform errors (status-codes page). Never retried automatically: a resend after
# an ambiguous outcome could deliver - and charge - twice.
TRANSIENT = {"E1601", "E1602", "E1603"}
USER_STATE = {"E1317", "E1326", "E1342", "E1343"}


class Loose(BaseModel):
    # Callbacks may grow fields; unknown ones are ignored, required ones are enforced.
    model_config = ConfigDict(extra="ignore", str_strip_whitespace=True)


class MoSms(Loose):
    """What AppLink POSTs to the SMS receive (MO) URL."""

    version: str
    applicationId: str
    sourceAddress: str = Field(min_length=4, max_length=64)
    message: str = Field(max_length=2000)
    requestId: str = Field(min_length=1, max_length=64)
    encoding: Literal["0", "240", "245"] = "0"


DELIVERY = Literal["DELIVERED", "EXPIRED", "DELETED", "UNDELIVERABLE", "ACCEPTED", "UNKNOWN",
                   "REJECTED"]  # fmt: skip
SMPP = {"DELIVRD": "DELIVERED", "UNDELIV": "UNDELIVERABLE", "ACCEPTD": "ACCEPTED",
        "REJECTD": "REJECTED"}  # fmt: skip


class DeliveryReport(Loose):
    """What AppLink POSTs to the delivery report URL (no applicationId in the payload)."""

    destinationAddress: str = Field(min_length=4, max_length=64)
    timeStamp: str = Field(max_length=20)
    requestId: str = Field(min_length=1, max_length=64)
    deliveryStatus: DELIVERY

    @classmethod
    def parse(cls, body: dict) -> "DeliveryReport":
        status = str(body.get("deliveryStatus", "")).upper()
        return cls.model_validate(body | {"deliveryStatus": SMPP.get(status, status)})


class UssdReceive(Loose):
    """What AppLink POSTs to the USSD receive URL."""

    version: str
    applicationId: str
    message: str = Field(max_length=200)
    requestId: str = Field(min_length=1, max_length=64)
    sessionId: str = Field(min_length=1, max_length=64)
    ussdOperation: Literal["mo-init", "mo-cont", "mt-init", "mt-cont", "mt-fin"]
    sourceAddress: str = Field(min_length=4, max_length=64)
    vlrAddress: str | None = None
    encoding: str | None = "440"


class SubscriptionNotice(Loose):
    """What AppLink POSTs to the subscriber notification URL. It carries the application's
    password: this model never stores it, and nothing logs the raw body."""

    version: str | None = None
    applicationId: str
    subscriberId: str = Field(min_length=4, max_length=64)
    timeStamp: str = Field(max_length=20)
    status: str = Field(max_length=24)
    frequency: str | None = None


class SendResult(BaseModel):
    """Outcome of one send. `accepted` means the platform took the request (S1000) - NOT that
    the handset received it; delivery is known only from a later delivery report."""

    outcome: Literal["accepted", "rejected", "transient_error", "unknown", "not_sent"]
    status_code: str | None = None
    status_detail: str | None = None
    request_id: str | None = None
    message_id: str | None = None


def tel(address: str) -> str:
    """Normalise to the documented `tel:8801XXXXXXXXX` form (masked addresses pass as-is)."""
    a = address.strip().replace(" ", "")
    if a.startswith("tel:"):
        a = a[4:]
    return "tel:" + a.lstrip("+")


class AppLinkClient:
    def __init__(self, application_id: str, password: SecretStr, base: str, client=None):
        self.application_id, self._password, self.base = application_id, password, base.rstrip("/")
        self.client = client or httpx.AsyncClient(timeout=TIMEOUT)

    def __repr__(self) -> str:  # never the password
        return f"AppLinkClient({self.application_id}, {self.base})"

    async def _post(self, path: str, body: dict) -> SendResult:
        payload = {"applicationId": self.application_id,
                   "password": self._password.get_secret_value(), **body}  # fmt: skip
        try:
            r = await self.client.post(
                self.base + path,
                json=payload,
                headers={"Content-Type": "application/json;charset=utf-8"},
            )
        except httpx.TimeoutException:
            # The platform may or may not have accepted it: record "unknown", never resend.
            log.warning("applink %s timed out; outcome unknown", path)
            return SendResult(outcome="unknown")
        except httpx.HTTPError as exc:
            log.warning("applink %s not reached: %s", path, type(exc).__name__)
            return SendResult(outcome="not_sent", status_detail=type(exc).__name__)
        try:
            data = r.json()
        except ValueError:
            return SendResult(outcome="unknown", status_detail=f"HTTP {r.status_code}, not JSON")
        code = str(data.get("statusCode", ""))
        first = (data.get("destinationResponses") or [{}])[0]
        result = SendResult(
            outcome="accepted" if code == "S1000" else "transient_error" if code in TRANSIENT else "rejected",
            status_code=code or None,
            status_detail=str(data.get("statusDetail", ""))[:300] or None,
            request_id=data.get("requestId"),
            message_id=first.get("messageId") if isinstance(first, dict) else None,
        )  # fmt: skip
        log.info("applink %s -> %s", path, code or f"HTTP {r.status_code}")
        return result

    async def send_sms(self, address: str, message: str, *, report: bool = True) -> SendResult:
        return await self._post("/sms/send", {
            "version": "1.0", "message": message, "destinationAddresses": [tel(address)],
            "deliveryStatusRequest": "1" if report else "0"})  # fmt: skip

    async def send_ussd(
        self, session_id: str, address: str, message: str, final: bool
    ) -> SendResult:
        return await self._post("/ussd/send", {
            "version": "1.0", "message": message, "sessionId": session_id,
            "ussdOperation": "mt-fin" if final else "mt-cont",
            "destinationAddress": tel(address), "encoding": "440"})  # fmt: skip
