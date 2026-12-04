# Adhyay AI 2.0 master functionality specification

The learner should be able to read an authorized book, ask for a grounded explanation, practice the concept, see assessed gaps, plan study time, revise and demonstrate mastery. Flutter remains the learner UI and FastAPI owns permissions, persistence and AI provider integration. Keep Aurora Forest and the existing sign-in, navigation and source credit UI.

| Milestone | Deliverable and acceptance |
| --- | --- |
| F-01 library | Discover authorized editions, classes, subjects, media and exact revisions. Navigate chapters, read derived text or mapped original pages, search entitled page text, bookmark, highlight, resume and inspect reading history. Offline is permitted and time-bounded. Ask in a page or chapter scope, with an editable draft for selected words. |
| F-02 retrieval | Versioned local baseline plus semantic candidates, BM25, Qdrant, calibrated relevance and abstention across Bangla, English and Banglish. Compare against the frozen hash baseline and keep a deterministic fallback. Expose only exact verified citations. |
| F-03 multimodal and mathematics | Image upload with consent and size/type limits, OCR/vision, correction UI and textbook-aligned results. Normalize supported math, solve and validate deterministically. Add opt-in speech input with confirmed transcription in a later iteration of this milestone. |
| F-04 assessments | Reviewed chapter-wise MCQ, short answer, numerical and structured question banks. Timed mock tests with persistent server timestamps, scoring rules and explanations pinned to source objectives. |
| F-05 adaptive learning | Record real learner attempts per reviewed concept, model interpretable mastery, choose appropriate practice and build a replannable calendar. |
| F-06 revision and laboratories | Persist notes, flashcards and review schedules. Deliver small accessible Flutter-native experiments linked to reviewed concept dependencies. |
| F-07 learning analytics | Summarize coverage, evidence of mastery, study-plan adherence and revision outcomes. Report uncertainty and collect only the data needed for supported educational use. |

Each slice requires a versioned contract where applicable, migration/rollback evidence where data changes, QA with self-authored or specifically authorized content, and Flutter tests covering accessibility, loading, error, rights withdrawal and applicable offline states. Simulation and tutor claims require subject-matter review. Keep purchased APIs disabled outside explicitly capped experiments.

## Initial multi-user capacity

Adhyay AI is a multi-user platform. The instructor evaluates the application first on a real phone, followed by a first cohort of 10–20 concurrently active learners with independent authenticated accounts. An active learner may read, practice, navigate, ask a question or check progress. This target does not require 20 simultaneous model calls.

Retain the asynchronous FastAPI modular monolith with PostgreSQL for private learner state and shared authorized curriculum data. Keep the identity and library, processing/indexing, tutor, multimodal solver, assessment, adaptation and knowledge tracing, planner, revision, and analytics boundaries explicit. Reuse the corpus, embeddings, Qdrant indexes, validated question bank and knowledge graph across learners. Future extraction of CPU/GPU-heavy code may use the same provider and storage contracts if measured load justifies it.

Tutor sessions, reading progress, attempts, mastery, plans, notes and flashcard reviews belong to the authenticated UID. The server determines ownership from the verified principal. Services should never accept an owner ID from the client as authorization. Keep local bookmarks and highlights scoped to the current learner and immutable revision. For later sync, use an owned record ID, revision/page anchor, content-only payload, a version and deletion timestamp, with idempotent offline reconciliation and account-scoped reads. Leave owned application state and shared immutable source assets in separate caches.

For initial capacity, bound compute concurrency and queue wait, reserve paid capacity atomically, and retain per-learner submission quotas. Pool PostgreSQL connections and reuse HTTP clients. Paginate catalogue and activity reads, lazy-load PDF and chapter content, and retain cancel-safe mobile requests. Use private pilot infrastructure until measured capacity, authentication, permission and device deployment gates pass. [F-02 performance protocol](f02/PERFORMANCE-EVALUATION-PROTOCOL.md)
