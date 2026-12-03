"""runtime spend ledger for live AI answers (Phase E-02)

Revision ID: 0013
Revises: 0012
Create Date: 2026-12-04 12:00:00
"""

import sqlalchemy as sa
from alembic import op

revision = "0013"
down_revision = "0012"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "ai_spend",
        sa.Column("id", sa.String(length=36), nullable=False),
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("session_id", sa.String(length=36), nullable=False),
        sa.Column("turn_key", sa.String(length=128), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("month", sa.Date(), nullable=False),
        sa.Column("reserved_usd", sa.Numeric(precision=14, scale=6), nullable=False),
        sa.Column("charged_usd", sa.Numeric(precision=14, scale=6), nullable=True),
        sa.Column("state", sa.String(length=16), server_default="reserved", nullable=False),
        sa.CheckConstraint(
            "reserved_usd >= 0 AND (charged_usd IS NULL OR charged_usd >= 0)",
            name=op.f("ck_ai_spend_usd"),
        ),
        sa.CheckConstraint("state IN ('reserved', 'settled')", name=op.f("ck_ai_spend_state")),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_ai_spend")),
    )
    op.create_index("ix_ai_spend_owner_created", "ai_spend", ["owner_uid", "created_at"])
    op.create_index("ix_ai_spend_month", "ai_spend", ["month"])


def downgrade() -> None:
    op.drop_index("ix_ai_spend_month", table_name="ai_spend")
    op.drop_index("ix_ai_spend_owner_created", table_name="ai_spend")
    op.drop_table("ai_spend")
