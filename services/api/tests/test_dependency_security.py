"""Dependency regressions found by the QA-01 audit (H01)."""

import certifi


def test_trust_store_excludes_the_compromised_emsign_roots():
    # GHSA-6q48-6c7w-9gw2 / PYSEC-2026-4320: intermediates chaining to these roots have
    # compromised keys. Fixed in certifi 2026.10.18; 2026.10.23 re-adds only the unaffected
    # RSA root "emSign Root CA - G1".
    bundle = open(certifi.where()).read()
    for root in ("emSign ECC Root CA - G3", "emSign ECC Root CA - C3", "emSign Root CA - C1"):
        assert root not in bundle, root
    assert tuple(int(p) for p in certifi.__version__.split(".")) >= (2026, 10, 18)
