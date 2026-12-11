"""Startup safety checks before a deployment answers with live AI (Phase E-02).

usage: ADHYAY_...=... python -m services.api.live_preflight

Reads the same ADHYAY_* environment the API reads. Makes no network call to any provider and
never prints the key or any amount. Exit 0 only if every check passes; the operator then
starts the API with that same environment. To return to extractive-only mode, start the API
without ADHYAY_TUTOR=openai (or with ADHYAY_TUTOR=demo); nothing else needs changing.
"""

import sys

from sqlalchemy import create_engine, func, select, text

CHECKS: list[tuple[str, bool, str]] = []


def check(name: str, ok: bool, detail: str = "") -> bool:
    CHECKS.append((name, ok, detail))
    return ok


def run(environ=None) -> bool:
    from services.api.settings import Settings

    try:
        settings = Settings.from_env(environ) if environ is not None else Settings.from_env()
    except ValueError as exc:
        # Only the message: a pydantic error's text repeats the raw input, key included.
        errors = exc.errors() if hasattr(exc, "errors") else [{"msg": "invalid configuration"}]
        check(
            "configuration is complete and valid", False, "; ".join(e["msg"] for e in errors)[:300]
        )
        return False
    if not check("live mode requested (ADHYAY_TUTOR=openai)", settings.tutor == "openai",
                 "extractive-only mode is configured; nothing to check"):  # fmt: skip
        return False
    check("configuration is complete and valid", True)
    check("hybrid claim verifier is on", settings.claim_verifier == "hybrid")
    check("evaluated retrieval (hybrid, hash embedder, 4 passages)",
          settings.retrieval == "hybrid" and settings.embedder == "hash" and settings.retrieval_k == 4)  # fmt: skip
    check("evaluated models (gpt-5.4-mini for generation and verification)",
          settings.openai_model == settings.openai_verifier_model == "gpt-5.4-mini")  # fmt: skip
    check("key comes from the environment", bool(settings.openai_api_key))
    check("not a production environment", settings.env != "production")
    try:
        from services.api.app import migration_head
        from services.api.ai_ledger import AiSpendRow
        from services.api.rights import GrantRow
        from services.api.sources import RevisionRow

        engine = create_engine(settings.database_url.get_secret_value())
        with engine.connect() as db:
            current = db.scalar(text("SELECT version_num FROM alembic_version"))
            check("database schema is current", current == migration_head(), f"at {current}")
            db.scalar(select(func.count()).select_from(AiSpendRow.__table__))
            check("spend ledger is reachable", True)
            granted = [
                (book, kind)
                for book, kind, processors in db.execute(
                    select(GrantRow.book_id, RevisionRow.source_kind, GrantRow.processors)
                    .join(RevisionRow, RevisionRow.book_id == GrantRow.book_id)
                    .where(GrantRow.use == "third_party_ai", GrantRow.revoked_at.is_(None))
                )
                if "openai" in (processors or [])
            ]
            books = sorted({b for b, _ in granted})
            check("at least one book may be sent to OpenAI", bool(books), ", ".join(books))
            check("no official (NCTB) book may be sent to OpenAI",
                  all(kind == "synthetic_fixture" for _, kind in granted))  # fmt: skip
        engine.dispose()
    except Exception as exc:
        check("database checks", False, type(exc).__name__)
    return all(ok for _, ok, _ in CHECKS)


def main() -> int:
    ok = run()
    for name, passed, detail in CHECKS:
        print(f"{'PASS' if passed else 'FAIL'}  {name}" + (f"  ({detail})" if detail else ""))
    print("LIVE PREFLIGHT PASSED" if ok else "LIVE PREFLIGHT FAILED: stay in extractive-only mode")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
