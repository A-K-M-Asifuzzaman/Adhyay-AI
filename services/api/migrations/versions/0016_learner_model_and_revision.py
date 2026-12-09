"""Learner model (BKT), study plans, notes and flashcards; true/false and fill-in-the-blank
questions with a review status; adaptive selection (F-04, F-05, F-06)."""

import sqlalchemy as sa
from alembic import op

revision = "0016"
down_revision = "0015"
branch_labels = None
depends_on = None

OLD_KIND = (
    "(kind = 'mcq' AND correct_option_id IS NOT NULL) "
    "OR (kind IN ('numeric', 'short_answer') AND answer IS NOT NULL)"
)
NEW_KIND = (
    "(kind IN ('mcq', 'true_false') AND correct_option_id IS NOT NULL) "
    "OR (kind IN ('numeric', 'short_answer', 'fill_blank') AND answer IS NOT NULL)"
)
TS = sa.DateTime(timezone=True)


def upgrade() -> None:
    op.drop_constraint(op.f("ck_practice_questions_kind"), "practice_questions", type_="check")
    op.create_check_constraint(op.f("ck_practice_questions_kind"), "practice_questions", NEW_KIND)
    op.add_column(
        "practice_questions",
        sa.Column(
            "review_status",
            sa.String(length=24),
            nullable=False,
            server_default="developer_checked",
        ),
    )
    op.create_check_constraint(
        op.f("ck_practice_questions_review_status"),
        "practice_questions",
        "review_status IN ('draft', 'developer_checked', 'teacher_reviewed', 'rejected')",
    )
    op.add_column(
        "practice_assessments",
        sa.Column("selection", sa.String(length=16), nullable=False, server_default="random"),
    )
    op.create_table(
        "knowledge_states",
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("revision_id", sa.String(length=128), nullable=False),
        sa.Column("concept_id", sa.String(length=128), nullable=False),
        sa.Column("chapter_id", sa.String(length=128), nullable=False),
        sa.Column("p_mastery", sa.Float(), nullable=False),
        sa.Column("answers", sa.Integer(), nullable=False),
        sa.Column("correct", sa.Integer(), nullable=False),
        sa.Column("updated_at", TS, nullable=False),
        sa.ForeignKeyConstraint(
            ["revision_id"],
            ["source_revisions.id"],
            name=op.f("fk_knowledge_states_revision_id_source_revisions"),
        ),
        sa.PrimaryKeyConstraint(
            "owner_uid", "revision_id", "concept_id", name=op.f("pk_knowledge_states")
        ),
    )
    op.create_table(
        "knowledge_events",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("attempt_id", sa.String(length=128), nullable=False),
        sa.Column("question_id", sa.String(length=128), nullable=False),
        sa.Column("revision_id", sa.String(length=128), nullable=False),
        sa.Column("chapter_id", sa.String(length=128), nullable=False),
        sa.Column("concept_id", sa.String(length=128), nullable=False),
        sa.Column("kind", sa.String(length=16), nullable=False),
        sa.Column("difficulty", sa.String(length=16), nullable=False),
        sa.Column("correct", sa.Boolean(), nullable=False),
        sa.Column("p_before", sa.Float(), nullable=False),
        sa.Column("p_after", sa.Float(), nullable=False),
        sa.Column("created_at", TS, nullable=False),
        sa.ForeignKeyConstraint(
            ["attempt_id"],
            ["practice_attempts.id"],
            name=op.f("fk_knowledge_events_attempt_id_practice_attempts"),
        ),
        sa.ForeignKeyConstraint(
            ["question_id"],
            ["practice_questions.id"],
            name=op.f("fk_knowledge_events_question_id_practice_questions"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_knowledge_events")),
    )
    op.create_index(op.f("ix_knowledge_events_owner_uid"), "knowledge_events", ["owner_uid"])
    op.create_index(op.f("ix_knowledge_events_created_at"), "knowledge_events", ["created_at"])
    op.create_table(
        "study_plans",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("revision_id", sa.String(length=128), nullable=False),
        sa.Column("chapter_ids", sa.JSON(), nullable=False),
        sa.Column("exam_date", sa.Date(), nullable=False),
        sa.Column("daily_minutes", sa.Integer(), nullable=False),
        sa.Column("weekday_minutes", sa.JSON(none_as_null=True), nullable=True),
        sa.Column("unscheduled_minutes", sa.Integer(), nullable=False),
        sa.Column("generated_at", TS, nullable=False),
        sa.Column("active", sa.Boolean(), nullable=False),
        sa.ForeignKeyConstraint(
            ["revision_id"],
            ["source_revisions.id"],
            name=op.f("fk_study_plans_revision_id_source_revisions"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_study_plans")),
    )
    op.create_index(op.f("ix_study_plans_owner_uid"), "study_plans", ["owner_uid"])
    op.create_table(
        "study_activities",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("plan_id", sa.String(length=128), nullable=False),
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("day", sa.Date(), nullable=False),
        sa.Column("position", sa.Integer(), nullable=False),
        sa.Column("kind", sa.String(length=16), nullable=False),
        sa.Column("chapter_id", sa.String(length=128), nullable=False),
        sa.Column("concept_id", sa.String(length=128), nullable=True),
        sa.Column("minutes", sa.Integer(), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False),
        sa.Column("reason_code", sa.String(length=32), nullable=False),
        sa.Column("updated_at", TS, nullable=False),
        sa.Column("note", sa.Text(), nullable=True),
        sa.CheckConstraint(
            "kind IN ('learn', 'practice', 'revise', 'mock_exam')",
            name=op.f("ck_study_activities_kind"),
        ),
        sa.CheckConstraint(
            "status IN ('planned', 'done', 'skipped')", name=op.f("ck_study_activities_status")
        ),
        sa.ForeignKeyConstraint(
            ["plan_id"], ["study_plans.id"], name=op.f("fk_study_activities_plan_id_study_plans")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_study_activities")),
    )
    op.create_index(op.f("ix_study_activities_plan_id"), "study_activities", ["plan_id"])
    op.create_index(op.f("ix_study_activities_owner_uid"), "study_activities", ["owner_uid"])
    op.create_table(
        "notes",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("revision_id", sa.String(length=128), nullable=False),
        sa.Column("chapter_id", sa.String(length=128), nullable=False),
        sa.Column("page_id", sa.String(length=128), nullable=True),
        sa.Column("quote", sa.Text(), nullable=True),
        sa.Column("body", sa.Text(), nullable=False),
        sa.Column("created_at", TS, nullable=False),
        sa.Column("updated_at", TS, nullable=False),
        sa.ForeignKeyConstraint(
            ["revision_id"],
            ["source_revisions.id"],
            name=op.f("fk_notes_revision_id_source_revisions"),
        ),
        sa.ForeignKeyConstraint(
            ["page_id"], ["source_pages.id"], name=op.f("fk_notes_page_id_source_pages")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_notes")),
    )
    op.create_index(op.f("ix_notes_owner_uid"), "notes", ["owner_uid"])
    op.create_table(
        "flashcard_decks",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("title", sa.String(length=120), nullable=False),
        sa.Column("revision_id", sa.String(length=128), nullable=True),
        sa.Column("chapter_id", sa.String(length=128), nullable=True),
        sa.Column("created_at", TS, nullable=False),
        sa.ForeignKeyConstraint(
            ["revision_id"],
            ["source_revisions.id"],
            name=op.f("fk_flashcard_decks_revision_id_source_revisions"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_flashcard_decks")),
    )
    op.create_index(op.f("ix_flashcard_decks_owner_uid"), "flashcard_decks", ["owner_uid"])
    op.create_table(
        "flashcards",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("deck_id", sa.String(length=128), nullable=False),
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("front", sa.Text(), nullable=False),
        sa.Column("back", sa.Text(), nullable=False),
        sa.Column("concept_id", sa.String(length=128), nullable=True),
        sa.Column("page_id", sa.String(length=128), nullable=True),
        sa.Column("source", sa.String(length=16), nullable=False),
        sa.Column("state", sa.String(length=16), nullable=False),
        sa.Column("stability", sa.Float(), nullable=True),
        sa.Column("difficulty", sa.Float(), nullable=True),
        sa.Column("reps", sa.Integer(), nullable=False),
        sa.Column("lapses", sa.Integer(), nullable=False),
        sa.Column("due", TS, nullable=False),
        sa.Column("last_review", TS, nullable=True),
        sa.Column("created_at", TS, nullable=False),
        sa.ForeignKeyConstraint(
            ["deck_id"], ["flashcard_decks.id"], name=op.f("fk_flashcards_deck_id_flashcard_decks")
        ),
        sa.ForeignKeyConstraint(
            ["page_id"], ["source_pages.id"], name=op.f("fk_flashcards_page_id_source_pages")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_flashcards")),
    )
    op.create_index(op.f("ix_flashcards_deck_id"), "flashcards", ["deck_id"])
    op.create_index(op.f("ix_flashcards_owner_uid"), "flashcards", ["owner_uid"])
    op.create_index(op.f("ix_flashcards_due"), "flashcards", ["due"])
    op.create_table(
        "flashcard_reviews",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("card_id", sa.String(length=128), nullable=False),
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("rating", sa.Integer(), nullable=False),
        sa.Column("reviewed_at", TS, nullable=False),
        sa.Column("elapsed_days", sa.Float(), nullable=False),
        sa.Column("scheduled_days", sa.Float(), nullable=False),
        sa.Column("stability", sa.Float(), nullable=False),
        sa.Column("difficulty", sa.Float(), nullable=False),
        sa.Column("duration_ms", sa.Integer(), nullable=False),
        sa.ForeignKeyConstraint(
            ["card_id"], ["flashcards.id"], name=op.f("fk_flashcard_reviews_card_id_flashcards")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_flashcard_reviews")),
    )
    op.create_index(op.f("ix_flashcard_reviews_card_id"), "flashcard_reviews", ["card_id"])
    op.create_index(op.f("ix_flashcard_reviews_owner_uid"), "flashcard_reviews", ["owner_uid"])
    op.create_index(op.f("ix_flashcard_reviews_reviewed_at"), "flashcard_reviews", ["reviewed_at"])


def downgrade() -> None:
    for table in (
        "flashcard_reviews",
        "flashcards",
        "flashcard_decks",
        "notes",
        "study_activities",
        "study_plans",
        "knowledge_events",
        "knowledge_states",
    ):
        op.drop_table(table)
    op.drop_column("practice_assessments", "selection")
    op.drop_constraint(
        op.f("ck_practice_questions_review_status"), "practice_questions", type_="check"
    )
    op.drop_column("practice_questions", "review_status")
    op.drop_constraint(op.f("ck_practice_questions_kind"), "practice_questions", type_="check")
    op.execute(
        "DELETE FROM practice_answers WHERE question_id IN (SELECT id FROM practice_questions "
        "WHERE kind IN ('true_false', 'fill_blank'))"
    )
    op.execute("DELETE FROM practice_questions WHERE kind IN ('true_false', 'fill_blank')")
    op.create_check_constraint(op.f("ck_practice_questions_kind"), "practice_questions", OLD_KIND)
