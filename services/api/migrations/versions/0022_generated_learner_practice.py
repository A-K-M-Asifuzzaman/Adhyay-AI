"""Practice generated locally from a learner's own copy (flagship E).

`generated_learner_copy` questions are built by deterministic code (no model writes them) from
one sentence of the learner's copy of a book, verified by rules before storage, and belong to
that learner alone: `owner_uid` is set exactly for them, with their `provenance` (generator
version, revision, page, block, citation, checks). Their review status `auto_verified` is not
a learner-ready bank status, so no shared-bank query (practice, SMS/USSD, concept maps) sees
them; only the owner's own assessments do."""

import sqlalchemy as sa
from alembic import op

revision = "0022"
down_revision = "0021"
branch_labels = None
depends_on = None

OLD_AUTHORSHIP = "authorship IN ('self_authored_demo', 'ai_generated_grounded')"
NEW_AUTHORSHIP = (
    "authorship IN ('self_authored_demo', 'ai_generated_grounded', 'generated_learner_copy')"
)
OLD_REVIEW = (
    "review_status IN ('draft', 'developer_checked', 'machine_checked', 'teacher_reviewed',"
    " 'rejected')"
)
NEW_REVIEW = (
    "review_status IN ('draft', 'developer_checked', 'machine_checked', 'auto_verified',"
    " 'teacher_reviewed', 'rejected')"
)
OWNED = (
    "(authorship = 'generated_learner_copy') = (owner_uid IS NOT NULL AND provenance IS NOT NULL)"
)


def replace(name: str, condition: str) -> None:
    op.drop_constraint(op.f(f"ck_practice_questions_{name}"), "practice_questions", type_="check")
    op.create_check_constraint(
        op.f(f"ck_practice_questions_{name}"), "practice_questions", condition
    )


def upgrade() -> None:
    op.add_column("practice_questions", sa.Column("owner_uid", sa.String(128), nullable=True))
    op.add_column("practice_questions", sa.Column("provenance", sa.JSON(), nullable=True))
    op.create_index(op.f("ix_practice_questions_owner_uid"), "practice_questions", ["owner_uid"])
    replace("authorship", NEW_AUTHORSHIP)
    replace("review_status", NEW_REVIEW)
    op.create_check_constraint(op.f("ck_practice_questions_owned"), "practice_questions", OWNED)


def downgrade() -> None:
    gone = "SELECT id FROM practice_questions WHERE authorship = 'generated_learner_copy'"
    op.execute(f"DELETE FROM knowledge_events WHERE question_id IN ({gone})")
    op.execute(f"DELETE FROM practice_answers WHERE question_id IN ({gone})")
    op.execute("DELETE FROM practice_questions WHERE authorship = 'generated_learner_copy'")
    op.drop_constraint(op.f("ck_practice_questions_owned"), "practice_questions", type_="check")
    replace("review_status", OLD_REVIEW)
    replace("authorship", OLD_AUTHORSHIP)
    op.drop_index(op.f("ix_practice_questions_owner_uid"), "practice_questions")
    op.drop_column("practice_questions", "provenance")
    op.drop_column("practice_questions", "owner_uid")
