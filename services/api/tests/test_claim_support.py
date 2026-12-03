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


def test_the_r2_independent_set_stays_at_its_measured_level():
    """QA-01-R2's 126-case set (written before R2 evaluated anything; used to design the R3
    clause-level rules, so no longer an unbiased measure; see docs/qa-01-r3). Pinned so the
    eight defects it exposed cannot return: one known miss, a Bangla reversal of two adjacent
    noun phrases (x100), is left to a future semantic layer."""
    rows = load("r2_independent.jsonl")
    wrong = [
        r["id"]
        for r in rows
        if r["label"] != "supported" and supported_by(r["claim"], r["evidence"])
    ]
    assert set(wrong) <= {"x100"}, wrong
    kept = sum(supported_by(r["claim"], r["evidence"]) for r in rows if r["label"] == "supported")
    assert kept >= 30  # 30/40 at R3; R1's validator kept 18/40


@pytest.mark.parametrize(
    ("evidence", "claim", "verdict"),
    [
        # D1: a contrastive clause decides only claims about itself.
        ("A magnet attracts iron but does not attract copper.", "Magnets attract iron.", "supported"),
        ("A magnet attracts iron but does not attract copper.", "A magnet attracts copper.", "contradicted"),
        ("Salt dissolves in water but sand does not.", "Sand dissolves in water.", "contradicted"),
        ("Salt dissolves in water but sand does not.", "Sand does not dissolve in water.", "supported"),
        # D2: an opposite-list word without its partner is new vocabulary.
        ("Water boils at 100 degrees Celsius.", "Water freezes at 100 degrees Celsius.", "contradicted"),
        # D3/D5: comparisons and order in time, however the sentence is arranged.
        ("Sound travels faster in water than in air.", "Sound travels faster in air than in water.", "contradicted"),
        ("Tadpoles grow legs before they lose their tails.", "Tadpoles lose their tails after they grow legs.", "supported"),
        ("Bangladesh became independent after the war.", "After the war, Bangladesh became independent.", "supported"),
        # D4: a reordered list is not a swap.
        ("A seed needs water, air and warmth.", "A seed needs warmth, air and water.", "supported"),
        # D6/D7: number words and spelling variants.
        ("মানুষের হৃৎপিণ্ডে চারটি প্রকোষ্ঠ আছে।", "মানুষের হৃৎপিণ্ডে ৪টি প্রকোষ্ঠ আছে।", "supported"),
        ("তামা বিদ্যুৎ সুপরিবাহী।", "তামা বিদ্যুত সুপরিবাহী।", "supported"),
        # A condition restated as a fact overreaches.
        ("If a plant gets no sunlight, it cannot make food.", "A plant gets no sunlight.", "insufficient"),
    ],
)  # fmt: skip
def test_r3_rule_corrections(evidence, claim, verdict):
    assert assess(claim, [evidence]).verdict.value == verdict
