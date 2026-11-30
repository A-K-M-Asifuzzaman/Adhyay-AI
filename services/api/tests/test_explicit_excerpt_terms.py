"""Excerpts-only permission is served only with the holder's own terms: a per-answer limit,
an aggregate allowance and its period. No engineering default stands in for a missing term.
Self-made test book and synthetic test grants only."""

from datetime import timedelta

import pytest
from sqlalchemy import text, update
from sqlalchemy.exc import IntegrityError

from services.api import rights
from services.api.requests import owner_lock
from services.api.rights import GrantRow, RightsError
from services.api.sources import IssuedCitationRow, RevisionRow

from test_real_books import (  # noqa: F401
    TEST_CREDIT,
    blob_dir,
    client_for,
    grant,
    imported,
    session,
)
from test_rights_conditions import answer_of, ask, current
from test_rights_remediation import EXCERPTS, cite, excerpts_only
from test_slice import connection, engine, headers  # noqa: F401

INCOMPLETE = [
    ({}, "max_excerpt_chars, max_total_excerpt_chars, excerpt_allowance_hours"),
    (dict(max_total_excerpt_chars=9000, excerpt_allowance_hours=24), "max_excerpt_chars"),
    (dict(max_excerpt_chars=3000, excerpt_allowance_hours=24), "max_total_excerpt_chars"),
    (dict(max_excerpt_chars=3000, max_total_excerpt_chars=9000), "excerpt_allowance_hours"),
]
INVALID = [
    (dict(max_excerpt_chars=0), "max_excerpt_chars must be positive"),
    (dict(max_excerpt_chars=-5), "max_excerpt_chars must be positive"),
    (dict(max_total_excerpt_chars=0), "max_total_excerpt_chars must be positive"),
    (dict(excerpt_allowance_hours=0), "excerpt_allowance_hours must be positive"),
    (dict(excerpt_allowance_hours=24 * 367), "excerpt_allowance_hours must be at most"),
    (dict(max_excerpt_chars=True), "max_excerpt_chars must be a whole number"),
    (dict(max_excerpt_chars=3000, max_total_excerpt_chars=2999), "smaller than one answer"),
]
COMPLETE = dict(max_excerpt_chars=3000, max_total_excerpt_chars=9000, excerpt_allowance_hours=24)


@pytest.mark.parametrize("terms,missing", INCOMPLETE)
def test_an_excerpts_only_grant_must_state_every_term(connection, terms, missing):  # noqa: F811
    with session(connection) as db, db.begin():
        with pytest.raises(RightsError, match=f"states the holder's {missing}$"):
            grant(db, "student_display", audience="all_learners", **terms)


@pytest.mark.parametrize("terms,problem", INVALID)
def test_invalid_or_contradictory_limits_are_refused(connection, terms, problem):  # noqa: F811
    with session(connection) as db, db.begin():
        with pytest.raises(RightsError, match=problem):
            grant(db, "student_display", audience="all_learners", **(COMPLETE | terms))


def test_a_whole_page_grant_states_no_excerpt_allowance(connection):  # noqa: F811
    with session(connection) as db, db.begin():
        for extra in (dict(max_total_excerpt_chars=9000), dict(excerpt_allowance_hours=24)):
            with pytest.raises(RightsError, match="whole-page grant states no excerpt allowance"):
                grant(db, "student_display", full_page_display=True, **extra)
        # Whole pages keep their own conditions; a per-answer limit stays allowed.
        g = grant(db, "student_display", full_page_display=True, max_excerpt_chars=500)
        assert rights.display_complete(g)
        assert rights.excerpt_allowance(rights.DisplayTerms(500, None, True)) is None


def test_the_database_refuses_an_incomplete_new_grant(connection):  # noqa: F811
    """Even written around record(), as a hand-entered row might be."""
    with session(connection) as db, db.begin():
        db.add(GrantRow(
            book_id="b", source_sha256="c" * 64, use="student_display", rights_holder="h",
            evidence_reference="e", effective_from=rights.now(), audience="all_learners",
            full_page_display=False, max_excerpt_chars=3000, recorded_by="t",
        ))  # fmt: skip
        with pytest.raises(IntegrityError, match="excerpt_terms"):
            db.flush()


def legacy_incomplete_grant(connection, result):  # noqa: F811
    """A display grant recorded before 0012, without an allowance or period. The check
    constraint is NOT VALID for old rows; here it is lifted inside the test's transaction
    (rolled back afterwards) to write such a row as it exists in an older database."""
    with session(connection) as db, db.begin():
        rights.revoke(db, current(db, result["revision_id"], "student_display").id, "t", "old")
        db.execute(text("ALTER TABLE source_grants DROP CONSTRAINT ck_source_grants_excerpt_terms"))
        r = db.get(RevisionRow, result["revision_id"])
        g = GrantRow(
            book_id=r.book_id, source_sha256=r.source_sha256, use="student_display",
            rights_holder="test rights holder", evidence_reference="test fixture",
            effective_from=rights.now() - timedelta(seconds=1), audience="all_learners",
            full_page_display=False, max_excerpt_chars=3000, attribution=TEST_CREDIT,
            recorded_by="test",
        )  # fmt: skip
        db.add(g)
        db.flush()
        rights.forget_cache(db)
        return g.id


def test_a_legacy_incomplete_grant_is_kept_but_never_served(connection, blob_dir):  # noqa: F811
    result = excerpts_only(connection, blob_dir)
    rev, book = result["revision_id"], result["book_id"]
    with client_for(connection, blob_dir) as c:
        _, path = ask(c, result, "leg1")
        cid = answer_of(c, path)[1]["citations"][0]["id"]
        assert cite(c, rev, cid).status_code == 200
        gid = legacy_incomplete_grant(connection, result)
        with session(connection) as db:
            assert db.get(GrantRow, gid).max_total_excerpt_chars is None  # kept as evidence
            assert not rights.display_complete(db.get(GrantRow, gid))
        # Nothing is served under it: listing, citation, stored answer, new questions.
        assert cite(c, rev, cid).status_code == 404
        assert c.get(path, headers=headers()).status_code == 404  # the cached answer too
        assert ask(c, result, "leg2")[0] == 404
        assert (
            c.get(f"/v1/catalog/revisions/{rev}/availability", headers=headers()).json()["data"][
                "available"
            ]
            is False
        )
        assert c.get(f"/v1/catalog/books/{book}/chapters?revision_id={rev}",
                     headers=headers()).status_code == 404  # fmt: skip


def test_expired_and_revoked_excerpt_grants_serve_nothing(connection, blob_dir):  # noqa: F811
    result = excerpts_only(connection, blob_dir)
    rev = result["revision_id"]
    with client_for(connection, blob_dir) as c:
        _, path = ask(c, result, "end1")
        cid = answer_of(c, path)[1]["citations"][0]["id"]
        with session(connection) as db, db.begin():
            rights.revoke(db, current(db, rev, "student_display").id, "t", "revoked")
        assert cite(c, rev, cid).status_code == 404
        with session(connection) as db, db.begin():
            now = rights.now()
            grant(db, "student_display", effective_from=now - timedelta(days=2),
                  expires_at=now - timedelta(seconds=1), **EXCERPTS)  # fmt: skip
        assert cite(c, rev, cid).status_code == 404
        assert c.get(path, headers=headers()).status_code == 404


def quoted(c, result, key, question):
    _, path = ask(c, result, key, question=question)
    return answer_of(c, path)[1]["citations"]


def test_the_stated_allowance_and_period_govern(connection, blob_dir):  # noqa: F811
    """Explicit valid terms are served, within the holder's allowance for their period;
    once the period has passed the allowance is available again."""
    result = excerpts_only(
        connection, blob_dir, max_excerpt_chars=3000, max_total_excerpt_chars=3000,
        excerpt_allowance_hours=6,
    )  # fmt: skip
    with client_for(connection, blob_dir) as c:
        first = quoted(c, result, "per1", "page 2")
        assert first and sum(len(x["quote"]) for x in first) <= 3000
        spent = sum(len(x["quote"]) for x in first)
        later = []
        for n in range(3, 12):
            later += quoted(c, result, f"per{n}", f"page {n}")
        assert spent + sum(len(x["quote"]) for x in later) <= 3000
        # Seven hours later (past the 6-hour period), the allowance is the holder's again.
        with session(connection) as db, db.begin():
            db.execute(update(IssuedCitationRow).values(
                issued_at=IssuedCitationRow.issued_at - timedelta(hours=7)))  # fmt: skip
        assert quoted(c, result, "per-next", "page 13")


def test_two_devices_of_one_learner_share_one_allowance(connection, blob_dir):  # noqa: F811
    result = excerpts_only(
        connection, blob_dir, max_excerpt_chars=3000, max_total_excerpt_chars=3000
    )
    with client_for(connection, blob_dir) as phone, client_for(connection, blob_dir) as tablet:
        given = sum(len(x["quote"]) for x in quoted(phone, result, "dev1", "page 2"))
        for n in range(3, 12):
            given += sum(len(x["quote"]) for x in quoted(tablet, result, f"dev{n}", f"page {n}"))
        assert 0 < given <= 3000


def test_renewal_with_a_smaller_allowance_counts_what_was_already_given(connection, blob_dir):  # noqa: F811
    result = excerpts_only(connection, blob_dir)
    rev = result["revision_id"]
    with client_for(connection, blob_dir) as c:
        given = sum(len(x["quote"]) for x in quoted(c, result, "ren1", "page 2"))
        assert given > 0
        with session(connection) as db, db.begin():
            rights.revoke(db, current(db, rev, "student_display").id, "t", "narrowed")
            grant(db, "student_display", effective_from=rights.now() - timedelta(seconds=1),
                  **(EXCERPTS | {"max_excerpt_chars": given, "max_total_excerpt_chars": given}))  # fmt: skip
        # The renewed allowance is already used up by what this learner holds.
        assert quoted(c, result, "ren2", "page 3") == []


def test_concurrent_turns_of_one_learner_are_serialised(engine):  # noqa: F811
    """The allowance is read and charged under one per-learner lock, so two requests at once
    (two devices) cannot both spend the same remainder."""
    with engine.connect() as first, engine.connect() as second:
        with first.begin(), second.begin():
            owner_lock(first, "uid-a@example.test")
            second.execute(text("SET LOCAL lock_timeout = '200ms'"))
            with pytest.raises(Exception, match="lock timeout"):
                owner_lock(second, "uid-a@example.test")


def sibling(db, r, suffix, sha):
    """Another revision row of the same book: a re-import of the same file (same sha) or
    another file (another edition, its own grant)."""
    s = RevisionRow(
        id=f"{r.book_id}-{suffix}", book_id=r.book_id, edition_id=r.edition_id,
        grade_id=r.grade_id, subject_id=r.subject_id, subject_title=r.subject_title,
        title=r.title, medium=r.medium, source_sha256=sha, pdf_page_count=1,
        pdf_store="blob", source_kind="official_pdf", text_source="ocr", approved=False,
        origin_url=r.origin_url, technical_status="technically_validated",
    )  # fmt: skip
    db.add(s)
    db.flush()
    return s.id


def exhaust(c, result):
    """Asks about one page after another until the allowance gives nothing more; returns
    that page (it has quotes to give, as its earlier pages had)."""
    for n in range(2, 20):
        if not quoted(c, result, f"exh{n}", f"page {n}"):
            return n
    raise AssertionError("the allowance was never used up")


@pytest.mark.parametrize("same_file", [True, False])
def test_the_allowance_belongs_to_the_file_not_the_revision(connection, blob_dir, same_file):  # noqa: F811
    # Small enough to be used up by a few answers about the test book.
    result = excerpts_only(
        connection, blob_dir, max_excerpt_chars=2000, max_total_excerpt_chars=2000
    )
    with client_for(connection, blob_dir) as c:
        page = exhaust(c, result)
        # The quotes were given while reading another revision row of this book.
        with session(connection) as db, db.begin():
            r = db.get(RevisionRow, result["revision_id"])
            other = sibling(db, r, "reimport" if same_file else "edition2",
                            r.source_sha256 if same_file else "e" * 64)  # fmt: skip
            db.execute(update(IssuedCitationRow).values(revision_id=other))
        again = quoted(c, result, "after-move", f"page {page}")
        if same_file:
            assert again == [], "a re-imported revision of the same file shares one allowance"
        else:
            assert again, "another file has its own grant and its own allowance"


def test_the_allowance_is_never_defaulted_even_if_reached():
    """Defence in depth: incomplete terms are rejected before serving, and the allowance
    itself refuses rather than invent one if that ever changed."""
    for terms in (
        rights.DisplayTerms(3000, TEST_CREDIT),
        rights.DisplayTerms(3000, TEST_CREDIT, max_total_excerpt_chars=9000),
        rights.DisplayTerms(3000, TEST_CREDIT, allowance_hours=24),
    ):
        with pytest.raises(RightsError, match="not served"):
            rights.excerpt_allowance(terms)
    stated = rights.DisplayTerms(3000, TEST_CREDIT, False, 9000, 24)
    assert rights.excerpt_allowance(stated) == rights.Allowance(9000, 24)
