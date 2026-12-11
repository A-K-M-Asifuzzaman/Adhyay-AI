"""Print a Mermaid ER diagram of the PostgreSQL schema from the SQLAlchemy models that
Alembic migrates (`alembic check` keeps the two equal). Usage: python -m contracts.er_diagram"""

from services.api import ai_ledger, catalog, openai_tutor, practice, progress, rights, sources  # noqa: F401  (registers tables)
from services.api.db import Base


def diagram() -> str:
    lines = ["erDiagram"]
    for table in sorted(Base.metadata.tables.values(), key=lambda t: t.name):
        lines.append(f"    {table.name} {{")
        for c in table.columns:
            keys = ",".join(
                k for k, on in (("PK", c.primary_key), ("FK", bool(c.foreign_keys))) if on
            )
            kind = type(c.type).__name__.lower()
            lines.append(f"        {kind} {c.name}{' ' + keys if keys else ''}")
        lines.append("    }")
    for table in sorted(Base.metadata.tables.values(), key=lambda t: t.name):
        for fk in sorted(table.foreign_key_constraints, key=lambda f: f.name or ""):
            cols = ", ".join(c.name for c in fk.columns)
            lines.append(f'    {fk.referred_table.name} ||--o{{ {table.name} : "{cols}"')
    return "\n".join(lines)


if __name__ == "__main__":
    print(diagram())
