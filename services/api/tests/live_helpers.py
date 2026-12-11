"""Shared test helpers for live AI answers (Phase E-02). Synthetic limits, never real ones."""

from decimal import Decimal

from services.api.ai_ledger import Ledger, Limits

# Settings fields a complete live configuration needs besides the key and monthly cap.
LIVE_FIELDS = dict(live_activation="approved", independent_review_ref="test-review",
                   openai_total_cap_usd="100", openai_session_cap_usd="1",
                   ai_answers_per_learner_per_day=100, ai_concurrent_answers=100,
                   openai_max_input_tokens=12000)  # fmt: skip


def generous_ledger(sessions, verifier_model: str | None = "gpt-5.4-mini") -> Ledger:
    return Ledger(sessions, Limits(
        total_usd=Decimal(1000), monthly_usd=Decimal(1000), session_usd=Decimal(1000),
        answers_per_day=1000, concurrent=1000, max_input_tokens=12000,
        generation_model="gpt-5.4-mini", generation_output_tokens=800,
        verifier_model=verifier_model, verifier_output_tokens=200,
    ))  # fmt: skip
