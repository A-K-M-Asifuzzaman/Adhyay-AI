"""monthly OpenAI spend ledger

Revision ID: 0004
Revises: 0003
Create Date: 2026-11-26 23:30:00
"""

import sqlalchemy as sa
from alembic import op

revision = "0004"
down_revision = "0003"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "provider_spend",
        sa.Column("month", sa.Date(), nullable=False),
        sa.Column("usd", sa.Numeric(precision=14, scale=6), nullable=False),
        sa.CheckConstraint("usd >= 0", name=op.f("ck_provider_spend_usd")),
        sa.PrimaryKeyConstraint("month", name=op.f("pk_provider_spend")),
    )


def downgrade() -> None:
    op.drop_table("provider_spend")
