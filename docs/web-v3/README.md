# Adhyay AI 3.0: web platform blueprint

This folder holds the W00 audit, architecture and product specification for Adhyay AI 3.0, a web-first bilingual learning platform for students, teachers and administrators in Bangladesh. It plans the work and adds no code: the evidence comes from the existing test suites and the existing load harness.

The existing Flutter app, FastAPI backend and academic history stay in place. The new browser frontend will live in `apps/web/` from W01.

## Reading order

| If you want to know | Read |
|---|---|
| Why the product exists and what "done" means | [00 Executive vision](00-EXECUTIVE-VISION.md) |
| What the code does today, with test evidence | [01 Existing system audit](01-EXISTING-SYSTEM-AUDIT.md) |
| What the product must do | [02 Product requirements](02-PRODUCT-REQUIREMENTS.md), [18 Acceptance criteria](18-ACCEPTANCE-CRITERIA.md) |
| How it is built | [04 System](04-SYSTEM-ARCHITECTURE.md), [05 Data](05-DATA-ARCHITECTURE.md), [06 API contracts](06-API-CONTRACTS.md) |
| How the AI Teacher answers and is measured | [07 Advanced RAG](07-ADVANCED-RAG-ARCHITECTURE.md), [13 Testing and AI evaluation](13-TESTING-AND-AI-EVALUATION.md) |
| How learning is modelled | [08 Adaptive learning](08-ADAPTIVE-LEARNING-ARCHITECTURE.md) |
| What the web app looks like and how it is organised | [09 Information architecture](09-WEB-INFORMATION-ARCHITECTURE.md), [10 Design system strategy](10-DESIGN-SYSTEM-STRATEGY.md) |
| How learners are protected | [11 Security, privacy and threat model](11-SECURITY-PRIVACY-THREAT-MODEL.md), [14 Content permissions](14-CONTENT-PERMISSIONS-AND-REVIEW.md) |
| How fast and how big | [12 Performance and scalability](12-PERFORMANCE-AND-SCALABILITY.md) |
| How it runs in production | [15 Deployment and operations](15-DEPLOYMENT-AND-OPERATIONS.md) |
| In what order it is built | [16 Implementation roadmap](16-IMPLEMENTATION-ROADMAP.md) |
| What could go wrong | [17 Risk register](17-RISK-REGISTER.md) |
| Where the market sits | [03 Competitive positioning](03-COMPETITIVE-POSITIONING.md) |
| Decisions and their reasons | [Architecture decision records](../adr/README.md) (ADR 0009 onwards) |
| What W00 delivered and what is still open | [W00 phase closure](PHASE-W00-CLOSURE.md) |

## Evidence labels

Every number in these documents carries one of four labels, so a reader can tell a measurement from a plan.

| Label | Meaning |
|---|---|
| **[M]** | Measured during W00, on 24 December 2026, against `dev` at `5ad28fb`. Raw output is in [`evidence/`](evidence/). |
| **[R]** | Recorded earlier in this repository. The source file is linked. It was not re-run in W00 unless the text says so. |
| **[T]** | A target for a later phase. Not yet measured. |
| **[A]** | An assumption that a later phase must check. |

Targets are never reported as results. A target becomes a result only when a phase measures it and records the run.

## What this folder does not replace

These existing documents stay authoritative and are referenced rather than copied:

- [`docs/architecture/`](../architecture/README.md): current system and mobile layering.
- [`docs/data-model.md`](../data-model.md): generated ER description of the 32 tables.
- [`docs/api.md`](../api.md) and [`contracts/openapi.yaml`](../../contracts/openapi.yaml): the current HTTP contract.
- [`docs/adr/0001`–`0008`](../adr/): earlier decisions, including rights, revocation and the OpenAI provider.
- [`docs/v2/EDUCATIONAL-EVALUATION-PROTOCOL.md`](../v2/EDUCATIONAL-EVALUATION-PROTOCOL.md) and [`docs/v2/flagship/eval/PROTOCOL.md`](../v2/flagship/eval/PROTOCOL.md): evaluation rules already in force.
- [`docs/v2/NCTB-PERMISSION-MATRIX.md`](../v2/NCTB-PERMISSION-MATRIX.md) and [`docs/rag/PERMISSIONS.md`](../rag/PERMISSIONS.md): content rights status.

## Status

W00 is a planning phase. Every ADR from 0009 is **Proposed** until the independent architecture review accepts it. Nothing here authorises W01 to start. See the [phase closure](PHASE-W00-CLOSURE.md).
