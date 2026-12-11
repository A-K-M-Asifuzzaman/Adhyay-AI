"""R-01 query understanding and answer labelling. Deterministic fixtures, no model."""

import asyncio

from services.api.grounding import extractive_answer, verify_answer
from services.api.multilingual_rag import explicit_premise
from services.api.query_parts import MAX_PARTS, generic_only, split_parts
from services.api.reader import evidence, scope_for
from services.api.seed_demo import CHAPTER, REVISION
from services.api.sources import RevisionRow
from services.api.tutor import labelled

from test_f02_rag import new_retriever
from test_slice import connection, edit, engine  # noqa: F401


def test_questions_split_into_independently_retrievable_parts():
    assert split_parts("What is evaporation?") == ["What is evaporation"]
    assert split_parts("How do plants make food using sunlight and water?") == [
        "How do plants make food using sunlight and water"
    ]  # one question about two things is not two questions
    assert split_parts("What is a lever and what is a pulley?") == [
        "What is a lever",
        "what is a pulley",
    ]
    assert split_parts("Compare a lever and a pulley.") == ["lever", "pulley"]
    assert split_parts("লিভার কী এবং কপিকল কী?") == ["লিভার কী", "কপিকল কী"]
    assert split_parts("liver ki ar kopikol ki?") == ["liver ki", "kopikol ki"]
    assert split_parts("এসিড ও ক্ষারের পার্থক্য কী?") == ["এসিড", "ক্ষারের"]
    assert split_parts("Explain photosynthesis and respiration and compare their differences.") == [
        "photosynthesis",
        "respiration",
    ]
    many = "What is a? What is b? What is c? What is d? What is e?"
    assert len(split_parts(many)) == MAX_PARTS  # bounded


def test_generic_questions_and_can_premises():
    assert generic_only(["explain", "process"]) and not generic_only(["explain", "lever"])
    assert explicit_premise("Why can sound travel through empty space?") == (
        "sound can travel through empty space"
    )
    assert explicit_premise("Why could it rain?") is None  # possibility, not a stated fact


def test_partial_ambiguous_and_follow_up_turns(connection):  # noqa: F811
    async def run():
        retriever = new_retriever()
        with edit(connection) as db:
            r = db.get(RevisionRow, REVISION)
            records = evidence(db, r, [CHAPTER])
            scope = scope_for(r, [CHAPTER])
            part = await retriever.plan("What does evaporation do? Who wrote Hamlet?", records)
            answer = verify_answer(extractive_answer(part.context.evidence, "en"), records, scope)
            shown = labelled(answer, part, "en")
            assert shown.answer_status == "partial" and shown.citations
            assert "Not covered in this book: Who wrote Hamlet." in shown.limitations
            verify_answer(shown, records, scope)  # a partial answer re-verifies (replay)
            vague = await retriever.plan("Explain the process.", records)
            assert vague.ambiguous and not vague.context.evidence
            assert labelled(answer, vague, "en").answer_status == "not_found"
            first = await retriever.plan("What does evaporation do?", records)
            again = await retriever.plan("Give another example.", records, first.context.evidence)
            assert "bind_follow_up" in again.stages
            assert {e.page.id for e in again.context.evidence} <= {
                e.page.id for e in first.context.evidence
            } and again.context.evidence

    asyncio.run(run())
