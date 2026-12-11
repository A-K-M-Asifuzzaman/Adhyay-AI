"""Phase B2 confidence gates and spend reservations. All provider clients are mocked."""

from concurrent.futures import ThreadPoolExecutor
from datetime import date
from decimal import Decimal

import asyncio

import pytest
from sqlalchemy import delete

from services.api.banglish import Vocabulary, evidence_coverage, expansions
from services.api.openai_tutor import Budget, BudgetExceeded, SpendRow
from services.api.retrieval import HashEmbedder, HybridRetriever, Ranked, VectorIndex
from test_slice import engine  # noqa: F401
from test_grounding import records  # noqa: F401


def test_spelling_retains_vowels_and_does_not_promote_incidental_skeletons():
    vocab = Vocabulary(["পানি পান করে। তামা তারে ব্যবহৃত হয়। বীজ থেকে গাছ হয়।"])
    assert expansions("amar phone er charger kothay", vocab) == {}
    assert expansions("amader team ki jitbe", vocab) == {}
    assert expansions("ekhon koyta baje", vocab) == {}


def test_full_query_coverage_is_within_one_passage_and_keeps_unknown_topics():
    assert evidence_coverage("bangladesh er rajdhani kothay", ["বাংলাদেশে বন্যা হয়।"]) == 0
    assert evidence_coverage("chumbok er meru koyta", ["চুম্বক লোহা টানে।", "পৃথিবীর মেরু।"]) == 0
    assert evidence_coverage("chumbok er meru koyta", ["চুম্বকের দুটি মেরু আছে।"]) == 1
    assert evidence_coverage("bon amader ki dey", ["বন প্রাণীদের আশ্রয় দেয়।"]) == 1
    assert evidence_coverage("tomar nam ki", ["এই প্রক্রিয়া পানিচক্র নামে পরিচিত।"]) == 0


def test_untrusted_expansion_cannot_bypass_gate_with_high_dense_score():
    retriever = HybridRetriever(VectorIndex(HashEmbedder()))
    assert not retriever.supported(Ranked(["irrelevant"], 0, 0.99, requires_lexical=True))
    assert retriever.supported(Ranked(["relevant"], 0, 0.99))


@pytest.fixture
def experiment_budget(engine):  # noqa: F811
    from sqlalchemy.orm import sessionmaker

    sessions = sessionmaker(engine, expire_on_commit=False)
    with sessions() as db, db.begin():
        db.execute(delete(SpendRow))
    yield Budget(sessions, Decimal("0.01"), period=date(2026, 11, 1))
    with sessions() as db, db.begin():
        db.execute(delete(SpendRow))


def test_reservations_round_up_and_failed_or_unmeasured_work_remains_charged(experiment_budget):
    budget = experiment_budget
    with budget.charge("text-embedding-3-small", 1, 0) as settle:
        assert budget.spent() == Decimal("0.000001")
        settle(1, 0)
    assert budget.spent() == Decimal("0.000001")
    before = budget.spent()
    with pytest.raises(RuntimeError), budget.charge("gpt-5.4-mini", 100, 100):
        raise RuntimeError("transport lost; provider may have billed")
    assert budget.spent() == before + Decimal("0.000525")
    with budget.charge("gpt-5.4-mini", 100, 100):
        pass  # unknown usage also retains the whole reservation
    assert budget.spent() == before + Decimal("0.001050")


@pytest.mark.parametrize("counts", [(-1, 0), (1, 101), (101, 1), (True, 1)])
def test_invalid_or_over_bound_usage_never_releases_a_reservation(experiment_budget, counts):
    with pytest.raises(ValueError), experiment_budget.charge("gpt-5.4-mini", 100, 100) as settle:
        settle(*counts)
    assert experiment_budget.spent() == Decimal("0.000525")


def test_dedicated_experiment_period_is_stable(experiment_budget):
    assert experiment_budget._month() == date(2026, 11, 1)


def test_concurrent_workers_cannot_reserve_more_than_total_cap(experiment_budget):
    def attempt(_):
        try:
            with experiment_budget.charge("gpt-5.4-mini", 1000, 800):
                pass  # reservation held, not returned while concurrent workers run
            return True
        except BudgetExceeded:
            return False

    with ThreadPoolExecutor(max_workers=8) as pool:
        accepted = list(pool.map(attempt, range(20)))
    assert sum(accepted) == 2
    assert experiment_budget.spent() == Decimal("0.008700") <= experiment_budget.cap


def test_free_abstention_is_localized_and_never_claims_live_generation():
    from services.api.openai_tutor import OpenAITutor

    class NeverCall:
        async def post(self, *args, **kwargs):
            pytest.fail("unsupported question reached paid transport")

    provider = OpenAITutor("synthetic", "gpt-5.4-mini", None, client=NeverCall())
    answer = asyncio.run(provider.generate("off-topic", "bn", []))
    assert answer.usage is None and not answer.citations
    assert "পাওয়া যায়নি" in answer.text
    assert "AI-generated" not in " ".join(answer.limitations)


def test_live_evaluation_rejects_other_sources_before_transport(records):  # noqa: F811
    from services.ingestion.phase_b2 import AuthoredTutor

    provider = AuthoredTutor("synthetic", "gpt-5.4-mini", None)
    with pytest.raises(ValueError, match="self-authored"):
        asyncio.run(provider.generate("What does evaporation do?", "en", records))


def test_headings_contribute_search_terms_without_displacing_body_evidence():
    from types import SimpleNamespace as NS
    from services.api.retrieval import retrieval_documents

    text = "Stars\nThe Sun is a star that produces light."
    page = NS(id="page-a", original_text=text, printed_page_label="9")
    heading = NS(page=page, block=NS(id="heading", kind="heading", span_start=0, span_end=5))
    body = NS(page=page, block=NS(id="body", kind="paragraph", span_start=6, span_end=len(text)))
    docs = retrieval_documents([heading, body])
    assert [d.id for d in docs] == ["body"] and docs[0].text == text
    selected = asyncio.run(
        HybridRetriever(VectorIndex(HashEmbedder()), k=1).retrieve(
            "What are stars?", [heading, body]
        )
    )
    assert selected == [body]


def test_printed_page_metadata_is_separate_from_the_quoted_source_text():
    from services.api.openai_tutor import render

    prompt = render(
        "", "What is on this page?", {"E1": "Stars produce light."}, {"E1": "printed page 9"}
    )
    assert "[E1] Stars produce light.\nVerified source locator: printed page 9" in prompt


@pytest.mark.parametrize(
    "text",
    [
        "Page 9 explains that stars produce light.",
        "On printed page 9, stars produce light.",
        "৯ নম্বর পাতায় তারা সম্পর্কে লেখা আছে।",
    ],
)
def test_navigation_numbers_are_attested_only_by_the_actual_cited_printed_page(text):
    from services.api.grounding import claim_content

    assert "9" not in claim_content(text, ["9"])
    with pytest.raises(ValueError, match="printed pages"):
        claim_content(text, ["8"])
    with pytest.raises(ValueError):
        claim_content(text, ["9", "8"])


def test_scientific_numbers_are_not_removed_with_the_navigation_prefix():
    from services.api.grounding import claim_content, supported_by

    content = claim_content("Page 9 says the Earth takes 400 days to orbit the Sun.", ["9"])
    assert "400" in content
    assert not supported_by(content, ["The Earth takes 365 days to orbit the Sun."])


def test_live_transport_halts_on_unknown_usage_and_redacts_error_keys(tmp_path):
    from types import SimpleNamespace
    import httpx
    from services.api.openai_tutor import OpenAITutor
    from services.ingestion.phase_b2 import RecordedClient

    secret = "synthetic-credential-must-not-be-written"
    transport = RecordedClient(tmp_path, SimpleNamespace(question_id="mock-only"))
    seen = []

    def reject(request):
        seen.append(request)
        return httpx.Response(401, json={"error": {"code": "invalid_api_key", "message": secret}})

    transport.client = httpx.AsyncClient(transport=httpx.MockTransport(reject))

    async def probe():
        request = {
            "model": "gpt-5.4-mini",
            "store": False,
            "service_tier": "default",
            "max_output_tokens": 100,
        }
        await transport.post(OpenAITutor.URL, headers={"Authorization": secret}, json=request)
        assert transport.halt
        with pytest.raises(ValueError):
            await transport.post(OpenAITutor.URL, headers={"Authorization": secret}, json=request)
        await transport.client.aclose()

    asyncio.run(probe())
    assert len(seen) == 1
    assert all(secret not in p.read_text() for p in tmp_path.iterdir())
