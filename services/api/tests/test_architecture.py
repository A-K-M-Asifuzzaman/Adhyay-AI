"""Backend dependency rule: domains share plumbing (requests, responses, schemas, db,
sources, grounding) and may build on the catalogue, but never on each other, except that
progress reads practice."""

import ast
from pathlib import Path

API = Path(__file__).resolve().parents[1]
DOMAINS = {"reader", "tutor", "practice", "progress"}
ALLOWED = {
    "reader": set(),
    "tutor": {"reader"},
    "practice": {"reader"},
    "progress": {"reader", "practice"},
}


def domain_imports(module: str) -> set[str]:
    tree = ast.parse((API / f"{module}.py").read_text())
    found = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.ImportFrom) and node.module:
            parts = node.module.split(".")
            if parts[:2] == ["services", "api"] and len(parts) > 2:
                found.add(parts[2])
            if node.module == "services.api":
                found.update(a.name for a in node.names)
    return found & DOMAINS - {module}


def test_domains_only_depend_where_allowed():
    for module, allowed in ALLOWED.items():
        assert domain_imports(module) <= allowed, (module, domain_imports(module))


def test_the_rule_sees_real_imports():
    assert domain_imports("progress") == {"reader", "practice"}
    assert domain_imports("tutor") == {"reader"}
