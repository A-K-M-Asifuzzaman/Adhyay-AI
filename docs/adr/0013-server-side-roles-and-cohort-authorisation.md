# ADR 0013: Roles and cohort access are decided on the server from PostgreSQL

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Awaits the independent architecture review. Implementation in W02 (model) and W08 (teacher and admin features).
- Context: [05 Data architecture](../web-v3/05-DATA-ARCHITECTURE.md#organisations-roles-and-consent), [11 Threat model](../web-v3/11-SECURITY-PRIVACY-THREAT-MODEL.md).

## Context

The API's principal is a verified Firebase UID and nothing else. Every learner table is keyed by `owner_uid`, and every query filters by it. Teachers, school administrators, reviewers and platform administrators need access to other people's data, but only to the right people's data, for the right purpose, with consent where required.

## Decision

1. **Authorisation data lives in PostgreSQL:** organisations (schools), cohorts (class sections), memberships (`uid`, organisation or cohort, role, status, granted by, granted at, ended at) and consent records.
2. **Firebase custom claims are not used for authorisation.** They are cached in tokens for up to an hour and cannot be revoked instantly. The API loads memberships per request (cached for the request only).
3. **Every cross-user read goes through one policy function**, `can(actor, action, subject)`, which:
   - requires an active membership with a role that allows the action;
   - requires the subject student's active membership in the same cohort;
   - requires a consent record covering the data category (for example practice results, but not AI Teacher conversations);
   - suppresses aggregates for groups below a minimum size;
   - writes an audit event for every allowed access to another person's data.
4. **Default deny.** Teachers do not see AI Teacher conversations unless both the school's policy and the student's (or guardian's) consent allow it. Platform administrators reach learner content only through an audited, time-limited break-glass grant approved by a second administrator.
5. Students join a cohort only by accepting an invitation. A teacher cannot add a student silently.

## Alternatives considered

| Option | Why not |
|---|---|
| Firebase custom claims for roles | Stale for up to an hour after revocation; claims are visible to the client; no place for cohort membership or consent |
| A policy engine (OPA, Cedar, Zanzibar-style service) | A new runtime dependency for a policy that fits in one tested Python module at this scale. Reconsider if policies multiply |
| Row-level security in PostgreSQL | Valuable defence in depth, but it moves policy into SQL that the team tests less well. Considered for W10 as an additional layer on learner tables, not as the primary mechanism |

## Consequences

- One extra indexed query per request for staff users; students' requests are unchanged.
- The policy function becomes the most security-critical code in the backend. It gets exhaustive tests, including every role against every action and every consent combination.

## Verification

- A generated test matrix: for each role, action and consent state, the expected allow or deny, run against the real database.
- The existing cross-account denial checks in the load harness are extended to teacher-to-non-cohort-student reads, which must be denied without revealing that the student exists.
