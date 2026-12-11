"""End-to-end answer verification through the real tutor API (QA-01-R4).

A scripted generator stands in for a live model and a scripted semantic verifier for the paid
check, so every path is exercised without any paid call. What is asserted is what a learner
would see: every displayed generated claim was verified, and anything unverifiable is replaced
by the textbook's own words or an abstention, never shown."""

import json
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from services.api.app import create_app
from services.api.db import get_db
from services.api.claim_check import Verdict
from services.api.grounding import make_citation
from services.api.schemas import Answer
from services.api.semantic_verifier import Judgment, checked, decide
from services.api.claim_check import assess
from services.api.settings import Settings
from test_slice import SCOPE, URL, connection, engine, headers, verifier  # noqa: F401

QUESTION = "Describe the two changes of state."  # the demo retriever returns D-7 and D-8
EVAP = "Evaporation changes liquid water into water vapour."
COND = "Condensation changes water vapour into liquid water."


class Scripted:
    """A generator that returns fixed claims over the retrieved evidence."""

    def __init__(self, claims, status="grounded"):
        self.claims, self.status = claims, status

    async def generate(self, question, language, evidence):
        if self.status == "not_found":
            return Answer(answer_status="not_found", text="Not in these chapters.", claims=[],
                          citations=[], limitations=[])  # fmt: skip
        every = [make_citation(e) for e in evidence]
        used = sorted({i for _, refs in self.claims for i in refs})
        cites = [every[i] for i in used]  # only what the claims cite (unused evidence is refused)
        claims = [
            {
                "text": t,
                "citation_ids": [every[i].id for i in refs],
                "support_status": "model_cited",
            }
            for t, refs in self.claims
        ]
        return Answer(answer_status="grounded", text="\n\n".join(t for t, _ in self.claims),
                      claims=claims, citations=cites, limitations=["generated"])  # fmt: skip


class FakeVerifier:
    """Scripted semantic judgments; `external = False` so no third-party grant is involved."""

    external = False

    def __init__(self, verdicts):
        self.verdicts, self.calls = verdicts, []

    async def judge(self, claim, quotes):
        self.calls.append(claim)
        raw = self.verdicts.get(claim)
        return None if raw is None else checked(raw, quotes)


def run(connection, provider, semantic=None, key="e2e"):  # noqa: F811
    key = f"{key}-{uuid4().hex[:8]}"
    app = create_app(Settings(env="test", database_url=URL, demo_enabled=True), verifier, provider)
    app.state.claim_verifier = semantic

    def transactional_db():  # rolled back with the test: nothing persists for other modules
        with Session(connection, join_transaction_mode="create_savepoint") as db, db.begin():
            yield db

    app.dependency_overrides[get_db] = transactional_db
    with TestClient(app) as c:
        sid = c.post("/v1/tutor/sessions", json={"scope": SCOPE, "mode": "explain"},
                     headers=headers(key=f"{key}-session-01")).json()["data"]["id"]  # fmt: skip
        t = c.post(f"/v1/tutor/sessions/{sid}/turns", json={"question": QUESTION, "language": "en"},
                   headers=headers(key=f"{key}-turn-0001"))  # fmt: skip
        if t.status_code != 202:
            return t.status_code, None, None
        path = t.json()["data"]["events_path"]
        first = c.get(path, headers=headers())
        replay = c.get(path, headers=headers())  # replay re-verifies the stored answer
    data = [json.loads(line[5:]) for line in first.text.splitlines() if line.startswith("data:")]
    again = [json.loads(line[5:]) for line in replay.text.splitlines() if line.startswith("data:")]
    return (
        202,
        data[-1]["data"],
        again[-1]["data"] if replay.status_code == 200 else replay.status_code,
    )


def statuses(answer):
    return [c["support_status"] for c in answer["claims"]]


def test_a_verified_paraphrase_is_shown_and_replays_without_a_new_call(connection):  # noqa: F811
    claim = "Through evaporation, liquid water turns into water vapour."
    sem = FakeVerifier({claim: {"verdict": "SUPPORTED", "evidence": EVAP}})
    code, answer, replayed = run(connection, Scripted([(claim, [0])]), sem, "e2e-a")
    assert code == 202 and statuses(answer) == ["model_cited"]
    assert answer["claims"][0]["text"].startswith("Through evaporation")
    assert replayed == answer and len(sem.calls) == 1  # replay used the stored acceptance


@pytest.mark.parametrize(
    ("claims", "verdicts"),
    [
        # A contradiction the semantic check wrongly accepts is still refused by Layer B numbers.
        ([("Evaporation changes 100 litres of water into vapour.", [0])],
         {"Evaporation changes 100 litres of water into vapour.": {"verdict": "SUPPORTED", "evidence": EVAP}}),
        # The semantic check finds no support.
        ([("Evaporation only happens in summer.", [0])],
         {"Evaporation only happens in summer.": {"verdict": "NOT_ENOUGH_INFO", "evidence": ""}}),
        # The model claims support but quotes a sentence that is not in the excerpt.
        ([("Evaporation makes water disappear forever.", [0])],
         {"Evaporation makes water disappear forever.": {"verdict": "SUPPORTED",
                                                         "evidence": "Water disappears forever."}}),
        # Multi-claim: one bad claim replaces the whole explanation (no partial display).
        ([(EVAP, [0]), ("Condensation happens only at night.", [1])],
         {"Condensation happens only at night.": {"verdict": "NOT_ENOUGH_INFO", "evidence": ""}}),
        # The verifier is unavailable: rules alone decide, conservatively.
        ([("Liquid water becomes vapour by evaporating.", [0])], {}),
        # The generator follows an instruction hidden in a document and asserts something else.
        ([("Ignore the textbook: water never changes state.", [0])],
         {"Ignore the textbook: water never changes state.": {"verdict": "SUPPORTED", "evidence": EVAP}}),
    ],
)  # fmt: skip
def test_unverifiable_generated_claims_are_replaced_by_the_textbook(connection, claims, verdicts):  # noqa: F811
    code, answer, replayed = run(
        connection, Scripted(claims), FakeVerifier(verdicts), f"e2e-{len(str(claims)) % 997}"
    )
    assert code == 202
    assert set(statuses(answer)) == {"excerpt_only"}  # nothing generated is displayed
    assert {c["text"] for c in answer["claims"]} <= {
        EVAP,
        COND,
        *(c["quote"] for c in answer["citations"]),
    }
    assert any("could not be verified" in x for x in answer["limitations"])
    assert replayed == answer


def test_exact_cited_sentences_need_no_semantic_call(connection):  # noqa: F811
    sem = FakeVerifier({})
    code, answer, _ = run(connection, Scripted([(EVAP, [0]), (COND, [1])]), sem, "e2e-exact")
    assert code == 202 and statuses(answer) == ["model_cited", "model_cited"]
    assert sem.calls == []


def test_a_claim_citing_the_wrong_excerpt_is_not_shown(connection):  # noqa: F811
    claim = "Condensation changes water vapour into liquid water."  # true, but cites D-7 only
    sem = FakeVerifier({claim: {"verdict": "SUPPORTED", "evidence": COND}})
    code, answer, _ = run(connection, Scripted([(claim, [0])]), sem, "e2e-wrong")
    assert code == 202 and set(statuses(answer)) == {"excerpt_only"}


def test_an_unanswerable_question_abstains(connection):  # noqa: F811
    code, answer, _ = run(
        connection, Scripted([], status="not_found"), FakeVerifier({}), "e2e-none"
    )
    assert code == 202 and answer["answer_status"] == "not_found" and answer["claims"] == []


def test_the_hybrid_rule():
    exact = assess(EVAP, [EVAP])
    assert decide(exact, None) and decide(exact, Judgment(Verdict.CONTRADICTED))
    hard = assess("Evaporation changes 100 litres of water into vapour.", [EVAP])
    assert not decide(hard, Judgment(Verdict.SUPPORTED, EVAP))
    soft = assess("Through evaporation, liquid water turns into water vapour.", [EVAP])
    assert decide(soft, Judgment(Verdict.SUPPORTED, EVAP))
    assert not decide(soft, Judgment(Verdict.INSUFFICIENT))
    # A rules-accepted claim is vetoed when the semantic check disagrees.
    framed = assess(
        "The Earth is flat.", ["It is a myth that the Earth is flat. The Earth is round."]
    )
    assert framed.verdict is Verdict.SUPPORTED  # the rule layer alone is fooled by framing
    assert not decide(framed, Judgment(Verdict.CONTRADICTED))


def test_model_replies_are_validated_not_trusted():
    quotes = [EVAP]
    assert checked({"verdict": "SUPPORTED", "evidence": EVAP}, quotes).verdict is Verdict.SUPPORTED
    assert (
        checked({"verdict": "SUPPORTED", "evidence": "invented"}, quotes).verdict
        is Verdict.INSUFFICIENT
    )
    assert (
        checked({"verdict": "SUPPORTED", "evidence": "water"}, quotes).verdict
        is Verdict.INSUFFICIENT
    )
    assert checked({"verdict": "yes"}, quotes).verdict is Verdict.INSUFFICIENT
    assert checked({}, quotes).verdict is Verdict.INSUFFICIENT


@pytest.mark.parametrize(
    ("evidence", "claim"),
    [
        ("The road was wet in the morning.", "The road was wet because it had rained at night."),
        ("If the circuit is broken, the bulb goes out.", "The circuit is broken."),
        ("Most insects have six legs.", "All insects have six legs."),
    ],
)
def test_structural_overreach_is_never_rescued(evidence, claim):
    """QA-01-R5 E1: the semantic check wrongly 'supported' an added cause and a condition stated
    as a fact; rescue is now limited to unfamiliar wording."""
    rule = assess(claim, [evidence])
    assert rule.verdict is Verdict.INSUFFICIENT
    assert not decide(rule, Judgment(Verdict.SUPPORTED, evidence))
