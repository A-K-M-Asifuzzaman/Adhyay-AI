"""source authorisation: technical status and per-use rights, separate from publication

Revision ID: 0007
Revises: 0006
Create Date: 2026-11-28 15:00:00
"""

import sqlalchemy as sa
from alembic import op

revision = "0007"
down_revision = "0006"
branch_labels = None
depends_on = None

RIGHTS = (
    "rights_local_processing",
    "rights_third_party_ai",
    "rights_student_display",
    "rights_redistribution",
)


def upgrade() -> None:
    op.add_column(
        "source_revisions",
        sa.Column("technical_status", sa.String(32), nullable=False, server_default="needs_review"),
    )
    for column in RIGHTS:
        op.add_column(
            "source_revisions",
            sa.Column(column, sa.String(16), nullable=False, server_default="pending"),
        )
        op.create_check_constraint(
            op.f(f"ck_source_revisions_{column}"),
            "source_revisions",
            f"{column} IN ('pending', 'granted', 'denied')",
        )
    op.add_column("source_revisions", sa.Column("rights_evidence", sa.Text(), nullable=True))
    op.create_check_constraint(
        op.f("ck_source_revisions_technical_status"),
        "source_revisions",
        "technical_status IN ('discovered', 'downloaded', 'extracted', 'needs_review',"
        " 'technically_validated')",
    )
    # Self-authored project content: written by the team, so every use is the team's own.
    # Official books keep the defaults (needs_review, all rights pending).
    op.execute(
        "UPDATE source_revisions SET technical_status = 'technically_validated',"
        " rights_local_processing = 'granted', rights_third_party_ai = 'granted',"
        " rights_student_display = 'granted', rights_redistribution = 'granted',"
        " rights_evidence = 'Self-authored project content (synthetic fixture)'"
        " WHERE source_kind = 'synthetic_fixture'"
    )


def downgrade() -> None:
    op.drop_constraint(
        op.f("ck_source_revisions_technical_status"), "source_revisions", type_="check"
    )
    op.drop_column("source_revisions", "rights_evidence")
    for column in RIGHTS:
        op.drop_constraint(op.f(f"ck_source_revisions_{column}"), "source_revisions", type_="check")
        op.drop_column("source_revisions", column)
    op.drop_column("source_revisions", "technical_status")
