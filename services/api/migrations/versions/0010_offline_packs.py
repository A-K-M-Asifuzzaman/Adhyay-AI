"""offline packs: a redistribution term separate from full PDF download

Revision ID: 0010
Revises: 0009
Create Date: 2026-11-29 10:00:00
"""

import sqlalchemy as sa
from alembic import op

revision = "0010"
down_revision = "0009"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "source_grants",
        sa.Column("offline_packs", sa.Boolean(), nullable=False, server_default=sa.false()),
    )
    op.alter_column("source_grants", "offline_packs", server_default=None)
    # Until now a redistribution grant always allowed offline packs; keep that meaning for the
    # grants already recorded. This schema migration is the one change made to existing grant
    # rows, so the permanence trigger is paused for it alone.
    op.execute("ALTER TABLE source_grants DISABLE TRIGGER source_grants_permanent")
    op.execute("UPDATE source_grants SET offline_packs = true WHERE use = 'redistribution'")
    op.execute("ALTER TABLE source_grants ENABLE TRIGGER source_grants_permanent")


def downgrade() -> None:
    op.drop_column("source_grants", "offline_packs")
