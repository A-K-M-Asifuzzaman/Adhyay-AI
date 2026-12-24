# ADR 0013: Roles and cohort access are decided on the server from PostgreSQL

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Revised on 24 December 2026 after the independent audit and the owner's privacy decision. Needs a person's acceptance. Implementation in W02 (model) and W08 (teacher and admin features).
- Context: [05 Data architecture](../web-v3/05-DATA-ARCHITECTURE.md#organisations-roles-and-consent), [11 Threat model](../web-v3/11-SECURITY-PRIVACY-THREAT-MODEL.md).

## Context

The API's principal is a verified Firebase UID and nothing else. Every learner table is keyed by `owner_uid`, and every query filters by it. Teachers, school administrators, reviewers and platform administrators need access to other people's data, but only to the right people's data, for the right purpose, with consent where required.

## Decision

1. **Authorisation data lives in PostgreSQL:** organisations (schools), cohorts (class sections), memberships (`uid`, organisation or cohort, role, status, granted by, granted at, ended at) and consent records.
2. **Firebase custom claims are not used for authorisation.** They are cached in tokens for up to an hour and cannot be revoked instantly. The API loads memberships per request (cached for the request only).
3. **Every cross-user read goes through one policy function**, `can(actor, action, subject)`, which:
   - requires an active membership with a role that allows the action;
   - requires the subject student's active membership in the same cohort;
   - returns **aggregates only** to teachers and school administrators, and has no action at all for reading a student's conversations;
   - requires a consent record covering the data category that is being aggregated;
   - gives no figure for a group of fewer than 10 students, and none that could be worked out by subtracting one shown group from another. Ten is the engineering default; the school partner and legal review may raise it;
   - writes an audit event for every allowed access to another person's data.
4. **AI Teacher conversations are private.** The owner decided this on 24 December 2026: conversations are private by default, and teachers see authorised learning aggregates only. No school policy and no consent record opens a conversation to a teacher or a school. Changing that needs a new owner decision and a new record, not a setting.
5. **Results of one named student** (for example, marks on work the teacher assigned) are not aggregates, so teachers do not get them until the owner says whether assigned work is included. Until then assignments show class-level results, and written feedback on an attempt stays out of scope.
6. **No break-glass access** until a second administrator exists to approve it; the project has one owner today. Until then platform administrators have no way to read learner content through the product. A person may still ask for help and share a specific item themselves.
7. **Row-level security in PostgreSQL arrives in W08, together with the first cross-user read.** It covers the learner-owned tables as a second barrier, so that one forgotten call to `can` returns nothing instead of a child's data.
8. Students join a cohort only by accepting an invitation. A teacher cannot add a student silently.

## Alternatives considered

| Option | Why not |
|---|---|
| Firebase custom claims for roles | Stale for up to an hour after revocation; claims are visible to the client; no place for cohort membership or consent |
| A policy engine (OPA, Cedar, Zanzibar-style service) | A new runtime dependency for a policy that fits in one tested Python module at this scale. Reconsider if policies multiply |
| Row-level security as the only mechanism | It moves the whole policy into SQL, which the team tests less well. Used as the second barrier (decision 7) |

## Consequences

- One extra indexed query per request for staff users; students' requests are unchanged.
- The policy function becomes the most security-critical code in the backend. It gets exhaustive tests, including every role against every action and every consent combination.

## Verification

- A generated test matrix: for each role, action and consent state, the expected allow or deny, run against the real database. It includes every staff role against a student's conversations, and every case is a denial.
- With the call to `can` removed on purpose, row-level security still returns no rows (test).
- The existing cross-account denial checks in the load harness are extended to teacher-to-non-cohort-student reads, which must be denied without revealing that the student exists.
