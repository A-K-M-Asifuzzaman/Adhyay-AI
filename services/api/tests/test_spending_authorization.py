"""Paid experiment runs are denied unless explicitly authorized at run time, and no amount
is kept in the repository. The ledger's own cap enforcement (reserve before sending, stop
at the cap) is tested in test_rag.py; this file covers how a cap is authorized."""

import re
import subprocess
import sys
from decimal import Decimal
from pathlib import Path

import pytest

from services.ingestion import phase_a, phase_b2
from services.ingestion.spending import PRIVATE_LOGS, authorized_cap, metering_log

ROOT = Path(__file__).parents[3]
APPROVAL = "ADHYAY_TEST_APPROVED_CAP_USD"


@pytest.mark.parametrize(
    "cap,env,message",
    [
        (None, {APPROVAL: "1"}, "needs --cap-usd"),
        ("abc", {APPROVAL: "1"}, "must be a number"),
        ("0", {APPROVAL: "1"}, "positive"),
        ("-1", {APPROVAL: "1"}, "positive"),
        ("NaN", {APPROVAL: "1"}, "positive"),
        ("Infinity", {APPROVAL: "1"}, "positive"),
        ("0.5", {}, "is not set"),
        ("0.5", {APPROVAL: ""}, "is not set"),
        ("0.5", {APPROVAL: "zero"}, "must be a number"),
        ("0.5", {APPROVAL: "0"}, "positive"),
        ("0.5", {APPROVAL: "0.4"}, "above the ceiling"),
    ],
)
def test_a_paid_run_is_denied_without_complete_authorization(cap, env, message):
    with pytest.raises(SystemExit, match=message):
        authorized_cap(cap, APPROVAL, env)


def test_an_authorized_cap_is_returned_exactly():
    assert authorized_cap("0.25", APPROVAL, {APPROVAL: "0.25"}) == Decimal("0.25")


def test_phase_a_refuses_a_paid_run_before_anything_starts(monkeypatch):
    monkeypatch.delenv("ADHYAY_PHASE_A_APPROVED_CAP_USD", raising=False)
    started = []
    monkeypatch.setattr(phase_a, "run", lambda a: started.append(a))
    run = ["--run", "--ledger-url", "postgresql:///none", "--cache", "/tmp/none"]
    with pytest.raises(SystemExit, match="needs --cap-usd"):
        phase_a.main(run)
    with pytest.raises(SystemExit, match="is not set"):
        phase_a.main([*run, "--cap-usd", "0.01"])
    monkeypatch.setenv("ADHYAY_PHASE_A_APPROVED_CAP_USD", "0.01")
    with pytest.raises(SystemExit, match="above the ceiling"):
        phase_a.main([*run, "--cap-usd", "0.02"])
    assert started == []


def test_phase_b2_refuses_a_paid_run_before_anything_starts(monkeypatch, tmp_path):
    monkeypatch.delenv("ADHYAY_PHASE_B2_APPROVED_CAP_USD", raising=False)
    started = []
    monkeypatch.setattr(phase_b2, "run", lambda *a, **k: started.append(a) or {"rows": []})
    for argv, message in (
        (["--run", "--out", str(tmp_path)], "needs --cap-usd"),
        (["--run", "--out", str(tmp_path), "--cap-usd", "0.01"], "is not set"),
    ):
        monkeypatch.setattr(sys, "argv", ["phase_b2", *argv])
        with pytest.raises(SystemExit, match=message):
            phase_b2.main()
    assert started == []


def test_a_paid_b2_run_cannot_start_without_a_cap(tmp_path):
    with pytest.raises(SystemExit, match="authorized cap"):
        phase_b2.run(tmp_path, paid=True, cap=None)


def test_committed_results_carry_no_amounts():
    report = {
        "rows": [{"id": "x", "calls": [{"model": "m", "cost_usd": "1", "reserved_usd": "1"}]}],
        "ledger_usd_after": "1",
        "remaining_cap_usd": "1",
        "paid": True,
    }
    clean = phase_b2.without_amounts(report)
    assert clean == {"rows": [{"id": "x", "calls": [{"model": "m"}]}], "paid": True}


def test_metering_logs_are_kept_out_of_the_repository():
    log = metering_log("test-only")
    assert log.parent == PRIVATE_LOGS
    ignored = subprocess.run(
        ["git", "check-ignore", "-q", str(log)], cwd=ROOT, check=False
    ).returncode
    assert ignored == 0, "the metering folder must be ignored by Git"


@pytest.mark.parametrize("script", ["phase_a.py", "phase_b2.py"])
def test_no_spending_amount_is_written_in_the_scripts(script):
    source = (ROOT / "services/ingestion" / script).read_text()
    assert not re.search(r"\$\s?\d", source), "no amount in text or help"
    assert not re.search(r"cap_usd\",?\s*type=Decimal,\s*default", source)
    assert not re.search(r"^CAP\s*=", source, re.M), "no module-level cap"
