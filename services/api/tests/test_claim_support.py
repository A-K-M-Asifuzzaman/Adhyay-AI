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


@pytest.mark.parametrize(
    ("name", "allowed_wrong", "min_supported"),
    [
        # R3's final set, consumed on 3 Dec 2026 and now development data. Known misses: Bangla
        # "নয়" (nine / not) and an adjacent Bangla role swap, left to a semantic layer.
        ("r3_consumed.jsonl", {"u082", "u088"}, 22),
        # R4 development set: the remaining misses are Bangla and Banglish role swaps.
        ("r4_dev.jsonl", {"r4d031", "r4d040"}, 13),
    ],
)
def test_development_sets_stay_at_their_measured_level(name, allowed_wrong, min_supported):
    rows = load(name)
    wrong = {
        r["id"]
        for r in rows
        if r["label"] != "supported" and supported_by(r["claim"], r["evidence"])
    }
    assert wrong <= allowed_wrong, wrong
    assert (
        sum(supported_by(r["claim"], r["evidence"]) for r in rows if r["label"] == "supported")
        >= min_supported
    )


@pytest.mark.parametrize(
    ("evidence", "claim", "verdict"),
    [
        # Layer B: a number belongs to its predicate and its clause.
        ("Pure water freezes at 0 °C and boils at 100 °C at sea level.", "Pure water freezes at 100 °C.", "contradicted"),
        ("The Language Movement took place in 1952, and independence came in 1971.", "The Language Movement took place in 1971.", "contradicted"),
        ("Seven is a prime number, but nine is not prime.", "Nine is a prime number.", "contradicted"),
        ("The bridge is about 4.8 kilometres long.", "The bridge is about 4,800 metres long.", "supported"),
        ("The bridge is about 4.8 kilometres long.", "The bridge is about 48 kilometres long.", "contradicted"),
        ("A rectangle 5 cm long and 3 cm wide has an area of 15 square centimetres.", "The area is 15 square metres.", "contradicted"),
        # Role: the claim's subject is only an object in the evidence.
        ("Green plants are producers; tigers are carnivores that eat deer.", "Deer are carnivores.", "insufficient"),
        ("The human heart has four chambers: two atria and two ventricles.", "The heart has two ventricles.", "supported"),
        # A subject-less coordinated clause keeps its subject (R3 mutant R3-C11 survived).
        ("Copper conducts electricity well and does not rust easily.", "Copper does not rust easily.", "supported"),
        ("Copper conducts electricity well and does not rust easily.", "Copper rusts easily.", "contradicted"),
        # Layer C: whole cited sentences, never fragments.
        ("Copper conducts electricity. It does not rust easily.", "It does not rust easily.", "supported"),
    ],
)  # fmt: skip
def test_r4_deterministic_layer(evidence, claim, verdict):
    assert assess(claim, [evidence]).verdict.value == verdict
