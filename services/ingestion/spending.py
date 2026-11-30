"""Spending authorization for the experiment scripts.

No amount lives in the repository. A paid run needs two things, both given at run time:

- the cap for this run, on the command line (`--cap-usd`);
- the ceiling the owner has approved, in the environment (one variable per script).

Missing, invalid or inconsistent configuration refuses to spend: there is no default cap
and no unlimited mode. The cap is then enforced by the PostgreSQL ledger
(`services.api.openai_tutor.Budget`), which reserves each call's worst case before sending
and stops the run when the cap would be passed. Amounts are metered in that ledger and in
a call log kept outside the repository, never in committed results.
"""

from decimal import Decimal, InvalidOperation
from pathlib import Path

PRIVATE_LOGS = Path(__file__).parents[2] / ".private-metering"


def _amount(raw, what: str) -> Decimal:
    try:
        value = Decimal(str(raw).strip())
    except (InvalidOperation, ValueError):
        raise SystemExit(f"{what} must be a number") from None
    if not value.is_finite() or value <= 0:
        raise SystemExit(f"{what} must be a positive amount")
    return value


def authorized_cap(cap, approval_variable: str, environ) -> Decimal:
    """The cap for one paid run, or SystemExit. [cap] comes from the command line; the
    owner's approved ceiling from [approval_variable] in [environ]."""
    if cap is None:
        raise SystemExit("A paid run needs --cap-usd: no default cap exists")
    run_cap = _amount(cap, "--cap-usd")
    if not environ.get(approval_variable):
        raise SystemExit(f"{approval_variable} is not set: no paid run is approved")
    approved = _amount(environ[approval_variable], approval_variable)
    if run_cap > approved:
        raise SystemExit(f"--cap-usd is above the ceiling approved in {approval_variable}")
    return run_cap


def metering_log(script: str) -> Path:
    """Where a script's per-call metering log is written: outside every committed folder
    (the directory is ignored by Git)."""
    PRIVATE_LOGS.mkdir(parents=True, exist_ok=True)
    return PRIVATE_LOGS / f"{script}-calls.jsonl"
