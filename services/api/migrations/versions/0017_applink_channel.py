"""Adhyay Connect over AppLink SMS/USSD (H-01): subscribers, provider events, USSD sessions,
and one-time codes that link a phone to an account."""

import sqlalchemy as sa
from alembic import op

revision = "0017"
down_revision = "0016"
branch_labels = None
depends_on = None
TS = sa.DateTime(timezone=True)


def upgrade() -> None:
    op.create_table(
        "channel_subscribers",
        sa.Column("id", sa.String(length=64), nullable=False),
        sa.Column("address", sa.String(length=64), nullable=False),
        sa.Column("opted_in", sa.Boolean(), nullable=False),
        sa.Column("opted_out_at", TS, nullable=True),
        sa.Column("language", sa.String(length=2), nullable=False),
        sa.Column("grade", sa.Integer(), nullable=True),
        sa.Column("revision_id", sa.String(length=128), nullable=True),
        sa.Column("chapter_id", sa.String(length=128), nullable=True),
        sa.Column("pending_question_id", sa.String(length=128), nullable=True),
        sa.Column("pending_attempt_id", sa.String(length=128), nullable=True),
        sa.Column("linked_uid", sa.String(length=128), nullable=True),
        sa.Column("linked_at", TS, nullable=True),
        sa.Column("daily_quiz", sa.Boolean(), nullable=False),
        sa.Column("created_at", TS, nullable=False),
        sa.Column("last_seen_at", TS, nullable=False),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_channel_subscribers")),
    )
    op.create_index(
        op.f("ix_channel_subscribers_linked_uid"), "channel_subscribers", ["linked_uid"]
    )
    op.create_table(
        "channel_events",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("kind", sa.String(length=16), nullable=False),
        sa.Column("provider_request_id", sa.String(length=64), nullable=True),
        sa.Column("provider_message_id", sa.String(length=64), nullable=True),
        sa.Column("subscriber_id", sa.String(length=64), nullable=True),
        sa.Column("command", sa.String(length=16), nullable=True),
        sa.Column("outcome", sa.String(length=24), nullable=False),
        sa.Column("status_code", sa.String(length=16), nullable=True),
        sa.Column("delivery_status", sa.String(length=16), nullable=True),
        sa.Column("segments", sa.Integer(), nullable=True),
        sa.Column("created_at", TS, nullable=False),
        sa.Column("updated_at", TS, nullable=False),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_channel_events")),
        sa.UniqueConstraint("kind", "provider_request_id", name=op.f("uq_channel_events_kind")),
    )
    op.create_index(
        op.f("ix_channel_events_provider_message_id"), "channel_events", ["provider_message_id"]
    )
    op.create_index(op.f("ix_channel_events_subscriber_id"), "channel_events", ["subscriber_id"])
    op.create_index(op.f("ix_channel_events_created_at"), "channel_events", ["created_at"])
    op.create_table(
        "ussd_sessions",
        sa.Column("session_id", sa.String(length=64), nullable=False),
        sa.Column("subscriber_id", sa.String(length=64), nullable=False),
        sa.Column("state", sa.JSON(), nullable=False),
        sa.Column("closed", sa.Boolean(), nullable=False),
        sa.Column("updated_at", TS, nullable=False),
        sa.PrimaryKeyConstraint("session_id", name=op.f("pk_ussd_sessions")),
    )
    op.create_table(
        "channel_link_codes",
        sa.Column("code_hash", sa.String(length=64), nullable=False),
        sa.Column("uid", sa.String(length=128), nullable=False),
        sa.Column("expires_at", TS, nullable=False),
        sa.Column("used_at", TS, nullable=True),
        sa.PrimaryKeyConstraint("code_hash", name=op.f("pk_channel_link_codes")),
    )
    op.create_index(op.f("ix_channel_link_codes_uid"), "channel_link_codes", ["uid"])


def downgrade() -> None:
    for table in ("channel_link_codes", "ussd_sessions", "channel_events", "channel_subscribers"):
        op.drop_table(table)
