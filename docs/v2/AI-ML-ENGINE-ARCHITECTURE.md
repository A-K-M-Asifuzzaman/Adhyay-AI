# AI and ML engine architecture

Use Flutter and the existing typed API boundary. FastAPI owns task authorization, rate limits, idempotency, storage and provider resolution. PostgreSQL holds immutable book revisions, pages, reviewed concepts, learner events and lineage. Qdrant stores derived vectors keyed by source SHA-256 and chunk identity. A rights or source-integrity failure returns an explicit unavailable state before inference.

## Tutor and question solving

Reuse the `Embedder` protocol, the Qdrant adapter, deterministic tutor and semantic claim verifier. The primary paid provider is the official OpenAI API. Prefer `text-embedding-3-large` as the quality candidate and benchmark against `text-embedding-3-small`. Ground tutor generation with the Responses API and validate structured results against exact citation spans and reusable semantic checks. The API key belongs exclusively to the backend. Mock external clients in automation. Reserve a capped allowance before calls and record usage, request identifiers, and per-request cost privately.

For a photo question, ask for explicit learner consent before upload. Validate media type by decoding, cap dimensions and pixels, remove EXIF, assign a short-lived learner-owned object, and reject incidental personal data where practical. Run authorized OCR or vision through allowlisted adapters. Let the learner correct extracted text and math before sending the question into the same page-scoped RAG path. Discard images by expiry and separate image-processing permission from textbook permission.

For supported symbolic questions use an explicit token grammar and SymPy on a bounded worker. Validate assumptions, units and domains, then verify by substitution and independent numeric checks. Never evaluate raw learner input as Python. If the diagram, table, variable or unit is ambiguous, ask for confirmation or cite the source and abstain. For voice, begin with on-device or backend transcription candidates on consenting Bangla speakers; show and correct the transcript before sending. Keep student recording retention minimal and exclude cloning from the design.

## Assessment, adaptation and planning

Draft assessment items from a reviewed objective and cited passage. Validate item type, answer alternatives, duplicate and leakage checks, numeric tolerances and explainability. Use versioned answer keys. Teachers review ambiguity, distractors and alignment before publication. The server owns exam start, end, resume and submission and persists answer state with idempotent writes. Rubric-assisted short answers need human calibration and a manual override route.

Start with per-skill Bayesian Knowledge Tracing. Track `P(L0)`, transition, guess and slip on attributable attempts. Update mastery using correctness likelihood then transition, persist the model version and guard against duplicate attempts. Use conservative priors and show insufficient evidence for sparse skills. Evaluate Brier score/calibration and compare with a simple mastery-count baseline on real consented data. Avoid using activity volume as proof of progress.

Build a constrained study schedule from due dates, time windows, reviewed prerequisites and mastery uncertainty. Prioritize essential weak concepts and space retrieval sessions. Demonstrate the schedule remains feasible under missed days. Notes and flashcards store learner text and optional source identifiers. A deterministic spaced-repetition scheduler stores due date, review result and scheduling version. Organize the knowledge graph around reviewed concept/prerequisite edges, validate cycles, and hand-correct mistaken mappings.

## Lab and analytics

Use Flutter-native component simulation for verifiable topics such as proportional relationships, simple circuits and forces after curriculum review. Model state explicitly, offer a nonvisual control/readout and preserve reduced motion. Add a short prediction and transfer question. Use a WebView only for a justified isolated simulation with audited assets, blocked networking and measured device cost. Analytics should report coverage, attempt-based uncertainty and progress on named objectives, using consented, minimal identifiers.

Keep generation, OCR and embedding jobs isolated from the instructor runtime. Run one heavyweight workload at a time on the M3 Pro with 18 GB unified memory. Optimize after profiling an authorized pilot and keep raw learner data out of evaluation exports.
