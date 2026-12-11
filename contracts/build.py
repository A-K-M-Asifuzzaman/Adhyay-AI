"""Generate the reviewable OpenAPI proposal from the same types as the mock server."""

import json
from dataclasses import dataclass
from pathlib import Path

from pydantic.json_schema import models_json_schema

from services.api import schemas as s

ROOT = Path(__file__).resolve().parents[1]
VERSION = "1.0.0-draft.1"


@dataclass(frozen=True)
class Operation:
    method: str
    path: str
    name: str
    response: type[s.Wire]
    fixture: str
    body: type[s.Wire] | None = None
    code: int = 200
    paginated: bool = False
    idempotent: bool = False


OPERATIONS = [
    Operation("get", "/v1/me", "getProfile", s.Envelope[s.Profile], "profile"),
    Operation("patch", "/v1/me", "updateProfile", s.Envelope[s.Profile], "profile", s.ProfilePatch),
    Operation(
        "get", "/v1/capabilities", "getCapabilities", s.Envelope[s.Capabilities], "capabilities"
    ),
    Operation(
        "get",
        "/v1/catalog/grades",
        "listGrades",
        s.Envelope[s.Page[s.GradeItem]],
        "grades",
        paginated=True,
    ),
    Operation(
        "get",
        "/v1/catalog/editions",
        "listEditions",
        s.Envelope[s.Page[s.CatalogueEdition]],
        "editions",
        paginated=True,
    ),
    Operation(
        "get",
        "/v1/catalog/books/{book_id}/page-search",
        "searchBookPages",
        s.Envelope[s.Page[s.PageSearchHit]],
        "page-search",
        paginated=True,
    ),
    Operation(
        "get",
        "/v1/catalog/subjects",
        "listSubjects",
        s.Envelope[s.Page[s.Subject]],
        "subjects",
        paginated=True,
    ),
    Operation(
        "get", "/v1/catalog/books", "listBooks", s.Envelope[s.Page[s.Book]], "books", paginated=True
    ),
    Operation(
        "get",
        "/v1/catalog/books/{book_id}/chapters",
        "listChapters",
        s.Envelope[s.Page[s.Chapter]],
        "chapters",
        paginated=True,
    ),
    Operation(
        "get",
        "/v1/catalog/chapters/{chapter_id}/sections",
        "listSections",
        s.Envelope[s.Page[s.Section]],
        "sections",
        paginated=True,
    ),
    Operation(
        "get", "/v1/catalog/pages/{page_id}", "getSourcePage", s.Envelope[s.SourcePage], "page"
    ),
    Operation(
        "get",
        "/v1/catalog/books/{book_id}/offline",
        "getOfflinePack",
        s.Envelope[s.OfflinePack],
        "offline-pack",
    ),
    Operation(
        "get",
        "/v1/catalog/citations/{citation_id}",
        "getCitation",
        s.Envelope[s.Citation],
        "citation",
    ),
    Operation(
        "get",
        "/v1/catalog/revisions/{revision_id}/availability",
        "getRevisionAvailability",
        s.Envelope[s.RevisionAvailability],
        "availability",
    ),
    Operation(
        "post",
        "/v1/tutor/sessions",
        "createSession",
        s.Envelope[s.Session],
        "session",
        s.SessionCreate,
        201,
        idempotent=True,
    ),
    Operation(
        "post",
        "/v1/tutor/sessions/{session_id}/turns",
        "createTurn",
        s.Envelope[s.TurnAccepted],
        "turn",
        s.TurnCreate,
        202,
        idempotent=True,
    ),
    Operation(
        "get",
        "/v1/tutor/turns/{turn_id}/events",
        "readTurnEvents",
        s.StreamFixture,
        "stream-grounded",
    ),
    # R-03 conversations: a conversation is a tutor session; its turns are the stored turns.
    Operation(
        "get",
        "/v1/tutor/sessions",
        "listSessions",
        s.Envelope[s.Page[s.ConversationSummary]],
        "conversations",
        paginated=True,
    ),
    Operation(
        "get",
        "/v1/tutor/sessions/{session_id}",
        "getSession",
        s.Envelope[s.Conversation],
        "conversation",
    ),  # fmt: skip
    Operation(
        "patch",
        "/v1/tutor/sessions/{session_id}",
        "renameSession",
        s.Envelope[s.Conversation],
        "conversation",
        s.ConversationPatch,
    ),  # fmt: skip
    Operation(
        "delete",
        "/v1/tutor/sessions/{session_id}",
        "deleteSession",
        s.Envelope[s.Deleted],
        "deleted",
    ),  # fmt: skip
    Operation(
        "get",
        "/v1/tutor/sessions/{session_id}/turns",
        "listTurns",
        s.Envelope[s.Page[s.ConversationTurn]],
        "conversation-turns",
        paginated=True,
    ),
    Operation(
        "post",
        "/v1/tutor/sessions/{session_id}/cancel",
        "cancelTurn",
        s.Envelope[s.TurnCancellation],
        "turn-cancellation",
        s.TurnCancel,
    ),  # fmt: skip
    Operation(
        "post",
        "/v1/assessments",
        "createAssessment",
        s.Envelope[s.Assessment],
        "assessment",
        s.AssessmentCreate,
        201,
        idempotent=True,
    ),
    Operation(
        "get",
        "/v1/assessments/{assessment_id}",
        "getAssessment",
        s.Envelope[s.Assessment],
        "assessment",
    ),
    Operation(
        "post",
        "/v1/attempts",
        "createAttempt",
        s.Envelope[s.Attempt],
        "attempt",
        s.AttemptCreate,
        201,
        idempotent=True,
    ),
    Operation("get", "/v1/attempts/{attempt_id}", "getAttempt", s.Envelope[s.Attempt], "attempt"),
    Operation(
        "post",
        "/v1/attempts/{attempt_id}/submit",
        "submitAttempt",
        s.Envelope[s.Result],
        "result",
        s.Submission,
        idempotent=True,
    ),
    Operation(
        "get", "/v1/attempts/{attempt_id}/result", "getResult", s.Envelope[s.Result], "result"
    ),
    Operation(
        "get",
        "/v1/attempts",
        "listAttempts",
        s.Envelope[s.Page[s.AttemptSummary]],
        "attempts",
        paginated=True,
    ),
    Operation(
        "post",
        "/v1/learning/events",
        "recordLearningEvent",
        s.Envelope[s.LearningEvent],
        "learning-event",
        s.LearningEventCreate,
        201,
    ),
    Operation("get", "/v1/learning/progress", "getProgress", s.Envelope[s.Progress], "progress"),
    Operation(
        "get",
        "/v1/learning/mastery",
        "getMastery",
        s.Envelope[s.Page[s.MasteryItem]],
        "mastery",
        paginated=True,
    ),
    Operation(
        "get",
        "/v1/learning/recommendations",
        "getRecommendations",
        s.Envelope[s.Page[s.Recommendation]],
        "recommendations",
        paginated=True,
    ),
    Operation(
        "get", "/v1/learning/analytics", "getAnalytics", s.Envelope[s.Analytics], "analytics"
    ),
    Operation(
        "get", "/v1/learning/study-plan", "getStudyPlan", s.Envelope[s.StudyPlan], "study-plan"
    ),
    Operation(
        "post",
        "/v1/learning/study-plan",
        "createStudyPlan",
        s.Envelope[s.StudyPlan],
        "study-plan",
        s.StudyPlanCreate,
        201,
    ),
    Operation(
        "post",
        "/v1/learning/study-plan/recalculate",
        "recalculateStudyPlan",
        s.Envelope[s.StudyPlan],
        "study-plan",
    ),
    Operation(
        "patch",
        "/v1/learning/study-plan/activities/{activity_id}",
        "updateStudyActivity",
        s.Envelope[s.StudyPlan],
        "study-plan",
        s.StudyActivityPatch,
    ),
    Operation("get", "/v1/notes", "listNotes", s.Envelope[s.Page[s.Note]], "notes", paginated=True),
    Operation("post", "/v1/notes", "createNote", s.Envelope[s.Note], "note", s.NoteCreate, 201),
    Operation(
        "patch", "/v1/notes/{note_id}", "updateNote", s.Envelope[s.Note], "note", s.NotePatch
    ),
    Operation("delete", "/v1/notes/{note_id}", "deleteNote", s.Envelope[s.Deleted], "deleted"),
    Operation(
        "get",
        "/v1/flashcards/decks",
        "listDecks",
        s.Envelope[s.Page[s.Deck]],
        "decks",
        paginated=True,
    ),
    Operation(
        "post", "/v1/flashcards/decks", "createDeck", s.Envelope[s.Deck], "deck", s.DeckCreate, 201
    ),
    Operation(
        "post", "/v1/flashcards/cards", "createCard", s.Envelope[s.Card], "card", s.CardCreate, 201
    ),
    Operation(
        "patch",
        "/v1/flashcards/cards/{card_id}",
        "updateCard",
        s.Envelope[s.Card],
        "card",
        s.CardPatch,
    ),
    Operation(
        "delete", "/v1/flashcards/cards/{card_id}", "deleteCard", s.Envelope[s.Deleted], "deleted"
    ),
    Operation(
        "get", "/v1/flashcards/queue", "getReviewQueue", s.Envelope[s.ReviewQueue], "review-queue"
    ),
    Operation(
        "post",
        "/v1/flashcards/cards/{card_id}/reviews",
        "reviewCard",
        s.Envelope[s.Card],
        "card",
        s.ReviewCreate,
    ),
    Operation(
        "post",
        "/v1/flashcards/from-mistakes",
        "cardsFromMistakes",
        s.Envelope[s.MistakeCards],
        "mistake-cards",
        s.MistakeCardsRequest,
    ),
    Operation(
        "post",
        "/v1/uploads",
        "requestUpload",
        s.Envelope[s.UploadGrant],
        "upload",
        s.UploadRequest,
        201,
        idempotent=True,
    ),
    Operation(
        "post",
        "/v1/feedback",
        "createFeedback",
        s.Envelope[s.Feedback],
        "feedback",
        s.FeedbackCreate,
        201,
        idempotent=True,
    ),
    Operation(
        "delete",
        "/v1/feedback/{feedback_id}",
        "deleteFeedback",
        s.Envelope[s.Deleted],
        "deleted",
    ),  # fmt: skip
    Operation(
        "post",
        "/v1/math/solve",
        "solveMath",
        s.Envelope[s.MathSolution],
        "math-solution",
        s.MathSolveRequest,
    ),
    Operation(
        "post",
        "/v1/photo/text",
        "readPhotoText",
        s.Envelope[s.PhotoText],
        "photo-text",
        s.PhotoTextRequest,
    ),
    Operation(
        "get",
        "/v1/connect/status",
        "getConnectStatus",
        s.Envelope[s.ConnectStatus],
        "connect-status",
    ),
    Operation(
        "post",
        "/v1/connect/link-code",
        "createConnectLinkCode",
        s.Envelope[s.ConnectLinkCode],
        "connect-link-code",
        code=201,
    ),
    Operation(
        "get",
        "/v1/connect/history",
        "listConnectHistory",
        s.Envelope[s.Page[s.ConnectEvent]],
        "connect-history",
        paginated=True,
    ),
    Operation(
        "patch",
        "/v1/connect/preferences",
        "updateConnectPreferences",
        s.Envelope[s.ConnectStatus],
        "connect-status",
        s.ConnectPreferences,
    ),
    Operation(
        "get",
        "/v1/nctb/official-books",
        "listOfficialBooks",
        s.Envelope[s.Page[s.OfficialBook]],
        "official-books",
        paginated=True,
    ),
    Operation(
        "post",
        "/v1/library",
        "addToLibrary",
        s.Envelope[s.LibraryEntry],
        "library-add",
        s.LibraryAdd,
    ),
    Operation(
        "delete",
        "/v1/library/{book_id}",
        "removeFromLibrary",
        s.Envelope[s.LibraryEntry],
        "library-remove",
    ),
    Operation(
        "post",
        "/v1/photo/vision",
        "readPhotoVision",
        s.Envelope[s.PhotoText],
        "photo-vision",
        s.PhotoVisionRequest,
    ),
]


def document():
    models = {s.ErrorResponse, s.StreamFixture}
    for op in OPERATIONS:
        models.add(op.response)
        if op.body:
            models.add(op.body)
    refs, definitions = models_json_schema(
        [(m, "validation") for m in sorted(models, key=lambda m: m.__name__)],
        ref_template="#/components/schemas/{model}",
    )
    paths = {}
    for op in OPERATIONS:
        parameters = []
        for segment in op.path.split("/"):
            if segment.startswith("{"):
                parameters.append(
                    {
                        "name": segment[1:-1],
                        "in": "path",
                        "required": True,
                        "schema": {
                            "type": "string",
                            "minLength": 1,
                            "maxLength": 128,
                            "pattern": "^[A-Za-z0-9_.:-]+$",
                        },
                    }
                )
        if op.paginated:
            parameters.extend(
                [
                    {
                        "name": "cursor",
                        "in": "query",
                        "required": False,
                        "schema": {"type": "string", "maxLength": 512},
                    },
                    {
                        "name": "limit",
                        "in": "query",
                        "required": False,
                        "schema": {"type": "integer", "minimum": 1, "maximum": 100, "default": 20},
                    },
                ]
            )
        if op.name in {"listSubjects", "listBooks"}:
            parameters.extend(
                [
                    {
                        "name": "grade",
                        "in": "query",
                        "required": True,
                        "schema": {"type": "integer", "minimum": 6, "maximum": 10},
                    },
                    {
                        "name": "medium",
                        "in": "query",
                        "required": True,
                        "schema": {"type": "string", "enum": ["bangla", "english"]},
                    },
                    {
                        "name": "edition_id",
                        "in": "query",
                        "required": True,
                        "schema": {"type": "string", "minLength": 1, "maxLength": 128},
                    },
                ]
            )
        if op.name == "searchBookPages":
            parameters.extend(
                [
                    {
                        "name": "revision_id",
                        "in": "query",
                        "required": True,
                        "schema": {
                            "type": "string",
                            "minLength": 1,
                            "maxLength": 128,
                            "pattern": "^[A-Za-z0-9_.:-]+$",
                        },
                    },
                    {
                        "name": "q",
                        "in": "query",
                        "required": True,
                        "schema": {"type": "string", "minLength": 2, "maxLength": 120},
                    },
                ]
            )
        if op.name == "listOfficialBooks":
            parameters.extend(
                [
                    {
                        "name": "grade",
                        "in": "query",
                        "required": True,
                        "schema": {"type": "integer", "minimum": 6, "maximum": 10},
                    },
                    {
                        "name": "medium",
                        "in": "query",
                        "required": True,
                        "schema": {"type": "string", "enum": ["bangla", "english"]},
                    },
                ]
            )
        if op.name == "listNotes":
            parameters.extend(
                [
                    {
                        "name": "q",
                        "in": "query",
                        "required": False,
                        "schema": {"type": "string", "maxLength": 100},
                    },
                    {
                        "name": "chapter_id",
                        "in": "query",
                        "required": False,
                        "schema": {"type": "string", "maxLength": 128},
                    },
                ]
            )
        if op.name == "getOfflinePack":
            parameters.append(
                {
                    "name": "revision_id",
                    "in": "query",
                    "required": True,
                    "description": "The exact revision to pack; any other returns 404.",
                    "schema": {
                        "type": "string",
                        "minLength": 1,
                        "maxLength": 128,
                        "pattern": "^[A-Za-z0-9_.:-]+$",
                    },
                }
            )
        if op.name in {"listChapters", "listSections", "getSourcePage", "getCitation"}:
            parameters.append(
                {
                    "name": "revision_id",
                    "in": "query",
                    "required": False,
                    "description": "Pin the immutable source revision; mismatches return 404.",
                    "schema": {
                        "type": "string",
                        "minLength": 1,
                        "maxLength": 128,
                        "pattern": "^[A-Za-z0-9_.:-]+$",
                    },
                }
            )
        if op.idempotent:
            parameters.append(
                {
                    "name": "Idempotency-Key",
                    "in": "header",
                    "required": True,
                    "description": "Unique per user and operation. Same key/body replays the original response; changed body returns 409. Retain at least 24 hours; no re-execution on SSE reconnect.",
                    "schema": {
                        "type": "string",
                        "minLength": 8,
                        "maxLength": 128,
                        "pattern": "^[A-Za-z0-9_.:-]+$",
                    },
                }
            )
        event_stream = op.name == "readTurnEvents"
        if event_stream:
            parameters.append(
                {
                    "name": "Last-Event-ID",
                    "in": "header",
                    "required": False,
                    "description": "Nonnegative sequence within this turn. Only later events replay. A cursor beyond the last persisted event returns 409; expired stream returns 410.",
                    "schema": {"type": "integer", "minimum": 0},
                }
            )
        media = (
            {"text/event-stream": {"schema": {"type": "string"}}}
            if event_stream
            else {"application/json": {"schema": refs[(op.response, "validation")]}}
        )
        item = {
            "operationId": op.name,
            "summary": op.name,
            "parameters": parameters,
            "responses": {
                str(op.code): {
                    "description": "SSE replay"
                    if event_stream
                    else "Success; inspect status before displaying content.",
                    "content": media,
                }
            },
        }
        for code, description in {
            401: "Invalid/missing/expired token",
            403: "Forbidden role",
            404: "Not found or not owned",
            409: "Idempotency/state conflict",
            410: "Stream expired",
            422: "Invalid request",
            429: "Quota exceeded",
            500: "Internal error",
            503: "Capability disabled/dependency unavailable",
            504: "Timeout",
        }.items():
            item["responses"][str(code)] = {
                "description": description,
                "content": {"application/json": {"schema": refs[(s.ErrorResponse, "validation")]}},
            }
        if op.body:
            item["requestBody"] = {
                "required": True,
                "content": {"application/json": {"schema": refs[(op.body, "validation")]}},
            }
        if event_stream:
            item["x-event-schema"] = definitions["$defs"]["StreamFixture"]["properties"]["events"][
                "items"
            ]
            item["description"] = (
                "Bearer-authenticated SSE. id=sequence, event=event discriminator, data=full event JSON. Exactly one complete or error terminal event. Delta text is provisional; complete is authoritative. Never include hidden reasoning. GET cannot generate or bill a model call."
            )
        paths.setdefault(op.path, {})[op.method] = item
    # Binary source retrieval is not a JSON fixture operation; S1 mock keeps it unavailable.
    source_responses = {
        str(code): {
            "description": "Source access error",
            "content": {"application/json": {"schema": refs[(s.ErrorResponse, "validation")]}},
        }
        for code in (401, 404, 422, 500, 503, 504)
    }
    source_responses["200"] = {
        "description": "Authenticated original PDF; demo-only in Phase 0C",
        "content": {"application/pdf": {"schema": {"type": "string", "format": "binary"}}},
    }
    paths["/v1/catalog/books/{book_id}/source.pdf"] = {
        "get": {
            "operationId": "getSourcePdf",
            "summary": "Get the exact source revision PDF",
            "parameters": [
                {
                    "name": name,
                    "in": location,
                    "required": True,
                    "schema": {
                        "type": "string",
                        "minLength": 1,
                        "maxLength": 128,
                        "pattern": "^[A-Za-z0-9_.:-]+$",
                    },
                }
                for name, location in (("book_id", "path"), ("revision_id", "query"))
            ],
            "responses": source_responses,
        }
    }
    return {
        "openapi": "3.1.0",
        "info": {
            "title": "Adhyay AI API — PROVISIONAL",
            "version": VERSION,
            "description": "Phase-zero proposal. Missing shared contract/course PDF: NOT frozen or approved. Every supplied fixture is mock; no authentic NCTB material is claimed.",
        },
        "servers": [
            {"url": "http://127.0.0.1:8000", "description": "Local explicit mock server only"}
        ],
        "security": [{"FirebaseBearer": []}],
        "paths": paths,
        "components": {
            "securitySchemes": {
                "FirebaseBearer": {
                    "type": "http",
                    "scheme": "bearer",
                    "bearerFormat": "Firebase ID token",
                    "description": "Production must verify via Firebase Admin including project audience, issuer, signature, expiry and revocation; UID comes only from verified claims. Mock server ONLY accepts documented synthetic credentials.",
                }
            },
            "schemas": definitions["$defs"],
        },
        "x-contract-status": "proposed-awaiting-authoritative-inputs",
    }


if __name__ == "__main__":
    # JSON is a YAML 1.2 subset and gives stable, reviewable OpenAPI serialization.
    (ROOT / "contracts/openapi.yaml").write_text(
        json.dumps(document(), ensure_ascii=False, indent=2) + "\n"
    )
