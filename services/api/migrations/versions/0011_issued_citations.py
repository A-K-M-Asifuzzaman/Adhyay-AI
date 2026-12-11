"""issued citations and an aggregate excerpt allowance

Revision ID: 0011
Revises: 0010
Create Date: 2026-11-29 18:00:00
"""

import sqlalchemy as sa
from alembic import op

revision = "0011"
down_revision = "0010"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "issued_citations",
        sa.Column("turn_id", sa.String(128), nullable=False),
        sa.Column("citation_id", sa.String(128), nullable=False),
        sa.Column("owner_uid", sa.String(128), nullable=False),
        sa.Column("revision_id", sa.String(128), nullable=False),
        sa.Column("quote_chars", sa.Integer(), nullable=False),
        sa.Column(
            "issued_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False
        ),
        sa.ForeignKeyConstraint(
            ["turn_id"],
            ["tutor_turns.id"],
            name=op.f("fk_issued_citations_turn_id_tutor_turns"),
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("turn_id", "citation_id", name=op.f("pk_issued_citations")),
    )
    op.create_index(
        "ix_issued_citations_owner_citation", "issued_citations", ["owner_uid", "citation_id"]
    )
    op.create_index(
        "ix_issued_citations_owner_revision",
        "issued_citations",
        ["owner_uid", "revision_id", "issued_at"],
    )
    op.add_column(
        "source_grants", sa.Column("max_total_excerpt_chars", sa.Integer(), nullable=True)
    )
    op.create_check_constraint(
        op.f("ck_source_grants_excerpt_total"),
        "source_grants",
        "max_total_excerpt_chars IS NULL OR max_total_excerpt_chars > 0",
    )


def downgrade() -> None:
    bind = op.get_bind()
    stated = bind.exec_driver_sql(
        "SELECT count(*) FROM source_grants WHERE max_total_excerpt_chars IS NOT NULL"
    ).scalar()
    if stated:
        # Dropping the column would lose a holder's stated allowance; the default that would
        # replace it may be larger.
        raise RuntimeError(
            f"{stated} grants state an aggregate excerpt allowance; downgrading would drop it"
        )
    issued = bind.exec_driver_sql("SELECT count(*) FROM issued_citations").scalar()
    if issued:
        # The record of what each learner was given: dropping it would reset every
        # excerpt allowance and every issued-only citation check.
        raise RuntimeError(
            f"{issued} issued citations are recorded; downgrading would discard them"
        )
    op.drop_constraint(op.f("ck_source_grants_excerpt_total"), "source_grants", type_="check")
    op.drop_column("source_grants", "max_total_excerpt_chars")
    op.drop_index("ix_issued_citations_owner_revision", table_name="issued_citations")
    op.drop_index("ix_issued_citations_owner_citation", table_name="issued_citations")
    op.drop_table("issued_citations")
