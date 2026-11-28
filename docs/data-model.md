# Data model (ER diagram)

Generated from the SQLAlchemy models that Alembic migrates (`python -m contracts.er_diagram`); `alembic check` confirms the migrated PostgreSQL schema equals those models, and `services/api/tests/test_contract.py` fails if this diagram drifts from them. Migrations: `0001_grades`, `0002_source_lineage`, `0003_practice_progress`.

There is no `users` table: identity is the Firebase UID from a verified ID token, stored as `owner_uid` on every learner-owned row and used in every query that reads one. Learner data on the device (downloaded books, photo questions, the class choice) is not in PostgreSQL; see `ARCHITECTURE.md`.

```mermaid
erDiagram
    grades {
        string id PK
        smallinteger numeric_grade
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
    practice_answers {
        string attempt_id PK,FK
        string question_id PK,FK
        string selected_option_id
        boolean correct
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
        text rationale
        string authorship
    }
    provider_spend {
        date month PK
        numeric usd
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
        string rights_local_processing
        string rights_third_party_ai
        string rights_student_display
        string rights_redistribution
        text rights_evidence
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
    }
    source_chapters ||--o{ learning_events : "chapter_id, revision_id"
    practice_attempts ||--o{ practice_answers : "attempt_id"
    practice_questions ||--o{ practice_answers : "question_id"
    source_revisions ||--o{ practice_assessments : "revision_id"
    practice_assessments ||--o{ practice_attempts : "assessment_id"
    source_blocks ||--o{ practice_questions : "block_id"
    source_chapters ||--o{ practice_questions : "chapter_id, revision_id"
    source_revisions ||--o{ practice_questions : "revision_id"
    source_pages ||--o{ source_blocks : "page_id"
    source_revisions ||--o{ source_chapters : "revision_id"
    source_chapters ||--o{ source_pages : "chapter_id, revision_id"
    source_revisions ||--o{ source_pages : "revision_id"
    source_revisions ||--o{ source_reviews : "revision_id"
    grades ||--o{ source_revisions : "grade_id"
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

- `practice_questions.authorship = 'self_authored_demo'`: no row can claim to be an official NCTB question. Each question cites one `source_blocks` row of its own revision and chapter (composite foreign key).
- `practice_attempts`: `state IN ('in_progress','submitted')`, and `submitted` exactly when `result`, `submitted_at`, `submit_key` and `correct_count` are all set (graded once, never half-graded). `(owner_uid, idempotency_key)` unique.
- `practice_answers` primary key `(attempt_id, question_id)`: one saved answer per question per attempt.
- `learning_events` primary key `(owner_uid, event_id)`: a retried event is stored once. Its chapter must exist in its revision (composite foreign key).
- Source blocks cited by a practice question cannot be deleted (foreign key).
- `source_revisions`: technical quality and legal rights are separate columns. `technical_status IN ('discovered','downloaded','extracted','needs_review','technically_validated')`; each of `rights_local_processing`, `rights_third_party_ai`, `rights_student_display`, `rights_redistribution` is `pending`, `granted` or `denied` (official books start `needs_review` with every right `pending`). Learners see a revision only when it is `approved`, `technically_validated` and display is granted; the PDF and offline pack also need redistribution; an external AI provider needs the third-party AI right.
- `source_reviews` is append-only: a page decision (`page_accept`, `page_correct` with its correction, `page_exclude`) names its page and the hash of the text the reviewer saw; an `authorize` row records each status or rights change with its evidence and names no page.
