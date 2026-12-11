"""QA-01-R2 independent mutation run.

usage: python r2_mutation_runner.py backend|flutter <throwaway-worktree> <out.json> [ids...]

The original (M01-M28, F01-F11) and R1 (N01-N10) mutants are read unchanged from the R1
harness files with `ast`, so the denominators cannot drift; R2's own mutants are listed below.
Before any mutant, the unmutated suite must pass (a red baseline would make every "kill"
meaningless). Each kill records its first failing test, and a kill caused by a collection or
import error is reported separately from a kill by a test assertion."""

import ast
import json
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
R1 = os.path.join(HERE, "..", "..", "qa-01-r1", "evidence")


def r1_list(name):
    tree = ast.parse(open(os.path.join(R1, name)).read())
    for node in tree.body:
        if isinstance(node, ast.Assign) and node.targets[0].id == "M":
            return ast.literal_eval(node.value)
    raise SystemExit(f"no M list in {name}")


R2_BACKEND = [
    ("R2-01 test DB with data claimed without marker", "services/api/tests/db_safety.py",
     "            if tables:\n", "            if False:\n"),
    ("R2-02 test DB name pattern dropped (deny-list only)", "services/api/tests/db_safety.py",
     "    if DENY.match(name) or not NAME.match(name):", "    if DENY.match(name):"),
    ("R2-03 test DB remote host allowed", "services/api/tests/db_safety.py",
     '    if not (host in LOCAL_HOSTS or host.startswith("/")):', "    if False:"),
    ("R2-04 test DB production environment allowed", "services/api/tests/db_safety.py",
     '    if environ.get("ADHYAY_ENV", "").lower() == "production":', "    if False:"),
    ("R2-05 near-miss marker accepted (prefix match)", "services/api/tests/db_safety.py",
     "            if comment == MARKER:", "            if comment and comment.startswith(MARKER):"),
    ("R2-06 body limit off by one (16385)", "services/api/app.py",
     "                            if len(raw) > 16384:", "                            if len(raw) > 16385:"),
    ("R2-07 citation limit refuses exactly-at-limit", "services/api/reader.py",
     "len(citation.quote) > terms.max_excerpt_chars", "len(citation.quote) >= terms.max_excerpt_chars"),
    ("R2-08 answer excerpt budget ignores the current claim", "services/api/rights.py",
     "        if limit is not None and total + size > limit:", "        if limit is not None and total > limit:"),
    ("R2-09 development learning routes without identity", "services/api/settings.py",
     '        if self.learning_routes and self.auth_mode == "disabled" and self.env != "test":',
     '        if self.learning_routes and self.auth_mode == "disabled" and self.env not in ("test", "development"):'),
    ("R2-10 claim numeric check skipped", "services/api/claim_check.py",
     "    if not check(claim, list(quotes)).ok:", "    if False:"),
    ("R2-11 claim universal-quantifier rule removed", "services/api/claim_check.py",
     "    if (claim_tokens & UNIVERSAL) - set(_tokens(best)):", "    if False:"),
    ("R2-12 claim causal rule removed", "services/api/claim_check.py",
     "    if claim_tokens & CAUSAL and not conditional_evidence:", "    if False:"),
    ("R2-13 claim substitution rule removed", "services/api/claim_check.py",
     "    if len(novel) == 1 and len(missing) == 1:", "    if False:"),
    ("R2-14 claim overlap floor removed", "services/api/claim_check.py",
     "    if len(c_set & all_e) / len(c_set) < 0.5:", "    if False:"),
    ("R2-15 comparative reversal accepted", "services/api/claim_check.py",
     "            if (flips + order_flip) % 2:", "            if False:"),
    ("R2-16 verifier result ignored in grounding", "services/api/grounding.py",
     "    return assess(claim, quotes).verdict is Verdict.SUPPORTED", "    return True"),
    ("R2-17 learning routes served in production by default", "services/api/app.py",
     "    serve_learning = settings.demo_enabled or settings.learning_routes",
     "    serve_learning = True"),
]  # fmt: skip

R2_FLUTTER = [
    ("R2-F1 status bar fallback removed", "lib/app/app.dart",
     "          value: appStatusBarStyle(Theme.of(context).brightness),",
     "          value: SystemUiOverlayStyle.dark,"),
]  # fmt: skip


def run_backend(root, db):
    env = dict(os.environ, ADHYAY_TEST_DATABASE_URL=db)
    r = subprocess.run([os.path.join(root, ".venv/bin/python"), "-m", "pytest", "-x", "-q", "-p",
                        "no:cacheprovider"], cwd=root, env=env, capture_output=True, text=True,
                       timeout=1500)  # fmt: skip
    lines = r.stdout.splitlines()
    first = next((l for l in lines if l.startswith(("FAILED", "ERROR"))), lines[-1] if lines else "")
    kind = "collection" if ("ERROR collecting" in r.stdout or "errors during collection" in r.stdout) else "test"
    return r.returncode, first, kind, lines[-1] if lines else ""


def run_flutter(root, _db):
    app = os.path.join(root, "apps/mobile")
    r = subprocess.run(["flutter", "test", "--exclude-tags", "golden", "-r", "expanded"], cwd=app,
                       capture_output=True, text=True, timeout=2400)  # fmt: skip
    fails = sorted({m.group(1).strip() for m in re.finditer(
        r"^\d\d:\d\d \+\d+(?: ~\d+)? -\d+: (.+?) \[E\]$", r.stdout, re.M)})  # fmt: skip
    kind = "compile" if ("Error: " in r.stdout and not fails) else "test"
    return r.returncode, "; ".join(fails[:2]), kind, r.stdout.strip().splitlines()[-1] if r.stdout.strip() else ""


def main():
    kind, root, out_path, *only = sys.argv[1:]
    if kind == "backend":
        sets = [("original", r1_list("mutants_backend.py")[:28]), ("r1-new", r1_list("mutants_backend.py")[28:]),
                ("r2-independent", R2_BACKEND)]  # fmt: skip
        runner, base = run_backend, ""
    else:
        sets = [("original", r1_list("mutants_flutter.py")), ("r2-independent", R2_FLUTTER)]
        runner, base = run_flutter, "apps/mobile/"
    db = os.environ.get("R2_MUT_DB", "")
    code, first, k, tail = runner(root, db)
    results = {"baseline": {"exit": code, "summary": tail}}
    print("baseline", code, tail, flush=True)
    if code != 0:
        raise SystemExit(f"baseline is red ({first}); mutation results would be meaningless")
    for group, mutants in sets:
        for name, path, old, new in mutants:
            if only and name.split()[0] not in only:
                continue
            p = os.path.join(root, base + path)
            src = open(p).read()
            if src.count(old) != 1:
                results[name] = {"group": group, "verdict": "ANCHOR-NOT-FOUND", "count": src.count(old)}
                print(name, "ANCHOR-NOT-FOUND", flush=True)
                continue
            open(p, "w").write(src.replace(old, new))
            t = time.time()
            try:
                code, first, k, tail = runner(root, db)
            finally:
                subprocess.run(["git", "checkout", "--", base + path], cwd=root, check=True)
            verdict = "SURVIVED" if code == 0 else ("KILLED-BY-" + k.upper())
            results[name] = {"group": group, "verdict": verdict, "seconds": round(time.time() - t),
                             "first_failure": first, "summary": tail}  # fmt: skip
            print(name, verdict, round(time.time() - t), "s |", first[:200], flush=True)
            json.dump(results, open(out_path, "w"), indent=1, ensure_ascii=False)
    dirty = subprocess.run(["git", "status", "--porcelain"], cwd=root, capture_output=True, text=True).stdout
    results["worktree_clean_after"] = dirty == ""
    json.dump(results, open(out_path, "w"), indent=1, ensure_ascii=False)
    print("worktree clean after:", dirty == "", flush=True)


main()
