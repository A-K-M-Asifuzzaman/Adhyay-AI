"""Count exact inputs for a proposed, unpaid OpenAI embedding comparison."""

import argparse
import json
import math
import os
from pathlib import Path

from scripts.eval.f02_retrieval import SUITE, authorized_books, questions
from services.api import sources
from services.api.db import make_sessions
from services.api.multilingual_rag import licensed_documents, normalize_query
from services.api.openai_tutor import count_tokens, cost

MODELS = ("text-embedding-3-large", "text-embedding-3-small")
BATCH = 64


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blobs", type=Path, required=True)
    parser.add_argument("--suite", type=Path, default=SUITE)
    parser.add_argument("--split", nargs="+", default=["calibration"])
    args = parser.parse_args()
    sources.BLOB_DIR = args.blobs
    with make_sessions(os.environ["ADHYAY_DATABASE_URL"])() as db:
        library = authorized_books(db, third_party=True)
        passages = [
            d.doc.text for _, _, evidence in library.values() for d in licensed_documents(evidence)
        ]
    queries = [
        normalize_query(q["question"]) for q in questions(args.suite) if q["split"] in args.split
    ]
    out = {}
    for model in MODELS:
        p, q = (sum(count_tokens(item, model) for item in batch) for batch in (passages, queries))
        out[model] = {
            "documents": len(passages),
            "queries": len(queries),
            "document_tokens": p,
            "query_tokens": q,
            "requests": math.ceil(len(passages) / BATCH) + math.ceil(len(queries) / BATCH),
            "cold_cost_usd_at_catalogue_price": str(cost(model, p + q, 0)),
        }
    print(json.dumps({"split": args.split, "suite": str(args.suite)} | out, indent=2))


if __name__ == "__main__":
    main()
