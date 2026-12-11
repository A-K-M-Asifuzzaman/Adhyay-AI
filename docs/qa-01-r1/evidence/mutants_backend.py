"""QA-01 controlled mutation run (audit worktree only). Each mutant weakens one security
guard; the suite must fail. Files are restored with git checkout after every mutant."""
import subprocess, sys, json, os, time
ROOT = sys.argv[1]  # a throwaway worktree, never the working checkout
M = [
 ("M01 ambiguous grants allowed", "services/api/rights.py",
  "    if len(live) != 1:  # none, or two at once: ambiguous, so deny\n        return None\n    g = live[0]",
  "    if not live:\n        return None\n    g = live[0]"),
 ("M02 revocation ignored", "services/api/rights.py",
  "        and (g.revoked_at is None or at < g.revoked_at)", "        and True"),
 ("M03 expiry ignored", "services/api/rights.py",
  "        and (g.expires_at is None or at < g.expires_at)", "        and True"),
 ("M04 audience not checked", "services/api/rights.py",
  "    if audience is not None and not covers(g.audience, audience):\n        return None", "    pass"),
 ("M05 incomplete display terms served", "services/api/rights.py",
  "        and d is not None\n        and display_complete(d)\n        and (r.source_kind", "        and d is not None\n        and (r.source_kind"),
 ("M06 attribution not required", "services/api/rights.py",
  "        and (r.source_kind != \"official_pdf\" or valid_attribution(d.attribution))\n    )", "    )"),
 ("M07 PDF download ignores pdf_download term", "services/api/rights.py",
  "        and bool(getattr(g, term))\n    )", "    )"),
 ("M08 tutor post-generation recheck removed", "services/api/tutor.py",
  "    if not authorised(fresh=True):\n        # Revoked or expired while this turn", "    if False:\n        # Revoked or expired while this turn"),
 ("M09 tutor replay skips issued-only filter", "services/api/tutor.py",
  "        shown = keep_within(shown, None, language, issued_note(language), only=issued)", "        pass"),
 ("M10 excerpt allowance not enforced", "services/api/tutor.py",
  "    remaining = max(0, allowance.chars - sum(held.values()))", "    remaining = 10**9"),
 ("M11 citation walk allowed", "services/api/reader.py",
  "    if not full_pages(r) and not issued_to(db, user.uid, r.id, citation_id):", "    if False:"),
 ("M12 citation excerpt limit ignored", "services/api/reader.py",
  "    if terms.max_excerpt_chars is not None and len(citation.quote) > terms.max_excerpt_chars:\n        missing()  # longer", "    if False:\n        missing()  # longer"),
 ("M13 PDF route skips may_download_pdf", "services/api/reader.py",
  "    if not may_download_pdf(r):\n        missing()  # the whole file", "    if False:\n        missing()  # the whole file"),
 ("M14 offline pack skips may_offline", "services/api/reader.py",
  "    if not may_offline(r):\n        missing()  # a pack", "    if False:\n        missing()  # a pack"),
 ("M15 practice ownership not checked", "services/api/practice.py",
  "    if row is None or row.owner_uid != uid:", "    if row is None:"),
 ("M16 resubmission regrades", "services/api/practice.py",
  "        raise ApiError(409, ErrorCode.conflict, \"This attempt was already submitted.\")", "        pass"),
 ("M17 foreign option accepted", "services/api/practice.py",
  "        if q is None or selection.option_id not in {o[\"id\"] for o in q.options}:", "        if q is None:"),
 ("M18 stored practice not rechecked", "services/api/practice.py",
  "    if not practice_shown(r):\n        missing()\n    return r", "    return r"),
 ("M19 progress shows withdrawn titles", "services/api/progress.py",
  "            visible[revision_id] = r is not None and student_visible(r)", "            visible[revision_id] = r is not None"),
 ("M20 tutor session owner not checked", "services/api/tutor.py",
  "            TutorSessionRow.id == session_id, TutorSessionRow.owner_uid == user.uid", "            TutorSessionRow.id == session_id"),
 ("M21 bearer whitespace accepted", "services/api/identity.py",
  "        or any(c.isspace() for c in token)\n", ""),
 ("M22 emulator allowed in production", "services/api/settings.py",
  "            if self.env == \"production\" or \"env\" not in self.model_fields_set:", "            if False:"),
 ("M23 emulator non-loopback clients allowed", "services/api/app.py",
  "                request.client is None or request.client.host not in {\"127.0.0.1\", \"::1\"}", "                False"),
 ("M24 emulator token lifetime unchecked", "services/api/firebase_identity.py",
  "                raise InvalidToken\n            return Principal", "                pass\n            return Principal"),
 ("M25 OpenAI without cap", "services/api/settings.py",
  "            if self.openai_monthly_cap_usd is None or self.openai_monthly_cap_usd <= 0:", "            if False:"),
 ("M26 demo body limit removed", "services/api/app.py",
  "                            if len(raw) > 16384:", "                            if False:"),
 ("M27 practice requires full pages removed", "services/api/practice.py",
  "    return r is not None and student_visible(r) and full_pages(r)", "    return r is not None and student_visible(r)"),
 ("M28 learning event visibility removed", "services/api/reader.py",
  "    if r is None or not student_visible(r) or (revision_id is not None and revision_id != r.id):", "    if r is None or (revision_id is not None and revision_id != r.id):"),

 ("N01 test DB marker not required", "services/api/tests/db_safety.py",
  "            if comment == MARKER:\n                return", "            return"),
 ("N02 test DB deny-list removed", "services/api/tests/db_safety.py",
  "    if DENY.match(name) or not NAME.match(name):", "    if not NAME.match(name):"),
 ("N03 claim negation check removed", "services/api/claim_check.py",
  "    if _negated(claim_norm) != _negated(best):", "    if False:"),
 ("N04 claim opposite terms ignored", "services/api/claim_check.py",
  "    flips = sum(1 for s in c_all if s in OPPOSITES and s not in e_all and OPPOSITES[s] & e_all)", "    flips = 0"),
 ("N05 claim subject-object swap ignored", "services/api/claim_check.py",
  "    if not converse and _block_swapped(", "    if False and _block_swapped("),
 ("N06 claim new vocabulary allowed", "services/api/claim_check.py",
  "    if novel:\n        return Assessment(Verdict.INSUFFICIENT", "    if False:\n        return Assessment(Verdict.INSUFFICIENT"),
 ("N07 production learning routes without Firebase", "services/api/settings.py",
  "        if self.learning_routes and self.env == \"production\" and self.auth_mode != \"firebase\":", "        if False:"),
 ("N08 body limit demo-only again", "services/api/app.py",
  "            if request.method in {\"POST\", \"PATCH\", \"PUT\"}:", "            if settings.demo_enabled and request.method in {\"POST\", \"PATCH\", \"PUT\"}:"),
 ("N09 tutor answers without a provider", "services/api/tutor.py",
  "    if request.app.state.tutor_provider is None:\n        raise ApiError(", "    if False:\n        raise ApiError("),
 ("N10 capabilities claim a tutor", "services/api/reader.py",
  "            tutor=request.app.state.tutor_provider is not None,", "            tutor=True,"),
]
only = set(sys.argv[1:])
env = dict(os.environ, ADHYAY_TEST_DATABASE_URL="postgresql+psycopg:///adhyay_qa01r1_mut_test", UV_OFFLINE="1")
results = []
for name, path, old, new in M:
    if only and name.split()[0] not in only: continue
    p = os.path.join(ROOT, path); src = open(p).read()
    if src.count(old) != 1:
        results.append((name, "ANCHOR-NOT-FOUND", 0)); print(name, "ANCHOR-NOT-FOUND", flush=True); continue
    open(p, "w").write(src.replace(old, new))
    t = time.time()
    try:
        r = subprocess.run(["uv", "run", "pytest", "-x", "-q", "-p", "no:cacheprovider"], cwd=ROOT, env=env,
                           capture_output=True, text=True, timeout=900)
        out = r.stdout.strip().splitlines()
        failed = [l for l in out if l.startswith("FAILED") or l.startswith("ERROR")]
        verdict = "KILLED" if r.returncode != 0 else "SURVIVED"
        detail = failed[0] if failed else (out[-1] if out else "")
    finally:
        subprocess.run(["git", "checkout", "--", path], cwd=ROOT, check=True)
    results.append((name, verdict, round(time.time() - t), detail))
    print(name, verdict, round(time.time() - t), "s |", detail[:160], flush=True)
assert subprocess.run(["git", "status", "--porcelain", "services"], cwd=ROOT, capture_output=True, text=True).stdout == ""
json.dump(results, open(sys.argv[2], "w"), indent=1)
