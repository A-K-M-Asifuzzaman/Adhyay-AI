"""source reviews: append-only audit trail of page decisions and authorisation changes

Revision ID: 0008
Revises: 0007
Create Date: 2026-11-28 17:00:00
"""

import sqlalchemy as sa
from alembic import op

revision = "0008"
down_revision = "0007"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "source_reviews",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("revision_id", sa.String(128), nullable=False),
        sa.Column("pdf_page_index", sa.Integer(), nullable=True),
        sa.Column("page_text_sha256", sa.String(64), nullable=True),
        sa.Column("reviewer", sa.String(200), nullable=False),
        sa.Column("action", sa.String(32), nullable=False),
        sa.Column("correction", sa.Text(), nullable=True),
        sa.Column("changes", sa.JSON(), nullable=True),
        sa.Column("note", sa.Text(), nullable=True),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False
        ),
        sa.CheckConstraint(
            "action IN ('page_accept', 'page_correct', 'page_exclude', 'authorize')",
            name=op.f("ck_source_reviews_action"),
        ),
        sa.CheckConstraint(
            "(action = 'authorize') = (pdf_page_index IS NULL)",
            name=op.f("ck_source_reviews_page_scope"),
        ),
        sa.CheckConstraint(
            "(action = 'page_correct') = (correction IS NOT NULL)",
            name=op.f("ck_source_reviews_correction"),
        ),
        sa.ForeignKeyConstraint(
            ["revision_id"],
            ["source_revisions.id"],
            name=op.f("fk_source_reviews_revision_id_source_revisions"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_source_reviews")),
    )
    op.create_index(
        op.f("ix_source_reviews_revision_id"), "source_reviews", ["revision_id"], unique=False
    )


def downgrade() -> None:
    op.drop_index(op.f("ix_source_reviews_revision_id"), table_name="source_reviews")
    op.drop_table("source_reviews")
