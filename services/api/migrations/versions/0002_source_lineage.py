"""source lineage and deterministic tutor slice

Revision ID: 0002
Revises: 0001
Create Date: 2026-10-30 11:39:52.287022
"""

import sqlalchemy as sa
from alembic import op

revision = "0002"
down_revision = "0001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "source_revisions",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("book_id", sa.String(length=128), nullable=False),
        sa.Column("edition_id", sa.String(length=128), nullable=False),
        sa.Column("grade_id", sa.String(length=32), nullable=False),
        sa.Column("subject_id", sa.String(length=128), nullable=False),
        sa.Column("subject_title", sa.String(length=200), nullable=False),
        sa.Column("title", sa.String(length=200), nullable=False),
        sa.Column("medium", sa.String(length=16), nullable=False),
        sa.Column("source_sha256", sa.String(length=64), nullable=False),
        sa.Column("pdf_page_count", sa.Integer(), nullable=False),
        sa.Column("pdf_bytes", sa.LargeBinary(), nullable=False),
        sa.Column("approved", sa.Boolean(), nullable=False),
        sa.CheckConstraint(
            "medium IN ('bangla', 'english')", name=op.f("ck_source_revisions_medium")
        ),
        sa.CheckConstraint(
            "octet_length(pdf_bytes) <= 262144", name=op.f("ck_source_revisions_pdf_size")
        ),
        sa.CheckConstraint(
            "pdf_page_count BETWEEN 1 AND 10", name=op.f("ck_source_revisions_page_count")
        ),
        sa.ForeignKeyConstraint(
            ["grade_id"], ["grades.id"], name=op.f("fk_source_revisions_grade_id_grades")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_source_revisions")),
        sa.UniqueConstraint(
            "book_id", "edition_id", "id", name=op.f("uq_source_revisions_book_id")
        ),
    )
    op.create_index(
        op.f("ix_source_revisions_book_id"), "source_revisions", ["book_id"], unique=False
    )
    op.create_table(
        "source_chapters",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("revision_id", sa.String(length=128), nullable=False),
        sa.Column("title", sa.String(length=200), nullable=False),
        sa.Column("ordinal", sa.Integer(), nullable=False),
        sa.CheckConstraint("ordinal >= 0", name=op.f("ck_source_chapters_ordinal")),
        sa.ForeignKeyConstraint(
            ["revision_id"],
            ["source_revisions.id"],
            name=op.f("fk_source_chapters_revision_id_source_revisions"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_source_chapters")),
        sa.UniqueConstraint("id", "revision_id", name=op.f("uq_source_chapters_id")),
        sa.UniqueConstraint("revision_id", "ordinal", name=op.f("uq_source_chapters_revision_id")),
    )
    op.create_table(
        "tutor_sessions",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("owner_uid", sa.String(length=128), nullable=False),
        sa.Column("revision_id", sa.String(length=128), nullable=False),
        sa.Column("scope", sa.JSON(), nullable=False),
        sa.Column("mode", sa.String(length=32), nullable=False),
        sa.Column("idempotency_key", sa.String(length=128), nullable=False),
        sa.Column("fingerprint", sa.String(length=64), nullable=False),
        sa.Column("response", sa.JSON(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["revision_id"],
            ["source_revisions.id"],
            name=op.f("fk_tutor_sessions_revision_id_source_revisions"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_tutor_sessions")),
        sa.UniqueConstraint(
            "owner_uid", "idempotency_key", name=op.f("uq_tutor_sessions_owner_uid")
        ),
    )
    op.create_index(
        op.f("ix_tutor_sessions_owner_uid"), "tutor_sessions", ["owner_uid"], unique=False
    )
    op.create_table(
        "source_pages",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("chapter_id", sa.String(length=128), nullable=False),
        sa.Column("revision_id", sa.String(length=128), nullable=False),
        sa.Column("section_id", sa.String(length=128), nullable=False),
        sa.Column("section_title", sa.String(length=200), nullable=False),
        sa.Column("pdf_page_index", sa.Integer(), nullable=False),
        sa.Column("printed_page_label", sa.String(length=32), nullable=False),
        sa.Column("original_text", sa.Text(), nullable=False),
        sa.Column("text_sha256", sa.String(length=64), nullable=False),
        sa.Column("extraction_method", sa.String(length=100), nullable=False),
        sa.Column("confidence", sa.Float(), nullable=True),
        sa.Column("representation", sa.String(length=16), nullable=False),
        sa.CheckConstraint(
            "confidence IS NULL OR confidence BETWEEN 0 AND 1",
            name=op.f("ck_source_pages_confidence"),
        ),
        sa.CheckConstraint(
            "length(original_text) <= 100000", name=op.f("ck_source_pages_text_size")
        ),
        sa.CheckConstraint("pdf_page_index >= 0", name=op.f("ck_source_pages_page_index")),
        sa.ForeignKeyConstraint(
            ["chapter_id", "revision_id"],
            ["source_chapters.id", "source_chapters.revision_id"],
            name=op.f("fk_source_pages_chapter_id_source_chapters"),
        ),
        sa.ForeignKeyConstraint(
            ["revision_id"],
            ["source_revisions.id"],
            name=op.f("fk_source_pages_revision_id_source_revisions"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_source_pages")),
        sa.UniqueConstraint(
            "revision_id", "pdf_page_index", name=op.f("uq_source_pages_revision_id")
        ),
        sa.UniqueConstraint("section_id", name=op.f("uq_source_pages_section_id")),
    )
    op.create_table(
        "tutor_turns",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("session_id", sa.String(length=128), nullable=False),
        sa.Column("idempotency_key", sa.String(length=128), nullable=False),
        sa.Column("fingerprint", sa.String(length=64), nullable=False),
        sa.Column("response", sa.JSON(), nullable=False),
        sa.Column("events", sa.JSON(), nullable=False),
        sa.Column("usage", sa.JSON(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["session_id"],
            ["tutor_sessions.id"],
            name=op.f("fk_tutor_turns_session_id_tutor_sessions"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_tutor_turns")),
        sa.UniqueConstraint(
            "session_id", "idempotency_key", name=op.f("uq_tutor_turns_session_id")
        ),
    )
    op.create_index(op.f("ix_tutor_turns_session_id"), "tutor_turns", ["session_id"], unique=False)
    op.create_table(
        "source_blocks",
        sa.Column("id", sa.String(length=128), nullable=False),
        sa.Column("page_id", sa.String(length=128), nullable=False),
        sa.Column("ordinal", sa.Integer(), nullable=False),
        sa.Column("kind", sa.String(length=16), nullable=False),
        sa.Column("span_start", sa.Integer(), nullable=False),
        sa.Column("span_end", sa.Integer(), nullable=False),
        sa.Column("citation_id", sa.String(length=128), nullable=False),
        sa.CheckConstraint(
            "kind IN ('heading','paragraph','pdf_fallback')", name=op.f("ck_source_blocks_kind")
        ),
        sa.CheckConstraint("ordinal >= 0", name=op.f("ck_source_blocks_ordinal")),
        sa.CheckConstraint(
            "span_start >= 0 AND span_end > span_start", name=op.f("ck_source_blocks_span")
        ),
        sa.ForeignKeyConstraint(
            ["page_id"], ["source_pages.id"], name=op.f("fk_source_blocks_page_id_source_pages")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_source_blocks")),
        sa.UniqueConstraint("citation_id", name=op.f("uq_source_blocks_citation_id")),
        sa.UniqueConstraint("page_id", "ordinal", name=op.f("uq_source_blocks_page_id")),
    )


def downgrade() -> None:
    op.drop_table("source_blocks")
    op.drop_index(op.f("ix_tutor_turns_session_id"), table_name="tutor_turns")
    op.drop_table("tutor_turns")
    op.drop_table("source_pages")
    op.drop_index(op.f("ix_tutor_sessions_owner_uid"), table_name="tutor_sessions")
    op.drop_table("tutor_sessions")
    op.drop_table("source_chapters")
    op.drop_index(op.f("ix_source_revisions_book_id"), table_name="source_revisions")
    op.drop_table("source_revisions")
