"""real books: content-addressed PDF store, OCR text provenance, up to 2000 pages

Revision ID: 0005
Revises: 0004
Create Date: 2026-11-27 02:00:00
"""

import sqlalchemy as sa
from alembic import op

revision = "0005"
down_revision = "0004"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "source_revisions",
        sa.Column("pdf_store", sa.String(length=16), server_default="inline", nullable=False),
    )
    op.add_column(
        "source_revisions",
        sa.Column(
            "source_kind", sa.String(length=32), server_default="synthetic_fixture", nullable=False
        ),
    )
    op.add_column(
        "source_revisions",
        sa.Column("text_source", sa.String(length=16), server_default="pdf_text", nullable=False),
    )
    op.add_column("source_revisions", sa.Column("origin_url", sa.String(length=500), nullable=True))
    op.alter_column("source_revisions", "pdf_bytes", existing_type=sa.LargeBinary(), nullable=True)
    op.drop_constraint(op.f("ck_source_revisions_pdf_size"), "source_revisions", type_="check")
    op.drop_constraint(op.f("ck_source_revisions_page_count"), "source_revisions", type_="check")
    op.create_check_constraint(
        op.f("ck_source_revisions_page_count"),
        "source_revisions",
        "pdf_page_count BETWEEN 1 AND 2000",
    )
    op.create_check_constraint(
        op.f("ck_source_revisions_pdf_storage"),
        "source_revisions",
        "(pdf_store = 'inline' AND pdf_bytes IS NOT NULL AND octet_length(pdf_bytes) <= 262144)"
        " OR (pdf_store = 'blob' AND pdf_bytes IS NULL)",
    )
    op.create_check_constraint(
        op.f("ck_source_revisions_source_kind"),
        "source_revisions",
        "source_kind IN ('synthetic_fixture', 'official_pdf')",
    )
    op.create_check_constraint(
        op.f("ck_source_revisions_text_source"),
        "source_revisions",
        "text_source IN ('pdf_text', 'ocr')",
    )
    op.create_check_constraint(
        op.f("ck_source_revisions_text_layer_inline"),
        "source_revisions",
        "text_source = 'ocr' OR pdf_store = 'inline'",
    )
    op.create_check_constraint(
        op.f("ck_source_revisions_origin"),
        "source_revisions",
        "source_kind = 'synthetic_fixture' OR origin_url IS NOT NULL",
    )


def downgrade() -> None:
    # Real books cannot fit the old inline-only schema: refuse rather than drop their rows.
    bind = op.get_bind()
    if bind.execute(
        sa.text("SELECT count(*) FROM source_revisions WHERE pdf_store = 'blob'")
    ).scalar():
        raise RuntimeError("blob-stored books exist; remove them before downgrading")
    for name in (
        "origin",
        "text_layer_inline",
        "text_source",
        "source_kind",
        "pdf_storage",
        "page_count",
    ):
        op.drop_constraint(op.f(f"ck_source_revisions_{name}"), "source_revisions", type_="check")
    op.create_check_constraint(
        op.f("ck_source_revisions_page_count"),
        "source_revisions",
        "pdf_page_count BETWEEN 1 AND 10",
    )
    op.create_check_constraint(
        op.f("ck_source_revisions_pdf_size"),
        "source_revisions",
        "octet_length(pdf_bytes) <= 262144",
    )
    op.alter_column("source_revisions", "pdf_bytes", existing_type=sa.LargeBinary(), nullable=False)
    for column in ("origin_url", "text_source", "source_kind", "pdf_store"):
        op.drop_column("source_revisions", column)
