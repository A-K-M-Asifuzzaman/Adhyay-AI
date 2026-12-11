# Production capability matrix (M01)

## What `ADHYAY_DEMO_ENABLED` meant (before)

Before QA-01-R1, one flag controlled six unrelated things:

1. demonstration seed data (`seed_demo` requires demo);
2. registration of every learning route;
3. the deterministic demonstration tutor and demo retrieval;
4. `X-Data-Status: mock` and `"status": "mock"` labelling;
5. the 16 KiB request-body limit;
6. whether `configure_ai` (OpenAI/hybrid) ran at all.

Demo mode is forbidden in production, so production served `listGrades` and nothing else, and the body limit did not apply.

## What changed

- **New setting `learning_routes` (`ADHYAY_LEARNING_ROUTES`):** serves the authenticated learning API without demo mode. Settings validation enforces:
  - it is refused when authentication is disabled (except `env=test`, where `create_app` accepts only an injected test verifier);
  - in production it requires `auth_mode=firebase`. Emulator authentication was already refused in production, and demo plus production was already refused.
- **Body limit:** the 16 KiB limit now applies in **every** configuration, before authentication.
- **AI Teacher off by default:** `app.state.tutor_provider` defaults to none. `createTurn` returns 503 `capability_disabled` unless a provider is configured, which happens only in demo mode today.
- **Capabilities tell the truth:** `getCapabilities` reports `tutor` only when a provider exists, and `curriculum_status` as `mock` (demo), `verified_subset` (at least one rights-visible revision) or `empty`.

Unchanged: rights stay default-deny on every route; mock labelling stays demo-only; seed data needs demo mode; no OpenAI configuration runs outside demo.

## Endpoint capability matrix

✓ means served; — means 503 `capability_disabled`.

| Operation group | 1. Local bundled demo (app without backend) | 2. Backend demo (`demo_enabled`, emulator auth, dev/test only) | 3. Production-safe, no authorised content (`env=production`, `auth_mode=firebase`, `learning_routes`, no grants) | 4. Future authorised production (as 3, plus recorded grants) |
|---|---|---|---|---|
| `listGrades` | n/a (bundled) | ✓ | ✓ | ✓ |
| Catalogue, reader, citations, availability, offline pack, PDF | Bundled demo book only | ✓ (demo content, rights-checked) | ✓ served, **empty** (default deny) | ✓ visible only under grants |
| Practice (assessments, attempts, results) | Not available (server-graded) | ✓ | ✓ served; nothing visible without grants | ✓ |
| Progress and learning events | Local only | ✓ | ✓ (own records only; titles only from visible books) | ✓ |
| Tutor sessions | Bundled demonstration answers | ✓ | ✓ (sessions only within a visible scope) | ✓ |
| Tutor turns (answers) | Demonstration answers | ✓ deterministic, verbatim excerpts | — **disabled** (no provider) | — until a provider is approved (generative tutoring is gated; see the RAG report) |
| `getCapabilities` | n/a | ✓ (`mock`, tutor on) | ✓ (`empty`, tutor off) | ✓ (`verified_subset`, tutor as configured) |
| Request-body limit 16 KiB | n/a | ✓ | ✓ | ✓ |
| Emulator tokens | n/a | ✓ (loopback, `demo-` project) | **refused** (settings validation) | refused |
| Demo labelling / mock status | n/a | ✓ | never | never |
| Paid AI | never | only with key + cap + verified price (not configured) | not configured by `learning_routes` | separate approval |

**Before vs after (production):** 1 real `/v1` operation before (`listGrades`). With `learning_routes`, all 21 learning operations plus the PDF route are registered. Every one still requires a verified Firebase identity and returns nothing without rights grants; the tutor stays disabled.

## Verification (`services/api/tests/test_production_capability.py`, 11 tests)

| Test | Proves |
|---|---|
| Production without learning routes is unchanged | No accidental exposure |
| Production with learning routes registers all 21 learning operations and the PDF route | M01 closed architecturally |
| Production rejects: no identity; emulator identity; demo enabled | Default-deny configuration |
| A 20 KiB padded body in production → 422 before authentication; no mock header | Body limit everywhere |
| Learning routes without demo: content visible only under a grant; revoking the grant makes it unavailable; capabilities `verified_subset` → `empty` | Rights still decide |
| Tutor turn without a provider → 503 `capability_disabled` | No unapproved generation |
| No token or a bad token → 401 | Identity still required |
| Development learning routes without identity are refused | No accidental dev bypass |

## Closure

**Partially remediated: architecturally prepared, operationally blocked.**
- The API can now serve production learning safely, and the request-size limit is unconditional.
- Production operation still needs:
  - a real Firebase project and service configuration;
  - a trusted HTTPS deployment;
  - recorded rights grants for real content;
  - for answers, an approved tutor provider (generative tutoring stays gated on M02's residual risk).

None of these was created, which is correct under the brief.
