"""SQLAlchemy foundation. PostgreSQL is the system of record; Alembic owns the schema."""

from collections.abc import Iterator

from fastapi import Request
from sqlalchemy import MetaData, create_engine, text
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker

# Stable constraint names keep Alembic migrations reviewable and reversible.
NAMING = {
    "ix": "ix_%(column_0_label)s",
    "uq": "uq_%(table_name)s_%(column_0_name)s",
    "ck": "ck_%(table_name)s_%(constraint_name)s",
    "fk": "fk_%(table_name)s_%(column_0_name)s_%(referred_table_name)s",
    "pk": "pk_%(table_name)s",
}


class Base(DeclarativeBase):
    metadata = MetaData(naming_convention=NAMING)


def make_sessions(url: str) -> sessionmaker[Session]:
    return sessionmaker(create_engine(url, pool_pre_ping=True), expire_on_commit=False)


def get_db(request: Request) -> Iterator[Session]:
    """One transaction per request: commit on success, roll back on any exception."""
    with request.app.state.sessions() as db, db.begin():
        db.info["audience"] = getattr(request.app.state, "audience", None)
        db.info["request"] = request  # library.learner reads the signed-in learner from it
        if request.app.state.demo_enabled:
            db.execute(text("SET LOCAL statement_timeout = '1500ms'"))
            db.execute(text("SET LOCAL lock_timeout = '500ms'"))
        yield db
