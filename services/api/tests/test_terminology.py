"""Bilingual terminology index: source-evidenced pairs only, never a guessed translation."""

import json

from services.api.banglish import TERMINOLOGY, aliases, recovery_match, recovery_support
from services.ingestion.terminology import build


def rows():
    return json.loads(TERMINOLOGY.read_text())["entries"]


def test_committed_index_is_reproducible_from_the_two_books():
    assert build()["entries"] == rows()


def test_every_verified_pair_carries_evidence_sources_and_status():
    verified = [r for r in rows() if r["status"] == "verified"]
    assert verified
    for r in verified:
        assert r["en"] and r["bn"] and r["sources"] and r["evidence"] and r["banglish_derived"]
        assert 0 < r["confidence"] <= 1
    by = {(r["en"], r["bn"]): r for r in verified}
    assert "title" in by[("area", "ক্ষেত্রফল")]["evidence"]
    assert "definition" in by[("evaporation", "বাষ্পীভবন")]["evidence"]


def test_ambiguous_alignments_stay_in_review_and_never_reach_retrieval():
    stomach = [r for r in rows() if r["en"] == "stomach"]
    assert stomach and all(r["status"] == "review" for r in stomach)
    assert not aliases("stomach")
    assert not recovery_match("stomach", "পাকস্থলীতে")
    assert recovery_match("area", "ক্ষেত্রফল") and recovery_match("epicentre", "উপকেন্দ্রের")


def test_a_terminology_match_alone_cannot_admit_a_passage():
    vitamin = "ভিটামিন সি দেহের ক্ষত সারাতে সাহায্য করে এবং মাড়ি ও ত্বক সুস্থ রাখে।"
    assert not recovery_support("vitamin C কি হৃৎপিণ্ড ভালো রাখে", vitamin)
    assert not recovery_support("area of a circle er sutro", "আয়তক্ষেত্রের ক্ষেত্রফল ৮ × ৫।")
    rain = "জলীয় বাষ্প ঠান্ডা হয়ে মেঘ তৈরি করে। বৃষ্টি হয়ে নিচে নামে।"
    assert not recovery_support("cloud storage kivabe kaj kore", rain)


def test_transliteration_variants_without_short_collisions():
    assert recovery_match("ovabe", "অভাবে") and recovery_match("chaya", "ছায়া")
    assert recovery_match("jouarer", "জোয়ারের") and recovery_match("potongo", "পতঙ্গের")
    assert recovery_match("shunnosthane", "শূন্যস্থানের")
    assert not recovery_match("pani", "পাশ") and not recovery_match("tara", "তার")


def test_statistical_only_and_audited_pairs_are_disabled_by_default(monkeypatch):
    from services.api import banglish

    def reload():
        for f in (banglish.terms, banglish.aliases, banglish.recovery_match):
            f.cache_clear()

    reload()
    assert "sac" not in banglish.terms() and "moon" not in banglish.terms()  # statistics only
    assert "build" not in banglish.terms() and "machine" not in banglish.terms()
    monkeypatch.setenv("ADHYAY_TERMINOLOGY_STATISTICAL", "1")
    reload()
    assert "sac" in banglish.terms()
    assert "build" not in banglish.terms() and "machine" not in banglish.terms()  # audited
    monkeypatch.delenv("ADHYAY_TERMINOLOGY_STATISTICAL")
    reload()
