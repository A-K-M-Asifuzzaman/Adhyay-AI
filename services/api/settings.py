"""Typed runtime settings read from ADHYAY_* environment variables."""

import os
from decimal import Decimal
from collections.abc import Mapping
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, SecretStr, model_validator


class Settings(BaseModel):
    model_config = ConfigDict(extra="ignore", frozen=True)

    env: Literal["development", "test", "production"] = "development"
    # Secret so that a password in the URL never appears in reprs or logs.
    database_url: SecretStr
    log_level: Literal["DEBUG", "INFO", "WARNING", "ERROR"] = "INFO"

    demo_enabled: bool = False
    # Serve the authenticated learning API (catalogue, reader, practice, progress, tutor
    # sessions) without demo mode. Every route still requires a verified identity and stays
    # default-deny on content rights; the AI Teacher answers only if a provider is configured.
    learning_routes: bool = False
    # Flagship E: practice generated from a learner's own copy of an official book. Off until
    # the owner confirms the rights boundary (docs/v2/flagship/E-NOTES.md); off = 404, as before.
    generated_practice: bool = False
    auth_mode: Literal["disabled", "firebase", "firebase_emulator"] = "disabled"
    firebase_project_id: str | None = None
    auth_emulator_host: str | None = None

    # AI Teacher. Defaults are free and offline; OpenAI needs a key AND a monthly cap.
    tutor: Literal["demo", "openai", "local_llm"] = "demo"
    retrieval: Literal["demo", "hybrid", "multilingual"] = "demo"
    embedder: Literal["hash", "openai"] = "hash"
    openai_api_key: SecretStr | None = None
    openai_model: str = "gpt-5.4-mini"
    openai_embedding_model: str = "text-embedding-3-small"
    # Claim verification for generated answers (QA-01-R4): "rules" is free and offline; "hybrid"
    # adds a paid semantic check of each generated claim (OpenAI), only inside live answers.
    claim_verifier: Literal["rules", "hybrid"] = "rules"
    openai_verifier_model: str = "gpt-5.4-mini"
    openai_monthly_cap_usd: Decimal | None = None
    # Live AI answers (Phase E-02). Off unless every limit below is set, activation is approved
    # and an independent review is referenced. Values come from the private environment only.
    live_activation: Literal["off", "approved"] = "off"
    independent_review_ref: str | None = None
    openai_total_cap_usd: Decimal | None = None
    # Per-learner rolling 24-hour limit (historically named "session"): the learner's spend over
    # the last 24 hours, whatever their client sessions (server-defined; see ai_ledger).
    openai_session_cap_usd: Decimal | None = None
    ai_answers_per_learner_per_day: int | None = None
    ai_concurrent_answers: int | None = None
    openai_max_input_tokens: int | None = None
    qdrant_path: str | None = None
    # The shared corpus index (Qdrant server): passages embedded there are not embedded again.
    corpus_qdrant_url: str | None = None
    local_embedding_snapshot: str | None = None
    # Where the question embedder runs. "mps" (Apple GPU) and "auto" are experimental for
    # serving; "cpu" is the supported default and the recovery setting (restart to change).
    local_embedding_device: Literal["cpu", "mps", "auto"] = "cpu"
    # Optional pinned local cross-encoder (BAAI/bge-reranker-v2-m3) for reranking and
    # answerability in the multilingual pipeline; it needs the local embedding snapshot too.
    local_reranker_snapshot: str | None = None
    # Optional pinned local multilingual NLI model for false-premise detection (F-02).
    local_entailment_snapshot: str | None = None
    # F-03: OpenAI vision for a photo the learner chooses to send after weak local OCR. Off by
    # default; "approved" needs the full live AI gate (activation, review, every limit).
    photo_vision: Literal["off", "approved"] = "off"
    # H-01 AppLink (Banglalink telecom APIs). Credentials come from the private environment
    # only. Callbacks are served only when a callback token is set (an unguessable path
    # segment registered in the AppLink portal); outbound SMS/USSD is sent only when
    # applink_send is "on" AND credentials are present - otherwise replies are recorded as
    # not sent, never faked as delivered.
    applink_application_id: str | None = None
    applink_password: SecretStr | None = None
    applink_api_base: str = "https://api.applink.com.bd"
    applink_callback_token: SecretStr | None = None
    applink_allowed_ips: str | None = None  # comma-separated IPs/CIDRs of AppLink egress
    applink_send: Literal["off", "on"] = "off"
    applink_short_code: str | None = None  # as assigned in the portal (display only)
    applink_sms_keyword: str | None = None
    applink_ussd_code: str | None = None
    applink_daily_mt_limit: int = Field(default=300, ge=0, le=100_000)
    # Evidence passages per question (hybrid retrieval). Fewer reads cleaner in a demo.
    retrieval_k: int = Field(default=4, ge=1, le=10)
    # D-03: the AI Teacher's per-turn budget for retrieval, ranking and checks. A warm turn takes
    # about 0.2-2.5 s; on a busy presentation machine (emulator, builds) turns reached 16-17 s,
    # so a demo may raise it. Bounded so a stuck turn always ends with a retryable 504. It covers
    # the turn's work, not admission queueing (up to 6 s); the app waits longer than both
    # (ADHYAY_TURN_TIMEOUT_SECONDS: default 25, demo 40 with a 30 s budget).
    tutor_turn_timeout_seconds: float = Field(default=15.0, ge=5.0, le=45.0)
    # Workstream H: ADHYAY_TUTOR=local_llm explains from the retrieved passages with a model on
    # this machine (Ollama on loopback only), checked sentence by sentence with the local NLI
    # model; any failure or a late reply falls back to the textbook's own words.
    local_llm_model: str = "qwen3.5:2b"  # docs/v2/flagship/eval/GENERATIVE-BENCH.md
    local_llm_url: str = "http://127.0.0.1:11434"
    # Generation plus checks, inside the turn budget (which also covers retrieval).
    local_llm_timeout_seconds: float = Field(default=20.0, ge=2.0, le=40.0)
    local_llm_keep_alive: str = "30s"  # short on a busy machine; longer for a demo
    local_llm_max_tokens: int = Field(default=500, ge=64, le=1200)
    # Content-addressed store for real book PDFs (see sources.BLOB_DIR). Unset: inline only.
    blob_dir: str | None = None
    # Who this deployment serves. A source is shown only under a display grant whose audience
    # covers it; unset means the widest audience, so only grants for all learners apply.
    audience: Literal["project_team", "pilot_testers", "all_learners"] = "all_learners"

    @model_validator(mode="after")
    def paid_calls_are_capped(self):
        from services.api.openai_tutor import PRICING

        paid = (
            self.tutor == "openai" or self.embedder == "openai" or self.claim_verifier == "hybrid"
        )
        if paid:
            if self.openai_api_key is None or not self.openai_api_key.get_secret_value():
                raise ValueError("OpenAI requires ADHYAY_OPENAI_API_KEY")
            if self.openai_monthly_cap_usd is None or self.openai_monthly_cap_usd <= 0:
                raise ValueError("OpenAI requires a positive ADHYAY_OPENAI_MONTHLY_CAP_USD")
            models = [self.openai_model, self.openai_embedding_model]
            if self.claim_verifier == "hybrid":
                models.append(self.openai_verifier_model)
            for model in models:
                if model not in PRICING:
                    raise ValueError(f"No verified price for {model}")
        elif self.openai_api_key is not None:
            raise ValueError("OpenAI key set but no OpenAI feature enabled")
        if self.photo_vision == "approved" and self.tutor != "openai":
            raise ValueError("Photo vision needs the live OpenAI configuration and its gate")
        if self.claim_verifier == "hybrid" and self.tutor != "openai":
            raise ValueError(
                "The hybrid claim verifier checks generated answers: it needs ADHYAY_TUTOR=openai"
            )
        if self.tutor == "local_llm" and not (
            self.retrieval == "multilingual" and self.local_entailment_snapshot
        ):
            raise ValueError("The local AI Teacher needs multilingual retrieval and the NLI model")
        if self.tutor == "local_llm" and (
            self.local_llm_timeout_seconds + 3 > self.tutor_turn_timeout_seconds
        ):
            raise ValueError("The local model's budget must leave time for retrieval in the turn")
        if self.tutor == "openai" and self.retrieval not in ("hybrid", "multilingual"):
            raise ValueError("The OpenAI tutor needs hybrid or multilingual retrieval")
        if paid:
            # RC3: every paid path (generation, claim verification, embeddings) needs the full
            # live gate: activation, an independent review reference and every limit. Embeddings
            # never pass it (live answers use the evaluated hash embedder).
            self.live_limits()
        return self

    def live_limits(self):
        """The validated runtime limits for live answers; any gap refuses paid execution."""
        from services.api.ai_ledger import Limits

        if self.live_activation != "approved" or not (self.independent_review_ref or "").strip():
            raise ValueError(
                "Live AI answers need ADHYAY_LIVE_ACTIVATION=approved and ADHYAY_INDEPENDENT_REVIEW_REF"
            )
        if self.embedder != "hash":
            raise ValueError("Live AI answers use the evaluated retrieval (hash embedder)")
        caps = (self.openai_total_cap_usd, self.openai_monthly_cap_usd, self.openai_session_cap_usd)
        counts = (self.ai_answers_per_learner_per_day, self.ai_concurrent_answers,
                  self.openai_max_input_tokens)  # fmt: skip
        if any(v is None or v <= 0 for v in caps + counts):
            raise ValueError("Live AI answers need every spending limit set to a positive value")
        total, monthly, session = caps
        if not session <= monthly <= total:
            raise ValueError("Spending limits must satisfy session <= monthly <= total")
        limits = Limits(
            total_usd=total, monthly_usd=monthly, session_usd=session,
            answers_per_day=self.ai_answers_per_learner_per_day,
            concurrent=self.ai_concurrent_answers, max_input_tokens=self.openai_max_input_tokens,
            generation_model=self.openai_model, generation_output_tokens=800,
            verifier_model=self.openai_verifier_model if self.claim_verifier == "hybrid" else None,
            verifier_output_tokens=200,
        )  # fmt: skip
        if limits.answer_worst_case() > session:
            raise ValueError("The session limit cannot cover one answer's worst case")
        return limits

    @model_validator(mode="after")
    def applink_is_configured_together(self):
        import re

        if self.applink_send == "on" and not (
            self.applink_application_id and self.applink_password
        ):
            raise ValueError("AppLink sending needs ADHYAY_APPLINK_APPLICATION_ID and _PASSWORD")
        if self.applink_application_id and not re.fullmatch(
            r"APP_[0-9]{6}", self.applink_application_id
        ):
            raise ValueError("AppLink application ids look like APP_000001")
        token = self.applink_callback_token
        if token is not None and not re.fullmatch(
            r"[A-Za-z0-9_-]{24,128}", token.get_secret_value()
        ):
            raise ValueError("The AppLink callback token must be 24-128 URL-safe characters")
        if not self.applink_api_base.startswith("https://"):
            raise ValueError("AppLink must be called over HTTPS")
        return self

    @model_validator(mode="after")
    def identity_environment(self):
        import re

        if self.auth_mode != "disabled":
            if not self.firebase_project_id or not re.fullmatch(
                r"[a-z][a-z0-9-]{4,62}", self.firebase_project_id
            ):
                raise ValueError("Authentication requires an explicit Firebase project ID")
        if self.auth_mode == "firebase_emulator":
            if self.env == "production" or "env" not in self.model_fields_set:
                raise ValueError("Emulator authentication requires explicit development/test")
            if not self.firebase_project_id.startswith("demo-"):
                raise ValueError("Emulator authentication requires an isolated demo- project")
            if (
                not self.auth_emulator_host
                or not re.fullmatch(r"127\.0\.0\.1:[0-9]{1,5}", self.auth_emulator_host)
                or not 1 <= int(self.auth_emulator_host.rsplit(":", 1)[1]) <= 65535
            ):
                raise ValueError("Auth Emulator must be an explicit IPv4 loopback host:port")
        elif self.auth_emulator_host is not None:
            raise ValueError("Emulator configuration forbidden outside emulator authentication")
        return self

    @model_validator(mode="after")
    def learning_routes_need_identity(self):
        # Automated tests inject a verifier instead (create_app allows that only in env=test).
        if self.learning_routes and self.auth_mode == "disabled" and self.env != "test":
            raise ValueError("Learning routes require configured authentication")
        if self.learning_routes and self.env == "production" and self.auth_mode != "firebase":
            raise ValueError("Production learning routes require Firebase authentication")
        return self

    @model_validator(mode="after")
    def production_has_no_demo(self):
        if self.demo_enabled and "env" not in self.model_fields_set:
            raise ValueError("Demo requires an explicitly selected development/test environment")
        if self.env == "production" and self.demo_enabled:
            raise ValueError("Demo is forbidden in production")
        return self

    @classmethod
    def from_env(cls, environ: Mapping[str, str] = os.environ) -> "Settings":
        prefix = "ADHYAY_"
        values = {
            k.removeprefix(prefix).lower(): v for k, v in environ.items() if k.startswith(prefix)
        }
        if "FIREBASE_AUTH_EMULATOR_HOST" in environ:
            values["auth_emulator_host"] = environ["FIREBASE_AUTH_EMULATOR_HOST"]
        return cls.model_validate(values)
