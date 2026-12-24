"""The dependency gate: an accepted advisory is exact, dated and ends when a fix is released."""

from datetime import date
from pathlib import Path

import pytest

from scripts.ci.osv_check import refusal

HIT = ("PyPI", "pillow", "13.0.0", "GHSA-x")
ENTRY = {
    "id": "GHSA-x",
    "package": "pillow",
    "version": "13.0.0",
    "expires": "2027-01-16",
    "reason": "unreachable",
}
DAY = date(2027, 1, 16)


def advisory(*events):
    affected = [{"package": {"name": "pillow"}, "ranges": [{"events": list(events)}]}]
    return lambda _id: {"affected": affected}


UNFIXED = advisory({"introduced": "0"}, {"last_affected": "13.0.0"})


def test_an_exact_dated_entry_without_a_released_fix_is_accepted():
    assert refusal(HIT, [ENTRY], DAY, UNFIXED) is None


@pytest.mark.parametrize(
    "hit, change, today, lookup, why",
    [
        (HIT, {"id": "GHSA-y"}, DAY, UNFIXED, "not accepted"),
        (HIT, {"package": "pypdf"}, DAY, UNFIXED, "not accepted"),
        ((*HIT[:2], "13.0.1", HIT[3]), {}, DAY, UNFIXED, "only"),
        (HIT, {"reason": " "}, DAY, UNFIXED, "reason"),
        (HIT, {}, date(2027, 1, 17), UNFIXED, "expired"),
        (HIT, {}, DAY, advisory({"introduced": "0"}, {"fixed": "13.1.0"}), "fixed release"),
    ],
)
def test_anything_else_still_fails(hit, change, today, lookup, why):
    assert why in refusal(hit, [ENTRY | change], today, lookup)


def test_nothing_here_uses_pillow_imagemath():
    """The reason the Pillow advisory is accepted. Delete with that entry."""
    root = Path(__file__).resolve().parents[3]
    files = [p for d in ("services", "scripts", "contracts") for p in (root / d).rglob("*.py")]
    users = [p for p in files if p != Path(__file__).resolve() and "ImageMath" in p.read_text()]
    assert len(files) > 100 and users == []
