"""Explicit local mock only. Never import this app into a production entrypoint."""

import copy
import hashlib
import json
import re
from uuid import uuid4

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse, StreamingResponse
from pydantic import ValidationError

from contracts.build import OPERATIONS, VERSION, document
from contracts.seed import DATA, OUT, SCOPE
from services.api.schemas import ErrorResponse


class MockError(Exception):
    def __init__(self, status, code, message):
        self.status, self.code, self.message = status, code, message


def create_app():
    app = FastAPI(title="Adhyay MOCK ONLY", version=VERSION)
    app.openapi = document
    profiles, objects, ledger, streams, results = {}, {}, {}, {}, {}

    @app.middleware("http")
    async def request_identity(request, call_next):
        request.state.request_id = str(uuid4())
        response = await call_next(request)
        response.headers.setdefault("X-Request-ID", request.state.request_id)
        response.headers["X-Data-Status"] = "mock"
        response.headers["Cache-Control"] = "no-store"
        return response

    @app.exception_handler(MockError)
    async def error(request, exc):
        value = ErrorResponse(
            status="mock",
            request_id=request.state.request_id,
            error={
                "code": exc.code,
                "message": exc.message,
                "retryable": exc.status in {429, 503, 504},
            },
        )
        headers = {"WWW-Authenticate": "Bearer"} if exc.status == 401 else {}
        if exc.status == 429:
            headers["Retry-After"] = "60"
        return JSONResponse(value.model_dump(mode="json"), status_code=exc.status, headers=headers)

    @app.get("/health", include_in_schema=False)
    async def health():
        return {"status": "mock", "service": "contract-fixture-server", "production_ready": False}

    def owned(uid, kind, object_id):
        value = objects.get((uid, kind, object_id))
        if value is None:
            raise MockError(404, "not_found", "Object not found.")
        return copy.deepcopy(value)

    def save(uid, kind, value):
        objects[(uid, kind, value["id"])] = copy.deepcopy(value)
        return value

    def endpoint(op):
        async def handle(request: Request):
            token = request.headers.get("authorization", "")
            credentials = {
                "Bearer mock-student-a": "mock-student-a",
                "Bearer mock-student-b": "mock-student-b",
            }
            uid = credentials.get(token)
            if uid is None:
                raise MockError(401, "unauthenticated", "Use a documented synthetic mock token.")
            if any(
                not re.fullmatch(r"[A-Za-z0-9_.:-]{1,128}", x) for x in request.path_params.values()
            ):
                raise MockError(422, "validation_error", "Invalid object identifier.")
            params = request.query_params
            limit, offset = 20, 0
            if op.paginated:
                try:
                    limit = int(params.get("limit", "20"))
                    raw_cursor = params.get("cursor", "0")
                    if not re.fullmatch(r"[0-9]{1,6}", raw_cursor):
                        raise ValueError
                    offset = int(raw_cursor)
                    if not 1 <= limit <= 100:
                        raise ValueError
                except ValueError:
                    raise MockError(422, "validation_error", "Invalid pagination.") from None
            if op.name in {"listSubjects", "listBooks"}:
                try:
                    grade = int(params["grade"])
                    if (
                        not 6 <= grade <= 10
                        or params["medium"] not in {"bangla", "english"}
                        or not 1 <= len(params["edition_id"]) <= 128
                    ):
                        raise ValueError
                except (KeyError, ValueError):
                    raise MockError(
                        422, "validation_error", "Grade, medium and edition_id are required."
                    ) from None
            body = None
            if op.body:
                raw = bytearray()
                async for part in request.stream():
                    raw.extend(part)
                    if len(raw) > 16384:
                        raise MockError(422, "validation_error", "Request body exceeds 16 KiB.")
                try:
                    body = op.body.model_validate_json(raw).model_dump(mode="json")
                except (ValidationError, ValueError):
                    # Never echo rejected data, tokens or provider errors into responses.
                    raise MockError(422, "validation_error", "Invalid request payload.") from None
            scenario = request.headers.get("X-Mock-Scenario", "grounded")
            if scenario not in {"grounded", "abstain", "error"}:
                raise MockError(422, "validation_error", "Unknown mock scenario.")
            fingerprint = hashlib.sha256(
                json.dumps([body, scenario], sort_keys=True).encode()
            ).hexdigest()
            key = None
            if op.idempotent:
                raw_key = request.headers.get("Idempotency-Key", "")
                if not re.fullmatch(r"[A-Za-z0-9_.:-]{8,128}", raw_key):
                    raise MockError(
                        422,
                        "validation_error",
                        "Idempotency-Key must contain 8–128 safe characters.",
                    )
                key = (uid, op.name, request.url.path, raw_key)
                if key in ledger:
                    prior_fingerprint, payload = ledger[key]
                    if fingerprint != prior_fingerprint:
                        raise MockError(
                            409, "conflict", "Idempotency key reused with different input."
                        )
                    return JSONResponse(
                        payload,
                        status_code=op.code,
                        headers={"X-Request-ID": payload["request_id"]},
                    )
                if len(ledger) >= 500:
                    raise MockError(
                        429, "quota_exceeded", "Mock state limit reached; restart local server."
                    )
            data = copy.deepcopy(DATA.get(op.fixture))
            name = op.name
            pp = request.path_params
            if name in {"getProfile", "updateProfile"}:
                data = profiles.setdefault(uid, {**copy.deepcopy(DATA["profile"]), "uid": uid})
                if body:
                    data.update({k: v for k, v in body.items() if v is not None})
            elif name == "searchBookPages":
                term = params.get("q", "").strip()
                if not 2 <= len(term) <= 120 or not params.get("revision_id"):
                    raise MockError(422, "validation_error", "Invalid book search parameters.")
                if (
                    pp.get("book_id") != DATA["books"]["items"][0]["id"]
                    or params["revision_id"] != SCOPE["revision_id"]
                ):
                    raise MockError(404, "not_found", "Object not found.")
                if term.casefold() not in DATA["page"]["original_text"].casefold():
                    data["items"] = []
            elif name in {"listSubjects", "listBooks"}:
                if (grade, params["medium"], params["edition_id"]) != (
                    6,
                    "bangla",
                    SCOPE["edition_id"],
                ):
                    data["items"] = []
            elif name in {"listChapters", "listSections", "getSourcePage", "getCitation"}:
                expected = {
                    "book_id": "mock-book",
                    "chapter_id": "mock-chapter",
                    "page_id": "mock-page",
                    "citation_id": "mock-citation",
                }
                if any(v != expected[k] for k, v in pp.items()):
                    raise MockError(404, "not_found", "Synthetic fixture not found.")
            elif name in {"createSession", "createAssessment"}:
                if {k: v for k, v in body["scope"].items() if v is not None} != SCOPE:
                    raise MockError(404, "not_found", "Only the documented synthetic scope exists.")
                if name == "createAssessment" and body["item_count"] != 1:
                    raise MockError(
                        422, "validation_error", "The mock contains exactly one synthetic item."
                    )
                data["id"] = "mock-" + str(uuid4())
                if name == "createSession":
                    data["mode"] = body["mode"]
                save(uid, "session" if name == "createSession" else "assessment", data)
            elif name == "createTurn":
                owned(uid, "session", pp["session_id"])
                if follow_up := body.get("follow_up_to"):
                    prior = owned(uid, "turn", follow_up)
                    if prior["session_id"] != pp["session_id"] or prior["state"] != "completed":
                        raise MockError(404, "not_found", "Prior answer not found in this session.")
                data.update(id="mock-" + str(uuid4()), session_id=pp["session_id"])
                data["events_path"] = f"/v1/tutor/turns/{data['id']}/events"
                data["state"] = "failed" if scenario == "error" else "completed"
                save(uid, "turn", data)
                fixture = json.loads((OUT / f"stream-{scenario}.json").read_text())
                events = fixture["events"]
                # A quiz prompt may only link to an assessment the student can actually open.
                if scenario == "grounded":
                    assessment = copy.deepcopy(DATA["assessment"])
                    assessment["id"] = "mock-" + str(uuid4())
                    save(uid, "assessment", assessment)
                for e in events:
                    e.update(turn_id=data["id"], request_id=request.state.request_id)
                    if e["event"] == "start":
                        e["data"]["turn_id"] = data["id"]
                    if e["event"] == "quiz_prompt":
                        e["data"]["assessment_id"] = assessment["id"]
                streams[(uid, data["id"])] = events
            elif name == "readTurnEvents":
                owned(uid, "turn", pp["turn_id"])
                events = streams[(uid, pp["turn_id"])]
                try:
                    after = int(request.headers.get("Last-Event-ID", "0"))
                    if after < 0:
                        raise ValueError
                except ValueError:
                    raise MockError(422, "validation_error", "Invalid stream cursor.") from None
                if after > events[-1]["sequence"]:
                    raise MockError(409, "conflict", "Stream cursor is ahead of persisted events.")

                async def replay():
                    for e in events:
                        if e["sequence"] > after:
                            yield f"id: {e['sequence']}\nevent: {e['event']}\ndata: {json.dumps(e, ensure_ascii=False)}\n\n"

                return StreamingResponse(
                    replay(), media_type="text/event-stream", headers={"X-Accel-Buffering": "no"}
                )
            elif name == "getAssessment":
                data = owned(uid, "assessment", pp["assessment_id"])
            elif name == "createAttempt":
                owned(uid, "assessment", body["assessment_id"])
                data.update(id="mock-" + str(uuid4()), assessment_id=body["assessment_id"])
                save(uid, "attempt", data)
            elif name in {"getAttempt", "submitAttempt", "getResult"}:
                attempt = owned(uid, "attempt", pp["attempt_id"])
                if name == "getAttempt":
                    data = attempt
                elif name == "getResult":
                    if (uid, attempt["id"]) not in results:
                        raise MockError(409, "conflict", "Attempt has not been submitted.")
                    data = results[(uid, attempt["id"])]
                else:
                    if attempt["state"] == "submitted":
                        raise MockError(409, "conflict", "Attempt already submitted.")
                    answers = body["answers"]
                    if (
                        len(answers) != 1
                        or answers[0]["question_id"] != "mock-question"
                        or answers[0]["option_id"] not in {"blue", "red", "green", "gold"}
                    ):
                        raise MockError(
                            422, "validation_error", "Answer does not belong to this assessment."
                        )
                    correct = answers[0]["option_id"] == "blue"
                    data["attempt_id"] = attempt["id"]
                    data["correct_count"] = int(correct)
                    data["items"][0].update(
                        selected_option_id=answers[0]["option_id"], correct=correct
                    )
                    attempt["state"] = "submitted"
                    save(uid, "attempt", attempt)
                    results[(uid, attempt["id"])] = data
            elif name in {"getMastery", "getStudyPlan"}:
                evidence = [value for (owner, _), value in results.items() if owner == uid]
                if evidence:
                    ids = [e["attempt_id"] for e in evidence]
                    if name == "getMastery":
                        data["items"][0].update(
                            evidence_status="mock",
                            observed_attempts=len(evidence),
                            estimate=(1 + sum(e["correct_count"] for e in evidence))
                            / (2 + len(evidence)),
                            evidence_attempt_ids=ids,
                        )
                    else:
                        data["items"] = [
                            {
                                "concept_id": "mock-concept",
                                "reason": "Review the synthetic assessment; no real learning improvement is established.",
                                "evidence_attempt_ids": ids,
                                "recommended_section_id": "mock-section",
                                "due_date": None,
                            }
                        ]
            elif name == "requestUpload":
                raise MockError(
                    503, "capability_disabled", "Image upload is disabled; no object URL is issued."
                )
            elif name == "createFeedback":
                owned(uid, "turn", body["turn_id"])
                data["id"] = "mock-" + str(uuid4())
            if op.paginated:
                items = data["items"]
                data["items"] = items[offset : offset + limit]
                data["next_cursor"] = str(offset + limit) if offset + limit < len(items) else None
            payload = op.response.model_validate(
                {
                    "status": "mock",
                    "request_id": request.state.request_id,
                    "contract_version": VERSION,
                    "data": data,
                }
            ).model_dump(mode="json")
            if key:
                ledger[key] = (fingerprint, copy.deepcopy(payload))
            return JSONResponse(payload, status_code=op.code)

        return handle

    for op in OPERATIONS:
        app.add_api_route(op.path, endpoint(op), methods=[op.method.upper()], name=op.name)
    return app
