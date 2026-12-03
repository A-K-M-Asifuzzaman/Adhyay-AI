"""Write a copy of a JSON evidence file with every monetary field removed (Phase E-02).

usage: python scripts/privacy/sanitize_evidence.py SOURCE.json DEST.json

Removes only keys that hold amounts; tokens, models, request IDs, decisions, latencies, errors
and evidence references are kept byte-for-byte in meaning. The source file is never modified.
Prints the SHA-256 of both files and the number of fields removed (never their values).
"""

import hashlib
import json
import sys

MONEY = {"cost_usd", "reserved_usd", "charged_usd", "usd", "spend_usd", "ledger_usd_after",
         "remaining_cap_usd", "cap_usd"}  # fmt: skip


def strip(value, removed: list):
    if isinstance(value, dict):
        removed.extend(k for k in value if k in MONEY)
        return {k: strip(v, removed) for k, v in value.items() if k not in MONEY}
    if isinstance(value, list):
        return [strip(v, removed) for v in value]
    return value


def main(src: str, dest: str) -> None:
    raw = open(src, "rb").read()
    removed: list = []
    clean = strip(json.loads(raw), removed)
    out = json.dumps(clean, ensure_ascii=False, indent=1) + "\n"
    assert not any(f'"{k}"' in out for k in MONEY)
    open(dest, "w").write(out)
    print(f"source  {hashlib.sha256(raw).hexdigest()}  {src}")
    print(f"output  {hashlib.sha256(out.encode()).hexdigest()}  {dest}")
    print(f"removed {len(removed)} monetary fields: {sorted(set(removed))}")


if __name__ == "__main__":
    main(*sys.argv[1:3])
