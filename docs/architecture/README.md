# Adhyay AI: final architecture (Phase B4)

This document extends [`docs/architecture/mobile.md`](../phase-b2/ARCHITECTURE.md), which still describes the app layering, data locations and the Practice and Progress APIs accurately. What changed after B2 is the **AI Teacher's retrieval and generation layer** (Phases A–B3) and the release configuration (B4).

## System

```mermaid
flowchart LR
  subgraph Device["Flutter app · Android & iOS"]
    UI["Screens (features/*)"] --> RP["Riverpod providers"]
    RP --> Repo["Repositories: Content · Tutor · Practice · Progress"]
    Repo --> Dio["Dio ApiClient · ID-token interceptor · idempotency keys"]
    Repo --> Off["OfflineLibrary (records + SHA-256-verified PDF cache)"]
    RP --> Photo["PhotoStore (device only)"]
  end
  Device -- "email/password" --> FA["Firebase Auth (local emulator for the demo)"]
  Dio -- "HTTPS in release · Bearer ID token" --> API
  subgraph Server["FastAPI service"]
    API["/v1 routes (28 operations)"] --> Ver["Firebase Admin token verification"]
    API --> DB[("PostgreSQL 16 · Alembic 0001–0006")]
    API --> Ret["HybridRetriever: BM25 (+Bangla stems, Banglish expansion) + Qdrant dense → RRF"]
    Ret --> Gate["Evidence gate: per-passage topic coverage; terminology aliases"]
    Gate -- enough --> Tut["Tutor: deterministic excerpt tutor (demo) · OpenAI Responses (capped)"]
    Gate -- not enough --> Ref["Refusal, no model call"]
    Tut --> Chk["Verifier: citation spans · numbers · units · page claims"]
    Chk --> SSE["SSE stream · Last-Event-ID replay"]
    Tut -. "server-only key, store:false" .-> OAI["OpenAI API"]
    Tut --> Led["Spend ledger (reserve worst case, fail closed)"]
  end
```

## Layers and responsibilities

| Layer | Code | Responsibility |
|---|---|---|
| Presentation | `apps/mobile/lib/features/*/presentation` | Screens and widgets, Jamdani theme; no I/O |
| State | Riverpod providers and controllers (`features/*/application`, `core/*`) | Screen state, async loading, error and empty states |
| Data | `features/*/data`, `core/api`, `core/content` | Repositories, wire models (`fromJson`), offline store |
| Platform | `core/auth`, `core/photo`, native `adhyay/pdf` channel | Firebase Auth, `image_picker`, PDFKit / PdfRenderer |
| API | `services/api/*.py` | Routes, identity, idempotency, rate limits |
| Retrieval | `services/api/retrieval.py`, `banglish.py`, `fixtures/terminology-*.json` | Hybrid ranking, evidence gate, Banglish recovery, source-verified terminology |
| Grounding | `services/api/grounding.py`, `numeric.py` | Citation and numeric verification, refusal |
| Generation | `services/api/openai_tutor.py`, `tutor.py` | Deterministic demo tutor; OpenAI Responses tutor behind a budget |
| Ingestion (offline tools) | `services/ingestion/*` | Book import, OCR quality gate, chapter and page-label detection, evaluations, terminology builder |

Layering is enforced by tests:

- `apps/mobile/test/architecture/layering_test.dart`: a feature never imports another feature.
- `services/api/tests/test_architecture.py`: domain dependencies.

## AI Teacher request path

1. The app sends a turn, `{question, language}`, to a session. The session's scope (grade, book, revision, chapters) is fixed on the server.
2. **Page routing:** "page 10" means the *printed* page label, not the PDF index.
3. **Hybrid retrieval** within the scope:
   - BM25 over raw words plus Bangla stems;
   - Banglish words also search the in-scope Bangla words they spell;
   - dense vectors via Qdrant (the demo uses a free local hash embedder; paid embeddings were never activated);
   - fusion by reciprocal rank.
4. **Evidence gate:**
   - A Latin-Banglish question needs at least 75% of its topic words in one passage.
   - Mixed-script and failed Banglish questions get one bounded lexical recovery pass:
     - ≤12 terms, ≤3 forms each, ≤12,000 scope words;
     - English terms are mapped only through **source-named terminology** (title, definition or loanword; 52 terms; statistical-only pairs disabled);
     - admission is still decided against the original question, inside one passage;
     - comparisons need both items in one sentence;
     - conflicting measurements are refused.
5. **Generation:**
   - The **demo tutor** quotes the retrieved spans and is labelled as prepared.
   - The **OpenAI tutor** (`gpt-5.4-mini`, strict JSON, `store: false`) runs only with an approved cap. The ledger reserves the worst-case cost before each call and halts on unknown usage.
6. **Verification:**
   - every citation must quote its page exactly;
   - numbers are recomputed, and units and formulas checked;
   - page-navigation claims must match.
   - A failure leads to refusal, not an unverified answer.
7. **Streaming:** SSE events with replay (`Last-Event-ID`). Idempotency keys make a retried turn return the same result.

## Data model

See [`docs/data-model.md`](../phase-b2/ER-DIAGRAM.md), generated from the migrated models by `contracts/er_diagram.py`.

Migrations 0005–0006 added:

- real-book storage: blob path, `text_source` (`pdf_text | ocr | authored`), printed page labels;
- authored text.

Learner tables stay keyed by the verified Firebase UID.

## Release configuration (B4)

| Item | Value |
|---|---|
| Application ID / bundle | `bd.adhyay.adhyay` |
| Version | 1.0.0 (build 2) |
| Android signing | `android/key.properties` only. A release build **fails** without it, unless `-PadhyayTestSigning=true` produces a debug-signed TEST build |
| Network | Release builds accept only an `https://` API origin and ignore the Auth Emulator |
| Permissions | Android: INTERNET; camera access goes through the system picker. iOS: camera and photo-library usage strings |

## Not built (by decision)

These remain owner decisions or Phase C work:

- NCTB textbooks for learners (permission pending; 162 PDFs are processed locally and hidden);
- production Firebase and HTTPS deployment;
- live paid generation in the demo;
- AI image understanding;
- mastery estimates;
- server-side account deletion.
