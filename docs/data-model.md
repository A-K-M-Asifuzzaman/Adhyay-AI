# Data model (ER diagram)

Generated from the SQLAlchemy models that Alembic migrates (`python -m contracts.er_diagram`); `alembic check` confirms the migrated PostgreSQL schema equals those models, and `services/api/tests/test_contract.py` fails if this diagram drifts from them. Migrations: `0001_grades`, `0002_source_lineage`, `0003_practice_progress`.

There is no `users` table: identity is the Firebase UID from a verified ID token, stored as `owner_uid` on every learner-owned row and used in every query that reads one. Learner data on the device (downloaded books, photo questions, the class choice) is not in PostgreSQL; see `ARCHITECTURE.md`.

```mermaid
erDiagram
    ai_spend {
        string id PK
        string owner_uid
        string session_id
        string turn_key
        datetime created_at
        date month
        numeric reserved_usd
        numeric charged_usd
        string state
    }
    channel_events {
        integer id PK
        string kind
        string provider_request_id
        string provider_message_id
        string subscriber_id
        string command
        string outcome
        string status_code
        string delivery_status
        integer segments
        datetime created_at
        datetime updated_at
    }
    channel_link_codes {
        string code_hash PK
        string uid
        datetime expires_at
        datetime used_at
    }
    channel_subscribers {
        string id PK
        string address
        boolean opted_in
        datetime opted_out_at
        string language
        integer grade
        string revision_id
        string chapter_id
        string pending_question_id
        string pending_attempt_id
        string linked_uid
        datetime linked_at
        boolean daily_quiz
        datetime created_at
        datetime last_seen_at
    }
    flashcard_decks {
        string id PK
        string owner_uid
        string title
        string revision_id FK
        string chapter_id
        datetime created_at
    }
    flashcard_reviews {
        integer id PK
        string card_id FK
        string owner_uid
        integer rating
        datetime reviewed_at
        float elapsed_days
        float scheduled_days
        float stability
        float difficulty
        integer duration_ms
    }
    flashcards {
        string id PK
        string deck_id FK
        string owner_uid
        text front
        text back
        string concept_id
        string page_id FK
        string source
        string state
        float stability
        float difficulty
        integer reps
        integer lapses
        datetime due
        datetime last_review
        datetime created_at
    }
    grades {
        string id PK
        smallinteger numeric_grade
    }
    issued_citations {
        string turn_id PK,FK
        string citation_id PK
        string owner_uid
        string revision_id
        integer quote_chars
        datetime issued_at
    }
    knowledge_events {
        integer id PK
        string owner_uid
        string attempt_id FK
        string question_id FK
        string revision_id
        string chapter_id
        string concept_id
        string kind
        string difficulty
        boolean correct
        float p_before
        float p_after
        datetime created_at
    }
    knowledge_states {
        string owner_uid PK
        string revision_id PK,FK
        string concept_id PK
        string chapter_id
        float p_mastery
        integer answers
        integer correct
        datetime updated_at
    }
    learner_library {
        string uid PK
        string book_id PK
        string source_sha256 PK
        datetime added_at
    }
    learning_events {
        string owner_uid PK
        string event_id PK
        string kind
        string book_id
        string revision_id FK
        string chapter_id FK
        datetime created_at
    }
    notes {
        string id PK
        string owner_uid
        string revision_id FK
        string chapter_id
        string page_id FK
        text quote
        text body
        datetime created_at
        datetime updated_at
    }
    practice_answers {
        string attempt_id PK,FK
        string question_id PK,FK
        string selected_option_id
        boolean correct
        text given
    }
    practice_assessments {
        string id PK
        string owner_uid
        string revision_id FK
        json scope
        json question_ids
        string idempotency_key
        string fingerprint
        json response
        datetime created_at
        string mode
        integer time_limit_seconds
        string selection
    }
    practice_attempts {
        string id PK
        string owner_uid
        string assessment_id FK
        string state
        string idempotency_key
        string fingerprint
        json response
        integer total_count
        integer correct_count
        string submit_key
        string submit_fingerprint
        json result
        datetime created_at
        datetime submitted_at
    }
    practice_questions {
        string id PK
        integer version
        string revision_id FK
        string chapter_id FK
        string block_id FK
        string concept_id
        string difficulty
        text prompt
        json options
        string correct_option_id
        string kind
        string review_status
        json answer
        text rationale
        string authorship
        string owner_uid
        json provenance
    }
    provider_spend {
        date month PK
        numeric usd
    }
    review_assignments {
        integer id PK
        string revision_id FK
        integer pdf_page_index
        string reviewer
        string role
        string stage
        string assigned_by
        datetime assigned_at
    }
    source_blocks {
        string id PK
        string page_id FK
        integer ordinal
        string kind
        integer span_start
        integer span_end
        string citation_id
    }
    source_chapters {
        string id PK
        string revision_id FK
        string title
        integer ordinal
    }
    source_grants {
        integer id PK
        string book_id
        string source_sha256
        string use
        string rights_holder
        string basis
        text evidence_reference
        datetime effective_from
        datetime expires_at
        string audience
        integer max_excerpt_chars
        integer max_total_excerpt_chars
        integer excerpt_allowance_hours
        boolean full_page_display
        text attribution
        json processors
        boolean pdf_download
        boolean offline_packs
        text restrictions
        string recorded_by
        datetime recorded_at
        datetime revoked_at
        string revoked_by
        text revocation_reason
    }
    source_pages {
        string id PK
        string chapter_id FK
        string revision_id FK
        string section_id
        string section_title
        integer pdf_page_index
        string printed_page_label
        text original_text
        string text_sha256
        string extraction_method
        float confidence
        string representation
    }
    source_reviews {
        integer id PK
        string revision_id FK
        integer pdf_page_index
        string role
        string page_text_sha256
        string reviewer
        string action
        text correction
        json changes
        text note
        datetime created_at
    }
    source_revisions {
        string id PK
        string book_id
        string edition_id
        integer edition_year
        string grade_id FK
        string subject_id
        string subject_title
        string title
        string medium
        string source_sha256
        integer pdf_page_count
        largebinary pdf_bytes
        string pdf_store
        string source_kind
        string text_source
        string origin_url
        boolean approved
        string technical_status
    }
    study_activities {
        string id PK
        string plan_id FK
        string owner_uid
        date day
        integer position
        string kind
        string chapter_id
        string concept_id
        integer minutes
        string status
        string reason_code
        datetime updated_at
        text note
    }
    study_plans {
        string id PK
        string owner_uid
        string revision_id FK
        json chapter_ids
        date exam_date
        integer daily_minutes
        json weekday_minutes
        integer unscheduled_minutes
        datetime generated_at
        boolean active
    }
    tutor_feedback {
        string id PK
        string owner_uid
        string turn_id FK
        string rating
        text comment
        datetime created_at
        datetime updated_at
    }
    tutor_sessions {
        string id PK
        string owner_uid
        string revision_id FK
        json scope
        string mode
        string idempotency_key
        string fingerprint
        json response
        datetime created_at
        string title
        datetime updated_at
        datetime deleted_at
    }
    tutor_turns {
        string id PK
        string session_id FK
        string idempotency_key
        string fingerprint
        json response
        json events
        json usage
        datetime created_at
        text question
        string language
        string mode
        string follow_up_to
    }
    ussd_sessions {
        string session_id PK
        string subscriber_id
        json state
        boolean closed
        datetime updated_at
    }
    source_revisions ||--o{ flashcard_decks : "revision_id"
    flashcards ||--o{ flashcard_reviews : "card_id"
    flashcard_decks ||--o{ flashcards : "deck_id"
    source_pages ||--o{ flashcards : "page_id"
    tutor_turns ||--o{ issued_citations : "turn_id"
    practice_attempts ||--o{ knowledge_events : "attempt_id"
    practice_questions ||--o{ knowledge_events : "question_id"
    source_revisions ||--o{ knowledge_states : "revision_id"
    source_chapters ||--o{ learning_events : "chapter_id, revision_id"
    source_pages ||--o{ notes : "page_id"
    source_revisions ||--o{ notes : "revision_id"
    practice_attempts ||--o{ practice_answers : "attempt_id"
    practice_questions ||--o{ practice_answers : "question_id"
    source_revisions ||--o{ practice_assessments : "revision_id"
    practice_assessments ||--o{ practice_attempts : "assessment_id"
    source_blocks ||--o{ practice_questions : "block_id"
    source_chapters ||--o{ practice_questions : "chapter_id, revision_id"
    source_revisions ||--o{ practice_questions : "revision_id"
    source_revisions ||--o{ review_assignments : "revision_id"
    source_pages ||--o{ source_blocks : "page_id"
    source_revisions ||--o{ source_chapters : "revision_id"
    source_chapters ||--o{ source_pages : "chapter_id, revision_id"
    source_revisions ||--o{ source_pages : "revision_id"
    source_revisions ||--o{ source_reviews : "revision_id"
    grades ||--o{ source_revisions : "grade_id"
    study_plans ||--o{ study_activities : "plan_id"
    source_revisions ||--o{ study_plans : "revision_id"
    tutor_turns ||--o{ tutor_feedback : "turn_id"
    source_revisions ||--o{ tutor_sessions : "revision_id"
    tutor_sessions ||--o{ tutor_turns : "session_id"
```

## Groups

| Group | Tables | Owner |
|---|---|---|
| Curriculum (read-only to learners) | `grades`, `source_revisions`, `source_chapters`, `source_pages`, `source_blocks` | Content pipeline; one self-authored demonstration revision today |
| AI Teacher | `tutor_sessions`, `tutor_turns` | `owner_uid` |
| Practice Arena | `practice_questions` (bank), `practice_assessments`, `practice_attempts`, `practice_answers` | Bank: content; the rest: `owner_uid` |
| Learning progress | `learning_events` | `owner_uid` |

## Integrity rules enforced by the database

- `practice_questions.authorship IN ('self_authored_demo','ai_generated_grounded')`: no row can claim to be an official NCTB question. `ai_generated_grounded` (migration 0021) is a question an AI model wrote from one textbook page, checked by software and an independent AI review against the cited page text (`services.ingestion.practice_pilot`); it is served with `provenance_status = 'ai_generated'`, self-authored ones with `'mock'`. Each question cites one `source_blocks` row of its own revision and chapter (composite foreign key).
- `practice_questions.review_status IN ('draft','developer_checked','machine_checked','teacher_reviewed','rejected')`. Learners see only `developer_checked`, `machine_checked` and `teacher_reviewed` (`practice.LEARNER_READY`). `machine_checked` means checked by software and an AI review, not by a person.
- `practice_attempts`: `state IN ('in_progress','submitted')`, and `submitted` exactly when `result`, `submitted_at`, `submit_key` and `correct_count` are all set (graded once, never half-graded). `(owner_uid, idempotency_key)` unique.
- `practice_answers` primary key `(attempt_id, question_id)`: one saved answer per question per attempt.
- `learning_events` primary key `(owner_uid, event_id)`: a retried event is stored once. Its chapter must exist in its revision (composite foreign key).
- Source blocks cited by a practice question cannot be deleted (foreign key).
- `source_revisions.technical_status IN ('discovered','downloaded','extracted','needs_review','technically_validated')`. Technical quality and legal rights are separate: rights are rows in `source_grants`, never columns of the revision.
- `source_grants`: one row permits one use (`local_processing`, `third_party_ai`, `student_display`, `redistribution`) of one exact file (`book_id` plus `source_sha256`), from a named rights holder, on written evidence, from `effective_from` until `expires_at` (if any). Each row carries its terms: the audience (`project_team` ⊂ `pilot_testers` ⊂ `all_learners`), the excerpt limit, whether whole pages may be shown, required attribution, the third-party processors (required for `third_party_ai`), and whether the full PDF may be downloaded. Absent, future, expired, revoked or overlapping grants all mean deny, and a new edition (another SHA-256) has none. Rows are never updated except to add their revocation, and never deleted except by a deletion request (database trigger).
- `source_reviews` is append-only (database trigger): a page decision (`page_accept`, `page_correct` with its correction, `page_exclude`) names its page, the reviewer's role and the hash of the text the reviewer saw; an `authorize` row records each technical-status or publication change with its evidence and names no page.
- `review_assignments`: one reviewer per role (`first`, `second`, `adjudicator`) per page, and one role per reviewer per page, so the people on a page are always different.
