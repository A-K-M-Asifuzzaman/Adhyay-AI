"""Fail when a locked dependency has a known advisory (QA-01 H01/L05). Queries OSV.dev
with package names and versions only. usage: osv_check.py uv.lock apps/mobile/pubspec.lock"""

import json
import re
import sys
import tomllib
import urllib.request


def locked(uv_lock, pub_lock):
    pkgs = [
        ("PyPI", p["name"], p["version"])
        for p in tomllib.load(open(uv_lock, "rb"))["package"]
        if "version" in p
        and not p.get("source", {}).get("editable")
        and not p.get("source", {}).get("virtual")
    ]
    name = src = None
    for line in open(pub_lock):
        if m := re.match(r"^  ([a-z0-9_]+):$", line):
            name, src = m.group(1), None
        elif m := re.match(r"^    source: (\w+)", line):
            src = m.group(1)
        elif (m := re.match(r'^    version: "([^"]+)"', line)) and name and src == "hosted":
            pkgs.append(("Pub", name, m.group(1)))
            name = None
    return pkgs


def main():
    pkgs = locked(*sys.argv[1:3])
    body = json.dumps(
        {"queries": [{"package": {"name": n, "ecosystem": e}, "version": v} for e, n, v in pkgs]}
    )
    req = urllib.request.Request(
        "https://api.osv.dev/v1/querybatch",
        body.encode(),
        {"Content-Type": "application/json", "User-Agent": "adhyay-ci"},
    )
    results = json.load(urllib.request.urlopen(req, timeout=60))["results"]
    hits = [
        (e, n, v, [x["id"] for x in r["vulns"]])
        for (e, n, v), r in zip(pkgs, results)
        if r.get("vulns")
    ]
    print(f"checked {len(pkgs)} locked packages")
    for h in hits:
        print("ADVISORY", *h)
    sys.exit(1 if hits else 0)


if __name__ == "__main__":
    main()
