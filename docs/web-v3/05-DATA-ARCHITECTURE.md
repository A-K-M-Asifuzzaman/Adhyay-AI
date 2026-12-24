# 05 Data architecture

The current schema is described table by table in [`docs/data-model.md`](../data-model.md), generated from the migrated models. This document covers the rules it follows, what 3.0 adds and how each kind of data is protected and retained.

## Rules that stay

1. **Source revisions are immutable.** A book edition is identified by the SHA-256 of its file. Pages, blocks and citations point to one revision. A new edition is a new revision with no grants. Answers keep pointing at the exact words they quoted.
2. **Learner data is keyed by the verified Firebase UID** (`owner_uid`) and every learner query filters by it. There is no users table holding profiles copied from Firebase.
3. **The database enforces integrity:** foreign keys, check constraints and unique keys, not only application code.
4. **Derived data is rebuildable.** Qdrant vectors, BM25 statistics and page images can be regenerated from PostgreSQL and the blob store.
5. **No learner data in Qdrant or in the blob store's content area.** Vectors and payloads describe books only.

## Current tables by group

| Group | Tables |
|---|---|
| Curriculum and sources | `grades`, `source_revisions`, `source_chapters`, `source_pages`, `source_blocks` |
| Rights and review | `source_grants`, `source_reviews`, `review_assignments`, `issued_citations` |
| Library | `learner_library` |
| Tutor | `tutor_sessions`, `tutor_turns`, `tutor_feedback` |
| Practice | `practice_questions`, `practice_assessments`, `practice_attempts`, `practice_answers` |
| Learning | `learning_events`, `knowledge_events`, `knowledge_states`, `study_plans`, `study_activities` |
| Study tools | `notes`, `flashcard_decks`, `flashcards`, `flashcard_reviews` |
| AI spend | `provider_spend`, `ai_spend` |
| SMS and USSD | `channel_subscribers`, `channel_link_codes`, `channel_events`, `ussd_sessions` |

32 tables, 22 migrations (`0001` to `0022`).

## Additions for 3.0

Each addition names its phase. Columns shown are the ones that carry a decision; timestamps and IDs are implied.

### Organisations, roles and consent

(W02 model, W08 features; [ADR 0013](../adr/0013-server-side-roles-and-cohort-authorisation.md))

| Table | Key columns | Notes |
|---|---|---|
| `organisations` | `kind` (school, platform), `name`, `verified_at`, `verified_by` | A school is verified by a platform administrator before its staff roles work |
| `cohorts` | `organisation_id`, `grade_id`, `name`, `academic_year`, `archived_at` | A class section |
| `memberships` | `uid`, `organisation_id`, `cohort_id` (nullable), `role` (student, teacher, school_admin, reviewer, platform_admin), `status`, `granted_by`, `ended_at` | One row per role held; ending a role sets `ended_at`, never deletes |
| `invitations` | `cohort_id`, `code_hash`, `role`, `expires_at`, `max_uses`, `uses` | Codes stored hashed |
| `consents` | `subject_uid`, `given_by_uid`, `basis` (self, guardian, school), `scope` (data categories), `purpose`, `policy_version`, `given_at`, `withdrawn_at` | Withdrawal takes effect on the next request |
| `guardian_links` | `student_uid`, `guardian_uid`, `verified_at`, `method` | Required where the student is under the consent age set by legal review |

### Annotations

(W03)

| Table | Key columns | Notes |
|---|---|---|
| `annotations` | `owner_uid`, `kind` (bookmark, highlight), `revision_id`, `page_id`, `span_start`, `span_end`, `quote_sha256`, `colour`, `version`, `deleted_at` | Anchored to the immutable revision. `quote_sha256` detects a changed page text after reprocessing. `version` and `deleted_at` support offline edits and sync |

Notes keep their existing table and gain the same anchor columns.

### Block geometry and document structure

(W03 for geometry, W09 for structure)

`source_blocks` gains:

- `bbox` (list of normalised rectangles on the page image, 0 to 1), so a citation can be highlighted on the original page;
- `layout_kind` (heading, paragraph, list item, table cell, equation, figure caption, exercise item);
- `structure_path` (chapter, section, subsection numbers as printed);
- `reading_order` within the page;
- `extraction` (pdf_text, ocr, authored) and an OCR confidence where relevant.

Geometry comes from the PDF text layer for digital pages and from OCR word boxes for scanned pages. Existing blocks without geometry still work; the reader then highlights in the text view only.

### Concepts, objectives and misconceptions

(W07, after content review exists)

| Table | Key columns | Notes |
|---|---|---|
| `concepts` | `subject`, `grade_id`, `slug`, `name_bn`, `name_en`, `status` (draft, reviewed, retired), `reviewed_by` | Not tied to one edition, so mastery survives a new edition |
| `concept_edges` | `from_concept`, `to_concept`, `kind` (prerequisite), `reviewed_by` | Acyclic, checked on write |
| `concept_sources` | `concept_id`, `revision_id`, `block_id` | Where a revision teaches the concept |
| `learning_objectives` | `concept_id`, `text_bn`, `text_en`, `level` | Shown per chapter |
| `misconceptions` | `concept_id`, `description_bn`, `description_en`, `reviewed_by` | |
| `item_misconceptions` | `question_id`, `option_id`, `misconception_id` | A wrong option tagged with the misconception it reveals |

`practice_questions.concept_id` and `knowledge_states.concept_id` then reference `concepts`. Today they hold free-text IDs from the self-authored bank; a migration maps them.

### Assignments

(W08)

| Table | Key columns |
|---|---|
| `assignments` | `cohort_id`, `created_by`, `kind` (practice, reading, timed_test), `title`, `opens_at`, `due_at`, `settings` |
| `assignment_items` | `assignment_id`, `question_id` or `chapter_id`, `order` |
| `assignment_submissions` | `assignment_id`, `owner_uid`, `attempt_id`, `submitted_at` |
| `teacher_feedback` | `attempt_id`, `teacher_uid`, `text`, `visible_at` |

### Audit and jobs

| Table | Key columns | Notes |
|---|---|---|
| `audit_events` | `at`, `actor_uid`, `actor_role`, `action`, `subject_kind`, `subject_id`, `subject_uid`, `request_id`, `result` | Append-only: the application role has `INSERT` and `SELECT` only. No free text, no content |
| `jobs` | `kind`, `args`, `status`, `attempts`, `run_after`, `lease_owner`, `lease_expires_at`, `result`, `error_code` | [ADR 0016](../adr/0016-postgres-job-queue.md) |

### Answer provenance

`tutor_turns` already stores `usage`, `events` and `response`. 3.0 adds explicit columns for `pipeline_version`, `retrieval_spec`, `generator` (provider, model, revision) and `verifier` versions, so an evaluation or an incident can be traced to exactly what produced an answer.

### Evaluation runs

(W09)

`eval_runs` records dataset ID and SHA-256, pipeline version, provider and model versions, start and end, and the metrics JSON. The run's detailed outputs stay in files referenced by hash. The admin evaluation report reads this table.

## Data classification

| Class | Examples | Where | Who can read | Retention |
|---|---|---|---|---|
| Public | Catalogue metadata, public pages | PostgreSQL, web build | Anyone | Indefinite |
| Licensed content | Page text, page images, PDFs, vectors | PostgreSQL, blob store, Qdrant | As each grant allows, or under the learner-copy basis ([14](14-CONTENT-PERMISSIONS-AND-REVIEW.md#what-the-code-allows-today)) | Until the grant or basis ends; then deleted or retained only as the grant says |
| Learner identity | Firebase UID, email (in Firebase), display name, grade, version | Firebase, PostgreSQL profile fields | The learner; school staff see the names in their own cohort's list | Until account deletion |
| Learner free text | Questions, notes, feedback text, AI Teacher conversations | PostgreSQL | The learner only | Until the learner deletes it or the account; questions in AI logs never |
| Learner performance | Attempts, answers, scores, events | PostgreSQL | The learner; teachers of a consented cohort in aggregate only | Until account deletion; aggregates without identifiers may be kept |
| Derived estimates | Mastery, recommendations, plans | PostgreSQL | As performance | Recomputable; deleted with the account |
| Uploaded images | Photographed questions | Blob store, uploads area | The learner | Hours by default (W05 sets the exact period), never used for training without separate consent |
| Staff and consent records | Memberships, consents, guardian links | PostgreSQL | Platform admins; the people concerned | Per legal review; consent records kept as evidence after withdrawal |
| Operational | Request logs, metrics, traces | Log store | Operations | Short (W10 sets the period); no request bodies, no content |
| Audit | `audit_events` | PostgreSQL | Platform admins, auditors | Per legal review |

## Deletion and export

- **Account deletion** (W02): a job deletes or anonymises every row with the learner's UID across all learner tables, removes uploads, deletes the Firebase account, and records a tombstone with only the deletion time and a hash of the UID. A test lists every table with an owner column and fails when a new one is not covered by the deletion job.
- **Export** (W10): a job produces a machine-readable file of the learner's own data.
- **Conversation deletion** already erases question and answer text (`conversations.py`).

## Qdrant

- One collection per embedding specification (model, revision, dimension, text recipe), as `VersionedIndex` does today.
- Payload: `revision_id`, `block_id`, `page_id`, `chapter_id`, printed page label, `layout_kind`. No text beyond what retrieval needs; PostgreSQL holds the canonical text.
- Points for a revision are deleted when its `local_processing` grant ends.

## Blob store

- Content area: files addressed by SHA-256. Written only by ingestion jobs. Read only by the API after a rights check.
- Uploads area: learner uploads with an expiry; a job deletes expired objects.
- Exports area: short-lived export files.

## Migrations

- Alembic, as today. Every migration is backward compatible with the previous release (expand, migrate, contract over two releases), so a deploy can roll back without a down-migration.
- Every migration is tested up from the previous head on a copy of the schema and down where a down-migration exists.
