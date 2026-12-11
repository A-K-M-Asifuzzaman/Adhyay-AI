"""Practice question kinds (numeric, short answer) and timed exams (F-04)."""

import sqlalchemy as sa
from alembic import op

revision = "0015"
down_revision = "0014"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "practice_questions",
        sa.Column("kind", sa.String(length=16), nullable=False, server_default="mcq"),
    )
    op.add_column("practice_questions", sa.Column("answer", sa.JSON(), nullable=True))
    op.alter_column("practice_questions", "correct_option_id", nullable=True)
    op.create_check_constraint(
        op.f("ck_practice_questions_kind"),
        "practice_questions",
        "(kind = 'mcq' AND correct_option_id IS NOT NULL) "
        "OR (kind IN ('numeric', 'short_answer') AND answer IS NOT NULL)",
    )
    op.add_column(
        "practice_assessments",
        sa.Column("mode", sa.String(length=16), nullable=False, server_default="practice"),
    )
    op.add_column(
        "practice_assessments", sa.Column("time_limit_seconds", sa.Integer(), nullable=True)
    )
    op.create_check_constraint(
        op.f("ck_practice_assessments_mode"),
        "practice_assessments",
        "(mode = 'practice' AND time_limit_seconds IS NULL) "
        "OR (mode = 'exam' AND time_limit_seconds BETWEEN 60 AND 7200)",
    )
    op.add_column("practice_answers", sa.Column("given", sa.Text(), nullable=True))


def downgrade() -> None:
    op.drop_column("practice_answers", "given")
    op.drop_constraint(op.f("ck_practice_assessments_mode"), "practice_assessments", type_="check")
    op.drop_column("practice_assessments", "time_limit_seconds")
    op.drop_column("practice_assessments", "mode")
    op.drop_constraint(op.f("ck_practice_questions_kind"), "practice_questions", type_="check")
    op.execute(
        "DELETE FROM practice_answers WHERE question_id IN "
        "(SELECT id FROM practice_questions WHERE kind <> 'mcq')"
    )
    op.execute("DELETE FROM practice_questions WHERE kind <> 'mcq'")
    op.alter_column("practice_questions", "correct_option_id", nullable=False)
    op.drop_column("practice_questions", "answer")
    op.drop_column("practice_questions", "kind")
