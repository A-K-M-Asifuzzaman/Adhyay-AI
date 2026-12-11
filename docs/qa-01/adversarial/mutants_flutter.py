"""QA-01 client mutation run in the audit worktree. Restored with git checkout after each."""
import subprocess, json, os, re, time, sys
ROOT = "/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-qa01"
APP = ROOT + "/apps/mobile"
M = [
 ("F01 no cover when inactive", "lib/app/app.dart", "      onInactive: _cover,", "      onInactive: () {},"),
 ("F02 uncover before access answers", "lib/app/app.dart",
  "      await refreshAccess(ref).timeout(accessDeadline);", "      unawaited(refreshAccess(ref));"),
 ("F03 refresh does not refetch catalogue", "lib/core/content/access_refresh.dart",
  "  ref.read(catalogueEpochProvider.notifier).bump();", ""),
 ("F04 ledger trusts another installation", "lib/core/content/rights_ledger.dart",
  "          (installId != null && json['install_id'] != installId) ||", "          false ||"),
 ("F05 ledger trusts another account", "lib/core/content/rights_ledger.dart",
  "          (account != null && json['account'] != account);", "          false;"),
 ("F06 sign-out keeps downloads", "lib/core/content/offline_library.dart",
  "  final gone = await library.signOut();", "  final gone = true;"),
 ("F07 API client follows redirects", "lib/core/api/api_client.dart",
  "        ..followRedirects = false\n        ..maxRedirects = 0;", "        ..followRedirects = true\n        ..maxRedirects = 5;"),
 ("F08 access deadline effectively unbounded", "lib/core/content/access_policy.dart",
  "const accessDeadline = Duration(seconds: 10);", "const accessDeadline = Duration(seconds: 1000);"),
 ("F09 reading place shared across accounts", "lib/core/progress/reader_position.dart",
  "    return owner == null ? null : 'private.$owner.reader';", "    return 'device.reader';"),
 ("F10 covered content still readable by screen readers", "lib/app/app.dart",
  "          offstage: covered,\n          child: ExcludeSemantics(\n            excluding: covered,",
  "          offstage: false,\n          child: ExcludeSemantics(\n            excluding: false,"),
 ("F11 reading place not reloaded on account change", "lib/core/progress/reader_position.dart",
  "  ReaderPosition? build() {\n    ref.watch(sessionOwnerProvider);", "  ReaderPosition? build() {"),
]
only = set(sys.argv[1:])
out = []
for name, path, old, new in M:
    if only and name.split()[0] not in only: continue
    p = os.path.join(APP, path); src = open(p).read()
    if src.count(old) != 1:
        print(name, "ANCHOR", src.count(old), flush=True); out.append((name, "ANCHOR", 0, "")); continue
    open(p, "w").write(src.replace(old, new))
    t = time.time()
    try:
        r = subprocess.run(["flutter", "test", "--exclude-tags", "golden", "-r", "expanded"], cwd=APP,
                           capture_output=True, text=True, timeout=1200)
        fails = sorted({m.group(1).strip() for m in re.finditer(r"^\d\d:\d\d \+\d+(?: ~\d+)? -\d+: (.+?) \[E\]$", r.stdout, re.M)})
        compile_err = "Error: " in r.stdout and not fails
        verdict = "KILLED" if r.returncode != 0 else "SURVIVED"
        if compile_err: verdict = "COMPILE-ERROR"
        detail = "; ".join(fails[:3])
    finally:
        subprocess.run(["git", "checkout", "--", path], cwd=APP, check=True)
    out.append((name, verdict, round(time.time() - t), detail))
    print(name, verdict, round(time.time() - t), "s |", detail[:300], flush=True)
assert subprocess.run(["git", "status", "--porcelain", "apps/mobile/lib"], cwd=ROOT, capture_output=True, text=True).stdout == ""
json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "mutants_flutter.json"), "w"), indent=1)
