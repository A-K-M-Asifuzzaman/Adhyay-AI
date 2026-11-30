"""explicit excerpt terms: an excerpts-only grant states its limits and allowance period

Revision ID: 0012
Revises: 0011
Create Date: 2026-11-30 10:00:00
"""

import sqlalchemy as sa
from alembic import op

revision = "0012"
down_revision = "0011"
branch_labels = None
depends_on = None

# Kept literally here (not imported) so this migration never changes with the model.
PERIOD = "excerpt_allowance_hours IS NULL OR excerpt_allowance_hours BETWEEN 1 AND 8784"
TERMS = (
    "use <> 'student_display'"
    " OR (full_page_display AND max_total_excerpt_chars IS NULL"
    " AND excerpt_allowance_hours IS NULL)"
    " OR (NOT full_page_display AND max_excerpt_chars IS NOT NULL"
    " AND max_total_excerpt_chars IS NOT NULL AND excerpt_allowance_hours IS NOT NULL"
    " AND max_total_excerpt_chars >= max_excerpt_chars)"
)


def upgrade() -> None:
    op.add_column("source_grants", sa.Column("excerpt_allowance_hours", sa.Integer()))
    op.create_check_constraint(op.f("ck_source_grants_excerpt_period"), "source_grants", PERIOD)
    # NOT VALID: every new grant must state complete terms, while grants recorded before stay
    # untouched as evidence. The server never serves an incomplete one (display_complete).
    op.execute(
        f"ALTER TABLE source_grants ADD CONSTRAINT ck_source_grants_excerpt_terms"
        f" CHECK ({TERMS}) NOT VALID"
    )


def downgrade() -> None:
    bind = op.get_bind()
    # Below 0012 an excerpts-only grant is served with an engineering default when its
    # holder stated no allowance, and a stated period is lost: both would broaden what is
    # served now. Refuse before anything changes; revoked grants count, their record stays.
    excerpts = bind.exec_driver_sql(
        "SELECT count(*) FROM source_grants WHERE use = 'student_display' AND NOT full_page_display"
    ).scalar()
    if excerpts:
        raise RuntimeError(
            f"{excerpts} excerpts-only display grants exist; below 0012 they could be served"
            " without the holder's stated allowance. Keep 0012"
        )
    op.drop_constraint(op.f("ck_source_grants_excerpt_terms"), "source_grants", type_="check")
    op.drop_constraint(op.f("ck_source_grants_excerpt_period"), "source_grants", type_="check")
    op.drop_column("source_grants", "excerpt_allowance_hours")
