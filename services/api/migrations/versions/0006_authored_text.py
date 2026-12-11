"""authored text source: self-authored demonstration books rendered to PDF

Revision ID: 0006
Revises: 0005
Create Date: 2026-11-28 01:00:00
"""

from alembic import op

revision = "0006"
down_revision = "0005"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_constraint(op.f("ck_source_revisions_text_source"), "source_revisions", type_="check")
    op.drop_constraint(
        op.f("ck_source_revisions_text_layer_inline"), "source_revisions", type_="check"
    )
    op.create_check_constraint(
        op.f("ck_source_revisions_text_source"),
        "source_revisions",
        "text_source IN ('pdf_text', 'ocr', 'authored')",
    )
    op.create_check_constraint(
        op.f("ck_source_revisions_text_layer_inline"),
        "source_revisions",
        "text_source IN ('ocr', 'authored') OR pdf_store = 'inline'",
    )


def downgrade() -> None:
    bind = op.get_bind()
    if bind.exec_driver_sql(
        "SELECT count(*) FROM source_revisions WHERE text_source = 'authored'"
    ).scalar():
        raise RuntimeError("authored books exist; remove them before downgrading")
    op.drop_constraint(op.f("ck_source_revisions_text_source"), "source_revisions", type_="check")
    op.drop_constraint(
        op.f("ck_source_revisions_text_layer_inline"), "source_revisions", type_="check"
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
