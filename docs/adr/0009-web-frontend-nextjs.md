# ADR 0009: A native web frontend in Next.js beside the Flutter app

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Revised on 24 December 2026 after the independent audit. Needs a person's acceptance and the owner's agreement.
- Context: [Web v3 system architecture](../web-v3/04-SYSTEM-ARCHITECTURE.md), [audit](../web-v3/01-EXISTING-SYSTEM-AUDIT.md).

## Context

Adhyay AI 3.0 is web-first. Students use shared family phones and school computers, and teachers work on laptops. The product needs:

- public, indexable pages in Bangla and English (what Adhyay is, which books are supported, privacy);
- a document reader with real text selection, find-in-page, zoom and screen-reader access;
- a fast first load on inexpensive Android phones on mobile data;
- correct Bangla shaping with several web fonts.

The Flutter app must keep working, and its submission history must stay intact.

## Decision

1. Build a new browser frontend in `apps/web/` with **Next.js (App Router), React and TypeScript in strict mode**.
2. Use Next.js conservatively:
   - public pages are pre-rendered at build time and carry no learner data;
   - the signed-in workspace renders on the client inside a shell that is also pre-rendered and is the same for everyone;
   - learner data and mutations go from the browser straight to the FastAPI API; no server actions or route handlers touch learner data;
   - the build uses `output: "standalone"` and runs as one container.
3. Keep `apps/mobile/` unchanged. The two clients share the HTTP contract, not code.

## Performance budgets

These budgets are part of the decision. All are targets [T]. Script and font sizes are Brotli-compressed transfer on first load, without the legacy bundle that modern browsers skip.

| Measure | Public pages | Signed-in shell | Where it is checked |
|---|---|---|---|
| JavaScript | ≤ 150 KB | ≤ 200 KB, including the Firebase sign-in code; reader and pdf.js load on demand | Every pull request, from the build output |
| Fonts, per language | ≤ 150 KB | ≤ 150 KB | Every pull request |
| Largest Contentful Paint | ≤ 2.5 s | ≤ 3.0 s | Lighthouse mobile profile, median of 5 runs; field p75 from the pilot |
| Total Blocking Time (lab stand-in for interaction delay) | ≤ 200 ms | ≤ 300 ms | Lighthouse, same runs |
| Interaction to Next Paint | ≤ 200 ms | ≤ 200 ms | Field p75 from the pilot |
| Cumulative Layout Shift | ≤ 0.1 | ≤ 0.1 | Lighthouse and field p75 |

An earlier draft set 100 KB for public pages. That cannot be met: an empty Next.js 16.5.3 page already loads 120 KB (Brotli; 140 KB gzip) of framework code [M]. The same empty page with Vite, React and React Router is 84 KB [M]. The figures come from one throwaway build described in the [baseline evidence](../web-v3/evidence/W00-BASELINE.md#web-framework-spike). So the public budget leaves about 30 KB for Adhyay's own code, and the shell about 80 KB.

## When to fall back to Vite

W01 builds the shell with sign-in code, navigation, both languages and fonts before any feature screen. The fallback is triggered when, after one optimisation pass of at most five working days, **any** of these is still true:

1. the shell is over 200 KB of JavaScript, or public pages are over 150 KB;
2. the median Largest Contentful Paint is over 3.0 s on public pages, or over 3.5 s on the shell;
3. the content security policy in [ADR 0011](0011-browser-authentication.md) cannot be enforced without `unsafe-inline`.

The fallback is a Vite single-page app for the signed-in workspace and a small set of public pages pre-rendered at build time, both served as static files. The component library, generated types, stream reader and messages carry over because none of them may import from `next/*`; a lint rule enforces that from the first day. The owner takes the decision with the measured numbers. Missing a budget by less than the trigger opens a ticket and does not trigger the fallback.

## Alternatives considered

| Option | Why not |
|---|---|
| Flutter Web | Large initial download before first paint; canvas rendering weakens text selection, browser find and screen readers in a document reader; poor indexing of public pages |
| React single-page app with Vite | Simpler to host (static files). Rejected because public bilingual pages would need a second tool for pre-rendering, and font optimisation and route-level splitting would be hand-built. It is the fallback, on the conditions above |
| Remix / React Router framework mode | Comparable capability. Next.js has the larger hiring and documentation base, which matters for a small team |
| SvelteKit, Vue/Nuxt | Viable, but the component and accessibility ecosystem the design system needs is broadest in React |

## Consequences

- A Node runtime joins the deployment. It holds no secrets and no learner data, so its compromise exposes only public pages and the app shell.
- Two clients must be kept in step with the contract. Contract-first generation ([ADR 0015](0015-contract-first-typescript-client.md)) and the CI drift check make breaking changes visible.
- Teams must respect the server/client boundary. A lint rule in W01 forbids importing the API client into server components.

## Verification

- W01 delivers the shell with the bundle and Lighthouse budgets above as required CI checks ([12](../web-v3/12-PERFORMANCE-AND-SCALABILITY.md)), and records the measured values in its closure report whether or not they pass.
- A W01 test asserts that no server-rendered response contains a field from a learner-scoped API schema.
