# ADR 0009: A native web frontend in Next.js beside the Flutter app

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Awaits the independent architecture review.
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
   - public pages are static or server-rendered and carry no learner data;
   - the authenticated workspace renders on the client inside a server-rendered shell;
   - learner data and mutations go from the browser straight to the FastAPI API; no server actions or route handlers touch learner data;
   - the build uses `output: "standalone"` and runs as one container.
3. Keep `apps/mobile/` unchanged. The two clients share the HTTP contract, not code.

## Alternatives considered

| Option | Why not |
|---|---|
| Flutter Web | Large initial download before first paint; canvas rendering weakens text selection, browser find and screen readers in a document reader; poor indexing of public pages |
| React single-page app with Vite | Simpler to host (static files). Rejected because public bilingual pages would need a second tool for pre-rendering, and font optimisation and route-level splitting would be hand-built. Remains the fallback if Next.js proves costly |
| Remix / React Router framework mode | Comparable capability. Next.js has the larger hiring and documentation base, which matters for a small team |
| SvelteKit, Vue/Nuxt | Viable, but the component and accessibility ecosystem the design system needs is broadest in React |

## Consequences

- A Node runtime joins the deployment. It holds no secrets and no learner data, so its compromise exposes only public pages and the app shell.
- Two clients must be kept in step with the contract. Contract-first generation ([ADR 0015](0015-contract-first-typescript-client.md)) and the CI drift check make breaking changes visible.
- Teams must respect the server/client boundary. A lint rule in W01 forbids importing the API client into server components.

## Verification

- W01 delivers the shell with a Lighthouse and Web Vitals budget check in CI ([12](../web-v3/12-PERFORMANCE-AND-SCALABILITY.md)).
- A W01 test asserts that no server-rendered response contains a field from a learner-scoped API schema.
