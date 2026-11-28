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
    # Before 0010 every redistribution grant allowed offline packs. A grant recorded since
    # with offline packs off (PDF download only) would silently gain them, and a later
    # upgrade would write that broadening back into the record. Refuse instead, before
    # anything changes; revoked grants count too, since their record must stay true.
    narrower = (
        op.get_bind()
        .exec_driver_sql(
            "SELECT count(*) FROM source_grants WHERE use = 'redistribution' AND NOT offline_packs"
        )
        .scalar()
    )
    if narrower:
        raise RuntimeError(
            f"{narrower} redistribution grants do not allow offline packs; downgrading below "
            "0010 would broaden them. Keep 0010, or have the owner revoke them first"
        )
    op.drop_column("source_grants", "offline_packs")
