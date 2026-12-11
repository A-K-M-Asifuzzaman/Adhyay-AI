"""Create the grades reference table for NCTB general secondary Classes 6–10.

Revision ID: 0001
Revises:
Create Date: 2026-10-14
"""

import sqlalchemy as sa
from alembic import op

revision = "0001"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    grades = op.create_table(
        "grades",
        sa.Column("id", sa.String(32), nullable=False),
        sa.Column("numeric_grade", sa.SmallInteger(), nullable=False),
        sa.CheckConstraint("numeric_grade BETWEEN 6 AND 10", name="ck_grades_numeric_grade_range"),
        sa.PrimaryKeyConstraint("id", name="pk_grades"),
        sa.UniqueConstraint("numeric_grade", name="uq_grades_numeric_grade"),
    )
    # Structural reference data (the class range itself), not textbook content.
    op.bulk_insert(grades, [{"id": f"grade-{n}", "numeric_grade": n} for n in range(6, 11)])


def downgrade() -> None:
    op.drop_table("grades")
