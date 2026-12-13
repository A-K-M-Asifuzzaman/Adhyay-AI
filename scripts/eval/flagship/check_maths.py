"""Independent SymPy check of every hand-derived maths gold in the frozen set, plus a
self-check of the harness's answer matcher on self-written answer strings.

    python -m scripts.eval.flagship.check_maths

Exits non-zero on any disagreement. Prints ids and booleans only.
"""

import json
import sys
from pathlib import Path

from sympy import Rational, S, factor, simplify, solve, solveset, symbols, sympify

from scripts.eval.flagship.run import math_correct

HERE = Path(__file__).parent


def recompute(spec: dict, gold: dict) -> bool:
    if "solve" in spec or "solve_real" in spec:
        eqs = [sympify(e) for e in spec.get("solve") or spec["solve_real"]]
        vs = symbols(spec["vars"])
        if "solve_real" in spec:
            sols = [] if solveset(eqs[0], vs[0], domain=S.Reals) == S.EmptySet else [None]
        else:
            sols = solve(eqs, vs, dict=True)
        if gold["kind"] == "no_solution":
            return sols == []
        if gold["kind"] == "value":
            return [s[vs[0]] for s in sols] == [Rational(gold["value"])]
        want = [{symbols(k): Rational(v) for k, v in s.items()} for s in gold["solutions"]]
        return sorted(map(str, sols)) == sorted(map(str, want))
    if "factor" in spec:
        g = sympify(gold["expr"])
        return simplify(factor(sympify(spec["factor"])) - g) == 0 and factor(g) == g
    if "value" in spec:
        return simplify(sympify(spec["value"]) - Rational(gold["value"])) == 0
    if "values" in spec:
        return [sympify(v) for v in spec["values"]] == [Rational(v) for v in gold["values"]]
    if "inequality" in spec:
        x = symbols(spec["vars"][0])
        got = solveset(sympify(spec["inequality"]), x, domain=S.Reals)
        want = solveset(sympify(gold["relation"]), x, domain=S.Reals)
        return got == want
    raise ValueError(spec)


# The matcher on answers written here (not server output): (gold, answer, expected).
MATCHER = [
    ({"kind": "solve", "solutions": [{"x": "2"}]}, "x = 2", True),
    ({"kind": "solve", "solutions": [{"x": "2"}]}, "উত্তর: x = ২", True),
    ({"kind": "solve", "solutions": [{"x": "2"}]}, "x = 3", False),
    ({"kind": "solve", "solutions": [{"x": "2"}, {"x": "3"}]}, "x = 2 or x = 3", True),
    ({"kind": "solve", "solutions": [{"x": "2"}, {"x": "3"}]}, "x = 2, 3", True),
    ({"kind": "solve", "solutions": [{"x": "2"}, {"x": "3"}]}, "x = 2", False),
    ({"kind": "solve", "solutions": [{"x": "1/2"}, {"x": "3"}]}, "x = 3 অথবা x = 1/2", True),
    ({"kind": "solve", "solutions": [{"x": "6", "y": "4"}]}, "x = 6, y = 4", True),
    ({"kind": "solve", "solutions": [{"x": "6", "y": "4"}]}, "x = 4, y = 6", False),
    ({"kind": "value", "value": "17/12"}, "2/3 + 3/4 = 17/12", True),
    ({"kind": "value", "value": "17/12"}, "1 5/12", True),
    ({"kind": "value", "value": "7/2"}, "3.5 hours", True),
    ({"kind": "value", "value": "1200"}, "Interest = 1,200 taka", True),
    ({"kind": "value", "value": "36"}, "15% of 240 = 35", False),
    ({"kind": "values", "values": ["45", "75"]}, "45 and 75", True),
    ({"kind": "factor", "expr": "(x + 2)*(x + 3)"}, "(x+2)(x+3)", True),
    ({"kind": "factor", "expr": "(x + 2)*(x + 3)"}, "x^2 + 5x + 6", False),
    ({"kind": "factor", "expr": "(a - 3*b)*(a + 3*b)"}, "= (a+3b)(a-3b)", True),
    ({"kind": "inequality", "relation": "x < 5"}, "x < 5", True),
    ({"kind": "inequality", "relation": "x < 5"}, "x > 5", False),
    ({"kind": "no_solution"}, "The equation has no solution.", True),
    ({"kind": "no_solution"}, "x = 3", False),
    ({"kind": "limitation"}, None, True),
    ({"kind": "limitation"}, "x = 1", False),
]


def main():
    bad = 0
    n = 0
    for split in ("dev", "heldout"):
        for line in (HERE / f"{split}.jsonl").open():
            it = json.loads(line)
            if "sympy" not in it or it["category"] != "maths":
                continue
            n += 1
            ok = recompute(it["sympy"], it["gold"]["math"])
            bad += not ok
            if not ok:
                print("GOLD MISMATCH", it["id"])
    print(f"gold recomputed by SymPy: {n - bad}/{n}")
    mbad = 0
    for gold, answer, expected in MATCHER:
        got = math_correct(gold, [answer] if answer is not None else [])
        if got != expected:
            mbad += 1
            print("MATCHER", gold["kind"], repr(answer), got)
    print(f"matcher self-check: {len(MATCHER) - mbad}/{len(MATCHER)}")
    sys.exit(1 if bad or mbad else 0)


if __name__ == "__main__":
    main()
