"""R-03: persistent AI Teacher conversations and answer feedback.

Sessions gain a learner-chosen title, a last-activity time and a deletion mark; turns keep the
learner's own question, language, mode and follow-up link (needed to show history: the answer
alone was stored before). Feedback is one row per learner per turn."""

import sqlalchemy as sa
from alembic import op

revision = "0020"
down_revision = "0019"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("tutor_sessions", sa.Column("title", sa.String(length=120), nullable=True))
    op.add_column(
        "tutor_sessions", sa.Column("updated_at", sa.DateTime(timezone=True), nullable=True)
    )
    op.add_column(
        "tutor_sessions", sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True)
    )
    op.execute("UPDATE tutor_sessions SET updated_at = created_at")
    op.create_index(
        "ix_tutor_sessions_owner_updated", "tutor_sessions", ["owner_uid", "updated_at"]
    )
    op.add_column("tutor_turns", sa.Column("question", sa.Text(), nullable=True))
    op.add_column("tutor_turns", sa.Column("language", sa.String(length=8), nullable=True))
    op.add_column("tutor_turns", sa.Column("mode", sa.String(length=32), nullable=True))
    op.add_column("tutor_turns", sa.Column("follow_up_to", sa.String(length=128), nullable=True))
    op.create_table(
        "tutor_feedback",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("turn_id", sa.String(length=128), nullable=False),
        sa.Column("rating", sa.String(length=32), nullable=False),
        sa.Column("comment", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["turn_id"],
            ["tutor_turns.id"],
            name=op.f("fk_tutor_feedback_turn_id_tutor_turns"),
            ondelete="CASCADE",
        ),  # fmt: skip
        sa.PrimaryKeyConstraint("id", name=op.f("pk_tutor_feedback")),
        sa.UniqueConstraint("owner_uid", "turn_id", name=op.f("uq_tutor_feedback_owner_uid")),
    )


def downgrade() -> None:
    op.drop_table("tutor_feedback")
    for column in ("follow_up_to", "mode", "language", "question"):
        op.drop_column("tutor_turns", column)
    op.drop_index("ix_tutor_sessions_owner_updated", table_name="tutor_sessions")
    for column in ("deleted_at", "updated_at", "title"):
        op.drop_column("tutor_sessions", column)
