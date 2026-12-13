"""Practice pilot: AI-generated questions grounded in a textbook page.

`ai_generated_grounded` questions are written by an AI model from one page of the book, then
checked by software and an independent AI review against the cited page text. Such a question
is `machine_checked`: it reaches learners, but it is NOT human-reviewed, and the wire says so
(`provenance_status = "ai_generated"`)."""

from alembic import op

revision = "0021"
down_revision = "0020"
branch_labels = None
depends_on = None

OLD_AUTHORSHIP = "authorship = 'self_authored_demo'"
NEW_AUTHORSHIP = "authorship IN ('self_authored_demo', 'ai_generated_grounded')"
OLD_REVIEW = "review_status IN ('draft', 'developer_checked', 'teacher_reviewed', 'rejected')"
NEW_REVIEW = (
    "review_status IN ('draft', 'developer_checked', 'machine_checked', 'teacher_reviewed',"
    " 'rejected')"
)


def replace(name: str, condition: str) -> None:
    op.drop_constraint(op.f(f"ck_practice_questions_{name}"), "practice_questions", type_="check")
    op.create_check_constraint(
        op.f(f"ck_practice_questions_{name}"), "practice_questions", condition
    )


def upgrade() -> None:
    replace("authorship", NEW_AUTHORSHIP)
    replace("review_status", NEW_REVIEW)


def downgrade() -> None:
    # The old constraints cannot hold AI-generated questions: remove them and what refers to
    # them (answers and learner-model events), as 0016's downgrade does for its kinds.
    gone = (
        "SELECT id FROM practice_questions WHERE authorship = 'ai_generated_grounded'"
        " OR review_status = 'machine_checked'"
    )
    op.execute(f"DELETE FROM knowledge_events WHERE question_id IN ({gone})")
    op.execute(f"DELETE FROM practice_answers WHERE question_id IN ({gone})")
    op.execute(
        "DELETE FROM practice_questions WHERE authorship = 'ai_generated_grounded'"
        " OR review_status = 'machine_checked'"
    )
    replace("review_status", OLD_REVIEW)
    replace("authorship", OLD_AUTHORSHIP)
