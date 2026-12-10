"""Content access simplification: a learner's library of held book files (learner-copy basis),
and learner-imported PDFs as a source kind."""

import sqlalchemy as sa
from alembic import op

revision = "0019"
down_revision = "0018"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "learner_library",
        sa.Column("uid", sa.String(length=128), nullable=False),
        sa.Column("book_id", sa.String(length=128), nullable=False),
        sa.Column("source_sha256", sa.String(length=64), nullable=False),
        sa.Column("added_at", sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint("uid", "book_id", "source_sha256", name=op.f("pk_learner_library")),
    )
    op.drop_constraint("source_kind", "source_revisions", type_="check")
    op.create_check_constraint(
        "source_kind",
        "source_revisions",
        "source_kind IN ('synthetic_fixture', 'official_pdf', 'learner_import')",
    )


def downgrade() -> None:
    op.drop_constraint("source_kind", "source_revisions", type_="check")
    op.create_check_constraint(
        "source_kind", "source_revisions", "source_kind IN ('synthetic_fixture', 'official_pdf')"
    )
    op.drop_table("learner_library")
