"""Migrations 0010 and 0011 never broaden a recorded permission. Each test runs on its own
disposable database, created and dropped here; the shared test database is not touched."""

import uuid

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url

from test_slice import ROOT, URL

GRANT = (
    "INSERT INTO source_grants (book_id, source_sha256, use, rights_holder, evidence_reference,"
    " effective_from, audience, full_page_display, pdf_download, recorded_by{extra_cols})"
    " VALUES ('{book}', repeat('a', 64), 'redistribution', 'test holder', 'migration test',"
    " now(), 'all_learners', false, {pdf}, 'test'{extra_vals})"
)


@pytest.fixture
def scratch():
    """A fresh database and an Alembic config pointing at it."""
    name = f"adhyay_mig_{uuid.uuid4().hex[:10]}"
    admin = create_engine(URL, isolation_level="AUTOCOMMIT")
    with admin.connect() as c:
        c.execute(text(f'CREATE DATABASE "{name}"'))
    url = make_url(URL).set(database=name).render_as_string(hide_password=False)
    config = Config(str(ROOT / "alembic.ini"))
    config.attributes.update(url=url, configure_logger=False)
    engine = create_engine(url)
    yield config, engine
    engine.dispose()
    with admin.connect() as c:
        c.execute(text(f'DROP DATABASE IF EXISTS "{name}" WITH (FORCE)'))
    admin.dispose()


def rows(engine):
    with engine.connect() as c:
        cols = {r[0] for r in c.execute(text(
            "SELECT column_name FROM information_schema.columns WHERE table_name='source_grants'"
        ))}  # fmt: skip
        pick = "offline_packs" if "offline_packs" in cols else "NULL"
        return sorted(c.execute(text(
            f"SELECT book_id, pdf_download, {pick} FROM source_grants ORDER BY book_id"
        )).all())  # fmt: skip


def version(engine):
    with engine.connect() as c:
        return c.execute(text("SELECT version_num FROM alembic_version")).scalar()


def insert(engine, book, pdf, offline):
    with engine.begin() as c:
        c.execute(text(GRANT.format(
            book=book, pdf=str(pdf).lower(), extra_cols=", offline_packs",
            extra_vals=f", {str(offline).lower()}",
        )))  # fmt: skip


def test_downgrade_is_refused_while_a_pdf_only_grant_exists(scratch):
    config, engine = scratch
    command.upgrade(config, "head")
    insert(engine, "both", True, True)
    insert(engine, "offline-only", False, True)
    insert(engine, "pdf-only", True, False)
    before = rows(engine)
    with pytest.raises(RuntimeError, match="would broaden them"):
        command.downgrade(config, "0009")
    # Nothing changed at all: the whole downgrade is one transaction, so even 0011's step
    # (which had nothing to lose) was rolled back with the refusal.
    assert version(engine) == "0011" and rows(engine) == before
    # A re-upgrade after the refusal restores nothing broader.
    command.upgrade(config, "head")
    assert rows(engine) == before


def test_downgrade_and_reupgrade_keep_meaning_when_nothing_would_broaden(scratch):
    config, engine = scratch
    command.upgrade(config, "head")
    insert(engine, "both", True, True)
    insert(engine, "offline-only", False, True)
    command.downgrade(config, "0009")
    assert version(engine) == "0009"
    command.upgrade(config, "head")
    # Before 0010 a redistribution grant always allowed offline packs: both keep them.
    assert rows(engine) == [("both", True, True), ("offline-only", False, True)]


def test_legacy_grants_keep_their_meaning_on_upgrade(scratch):
    config, engine = scratch
    command.upgrade(config, "0009")
    with engine.begin() as c:
        c.execute(text(GRANT.format(book="legacy", pdf="false", extra_cols="", extra_vals="")))
    command.upgrade(config, "head")
    assert rows(engine) == [("legacy", False, True)]


def test_an_interrupted_upgrade_leaves_0009_intact(scratch):
    config, engine = scratch
    command.upgrade(config, "0009")
    with engine.begin() as c:
        c.execute(text(GRANT.format(book="legacy", pdf="true", extra_cols="", extra_vals="")))
        # Make the data step fail half-way through the migration.
        c.execute(text(
            "CREATE FUNCTION fail_update() RETURNS trigger AS $$ BEGIN RAISE EXCEPTION 'boom';"
            " END $$ LANGUAGE plpgsql;"
            " CREATE TRIGGER interrupt BEFORE UPDATE ON source_grants"
            " FOR EACH ROW EXECUTE FUNCTION fail_update();"
        ))  # fmt: skip
    with pytest.raises(Exception, match="boom"):
        command.upgrade(config, "0010")
    assert version(engine) == "0009"
    assert rows(engine) == [("legacy", True, None)]  # no offline_packs column
    with engine.connect() as c:
        # The permanence trigger the migration pauses is enabled again (rolled back).
        state = c.execute(text(
            "SELECT tgenabled FROM pg_trigger WHERE tgname = 'source_grants_permanent'"
        )).scalar()  # fmt: skip
    assert state == "O"


def test_0011_downgrade_is_refused_when_an_allowance_is_stated(scratch):
    config, engine = scratch
    command.upgrade(config, "head")
    with engine.begin() as c:
        c.execute(text(
            "INSERT INTO source_grants (book_id, source_sha256, use, rights_holder,"
            " evidence_reference, effective_from, audience, full_page_display, pdf_download,"
            " offline_packs, max_total_excerpt_chars, recorded_by) VALUES ('b', repeat('a',64),"
            " 'student_display', 'h', 'e', now(), 'all_learners', false, false, false, 5000, 't')"
        ))  # fmt: skip
    with pytest.raises(RuntimeError, match="aggregate excerpt allowance"):
        command.downgrade(config, "0010")
    assert version(engine) == "0011"
