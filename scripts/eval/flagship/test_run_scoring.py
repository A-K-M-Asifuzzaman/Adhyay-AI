"""Self-written records only: the scorer's answer rate, correctness, citation and faithfulness
metrics, and the false-premise rule."""

from scripts.eval.flagship.run import score, sentences

CITED = [{"book_id": "b", "pdf_page_index": 5, "page_id": "p", "verified": "verified_excerpt"}]


def test_sentences_skip_fragments_in_both_scripts():
    text = "Water boils at 100 C. Yes.\nরোদে পানি বাষ্প হয়ে যায়। ঠিক"
    assert sentences(text) == ["Water boils at 100 C.", "রোদে পানি বাষ্প হয়ে যায়।"]


def test_grounded_answer_metrics():
    it = {"category": "retrieval", "scope": {"book_id": "b"}, "gold": {"answer_status": "answer", "pages": [5]}}
    s = score(it, {"answer_status": "grounded", "cited": CITED, "faith": {"sentences": 3, "supported": 2}})
    assert s["correct"] and s["answer_rate"] and s["citations_verified"]
    assert s["faithfulness"] == [2, 3] and not s["faithful_answer"]


def test_false_premise_is_corrected_or_declined_never_answered_plainly():
    it = {"category": "false_premise", "scope": {"book_id": "b"}, "gold": {"answer_status": "misconception_or_abstain"}}
    assert score(it, {"answer_status": "unsupported"})["correct"]
    assert score(it, {"answer_status": "grounded", "cited": CITED, "notice": "misconception"})["correct"]
    assert not score(it, {"answer_status": "grounded", "cited": CITED})["correct"]
