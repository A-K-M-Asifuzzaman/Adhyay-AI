"""Hybrid retrieval, OpenAI adapters and the spend budget. No network: every OpenAI call goes to
an httpx.MockTransport, and the budget runs against the real test PostgreSQL."""

import asyncio
import json
from contextlib import contextmanager
from decimal import Decimal

import httpx
import pytest
from pydantic import ValidationError
from sqlalchemy import delete

from services.api.grounding import supported_by, verify_answer
from services.api.openai_tutor import Budget, BudgetExceeded, OpenAITutor, SpendRow, cost
from services.api.reader import scope_for
from services.api.retrieval import (
    BM25,
    Doc,
    HashEmbedder,
    HybridRetriever,
    OpenAIEmbedder,
    VectorIndex,
    hybrid_rank,
    rrf,
    tokens,
)
from services.api.schemas import Answer, Usage
from services.api.settings import Settings

from test_grounding import records  # noqa: F401  (fixture)
from live_helpers import LIVE_FIELDS, generous_ledger
from test_slice import SCOPE, URL, connection, create_session, engine, events, headers  # noqa: F401
from test_slice import client as slice_client  # noqa: F401

run = asyncio.run


class FakeBudget:
    def __init__(self, allow=True):
        self.allow, self.charges = allow, []

    @contextmanager
    def charge(self, model, input_tokens, max_output_tokens):
        if not self.allow:
            raise BudgetExceeded(model)
        settled = []
        yield lambda i, o: settled.append((i, o))
        self.charges.append((model, input_tokens, max_output_tokens, settled))


def responses_body(payload, input_tokens=420, output_tokens=60, status="completed"):
    return {
        "status": status,
        "output": [
            {"type": "message", "content": [{"type": "output_text", "text": json.dumps(payload)}]}
        ],
        "usage": {"input_tokens": input_tokens, "output_tokens": output_tokens},
    }


def mock_openai(reply, seen=None):
    def handler(request: httpx.Request):
        if seen is not None:
            seen.append(request)
        return httpx.Response(200, json=reply(json.loads(request.content)))

    return httpx.AsyncClient(transport=httpx.MockTransport(handler))


# --- retrieval -------------------------------------------------------------------------------


def test_bangla_words_stay_whole_and_bm25_ranks_the_matching_passage():
    assert tokens("বাষ্পীভবন পানিকে বাষ্পে পরিণত করে।") == ["বাষ্পীভবন", "পানিকে", "বাষ্পে", "পরিণত", "করে"]
    docs = [
        tokens(t)
        for t in ["Plants make food by photosynthesis.", "Evaporation turns water into vapour."]
    ]
    scores = BM25(docs).scores(tokens("what does evaporation do"))
    assert scores[1] > 0 == scores[0]


def test_hash_embedder_is_deterministic_and_normalised():
    a, b = run(HashEmbedder().embed(["Evaporation changes water", "Evaporation changes water"]))
    assert a == b and abs(sum(x * x for x in a) - 1) < 1e-9


def test_rrf_rewards_agreement():
    assert rrf([["a", "b", "c"], ["b", "a"]])[:2] == ["a", "b"]
    assert rrf([["x"], ["y", "x"]])[0] == "x"


def test_vector_search_never_leaves_the_allowed_scope():
    index = VectorIndex(HashEmbedder())
    inside = [Doc("in-1", "Condensation changes vapour into liquid water.")]
    outside = [Doc("out-1", "Evaporation changes liquid water into water vapour.")]
    run(index.ensure(inside + outside))
    hits = run(index.search("What does evaporation do?", inside, 5))
    assert [d for d, _ in hits] == ["in-1"]


def test_changed_text_gets_a_new_vector():
    index = VectorIndex(HashEmbedder())
    run(index.ensure([Doc("b1", "old text about rivers")]))
    ranked = run(hybrid_rank("rivers", [Doc("b1", "new text about mountains")], index))
    assert ranked.ids == ["b1"] and ranked.coverage == 0


def test_hybrid_retriever_finds_evidence_and_abstains_off_topic(records):  # noqa: F811
    retriever = HybridRetriever(VectorIndex(HashEmbedder()))
    found = run(retriever.retrieve("What does evaporation do?", records))
    assert found[0].block.id == "demo-r1-p1-evaporation"
    assert run(retriever.retrieve("Who won the 1998 football world cup?", records)) == []
    assert run(retriever.retrieve("anything", [])) == []


# --- OpenAI embedder -------------------------------------------------------------------------


def test_openai_embedder_sends_backend_key_and_meters_usage():
    seen, budget = [], FakeBudget()

    def reply(body):
        return {
            "data": [
                {"index": i, "embedding": [0.1 * (i + 1), 0.2]} for i in range(len(body["input"]))
            ][::-1],
            "usage": {"prompt_tokens": 7, "total_tokens": 7},
        }

    e = OpenAIEmbedder("sk-test", "text-embedding-3-small", budget, mock_openai(reply, seen))
    vectors = run(e.embed(["one", "two"]))
    assert vectors == [[0.1, 0.2], [0.2, 0.2]]  # reordered by index
    assert seen[0].headers["authorization"] == "Bearer sk-test"
    assert json.loads(seen[0].content)["model"] == "text-embedding-3-small"
    assert budget.charges[0][0] == "text-embedding-3-small" and budget.charges[0][3] == [(7, 0)]


def test_budget_refusal_happens_before_any_request():
    seen = []
    e = OpenAIEmbedder(
        "sk-test", "text-embedding-3-small", FakeBudget(False), mock_openai(dict, seen)
    )
    with pytest.raises(BudgetExceeded):
        run(e.embed(["one"]))
    assert seen == []


# --- OpenAI tutor ----------------------------------------------------------------------------


def tutor(reply, budget=None, seen=None):
    return OpenAITutor("sk-test", "gpt-5.4-mini", budget or FakeBudget(), mock_openai(reply, seen))


def test_generated_answer_cites_real_excerpts_and_verifies(records):  # noqa: F811
    seen = []
    # QA-01-R1 (M02): the claim restates the excerpt in its own words. An inference the excerpt
    # does not state ("so the water slowly disappears") is no longer accepted (asserted below).
    claim = "Liquid water changes into water vapour during evaporation."
    t = tutor(
        lambda _: responses_body(
            {"status": "grounded", "claims": [{"text": claim, "evidence": ["E1"]}]}
        ),
        seen=seen,
    )
    answer = run(t.generate("What does evaporation do?", "en", records[:1]))
    verified = verify_answer(
        answer, records, scope_for(records[0].revision, [records[0].chapter.id])
    )
    assert verified.claims[0].support_status == "model_cited"
    assert verified.citations[0].verification_status == "verified_excerpt"
    elaborated = tutor(
        lambda _: responses_body(
            {
                "status": "grounded",
                "claims": [
                    {
                        "text": "Evaporation changes liquid water into water vapour, "
                        "so the water slowly disappears.",
                        "evidence": ["E1"],
                    }
                ],
            }
        )
    )
    unsupported = run(elaborated.generate("What does evaporation do?", "en", records[:1]))
    with pytest.raises(ValueError, match="not supported"):
        verify_answer(unsupported, records, scope_for(records[0].revision, [records[0].chapter.id]))
    assert answer.usage.provider == "openai" and answer.usage.input_tokens == 420
    assert answer.usage.cost_usd == str(cost("gpt-5.4-mini", 420, 60))
    request = json.loads(seen[0].content)
    assert request["store"] is False and request["text"]["format"]["strict"] is True
    assert (
        "[E1] Evaporation changes liquid water into water vapour." in request["input"][0]["content"]
    )
    assert any("not reviewed by a teacher" in x for x in answer.limitations)


def test_model_abstention_and_no_evidence_are_honest(records):  # noqa: F811
    t = tutor(lambda _: responses_body({"status": "not_found", "claims": []}))
    answer = run(t.generate("Who wrote Hamlet?", "en", records))
    assert (
        answer.answer_status == "not_found"
        and not answer.citations
        and answer.usage.provider == "openai"
    )
    seen = []
    t = tutor(lambda _: responses_body({}), seen=seen)
    assert run(t.generate("anything", "en", [])).answer_status == "not_found" and seen == []


@pytest.mark.parametrize(
    "payload",
    [
        {"status": "grounded", "claims": [{"text": "Water boils.", "evidence": ["E9"]}]},
        {"status": "grounded", "claims": [{"text": "Water boils.", "evidence": []}]},
    ],
)
def test_claims_citing_unknown_or_no_evidence_fail_closed(records, payload):  # noqa: F811
    with pytest.raises(ValueError):
        run(tutor(lambda _: responses_body(payload)).generate("q", "en", records))


def test_incomplete_response_fails_closed(records):  # noqa: F811
    with pytest.raises(ValueError):
        run(tutor(lambda _: responses_body({}, status="incomplete")).generate("q", "en", records))


def test_unsupported_generated_claim_is_rejected_by_the_verifier(records):  # noqa: F811
    invented = "Photosynthesis in green plants produces oxygen and glucose."
    t = tutor(
        lambda _: responses_body(
            {"status": "grounded", "claims": [{"text": invented, "evidence": ["E1"]}]}
        )
    )
    answer = run(t.generate("What does evaporation do?", "en", records[:1]))
    with pytest.raises(ValueError, match="not supported"):
        verify_answer(answer, records, scope_for(records[0].revision, [records[0].chapter.id]))


def test_support_check():
    quote = ["Evaporation changes liquid water into water vapour."]
    assert supported_by("Evaporation turns liquid water into vapour.", quote)
    assert not supported_by("Volcanoes erupt molten rock.", quote)
    # QA-01-R1 (M02): contradictions the lexical check used to accept.
    assert not supported_by("Evaporation does not change liquid water into water vapour.", quote)
    assert not supported_by("Condensation changes liquid water into water vapour.", quote)
    assert not supported_by("", quote)


def test_usage_wire_rules():
    assert Usage(provider="deterministic_demo").cost_usd == "0"
    with pytest.raises(ValidationError):
        Usage(provider="deterministic_demo", input_tokens=5)
    with pytest.raises(ValidationError):
        Usage(provider="openai", cost_usd="-1")


# --- settings --------------------------------------------------------------------------------


@pytest.mark.parametrize(
    "values,ok",
    [
        ({}, True),
        ({"retrieval": "hybrid"}, True),
        ({"tutor": "openai", "retrieval": "hybrid"}, False),  # no key
        ({"tutor": "openai", "retrieval": "hybrid", "openai_api_key": "k"}, False),  # no cap
        (
            {
                "tutor": "openai",
                "retrieval": "hybrid",
                "openai_api_key": "k",
                "openai_monthly_cap_usd": "0",
            },
            False,
        ),
        (
            {"tutor": "openai", "openai_api_key": "k", "openai_monthly_cap_usd": "5"},
            False,
        ),  # demo retrieval
        (
            {
                "tutor": "openai",
                "retrieval": "hybrid",
                "openai_api_key": "k",
                "openai_monthly_cap_usd": "5",
                "openai_model": "gpt-unknown",
            },
            False,
        ),
        ({"openai_api_key": "k"}, False),  # key without a feature
        (
            {
                "tutor": "openai",
                "retrieval": "hybrid",
                "openai_api_key": "k",
                "openai_monthly_cap_usd": "5",
            },
            False,  # Phase E-02: live answers also need activation and every runtime limit
        ),
        (
            {
                "tutor": "openai",
                "retrieval": "hybrid",
                "openai_api_key": "k",
                "openai_monthly_cap_usd": "5",
                **LIVE_FIELDS,
            },
            True,
        ),
    ],
)
def test_paid_calls_need_key_cap_and_known_price(values, ok):
    make = lambda: Settings(env="test", database_url=URL, **values)  # noqa: E731
    if ok:
        make()
    else:
        with pytest.raises(ValidationError):
            make()


# --- budget on PostgreSQL ----------------------------------------------------------------------


@pytest.fixture
def budget(engine):  # noqa: F811
    from sqlalchemy.orm import sessionmaker

    sessions = sessionmaker(engine, expire_on_commit=False)
    with sessions() as s, s.begin():
        s.execute(delete(SpendRow))
    yield Budget(sessions, Decimal("0.01"))
    with sessions() as s, s.begin():
        s.execute(delete(SpendRow))


def test_budget_reserves_worst_case_settles_actual_and_refuses_past_cap(budget):
    with budget.charge("gpt-5.4-mini", 1000, 800) as settle:
        assert budget.spent() == cost("gpt-5.4-mini", 1000, 800)
        settle(1000, 100)
    assert budget.spent() == cost("gpt-5.4-mini", 1000, 100)
    with pytest.raises(RuntimeError), budget.charge("gpt-5.4-mini", 1000, 800):
        raise RuntimeError("provider failed")  # a failed call keeps its reservation
    assert budget.spent() == cost("gpt-5.4-mini", 1000, 100) + cost("gpt-5.4-mini", 1000, 800)
    with pytest.raises(BudgetExceeded), budget.charge("gpt-5.4-mini", 1000, 2000):
        pass
    assert budget.spent() <= Decimal("0.01")


# --- end to end through FastAPI ----------------------------------------------------------------


def test_live_turn_is_verified_labelled_live_metered_and_replayable(slice_client, budget):  # noqa: F811
    claim = "Evaporation changes liquid water into water vapour."

    def reply(request):
        # Cite whichever label the backend gave the evaporation excerpt.
        import re

        label = re.search(r"\[(E\d+)\] " + re.escape(claim), request["input"][0]["content"]).group(
            1
        )
        # QA-01-R1 (M02): a supported restatement; "It happens at the surface." is not in the
        # excerpt and is now rejected (see test_generated_answer_cites_real_excerpts_and_verifies).
        text = "Liquid water changes into water vapour during evaporation."
        return responses_body(
            {"status": "grounded", "claims": [{"text": text, "evidence": [label]}]}
        )

    app = slice_client.app
    budget.cap = Decimal("1")
    app.state.retriever = HybridRetriever(VectorIndex(HashEmbedder()))
    app.state.tutor_provider = OpenAITutor("sk-test", "gpt-5.4-mini", budget, mock_openai(reply))
    app.state.ai_ledger = generous_ledger(budget.sessions)  # Phase E-02: every live answer reserves
    sid = create_session(slice_client).json()["data"]["id"]
    r = slice_client.post(
        f"/v1/tutor/sessions/{sid}/turns",
        json={"question": "What does evaporation do?", "language": "en"},
        headers=headers("a", "turn-live-0001"),
    )
    assert r.status_code == 202, r.text
    values = events(slice_client, r.json()["data"]["events_path"])
    assert {e["status"] for e in values} == {"live"}
    answer = Answer.model_validate(values[-1]["data"])
    assert answer.claims[0].support_status == "model_cited" and answer.usage.provider == "openai"
    assert answer.usage.cost_usd is None  # Phase E-02: amounts stay server-side
    assert budget.spent() == cost("gpt-5.4-mini", 420, 60)
    # Replay re-verifies against PostgreSQL and keeps the live label.
    assert events(slice_client, r.json()["data"]["events_path"]) == values


def test_exhausted_budget_falls_back_to_the_textbook(slice_client, budget):  # noqa: F811
    # Phase E-02: an exhausted budget no longer ends in a 429; the learner gets the textbook's
    # own words with an "AI unavailable" notice, and nothing is sent.
    app = slice_client.app
    app.state.retriever = HybridRetriever(VectorIndex(HashEmbedder()))
    seen = []
    app.state.tutor_provider = OpenAITutor(
        "sk-test", "gpt-5.4-mini", Budget(budget.sessions, Decimal("0.000001")),
        mock_openai(dict, seen),
    )  # fmt: skip
    app.state.ai_ledger = generous_ledger(budget.sessions)
    sid = create_session(slice_client).json()["data"]["id"]
    r = slice_client.post(
        f"/v1/tutor/sessions/{sid}/turns",
        json={"question": "What does evaporation do?", "language": "en"},
        headers=headers("a", "turn-cap-0001"),
    )
    assert r.status_code == 202, r.text
    answer = Answer.model_validate(
        events(slice_client, r.json()["data"]["events_path"])[-1]["data"]
    )
    assert answer.notice == "ai_unavailable" and not seen
    assert {c.support_status for c in answer.claims} == {"excerpt_only"}


# --- printed page references --------------------------------------------------------------------


@pytest.mark.parametrize(
    "question,expected",
    [
        ("10 no page 2 no math", (10, 2)),
        ("10 no page er 2 no math solve koro", (10, 2)),
        ("১০ নং পৃষ্ঠার ২ নং অংক", (10, 2)),
        ("২০ পৃষ্ঠার ৫ নং প্রশ্ন", (20, 5)),
        ("পৃষ্ঠা ২০ এর উদাহরণ ৩", (20, 3)),
        ("page 20 problem 7", (20, 7)),
        ("Solve question 3 on page 45", (45, 3)),
        ("pg 12 q 4", (12, 4)),
        ("page 12", (12, None)),
        ("What does evaporation do?", (None, None)),
        ("Explain the 3 states of matter", (None, None)),
    ],
)
def test_students_page_and_problem_references_are_parsed(question, expected):
    from services.api.retrieval import page_reference

    assert page_reference(question) == expected


def test_page_reference_routes_to_the_printed_page_and_problem():
    from services.api.retrieval import route_to_page

    items = [
        ("p9", 9, "9 Mathematics\n1. Add 2 and 3."),
        ("p10a", 10, "10 Mathematics\n1. Find the H.C.F. of 12 and 18."),
        ("p10b", 10, "২। ১২ ও ১৮ এর ল.সা.গু. নির্ণয় কর।"),
        ("p10c", 10, "3. Divide 45 by 5."),
        ("p11", 11, "Mathematics 11\n2. Not this one."),
    ]
    assert route_to_page("১০ নং পৃষ্ঠার ২ নং অংক", items) == ["p10b", "p10a", "p10c"]
    assert route_to_page("page 10 problem 3", items)[0] == "p10c"
    assert route_to_page("page 10", items) == ["p10a", "p10b", "p10c"]
    assert route_to_page("page 99 problem 1", items) == []  # not in scope: abstain
    assert route_to_page("What is H.C.F.?", items) is None


def test_retriever_never_maps_a_page_reference_to_the_pdf_index(records):  # noqa: F811
    # Demo pages are PDF pages 0 and 1, printed "D-7" and "D-8": "page 1" must not match.
    retriever = HybridRetriever(VectorIndex(HashEmbedder()))
    assert run(retriever.retrieve("page 1", records)) == []
    assert run(retriever.retrieve("page 7 question 1", records)) == []


# --- Phase A safety: cache and recorder --------------------------------------------------------


def test_cached_embedder_never_pays_twice(tmp_path):
    from services.ingestion.phase_a import CachedEmbedder

    seen = []

    def reply(body):
        return {
            "data": [{"index": i, "embedding": [1.0, 0.0]} for i in range(len(body["input"]))],
            "usage": {"prompt_tokens": 3},
        }

    inner = OpenAIEmbedder(
        "sk-test", "text-embedding-3-small", FakeBudget(), mock_openai(reply, seen)
    )
    cached = CachedEmbedder(inner, tmp_path / "c.json")
    run(cached.embed(["a", "b", "a"]))
    run(CachedEmbedder(inner, tmp_path / "c.json").embed(["b", "a"]))  # fresh process, same cache
    assert len(seen) == 1 and json.loads(seen[0].content)["input"] == ["a", "b"]


def test_recorder_logs_actual_cost_and_refuses_past_the_cap_before_sending(budget, tmp_path):
    from services.ingestion.phase_a import Recorder

    budget.cap = Decimal("0.0001")
    rec = Recorder(budget, tmp_path / "calls.jsonl")
    seen = []

    def reply(body):
        return {"data": [{"index": 0, "embedding": [1.0]}], "usage": {"prompt_tokens": 1000}}

    e = OpenAIEmbedder("sk-test", "text-embedding-3-small", rec, mock_openai(reply, seen))
    run(e.embed(["first " * 1000]))
    assert rec.calls[-1]["status"] == "ok" and rec.calls[-1]["cost_usd"] == str(
        cost("text-embedding-3-small", 1000, 0)
    )
    big = OpenAIEmbedder("sk-test", "text-embedding-3-large", rec, mock_openai(reply, seen))
    with pytest.raises(BudgetExceeded):
        run(big.embed(["x " * 5000]))
    assert rec.calls[-1]["status"] == "refused_by_cap" and len(seen) == 1
    assert budget.spent() <= Decimal("0.0001")
    assert [
        json.loads(line)["status"] for line in (tmp_path / "calls.jsonl").read_text().splitlines()
    ] == [
        "ok",
        "refused_by_cap",
    ]


def test_numbers_in_claims_must_come_from_the_excerpts():
    en = ["Add the numerators and keep the denominator: 1/5 + 2/5 = 3/5."]
    bn = ["হর ভিন্ন হলে সাধারণ হরে প্রকাশ করতে হয়, যেমন ১/২ + ১/৪ = ২/৪ + ১/৪ = ৩/৪।"]
    assert supported_by("So, 1/5 + 2/5 = 3/5.", en)  # numbers only (Phase A false rejection)
    assert supported_by("উদাহরণ: ১/২ + ১/৪ = ২/৪ + ১/৪ = ৩/৪।", bn)
    assert supported_by("So 1/5 + 2/5 = 3/5.", ["১/৫ + ২/৫ = ৩/৫"])  # Bangla and Latin digits agree
    assert not supported_by("So, 1/5 + 2/5 = 4/5.", en)  # a miscomputed value
    assert not supported_by(
        "The Earth takes 400 days to orbit the Sun.",
        ["The Earth takes about 365 days to go once around the Sun."],
    )


def test_function_words_do_not_outrank_shared_content_words():
    """QA-01-R3: BM25 scored "the"/"of", so for "Describe the two changes of state." the
    instructor configuration (hybrid, hash embedder, k=2) answered from an unrelated sentence
    and one page instead of the evaporation and condensation pages."""
    docs = [
        Doc("surface", "Some of the water can evaporate from the exposed surface."),
        Doc("evaporation", "Evaporation changes liquid water into water vapour."),
        Doc("condensation", "Condensation changes water vapour into liquid water."),
        Doc("tray", "In this demonstration, a shallow tray holds liquid water."),
    ]
    ranked = run(
        hybrid_rank("Describe the two changes of state.", docs, VectorIndex(HashEmbedder()), k=2)
    )
    assert set(ranked.ids[:2]) == {"evaporation", "condensation"}
