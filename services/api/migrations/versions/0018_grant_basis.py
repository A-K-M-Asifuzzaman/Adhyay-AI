"""N-01: a grant's legal basis, the rights holder's permission or a statutory exception."""

import sqlalchemy as sa
from alembic import op

revision = "0018"
down_revision = "0017"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "source_grants",
        sa.Column("basis", sa.String(length=32), server_default="holder_grant", nullable=False),
    )
    op.create_check_constraint(
        "basis", "source_grants", "basis IN ('holder_grant', 'statutory_exception')"
    )


def downgrade() -> None:
    op.drop_constraint("basis", "source_grants", type_="check")
    op.drop_column("source_grants", "basis")
