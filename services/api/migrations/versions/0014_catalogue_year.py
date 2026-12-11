"""Store the academic year of each immutable book revision."""

import sqlalchemy as sa
from alembic import op

revision = "0014"
down_revision = "0013"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "source_revisions",
        sa.Column("edition_year", sa.Integer(), nullable=False, server_default="2026"),
    )
    op.execute(
        "UPDATE source_revisions SET edition_year = right(edition_id, 4)::integer "
        "WHERE edition_id ~ '-(20[0-9]{2}|2100)$'"
    )
    op.create_check_constraint(
        op.f("ck_source_revisions_edition_year"),
        "source_revisions",
        "edition_year BETWEEN 2000 AND 2100",
    )


def downgrade() -> None:
    op.drop_constraint(op.f("ck_source_revisions_edition_year"), "source_revisions", type_="check")
    op.drop_column("source_revisions", "edition_year")
