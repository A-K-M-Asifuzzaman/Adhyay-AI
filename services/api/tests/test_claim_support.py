"""Claim-support validator (QA-01-R1, finding M02).

Two self-authored sets: `dev.jsonl` (rules were designed on it) and `heldout.jsonl` (frozen in
commit a77e8f4 before any rule existed; evaluated once). Both include genuinely supported
claims, so a validator that rejects everything cannot pass."""

import json
from pathlib import Path

import pytest

from services.api.claim_check import Verdict, assess
from services.api.grounding import supported_by

SETS = Path(__file__).parent / "fixtures" / "claim_support"


def load(name):
    return [json.loads(line) for line in (SETS / name).read_text().splitlines()]


@pytest.mark.parametrize("name", ["dev.jsonl", "heldout.jsonl"])
def test_no_contradicted_or_unsupported_claim_is_accepted(name):
    accepted = [
        r["id"]
        for r in load(name)
        if r["label"] != "supported" and supported_by(r["claim"], r["evidence"])
    ]
    assert accepted == []


def test_supported_claims_are_accepted():
    dev = [r for r in load("dev.jsonl") if r["label"] == "supported"]
    held = [r for r in load("heldout.jsonl") if r["label"] == "supported"]
    assert all(supported_by(r["claim"], r["evidence"]) for r in dev)
    # Held-out: 11/13 at freeze time. Known strict rejections: an unlisted synonym (h20)
    # and a Bangla spelling variant (b17). Guard against regressions below that.
    assert sum(supported_by(r["claim"], r["evidence"]) for r in held) >= 11


def test_the_qa01_reproduction_is_rejected():
    q = ["Evaporation needs heat from the sun, so a puddle dries faster in sunlight."]
    assert supported_by("Evaporation needs heat from the sun.", q)
    assert assess("Evaporation does not need heat from the sun.", q).verdict is Verdict.CONTRADICTED
    assert (
        assess("A puddle dries slower in sunlight because evaporation needs heat.", q).verdict
        is not Verdict.SUPPORTED
    )


@pytest.mark.parametrize(
    ("claim", "evidence", "verdict"),
    [
        ("Iron is not magnetic.", ["Iron is magnetic."], Verdict.CONTRADICTED),
        ("লোহা চুম্বকীয় নয়।", ["লোহা চুম্বকীয়।"], Verdict.CONTRADICTED),
        ("The cup holds 3 litres.", ["The cup holds 2 litres."], Verdict.CONTRADICTED),
        ("All rivers flow south.", ["Most rivers flow south."], Verdict.INSUFFICIENT),
        (
            "The bus stopped because it rained.",
            ["The bus stopped. It rained."],
            Verdict.INSUFFICIENT,
        ),
        ("Water is heavier than oil.", ["Oil is lighter than water."], Verdict.SUPPORTED),
        ("", ["Anything."], Verdict.INSUFFICIENT),
    ],
)
def test_verdict_classes(claim, evidence, verdict):
    assert assess(claim, evidence).verdict is verdict
