"""Runtime spend ledger for live AI answers (Phase E-02). Persistent, atomic, fail-closed.

One row per live answer attempt, reserved for the whole answer's worst case (one generation plus
every permitted verification, each at the request-size bound) before anything is sent. Every
limit is a SUM or COUNT over these rows, checked and inserted under one PostgreSQL advisory lock,
so concurrent workers cannot overshoot and a restart loses nothing:

- total ceiling (all rows ever), monthly ceiling (rows of the current UTC month);
- learner session ceiling: the learner's rows in the last 24 h. The spending session is defined
  server-side by authenticated identity and database time, so opening new tutor sessions on the
  client does not start a fresh allowance;
- answer attempts per learner in the last 24 h;
- answers in flight across all learners (unsettled rows younger than STALE).

A row is settled to the measured cost after the answer; a call without measured usage keeps its
worst case, and a row never settled (crash, cancellation) keeps its whole reservation. Amounts
are configuration (environment), never source code.
"""

import contextvars
from contextlib import contextmanager
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from decimal import ROUND_CEILING, Decimal
from uuid import uuid4

from sqlalchemy import (
    CheckConstraint,
    Date,
    DateTime,
    Index,
    Numeric,
    String,
    func,
    select,
    text,
    update,
)
from sqlalchemy.orm import Mapped, mapped_column

from services.api.db import Base
from services.api.openai_tutor import BudgetExceeded, cost

LOCK_KEY = 0x4164687961  # one global advisory lock for reservations ("Adhya")
STALE = timedelta(
    seconds=120
)  # an unsettled row older than this no longer holds a concurrency slot
SIX = Decimal("0.000001")


class AiSpendRow(Base):
    __tablename__ = "ai_spend"
    __table_args__ = (
        CheckConstraint(
            "reserved_usd >= 0 AND (charged_usd IS NULL OR charged_usd >= 0)", name="usd"
        ),
        CheckConstraint("state IN ('reserved', 'settled')", name="state"),
        Index("ix_ai_spend_owner_created", "owner_uid", "created_at"),
        Index("ix_ai_spend_month", "month"),
    )
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128))
    session_id: Mapped[str] = mapped_column(String(36))
    turn_key: Mapped[str] = mapped_column(String(128))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    month: Mapped[date] = mapped_column(Date)
    reserved_usd: Mapped[Decimal] = mapped_column(Numeric(14, 6))
    charged_usd: Mapped[Decimal | None] = mapped_column(Numeric(14, 6), nullable=True)
    state: Mapped[str] = mapped_column(String(16), server_default="reserved")


class LimitReached(BudgetExceeded):
    """`usage_limit`: this learner's allowance; `ai_unavailable`: shared capacity or budget."""

    def __init__(self, reason: str, detail: str):
        super().__init__(detail)
        self.reason = reason


@dataclass(frozen=True)
class Limits:
    total_usd: Decimal
    monthly_usd: Decimal
    session_usd: Decimal
    answers_per_day: int
    concurrent: int
    max_input_tokens: int
    generation_model: str
    generation_output_tokens: int
    verifier_model: str | None
    verifier_output_tokens: int
    verifications_per_answer: int = 4  # OpenAITutor's schema allows at most 4 claims

    def answer_worst_case(self, price=cost) -> Decimal:
        worst = price(self.generation_model, self.max_input_tokens, self.generation_output_tokens)
        if self.verifier_model:
            worst += self.verifications_per_answer * price(
                self.verifier_model, self.max_input_tokens, self.verifier_output_tokens
            )
        return worst.quantize(SIX, rounding=ROUND_CEILING)


class Ledger:
    def __init__(self, sessions, limits: Limits, *, price=cost):
        self.sessions, self.limits, self.price = sessions, limits, price

    def reserve(self, owner_uid: str, session_id: str, turn_key: str, *, once=False) -> "Allowance":
        lim, worst = self.limits, self.limits.answer_worst_case(self.price)
        amount = func.coalesce(AiSpendRow.charged_usd, AiSpendRow.reserved_usd)
        with self.sessions() as s, s.begin():
            # ponytail: one global lock serialises reservations; fine for a classroom demo,
            # per-learner locks plus a shared-row lock if throughput ever matters.
            s.execute(select(func.pg_advisory_xact_lock(LOCK_KEY)))
            if once and s.scalar(
                select(AiSpendRow.id)
                .where(
                    AiSpendRow.owner_uid == owner_uid,
                    AiSpendRow.session_id == session_id,
                    AiSpendRow.turn_key == turn_key,
                )
                .limit(1)
            ):
                raise LimitReached("usage_limit", "shadow case already reserved")
            now = s.scalar(select(func.now()))
            day = now - timedelta(days=1)
            month = s.scalar(
                select(func.date_trunc("month", text("now() AT TIME ZONE 'UTC'")))
            ).date()
            mine = (AiSpendRow.owner_uid == owner_uid, AiSpendRow.created_at > day)

            def total(*where) -> Decimal:
                return s.scalar(select(func.coalesce(func.sum(amount), 0)).where(*where))

            if (
                s.scalar(select(func.count()).select_from(AiSpendRow).where(*mine))
                >= lim.answers_per_day
            ):
                raise LimitReached("usage_limit", "daily answer limit")
            if total(*mine) + worst > lim.session_usd:
                raise LimitReached("usage_limit", "session spending limit")
            busy = s.scalar(
                select(func.count())
                .select_from(AiSpendRow)
                .where(AiSpendRow.state == "reserved", AiSpendRow.created_at > now - STALE)
            )
            if busy >= lim.concurrent:
                raise LimitReached("ai_unavailable", "concurrency limit")
            if total(AiSpendRow.month == month) + worst > lim.monthly_usd:
                raise LimitReached("ai_unavailable", "monthly spending limit")
            if total() + worst > lim.total_usd:
                raise LimitReached("ai_unavailable", "total spending limit")
            row_id = str(uuid4())
            s.add(AiSpendRow(id=row_id, owner_uid=owner_uid, session_id=session_id,
                             turn_key=turn_key, month=month, reserved_usd=worst))  # fmt: skip
        return Allowance(self, row_id, worst)

    def settle(self, row_id: str, charged: Decimal) -> None:
        with self.sessions() as s, s.begin():
            s.execute(
                update(AiSpendRow)
                .where(AiSpendRow.id == row_id, AiSpendRow.state == "reserved")
                .values(charged_usd=charged.quantize(SIX, rounding=ROUND_CEILING), state="settled")
            )


class Allowance:
    """One answer's reservation. Paid calls draw from it with Budget.charge's contract."""

    def __init__(self, ledger: Ledger, row_id: str, reserved: Decimal):
        self.ledger, self.row_id, self.reserved = ledger, row_id, reserved
        self.committed = Decimal(0)  # measured cost, or worst case for unmeasured calls

    @contextmanager
    def charge(self, model: str, input_tokens: int, max_output_tokens: int):
        lim = self.ledger.limits
        allowed_out = (
            lim.generation_output_tokens
            if model == lim.generation_model
            else lim.verifier_output_tokens
        )
        if (
            model not in (lim.generation_model, lim.verifier_model)
            or max_output_tokens > allowed_out
        ):
            raise BudgetExceeded(model)
        if input_tokens > lim.max_input_tokens:
            raise BudgetExceeded("request larger than the input bound")
        worst = self.ledger.price(model, input_tokens, max_output_tokens).quantize(
            SIX, rounding=ROUND_CEILING
        )
        if self.committed + worst > self.reserved:
            raise BudgetExceeded("answer reservation exhausted")
        self.committed += worst
        actual: list[Decimal] = []

        def settle(i: int, o: int) -> None:
            if actual or i < 0 or o < 0 or i > input_tokens or o > max_output_tokens:
                raise ValueError("Provider usage exceeds reservation or is invalid")
            actual.append(self.ledger.price(model, i, o).quantize(SIX, rounding=ROUND_CEILING))

        yield settle
        if actual:  # measured success only; otherwise the worst case stays committed
            self.committed += actual[-1] - worst


CURRENT: contextvars.ContextVar[Allowance | None] = contextvars.ContextVar(
    "ai_allowance", default=None
)


class LedgerBudget:
    """The budget the live provider and verifier hold. Every paid call must happen inside an
    answer's reservation (`CURRENT`); outside one, nothing is sent."""

    @contextmanager
    def charge(self, model: str, input_tokens: int, max_output_tokens: int):
        allowance = CURRENT.get()
        if allowance is None:
            raise BudgetExceeded("no answer reservation")
        with allowance.charge(model, input_tokens, max_output_tokens) as settle:
            yield settle
