"""Fail when a locked dependency has a known advisory (QA-01 H01/L05). Queries OSV.dev
with package names and versions only. usage: osv_check.py uv.lock apps/mobile/pubspec.lock

An advisory with no released fix can be accepted in osv-accepted.json, for one exact package
version, with a reason and an expiry date. It is still printed on every run, and it fails again
once the date passes, the version changes or OSV lists a fixed release."""

import json
import re
import sys
import tomllib
import urllib.request
from datetime import UTC, date, datetime
from pathlib import Path

ACCEPTED = Path(__file__).with_name("osv-accepted.json")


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


def fetch(url, body=None):
    req = urllib.request.Request(
        url, body, {"Content-Type": "application/json", "User-Agent": "adhyay-ci"}
    )
    return json.load(urllib.request.urlopen(req, timeout=60))


def has_fix(advisory, package):
    return any(
        "fixed" in event
        for a in advisory.get("affected", [])
        if a.get("package", {}).get("name", "").lower() == package.lower()
        for r in a.get("ranges", [])
        for event in r.get("events", [])
    )


def refusal(hit, accepted, today, advisory):
    """Why this (ecosystem, package, version, id) still fails, or None when it is accepted."""
    entry = next((a for a in accepted if (a["package"], a["id"]) == (hit[1], hit[3])), None)
    if entry is None:
        return "not accepted"
    if entry["version"] != hit[2]:
        return f"accepted for {entry['version']} only"
    if not entry["reason"].strip():
        return "accepted without a reason"
    if today > date.fromisoformat(entry["expires"]):
        return f"acceptance expired on {entry['expires']}"
    if has_fix(advisory(hit[3]), hit[1]):
        return "a fixed release exists: upgrade"
    return None


def main():
    pkgs = locked(*sys.argv[1:3])
    body = json.dumps(
        {"queries": [{"package": {"name": n, "ecosystem": e}, "version": v} for e, n, v in pkgs]}
    )
    results = fetch("https://api.osv.dev/v1/querybatch", body.encode())["results"]
    print(f"checked {len(pkgs)} locked packages")
    accepted = json.loads(ACCEPTED.read_text())
    today, failed = datetime.now(UTC).date(), False
    for pkg, result in zip(pkgs, results, strict=True):
        for vuln in result.get("vulns") or []:
            hit = (*pkg, vuln["id"])
            why = refusal(
                hit, accepted, today, lambda i: fetch(f"https://api.osv.dev/v1/vulns/{i}")
            )
            print("ADVISORY" if why else "ACCEPTED", *hit, f"({why})" if why else "")
            failed |= bool(why)
    sys.exit(failed)


if __name__ == "__main__":
    main()
