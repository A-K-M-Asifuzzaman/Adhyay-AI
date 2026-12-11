"""conditional rights: dated, scoped grants per exact file; review roles, assignments and an
immutable audit trail

Revision ID: 0009
Revises: 0008
Create Date: 2026-11-28 21:00:00
"""

import sqlalchemy as sa
from alembic import op

revision = "0009"
down_revision = "0008"
branch_labels = None
depends_on = None

RIGHTS = (
    "rights_local_processing",
    "rights_third_party_ai",
    "rights_student_display",
    "rights_redistribution",
)
USES = ("local_processing", "third_party_ai", "student_display", "redistribution")
AUDIENCES = ("project_team", "pilot_testers", "all_learners")

# Reviews and grants are evidence: never updated (a grant may only gain its revocation) and
# never deleted, except by a deletion request carried out with `SET LOCAL adhyay.purge = 'on'`.
GUARD = """
CREATE FUNCTION adhyay_guard_audit() RETURNS trigger AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF coalesce(current_setting('adhyay.purge', true), '') = 'on' THEN RETURN OLD; END IF;
    RAISE EXCEPTION '% rows are permanent', TG_TABLE_NAME;
  END IF;
  IF TG_TABLE_NAME = 'source_grants'
     AND to_jsonb(OLD) ->> 'revoked_at' IS NULL AND to_jsonb(NEW) ->> 'revoked_at' IS NOT NULL
     AND (to_jsonb(NEW) - 'revoked_at' - 'revoked_by' - 'revocation_reason')
       = (to_jsonb(OLD) - 'revoked_at' - 'revoked_by' - 'revocation_reason') THEN
    RETURN NEW;
  END IF;
  RAISE EXCEPTION '% rows cannot be changed', TG_TABLE_NAME;
END $$ LANGUAGE plpgsql;
"""


def upgrade() -> None:
    op.create_table(
        "source_grants",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("book_id", sa.String(128), nullable=False),
        sa.Column("source_sha256", sa.String(64), nullable=False),
        sa.Column("use", sa.String(32), nullable=False),
        sa.Column("rights_holder", sa.String(200), nullable=False),
        sa.Column("evidence_reference", sa.Text(), nullable=False),
        sa.Column("effective_from", sa.DateTime(timezone=True), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("audience", sa.String(32), nullable=False),
        sa.Column("max_excerpt_chars", sa.Integer(), nullable=True),
        sa.Column("full_page_display", sa.Boolean(), nullable=False),
        sa.Column("attribution", sa.Text(), nullable=True),
        sa.Column("processors", sa.JSON(), nullable=True),
        sa.Column("pdf_download", sa.Boolean(), nullable=False),
        sa.Column("restrictions", sa.Text(), nullable=True),
        sa.Column("recorded_by", sa.String(200), nullable=False),
        sa.Column(
            "recorded_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False
        ),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("revoked_by", sa.String(200), nullable=True),
        sa.Column("revocation_reason", sa.Text(), nullable=True),
        sa.CheckConstraint(f"use IN {USES}", name=op.f("ck_source_grants_use")),
        sa.CheckConstraint(f"audience IN {AUDIENCES}", name=op.f("ck_source_grants_audience")),
        sa.CheckConstraint(
            "expires_at IS NULL OR expires_at > effective_from",
            name=op.f("ck_source_grants_window"),
        ),
        sa.CheckConstraint(
            "max_excerpt_chars IS NULL OR max_excerpt_chars > 0",
            name=op.f("ck_source_grants_excerpt"),
        ),
        sa.CheckConstraint(
            "use <> 'third_party_ai' OR processors IS NOT NULL",
            name=op.f("ck_source_grants_processors"),
        ),
        sa.CheckConstraint(
            "(revoked_at IS NULL) = (revoked_by IS NULL AND revocation_reason IS NULL)",
            name=op.f("ck_source_grants_revocation"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_source_grants")),
    )
    op.create_index(op.f("ix_source_grants_book_id"), "source_grants", ["book_id"], unique=False)

    bind = op.get_bind()
    official = bind.exec_driver_sql(
        "SELECT count(*) FROM source_revisions WHERE source_kind = 'official_pdf' AND ("
        + " OR ".join(f"{c} = 'granted'" for c in RIGHTS)
        + ")"
    ).scalar()
    if official:
        raise RuntimeError(
            "an official book has a granted right with no recorded grant evidence; record it as "
            "a grant by hand before migrating"
        )
    # Self-authored books: the same four uses they had, now as grants with no end date.
    for use, extra in (
        ("local_processing", "'project_team', false, NULL, false"),
        ("third_party_ai", "'project_team', false, '[\"openai\"]', false"),
        ("student_display", "'all_learners', true, NULL, false"),
        ("redistribution", "'all_learners', false, NULL, true"),
    ):
        bind.exec_driver_sql(
            "INSERT INTO source_grants (book_id, source_sha256, use, rights_holder,"
            " evidence_reference, effective_from, audience, full_page_display, processors,"
            " pdf_download, recorded_by)"
            f" SELECT book_id, source_sha256, '{use}',"
            " 'Adhyay project team (self-authored content)',"
            " 'Written by the project team; no third-party material',"
            " TIMESTAMPTZ '2026-01-01 00:00:00+00',"
            f" {extra}, 'migration 0009'"
            " FROM source_revisions WHERE source_kind = 'synthetic_fixture'"
            f" AND rights_{use} = 'granted'"
        )
    for column in RIGHTS:
        op.drop_constraint(op.f(f"ck_source_revisions_{column}"), "source_revisions", type_="check")
        op.drop_column("source_revisions", column)
    op.drop_column("source_revisions", "rights_evidence")

    op.add_column("source_reviews", sa.Column("role", sa.String(16), nullable=True))
    op.create_check_constraint(
        op.f("ck_source_reviews_role"),
        "source_reviews",
        "role IS NULL OR role IN ('first', 'second', 'adjudicator')",
    )
    op.create_table(
        "review_assignments",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("revision_id", sa.String(128), nullable=False),
        sa.Column("pdf_page_index", sa.Integer(), nullable=False),
        sa.Column("reviewer", sa.String(200), nullable=False),
        sa.Column("role", sa.String(16), nullable=False),
        sa.Column("stage", sa.String(64), nullable=False),
        sa.Column("assigned_by", sa.String(200), nullable=False),
        sa.Column(
            "assigned_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False
        ),
        sa.CheckConstraint(
            "role IN ('first', 'second', 'adjudicator')", name=op.f("ck_review_assignments_role")
        ),
        sa.ForeignKeyConstraint(
            ["revision_id"],
            ["source_revisions.id"],
            name=op.f("fk_review_assignments_revision_id_source_revisions"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_review_assignments")),
        sa.UniqueConstraint(
            "revision_id",
            "pdf_page_index",
            "role",
            name=op.f("uq_review_assignments_page_role"),
        ),
        sa.UniqueConstraint(
            "revision_id",
            "pdf_page_index",
            "reviewer",
            name=op.f("uq_review_assignments_page_reviewer"),
        ),
    )
    op.create_index(
        op.f("ix_review_assignments_revision_id"),
        "review_assignments",
        ["revision_id"],
        unique=False,
    )
    op.execute(GUARD)
    for table in ("source_reviews", "source_grants"):
        op.execute(
            f"CREATE TRIGGER {table}_permanent BEFORE UPDATE OR DELETE ON {table}"
            " FOR EACH ROW EXECUTE FUNCTION adhyay_guard_audit()"
        )


def downgrade() -> None:
    for table in ("source_reviews", "source_grants"):
        op.execute(f"DROP TRIGGER {table}_permanent ON {table}")
    op.execute("DROP FUNCTION adhyay_guard_audit()")
    op.drop_index(op.f("ix_review_assignments_revision_id"), table_name="review_assignments")
    op.drop_table("review_assignments")
    op.drop_constraint(op.f("ck_source_reviews_role"), "source_reviews", type_="check")
    op.drop_column("source_reviews", "role")
    op.add_column("source_revisions", sa.Column("rights_evidence", sa.Text(), nullable=True))
    for column in RIGHTS:
        op.add_column(
            "source_revisions",
            sa.Column(column, sa.String(16), nullable=False, server_default="pending"),
        )
        op.create_check_constraint(
            op.f(f"ck_source_revisions_{column}"),
            "source_revisions",
            f"{column} IN ('pending', 'granted', 'denied')",
        )
    # Only self-authored grants map back; official grants have no column form, and their
    # books return to pending (the safe direction).
    bind = op.get_bind()
    for use in USES:
        bind.exec_driver_sql(
            f"UPDATE source_revisions r SET rights_{use} = 'granted',"
            " rights_evidence = 'Self-authored project content (synthetic fixture)'"
            " FROM source_grants g WHERE r.source_kind = 'synthetic_fixture'"
            f" AND g.book_id = r.book_id AND g.source_sha256 = r.source_sha256 AND g.use = '{use}'"
            " AND g.revoked_at IS NULL"
        )
    op.drop_index(op.f("ix_source_grants_book_id"), table_name="source_grants")
    op.drop_table("source_grants")
