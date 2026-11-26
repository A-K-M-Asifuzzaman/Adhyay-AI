"""Reproducible retrieval and answer-quality evaluation on OCR'd NCTB books.

    python -m services.ingestion.evaluate --data DIR [--gold FILE] [--tutor extractive|openai]

Retrieval (free, deterministic): BM25, dense (HashEmbedder unless --embedder openai), and the
hybrid RRF ranker, scored by recall@k and MRR against gold pages; plus the abstention gate on
off-topic questions. Scope is one whole book, as a learner's scope would be.

Answer quality: each question's top-k passages go to a tutor. `extractive` (default, free) is a
deterministic stand-in that quotes the top passage, so its numbers measure the pipeline, not a
model. `openai` makes paid calls and refuses to start without --cap-usd; it uses an in-process
budget for that run only.
"""

import argparse
import asyncio
import json
import os
import re
from contextlib import contextmanager
from decimal import Decimal
from pathlib import Path

from services.api.grounding import supported_by
from services.api.retrieval import (
    route_to_page,
    BM25,
    Doc,
    HashEmbedder,
    HybridRetriever,
    VectorIndex,
    hybrid_rank,
    tokens,
)
from services.ingestion.nctb import chunks

GOLD = Path(__file__).parent / "eval" / "c6-science.json"


class RunBudget:
    """Cap for one evaluation run (the app uses the PostgreSQL ledger instead)."""

    def __init__(self, cap: Decimal):
        self.cap, self.spent = cap, Decimal(0)

    @contextmanager
    def charge(self, model, input_tokens, max_output_tokens):
        from services.api.openai_tutor import BudgetExceeded, cost

        reserved = cost(model, input_tokens, max_output_tokens)
        if self.spent + reserved > self.cap:
            raise BudgetExceeded(model)
        self.spent += reserved
        actual = []
        yield lambda i, o: actual.append(cost(model, i, o))
        if actual:
            self.spent += actual[-1] - reserved


class Extractive:
    """Free stand-in tutor: quotes the first sentence of the top passage."""

    async def ask(self, question, language, quotes):
        if not quotes:
            return {"status": "not_found", "claims": []}, None
        label, text = next(iter(quotes.items()))
        first = re.split(r"(?<=[.?!।])\s", text.strip(), maxsplit=1)[0]
        return {"status": "grounded", "claims": [{"text": first, "evidence": [label]}]}, None


def prompt_size(question: str, language: str, quotes: dict[str, str]) -> int:
    from services.api.openai_tutor import INSTRUCTIONS, LANGUAGES, count_tokens, render

    return count_tokens(
        render(INSTRUCTIONS.format(language=LANGUAGES[language]), question, quotes), "gpt-5.4-mini"
    )


def check_gold(book: dict, pages: dict[int, str]) -> None:
    for item in book["questions"]:
        text = " ".join(pages.get(p, "") for p in item["pages"]).casefold()
        missing = [t for t in item["terms"] if t.casefold() not in text]
        if missing:
            raise SystemExit(f"gold pages {item['pages']} lack {missing} for: {item['q']}")


def rank_scores(ranking: list[str], page_of: dict[str, int], gold: set[int]) -> int | None:
    for i, doc_id in enumerate(ranking):
        if page_of[doc_id] in gold:
            return i + 1
    return None


def summary(ranks: list[int | None]) -> dict:
    n = len(ranks)
    return {
        "recall@1": round(sum(1 for r in ranks if r and r <= 1) / n, 3),
        "recall@4": round(sum(1 for r in ranks if r and r <= 4) / n, 3),
        "recall@10": round(sum(1 for r in ranks if r and r <= 10) / n, 3),
        "mrr": round(sum(1 / r for r in ranks if r) / n, 3),
    }


async def evaluate(data: Path, gold_path: Path, tutor, embedder, k: int, overlap: int = 0) -> dict:
    gold = json.loads(gold_path.read_text())
    all_chunks = list(chunks(data, overlap=overlap))
    report = {
        "gold": str(gold_path.name),
        "embedder": embedder.model,
        "k": k,
        "overlap": overlap,
        "books": [],
    }
    for book in gold["books"]:
        mine = [c for c in all_chunks if c["token"] == book["token"]]
        if not mine:
            raise SystemExit(f"no OCR chunks for {book['token']}; run nctb ocr first")
        pages: dict[int, str] = {}
        for c in mine:
            pages[c["pdf_page_index"]] = pages.get(c["pdf_page_index"], "") + "\n" + c["text"]
        check_gold(book, pages)
        docs = [Doc(c["id"], c["text"]) for c in mine]
        page_of = {c["id"]: c["pdf_page_index"] for c in mine}
        index = VectorIndex(embedder)
        await index.ensure(docs)
        bm25 = BM25([tokens(d.text) for d in docs])
        gate = HybridRetriever(index, k=k)
        ranks = {"bm25": [], "dense": [], "hybrid": []}
        positives = []
        for item in book["questions"]:
            gold_pages = set(item["pages"])
            s = bm25.scores(tokens(item["q"]))
            lex = [docs[i].id for i in sorted(range(len(docs)), key=lambda i: -s[i]) if s[i] > 0]
            dense = [d for d, _ in await index.search(item["q"], docs, 20)]
            hybrid = await hybrid_rank(item["q"], docs, index, k=k)
            ranks["bm25"].append(rank_scores(lex, page_of, gold_pages))
            ranks["dense"].append(rank_scores(dense, page_of, gold_pages))
            ranks["hybrid"].append(rank_scores(hybrid.ids, page_of, gold_pages))
            positives.append((item, hybrid))
        negatives = [(q, await hybrid_rank(q, docs, index, k=k)) for q in book["negatives"]]

        # Answer quality over the hybrid top-k.
        text_of = {d.id: d.text for d in docs}
        answered = supported = relevant_citations = citations = abstained_neg = 0
        prompt_tokens = []
        for item, hybrid in positives:
            ids = hybrid.ids[:k] if gate.supported(hybrid) else []
            quotes = {f"E{i + 1}": text_of[d] for i, d in enumerate(ids)}
            prompt_tokens.append(prompt_size(item["q"], book["language"], quotes))
            reply, _ = await tutor.ask(item["q"], book["language"], quotes)
            if reply["status"] != "grounded" or not reply["claims"]:
                continue
            answered += 1
            ok = True
            for claim in reply["claims"]:
                cited = [quotes[e] for e in claim["evidence"] if e in quotes]
                ok &= bool(cited) and len(cited) == len(claim["evidence"])
                ok &= supported_by(claim["text"], cited)
                for e in claim["evidence"]:
                    citations += 1
                    if e in quotes and page_of[ids[int(e[1:]) - 1]] in set(item["pages"]):
                        relevant_citations += 1
            supported += ok
        for q, hybrid in negatives:
            ids = hybrid.ids[:k] if gate.supported(hybrid) else []
            quotes = {f"E{i + 1}": text_of[d] for i, d in enumerate(ids)}
            reply, _ = await tutor.ask(q, book["language"], quotes)
            abstained_neg += reply["status"] != "grounded" or not reply["claims"]
        n, m = len(positives), len(negatives)
        report["books"].append(
            {
                "token": book["token"],
                "language": book["language"],
                "chunks": len(docs),
                "questions": n,
                "negatives": m,
                "retrieval": {name: summary(r) for name, r in ranks.items()},
                "gate": {
                    "kept_positive": sum(gate.supported(h) for _, h in positives) / n,
                    "abstained_negative": sum(not gate.supported(h) for _, h in negatives) / m,
                    "coverage_positive": [round(h.coverage, 2) for _, h in positives],
                    "coverage_negative": [round(h.coverage, 2) for _, h in negatives],
                    "dense_positive": [round(h.best_dense, 2) for _, h in positives],
                    "dense_negative": [round(h.best_dense, 2) for _, h in negatives],
                },
                "answers": {
                    "tutor": type(tutor).__name__,
                    "answered": round(answered / n, 3),
                    "verifier_pass": round(supported / answered, 3) if answered else None,
                    "citations_on_gold_pages": round(relevant_citations / citations, 3)
                    if citations
                    else None,
                    "abstained_negative": round(abstained_neg / m, 3),
                    # Exact o200k_base size of the prompt a GPT-5 model would receive.
                    "prompt_tokens_mean": round(sum(prompt_tokens) / n),
                    "prompt_tokens_max": max(prompt_tokens),
                },
            }
        )
    report["page_questions"] = page_questions(gold.get("page_questions", []), all_chunks)
    return report


def page_questions(cases: list[dict], all_chunks: list[dict]) -> dict:
    """Printed-page references ("page 20 problem 7") must route to the right page and problem."""
    details = []
    for case in cases:
        mine = [c for c in all_chunks if c["token"] == case["token"]]
        ids = route_to_page(case["q"], [(c["id"], c["printed_page"], c["text"]) for c in mine])
        first = next((c for c in mine if ids and c["id"] == ids[0]), None)
        ok = (
            bool(first)
            and first["pdf_page_index"] == case["pdf_page"]
            and case["contains"] in first["text"]
        )
        details.append(
            {"q": case["q"], "ok": ok, "pdf_page": first["pdf_page_index"] if first else None}
        )
    n = len(details)
    return {
        "cases": n,
        "first_chunk_correct": round(sum(d["ok"] for d in details) / n, 3) if n else None,
        "details": details,
    }


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.evaluate")
    p.add_argument("--data", type=Path, required=True)
    p.add_argument("--gold", type=Path, default=GOLD)
    p.add_argument("--k", type=int, default=4)
    p.add_argument("--tutor", choices=["extractive", "openai"], default="extractive")
    p.add_argument("--embedder", choices=["hash", "openai"], default="hash")
    p.add_argument("--model", default="gpt-5.4-mini")
    p.add_argument("--embedding-model", default="text-embedding-3-small")
    p.add_argument("--cap-usd", type=Decimal)
    p.add_argument("--out", type=Path)
    p.add_argument("--overlap", type=int, default=0)
    a = p.parse_args(argv)
    paid = a.tutor == "openai" or a.embedder == "openai"
    if paid and (
        a.cap_usd is None or a.cap_usd <= 0 or not os.environ.get("ADHYAY_OPENAI_API_KEY")
    ):
        raise SystemExit("paid evaluation needs ADHYAY_OPENAI_API_KEY and a positive --cap-usd")
    budget = RunBudget(a.cap_usd or Decimal(0))
    key = os.environ.get("ADHYAY_OPENAI_API_KEY", "")
    if a.embedder == "openai":
        from services.api.retrieval import OpenAIEmbedder

        embedder = OpenAIEmbedder(key, a.embedding_model, budget)
    else:
        embedder = HashEmbedder()
    if a.tutor == "openai":
        from services.api.openai_tutor import OpenAITutor

        tutor = OpenAITutor(key, a.model, budget)
    else:
        tutor = Extractive()
    report = asyncio.run(evaluate(a.data, a.gold, tutor, embedder, a.k, a.overlap))
    report["spent_usd"] = str(budget.spent)
    text = json.dumps(report, ensure_ascii=False, indent=1)
    if a.out:
        a.out.write_text(text + "\n")
    print(text)


if __name__ == "__main__":
    main()
