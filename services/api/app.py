"""Live Adhyay API on PostgreSQL. Contract operations are implemented slice by slice; every
operation not yet implemented answers 503 `capability_disabled` instead of mock data."""

import asyncio
import json
import logging
import os
import time
from contextlib import asynccontextmanager
from typing import Annotated
from uuid import uuid4

from alembic.config import Config
from alembic.script import ScriptDirectory
from fastapi import Depends, FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.exc import OperationalError, ProgrammingError, SQLAlchemyError
from starlette.exceptions import HTTPException

from contracts.build import OPERATIONS, ROOT, VERSION, document
from services.api import (
    catalog,
    learning,
    library,
    nctb_links,
    practice,
    progress,
    reader,
    revision,
    study_tools,
    conversations,
    tutor,
)
from services.api.applink import channel
from services.api.db import make_sessions
from services.api.grounding import DemoRetriever, DeterministicTutor, TutorProvider
from services.api.identity import Principal, TokenVerifier, current_principal
from services.api.responses import ApiError, error_body
from services.api.schemas import ErrorCode
from services.api.settings import Settings

log = logging.getLogger("adhyay.api")

IMPLEMENTED = {"listGrades": catalog.list_grades}


class JsonFormatter(logging.Formatter):
    """One JSON object per line. Only allowlisted fields: never headers, bodies or query strings."""

    FIELDS = ("request_id", "method", "route", "status", "duration_ms", "fallback")

    def __init__(self, traces: bool):
        super().__init__()
        self.traces = traces

    def format(self, record):
        value = {"level": record.levelname, "event": record.getMessage()}
        value.update({k: getattr(record, k) for k in self.FIELDS if hasattr(record, k)})
        if record.exc_info:
            # Exception messages can embed SQL parameters; production logs keep the type only.
            value["exception"] = (
                self.formatException(record.exc_info)
                if self.traces
                else record.exc_info[0].__name__
            )
        return json.dumps(value)


def configure_logging(settings: Settings) -> None:
    handler = logging.StreamHandler()
    handler.setFormatter(JsonFormatter(traces=False))
    # The local teacher's fallback reasons (counts and codes only) go to the same stream.
    for logger in (log, logging.getLogger("adhyay.generative")):
        logger.handlers[:] = [handler]
        logger.setLevel(settings.log_level)
        logger.propagate = False


PHOTO_ROUTES = {"/v1/photo/text", "/v1/photo/vision"}
PHOTO_BODY_BYTES = 7_100_000  # PhotoTextRequest allows 7,000,000 base64 characters


def migration_head() -> str | None:
    return ScriptDirectory.from_config(Config(str(ROOT / "alembic.ini"))).get_current_head()


def disabled(_: Annotated[Principal, Depends(current_principal)]):
    raise ApiError(503, ErrorCode.capability_disabled, "This feature is not available yet.")


@asynccontextmanager
async def lifespan(app: FastAPI):
    warm = getattr(getattr(app.state, "retriever", None), "warm", None)
    if warm is not None:
        await warm()  # load local models before the first learner asks (cold start ~10 s)
    yield
    app.state.sessions.kw["bind"].dispose()  # close pooled connections on shutdown/reload
    if app.state.firebase_verifier is not None:
        app.state.firebase_verifier.close()
    if getattr(app.state, "turn_admission", None) is not None:
        app.state.retriever.index.client.close()


def configure_ai(app: FastAPI, settings: Settings, provider=None) -> None:
    """Swap in hybrid retrieval and/or OpenAI generation when configured (off by default)."""
    if settings.retrieval == "demo":
        return
    from decimal import Decimal

    from services.api.openai_tutor import Budget, OpenAITutor
    from services.api.retrieval import HashEmbedder, HybridRetriever, OpenAIEmbedder, VectorIndex

    budget = Budget(app.state.sessions, settings.openai_monthly_cap_usd or Decimal(0))
    key = settings.openai_api_key.get_secret_value() if settings.openai_api_key else ""
    embedder = (
        OpenAIEmbedder(key, settings.openai_embedding_model, budget)
        if settings.embedder == "openai"
        else HashEmbedder()
    )
    client = None
    if settings.qdrant_path:
        from qdrant_client import QdrantClient

        client = QdrantClient(path=settings.qdrant_path)
    if settings.retrieval == "multilingual":
        from pathlib import Path
        from services.api.multilingual_index import (
            EmbeddingSpec,
            LocalQwenEmbedder,
            VersionedIndex,
            resolve_device,
        )
        from services.api.multilingual_rag import MultilingualRetriever, Relevance
        from services.api.turn_admission import TurnAdmission

        embedder = (
            LocalQwenEmbedder(
                Path(settings.local_embedding_snapshot),
                resolve_device(settings.local_embedding_device),
            )
            if settings.local_embedding_snapshot
            else HashEmbedder()
        )
        spec = (
            embedder.spec
            if isinstance(embedder, LocalQwenEmbedder)
            else EmbeddingSpec(embedder.model, "v1", embedder.dim, "source-heading-v1")
        )
        gate = Relevance() if settings.local_embedding_snapshot else Relevance(dense_floor=1.0)
        reranker = None
        if settings.local_reranker_snapshot:
            if not settings.local_embedding_snapshot:
                raise ValueError("The local reranker needs the local embedding snapshot")
            from services.api.cross_encoder import LocalCrossEncoder

            reranker = LocalCrossEncoder(Path(settings.local_reranker_snapshot))
        entailment = None
        if settings.local_entailment_snapshot:
            from services.api.entailment import LocalEntailment

            entailment = LocalEntailment(Path(settings.local_entailment_snapshot))
        index = VersionedIndex(embedder, spec, client)
        if settings.corpus_qdrant_url:
            from qdrant_client import QdrantClient

            from services.api.corpus_retrieval import SharedCorpusIndex

            shared = QdrantClient(url=settings.corpus_qdrant_url, prefer_grpc=True, timeout=30)
            index = SharedCorpusIndex(shared, spec, index)
        app.state.retriever = MultilingualRetriever(index, gate, reranker, entailment)
        app.state.turn_admission = TurnAdmission()
    else:
        app.state.retriever = HybridRetriever(VectorIndex(embedder, client), k=settings.retrieval_k)
    app.state.budget = budget
    app.state.turn_timeout = settings.tutor_turn_timeout_seconds
    app.state.ai_ledger = None
    if settings.tutor == "openai":
        from services.api.ai_ledger import Ledger, LedgerBudget

        # Live answers draw only from a per-answer reservation in the persistent ledger.
        app.state.ai_ledger = Ledger(app.state.sessions, settings.live_limits())
        budget = LedgerBudget()
    if settings.claim_verifier == "hybrid":
        from services.api.semantic_verifier import OpenAIClaimVerifier

        app.state.claim_verifier = OpenAIClaimVerifier(key, settings.openai_verifier_model, budget)
    if settings.photo_vision == "approved":
        from services.api.study_tools import PhotoVision

        app.state.photo_vision = PhotoVision(key, settings.openai_model, app.state.budget)
    if settings.tutor == "local_llm" and provider is None:
        from services.api.generative_teacher import LocalClaimVerifier, LocalTeacher, OllamaClient

        # Workstream H: a local model explains; the retriever's NLI model checks each sentence.
        client = OllamaClient(settings.local_llm_model, settings.local_llm_url,
                              timeout=settings.local_llm_timeout_seconds,
                              keep_alive=settings.local_llm_keep_alive,
                              max_tokens=settings.local_llm_max_tokens)  # fmt: skip
        checker = LocalClaimVerifier(app.state.retriever.entailment)
        app.state.tutor_provider = LocalTeacher(client, checker,
                                                budget_seconds=settings.local_llm_timeout_seconds)  # fmt: skip
        app.state.claim_verifier = checker
    if settings.tutor == "openai" and provider is None:
        # Only demonstration content is approved today (the water fixture and the
        # self-authored demo books); NCTB books stay unapproved.
        app.state.tutor_provider = OpenAITutor(
            key,
            settings.openai_model,
            budget,
            source_note="DEMONSTRATION CONTENT - self-authored for Adhyay, not NCTB.",
        )


def create_app(
    settings: Settings | None = None,
    verifier: TokenVerifier | None = None,
    provider: TutorProvider | None = None,
) -> FastAPI:
    settings = settings or Settings.from_env()
    if provider is not None and not settings.demo_enabled:
        raise ValueError("Injected tutor providers require explicit demo activation")
    if verifier is not None and settings.env != "test":
        raise ValueError("Injected identity verifiers are restricted to automated tests")
    if (
        settings.auth_mode != "firebase_emulator"
        and os.environ.get("FIREBASE_AUTH_EMULATOR_HOST") is not None
    ):
        raise ValueError("Emulator SDK configuration forbidden outside explicit emulator mode")
    firebase_verifier = None
    if verifier is None and settings.auth_mode != "disabled":
        from services.api.firebase_identity import FirebaseVerifier

        firebase_verifier = FirebaseVerifier(settings)
        verifier = firebase_verifier
    configure_logging(settings)
    public_docs = settings.env != "production"
    app = FastAPI(
        title="Adhyay API",
        lifespan=lifespan,
        version=VERSION,
        docs_url="/docs" if public_docs else None,
        redoc_url=None,
        openapi_url="/openapi.json" if public_docs else None,
    )
    app.openapi = document
    app.state.sessions = make_sessions(settings.database_url.get_secret_value())
    app.state.audience = settings.audience
    app.state.generated_practice = settings.generated_practice
    if settings.blob_dir:
        from pathlib import Path

        from services.api import sources

        sources.BLOB_DIR = Path(settings.blob_dir)
    app.state.verifier = verifier
    app.state.firebase_verifier = firebase_verifier
    app.state.demo_enabled = settings.demo_enabled
    # No tutor unless one is configured: outside demo mode the AI Teacher reports itself
    # disabled (generative tutoring is a separate, unapproved gate; QA-01 M02).
    app.state.tutor_provider = None
    app.state.retriever = None
    app.state.claim_verifier = None
    app.state.ai_ledger = None
    app.state.photo_vision = None
    from services.api.applink.channel import AppLinkConfig

    app.state.applink = AppLinkConfig.from_settings(settings)
    serve_learning = settings.demo_enabled or settings.learning_routes
    if settings.demo_enabled:
        app.state.tutor_provider = provider or DeterministicTutor()
        app.state.retriever = DemoRetriever()
        configure_ai(app, settings, provider)
    app.state.migration_head = migration_head()

    @app.middleware("http")
    async def request_context(request: Request, call_next):
        request.state.request_id = str(uuid4())
        start, status = time.perf_counter(), 500
        try:
            if settings.auth_mode == "firebase_emulator" and (
                request.client is None or request.client.host not in {"127.0.0.1", "::1"}
            ):
                raise ApiError(403, ErrorCode.forbidden, "Local emulator access only.")
            # Every configuration bounds request bodies (QA-01 M01/L07), not only demo mode.
            if request.method in {"POST", "PATCH", "PUT"}:
                raw = bytearray()
                # A photographed question (base64, up to 5 MB decoded) is the one large body;
                # everything else stays at 16 KiB.
                photo = request.url.path in PHOTO_ROUTES
                limit, seconds = (PHOTO_BODY_BYTES, 30) if photo else (16384, 2)
                try:
                    async with asyncio.timeout(seconds):
                        async for chunk in request.stream():
                            raw.extend(chunk)
                            if len(raw) > limit:
                                message = (
                                    "The photo is too large."
                                    if photo
                                    else "Request body exceeds 16 KiB."
                                )
                                raise ApiError(422, ErrorCode.validation_error, message)
                    request._body = bytes(raw)
                except TimeoutError:
                    raise ApiError(504, ErrorCode.timeout, "Request body timed out.") from None
            response = await call_next(request)
            status = response.status_code
        except ApiError as exc:
            response = fail(request, exc.status, exc.code, exc.message)
            status = response.status_code
        finally:
            route = request.scope.get("route")
            log.info(
                "request",
                extra={
                    "request_id": request.state.request_id,
                    "method": request.method,
                    # Route template, not the concrete path: object IDs stay out of logs.
                    "route": getattr(route, "path", "<unmatched>"),
                    "status": status,
                    "duration_ms": round((time.perf_counter() - start) * 1000, 1),
                },
            )
        timing = []
        if hasattr(request.state, "turn_queue_ms"):
            timing.append(f"tutor-queue;dur={request.state.turn_queue_ms:.2f}")
        if hasattr(request.state, "retrieval_ms"):
            timing.append(f"retrieval;dur={request.state.retrieval_ms:.2f}")
        if timing:
            response.headers["Server-Timing"] = ", ".join(timing)
        response.headers.setdefault("X-Request-ID", request.state.request_id)
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        if settings.demo_enabled:
            response.headers["X-Data-Status"] = "mock"
        return response

    def fail(request: Request, status: int, code: ErrorCode, message: str, headers=None):
        rid = getattr(request.state, "request_id", str(uuid4()))
        # Set here too: crash responses are rendered outside the request middleware.
        headers = {
            **(headers or {}),
            "X-Request-ID": rid,
            "Cache-Control": "no-store",
            "X-Content-Type-Options": "nosniff",
        }
        body = error_body(rid, status, code, message)
        if settings.demo_enabled:
            body["status"] = "mock"
            headers["X-Data-Status"] = "mock"
        return JSONResponse(body, status, headers=headers)

    @app.exception_handler(ApiError)
    async def api_error(request: Request, exc: ApiError):
        headers = {"WWW-Authenticate": "Bearer"} if exc.status == 401 else {}
        if exc.status == 429:
            headers["Retry-After"] = "60"
        return fail(request, exc.status, exc.code, exc.message, headers)

    @app.exception_handler(RequestValidationError)
    async def invalid_request(request: Request, _):
        # Never echo rejected input back: it may contain tokens or student text.
        return fail(request, 422, ErrorCode.validation_error, "Invalid request.")

    @app.exception_handler(HTTPException)
    async def http_error(request: Request, exc: HTTPException):
        if exc.status_code in {404, 405}:
            return fail(request, exc.status_code, ErrorCode.not_found, "Not found.")
        return fail(request, exc.status_code, ErrorCode.internal_error, "Request failed.")

    @app.exception_handler(OperationalError)
    async def database_down(request: Request, _):
        if getattr(_.orig, "sqlstate", None) in {"57014", "55P03"}:
            return fail(request, 504, ErrorCode.timeout, "Database request timed out.")
        log.warning("database_unavailable", extra={"request_id": request.state.request_id})
        return fail(
            request, 503, ErrorCode.dependency_unavailable, "Service temporarily unavailable."
        )

    @app.exception_handler(Exception)
    async def crash(request: Request, _):
        log.exception("unhandled_error", extra={"request_id": request.state.request_id})
        return fail(request, 500, ErrorCode.internal_error, "Something went wrong.")

    @app.get("/health", include_in_schema=False)
    def health():
        """Liveness only: the process is serving. Does not touch the database."""
        return {"status": "ok", "service": "adhyay-api", "contract_version": VERSION}

    @app.get("/ready", include_in_schema=False)
    def ready(request: Request):
        """Readiness: database reachable and schema at the Alembic head this build expects."""
        try:
            with app.state.sessions() as db:
                revision = db.scalar(text("SELECT version_num FROM alembic_version"))
        except ProgrammingError:
            revision = None  # alembic_version does not exist: never migrated
        except SQLAlchemyError:
            log.warning("database_unavailable", extra={"request_id": request.state.request_id})
            body = {"status": "unavailable", "database": "unreachable", "migrations": "unknown"}
            return JSONResponse(body, 503)
        if revision != app.state.migration_head:
            body = {"status": "unavailable", "database": "ok", "migrations": "pending"}
            return JSONResponse(body, 503)
        return {"status": "ready", "database": "ok", "migrations": "current"}

    for op in OPERATIONS:
        implemented = (
            {
                **IMPLEMENTED,
                **reader.HANDLERS,
                **tutor.HANDLERS,
                **conversations.HANDLERS,
                **practice.HANDLERS,
                **progress.HANDLERS,
                **study_tools.HANDLERS,
                **learning.HANDLERS,
                **revision.HANDLERS,
                **nctb_links.HANDLERS,
                **library.HANDLERS,
                **channel.HANDLERS,
            }
            if serve_learning
            else IMPLEMENTED
        )
        handler = implemented.get(op.name, disabled)
        app.add_api_route(
            op.path,
            handler,
            methods=[op.method.upper()],
            name=op.name,
            status_code=op.code,
            response_model=None if handler is disabled else op.response,
        )
    # AppLink callbacks (H-01): machine-to-machine, outside the app contract. They answer 404
    # unless this server has a callback token and the path carries it.
    for path, handler in (
        ("sms/receive", channel.sms_receive),
        ("sms/report", channel.sms_report),
        ("ussd/receive", channel.ussd_receive),
        ("subscription/notify", channel.subscription_notify),
    ):
        app.add_api_route(
            f"/applink/{{token}}/{path}", handler, methods=["POST"], include_in_schema=False
        )
    app.add_api_route(
        "/v1/catalog/books/{book_id}/source.pdf",
        reader.source_pdf if serve_learning else disabled,
        methods=["GET"],
        name="getSourcePdf",
    )
    return app
