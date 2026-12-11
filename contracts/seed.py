"""Build synthetic interface examples; these are never curriculum seeds."""

import hashlib
import json

from contracts.build import OPERATIONS, ROOT
from services.api.schemas import ErrorResponse, StreamFixture

OUT = ROOT / "contracts/examples"
RID = "00000000-0000-4000-8000-000000000001"
TEXT = "Synthetic evidence for API tests only. The fixture marker is BLUE. This is not an NCTB passage."
HASH = hashlib.sha256(TEXT.encode()).hexdigest()
SCOPE = {
    "grade": 6,
    "medium": "bangla",
    "track": "general_secondary",
    "edition_id": "mock-edition-2026",
    "book_id": "mock-book",
    "chapter_ids": ["mock-chapter"],
}
QUOTE = "The fixture marker is BLUE."
CITATION = {
    "id": "mock-citation",
    "source_chunk_id": "mock-chunk",
    "source_page_id": "mock-page",
    "book_id": "mock-book",
    "edition_id": "mock-edition-2026",
    "source_sha256": HASH,
    "page_text_sha256": HASH,
    "pdf_page_index": None,
    "printed_page_label": None,
    "span_start": TEXT.index(QUOTE),
    "span_end": TEXT.index(QUOTE) + len(QUOTE),
    "quote": QUOTE,
    "verification_status": "mock",
}
ANSWER = {
    "answer_status": "grounded",
    "text": QUOTE,
    "claims": [{"text": QUOTE, "citation_ids": ["mock-citation"], "support_status": "mock"}],
    "citations": [CITATION],
    "limitations": [
        "Synthetic interface fixture, not an NCTB answer. No factual entailment evaluation has run."
    ],
}


CONVERSATION = {
    "id": "mock-session", "title": "What does evaporation do?", "mode": "explain",
    "book_id": "mock-book", "revision_id": "mock-revision", "chapter_ids": ["mock-chapter"],
    "grade": 6, "medium": "bangla", "created_at": "2026-12-11T10:00:00+00:00",
    "updated_at": "2026-12-11T10:05:00+00:00", "turn_count": 2, "available": True,
}  # fmt: skip


def envelope(data):
    return {"status": "mock", "request_id": RID, "contract_version": "1.0.0-draft.1", "data": data}


def page(*items):
    return {"items": list(items), "next_cursor": None}


def event(sequence, name, data):
    return {
        "status": "mock",
        "request_id": RID,
        "contract_version": "1.0.0-draft.1",
        "sequence": sequence,
        "turn_id": "mock-turn",
        "event": name,
        "data": data,
    }


DATA = {
    "profile": {
        "uid": "mock-student-a",
        "display_name": "Demo student",
        "grade": 6,
        "medium": "bangla",
        "language": "bn",
        "role": "student",
    },
    "capabilities": {
        "catalog": True,
        "tutor": True,
        "assessments": True,
        "analytics": True,
        "image_upload": False,
        "jev_mode": "off",
        "curriculum_status": "mock",
        "tutor_modes": [
            {"id": "explain", "available": True},
            *(
                {"id": m, "available": True}
                for m in (
                    "explain_simply",
                    "deep_dive",
                    "step_by_step",
                    "guide_me",
                    "summarize",
                    "test_me",
                    "correct_understanding",
                )
            ),
            *(
                {"id": m, "available": False}
                for m in (
                    "guided_lesson",
                    "hint",
                    "practice_review",
                    "exam_review",
                    "remediate",
                    "compare_chapters",
                )
            ),
        ],  # fmt: skip
    },
    "availability": {"revision_id": "demo-water-r1", "available": True, "offline_copy": True},
    "editions": page({"id": SCOPE["edition_id"], "year": 2026}),
    "page-search": page(
        {
            "page_id": "mock-page",
            "chapter_id": "mock-chapter",
            "section_id": "mock-section",
            "printed_page_label": "1",
        }
    ),
    "grades": page(*[{"id": f"grade-{n}", "grade": n} for n in range(6, 11)]),
    "subjects": page(
        {
            "id": "mock-subject",
            "title": "Synthetic fixture subject — not NCTB",
            "provenance_status": "mock",
        }
    ),
    "books": page(
        {
            "id": "mock-book",
            "subject_id": "mock-subject",
            "title": "Synthetic contract fixture — not NCTB",
            "edition_id": "mock-edition-2026",
            "edition_year": 2026,
            "grades": [6],
            "medium": "bangla",
            "track": "general_secondary",
            "origin_url": None,
            "source_sha256": HASH,
            "provenance_status": "mock",
            "rights_status": "synthetic",
            "ingestion_status": "mock",
            "pdf_page_count": None,
        }
    ),
    "chapters": page(
        {
            "id": "mock-chapter",
            "book_id": "mock-book",
            "title": "Synthetic chapter",
            "order": 0,
            "mapping_status": "mock",
        }
    ),
    "sections": page(
        {
            "id": "mock-section",
            "chapter_id": "mock-chapter",
            "title": "Fixture evidence",
            "source_page_ids": ["mock-page"],
        }
    ),
    "page": {
        "id": "mock-page",
        "book_id": "mock-book",
        "edition_id": "mock-edition-2026",
        "source_kind": "synthetic_fixture",
        "pdf_page_index": None,
        "printed_page_label": None,
        "original_text": TEXT,
        "text_sha256": HASH,
        "source_sha256": HASH,
        "origin_url": None,
        "provenance_status": "mock",
    },
    "citation": CITATION,
    "session": {"id": "mock-session", "scope": SCOPE, "mode": "explain"},
    "turn": {
        "id": "mock-turn",
        "session_id": "mock-session",
        "state": "completed",
        "events_path": "/v1/tutor/turns/mock-turn/events",
    },
    "assessment": {
        "id": "mock-assessment",
        "scope": SCOPE,
        "questions": [
            {
                "id": "mock-question",
                "concept_id": "mock-concept",
                "prompt": "Which marker appears in the synthetic fixture?",
                "options": [{"id": x.lower(), "text": x} for x in ["BLUE", "RED", "GREEN", "GOLD"]],
                "time_limit_seconds": 60,
                "provenance_status": "mock",
            }
        ],
        "use": "formative",
    },
    "attempt": {"id": "mock-attempt", "assessment_id": "mock-assessment", "state": "in_progress"},
    "result": {
        "attempt_id": "mock-attempt",
        "correct_count": 1,
        "total_count": 1,
        "items": [
            {
                "question_id": "mock-question",
                "selected_option_id": "blue",
                "correct_option_id": "blue",
                "correct": True,
                "rationale": "The synthetic fixture explicitly says BLUE.",
                "citations": [CITATION],
            }
        ],
        "policy_version": "formative-v1",
    },
    "offline-pack": "DERIVED",
    "attempts": page(
        {
            "id": "mock-attempt",
            "assessment_id": "mock-assessment",
            "state": "submitted",
            "scope": SCOPE,
            "chapter_titles": ["Synthetic chapter"],
            "correct_count": 1,
            "total_count": 1,
            "created_at": "2026-01-01T00:00:00+00:00",
            "submitted_at": "2026-01-01T00:01:00+00:00",
        }
    ),
    "learning-event": {
        "id": "mock-event-0001",
        "kind": "chapter_opened",
        "book_id": "mock-book",
        "revision_id": "mock-revision",
        "chapter_id": "mock-chapter",
        "chapter_title": "Synthetic chapter",
        "recorded_at": "2026-01-01T00:00:00+00:00",
    },
    "progress": {
        "continue_reading": None,
        "completed_chapters": [],
        "recent_scores": [],
        "weak_chapters": [],
        "suggestions": [],
        "history": [],
        "policy_version": "latest-attempt-below-60pct-v1",
    },
    "mastery": page(
        {
            "concept_id": "mock-concept",
            "revision_id": "mock-revision",
            "chapter_id": "mock-chapter",
            "estimate": 0.25,
            "observed_answers": 0,
            "correct_answers": 0,
            "label": "insufficient_data",
            "last_practised_at": None,
            "policy_version": "bkt-uncalibrated-v1",
        }
    ),
    "recommendations": page(
        {
            "kind": "practice",
            "reason_code": "insufficient_data",
            "concept_id": "mock-concept",
            "revision_id": "mock-revision",
            "chapter_id": "mock-chapter",
            "estimate": None,
            "evidence": {"answers": 0, "needed": 3},
        }
    ),
    "study-plan": {
        "id": "mock-plan",
        "revision_id": "mock-revision",
        "chapter_ids": ["mock-chapter"],
        "exam_date": "2026-02-01",
        "daily_minutes": 60,
        "weekday_minutes": None,
        "activities": [
            {
                "id": "mock-activity",
                "day": "2026-01-02",
                "kind": "learn",
                "chapter_id": "mock-chapter",
                "concept_id": "mock-concept",
                "minutes": 15,
                "status": "planned",
                "reason_code": "not_read_yet",
            }
        ],
        "unscheduled_minutes": 0,
        "generated_at": "2026-01-01T00:00:00+00:00",
        "policy_version": "greedy-constrained-v1",
    },
    "upload": {
        "upload_id": "mock-upload",
        "upload_url": "https://example.invalid/mock-upload-disabled",
        "method": "PUT",
        "required_headers": {"Content-Type": "image/png"},
        "expires_in_seconds": 60,
        "max_size_bytes": 5242880,
    },
    "feedback": {
        "id": "mock-feedback",
        "accepted": True,
        "turn_id": "mock-turn",
        "rating": "helpful",
        "comment": None,
        "updated_at": "2026-12-11T10:00:00+00:00",
    },  # fmt: skip
    "conversations": page(CONVERSATION),
    "conversation": CONVERSATION | {"scope": SCOPE},
    "conversation-turns": page(
        {
            "id": "mock-turn",
            "question": "What does evaporation do?",
            "language": "en",
            "mode": "explain",
            "follow_up_to": None,
            "created_at": "2026-12-11T10:00:00+00:00",
            "answer": ANSWER,
            "feedback": None,
        }
    ),  # fmt: skip
    "turn-cancellation": {"state": "cancelled"},
}
# One complete synthetic revision, assembled from the single-record examples above.
NOTE = {
    "id": "mock-note-0001",
    "revision_id": "mock-revision",
    "chapter_id": "mock-chapter",
    "chapter_title": "Synthetic chapter",
    "page_id": "mock-page",
    "printed_page_label": None,
    "quote": QUOTE,
    "body": "Remember the marker.",
    "created_at": "2026-01-01T00:00:00+00:00",
    "updated_at": "2026-01-01T00:00:00+00:00",
}
CARD = {
    "id": "mock-card-0001",
    "deck_id": "mock-deck-0001",
    "front": "What is the fixture marker?",
    "back": "BLUE",
    "concept_id": "mock-concept",
    "page_id": "mock-page",
    "source": "learner",
    "state": "new",
    "due": "2026-01-01T00:00:00+00:00",
    "stability": None,
    "difficulty": None,
    "reps": 0,
    "lapses": 0,
    "weak_concept": False,
}
DECK = {
    "id": "mock-deck-0001",
    "title": "Synthetic deck",
    "revision_id": "mock-revision",
    "chapter_id": "mock-chapter",
    "card_count": 1,
    "due_count": 1,
}
DATA["note"] = NOTE
DATA["notes"] = page(NOTE)
DATA["deleted"] = {"id": "mock-note-0001", "deleted": True}
DATA["deck"] = DECK
DATA["decks"] = page(DECK)
DATA["card"] = CARD
DATA["review-queue"] = {
    "cards": [CARD],
    "due_count": 1,
    "new_count": 1,
    "reviewed_today": 0,
    "policy_version": "fsrs-4.5-default",
}
DATA["mistake-cards"] = {"deck_id": "mistakes-mock", "created": 1, "existing": 0}
DATA["analytics"] = {
    "practice_minutes": 0,
    "review_minutes": 0,
    "chapters_completed": 0,
    "answered": 0,
    "correct": 0,
    "by_kind": {},
    "attempts": [],
    "mastery": [],
    "weekly": [{"week_start": "2026-01-05", "answered": 0, "correct": 0}],
    "next_activity": None,
    "reading_time_measured": False,
}
DATA["connect-status"] = {
    "receiving_configured": False,
    "sending_enabled": False,
    "short_code": None,
    "keyword": None,
    "ussd_code": None,
    "last_provider_acceptance": None,
    "last_inbound_message": None,
    "commands": ["HELP", "QUIZ", "STOP"],
    "phones": [],
}
DATA["connect-link-code"] = {
    "code": "123456",
    "expires_in_seconds": 600,
    "sms_text": "LINK 123456",
    "short_code": None,
}
DATA["connect-history"] = page(
    {
        "channel": "sms",
        "direction": "in",
        "command": "QUIZ",
        "outcome": "processed",
        "delivery_status": None,
        "at": "2026-01-01T00:00:00+00:00",
    }
)
DATA["official-books"] = page(
    {
        "academic_year": 2026,
        "grade": "6",
        "version": "bangla",
        "title": "Synthetic official title",
        "serial": "1",
        "subject_family": "language",
        "official_page": "https://nctb.gov.bd/pages/static-pages/example",
        "availability": "add_to_library",
        "book_id": "nctb-2026-ExampleToken1",
        "pdf_url": "https://drive.egovcloud.gov.bd/index.php/s/ExampleToken1/download",
        "source_sha256": "0" * 64,
    }
)
DATA["library-add"] = {
    "book_id": "nctb-2026-ExampleToken1",
    "revision_id": "nctb-2026-ExampleToken1-000000000000",
    "source_sha256": "0" * 64,
    "in_library": True,
}
DATA["library-remove"] = {"book_id": "nctb-2026-ExampleToken1", "in_library": False}
DATA["photo-vision"] = {
    "text": "2x + 3 = 11",
    "lines": ["2x + 3 = 11"],
    "languages": "bn+en",
    "mean_confidence": None,
    "engine": "openai_vision",
    "low_confidence": False,
}
DATA["math-solution"] = {
    "kind": "linear_equation",
    "problem": "2x + 3 = 11",
    "steps": [
        "Bring every term to one side: 2x - 8 = 0",
        "2x = 8 (move the constant to the right)",
        "Divide both sides by 2: x = 4",
        "Check: both sides are equal",
    ],
    "answer": "x = 4",
}
DATA["photo-text"] = {
    "text": "2x + 3 = 11",
    "lines": ["2x + 3 = 11"],
    "languages": "bn+en",
    "mean_confidence": 91.0,
}
DATA["offline-pack"] = {
    "book": DATA["books"]["items"][0],
    "chapters": DATA["chapters"]["items"],
    "sections": {DATA["chapters"]["items"][0]["id"]: DATA["sections"]["items"]},
    "pages": {DATA["page"]["id"]: DATA["page"]},
    "citations": {CITATION["id"]: CITATION},
}
REQUESTS = {
    "updateProfile": {"language": "bn", "grade": 6},
    "addToLibrary": {"book_id": "nctb-2026-ExampleToken1", "source_sha256": "0" * 64},
    "createSession": {"scope": SCOPE, "mode": "explain"},
    "createTurn": {
        "question": "এই কৃত্রিম উদাহরণের মার্কারটি কী?",
        "language": "bn",
        "allow_broader_scope": False,
    },
    "createAssessment": {"scope": SCOPE, "item_count": 1, "difficulty": "easy"},
    "createAttempt": {"assessment_id": "mock-assessment"},
    "submitAttempt": {"answers": [{"question_id": "mock-question", "option_id": "blue"}]},
    "recordLearningEvent": {
        "id": "mock-event-0001",
        "kind": "chapter_opened",
        "book_id": "mock-book",
        "revision_id": "mock-revision",
        "chapter_id": "mock-chapter",
    },
    "requestUpload": {
        "content_type": "image/png",
        "size_bytes": 100,
        "purpose": "question_image",
        "consent": True,
    },
    "createFeedback": {"turn_id": "mock-turn", "rating": "too_difficult", "comment": "Too long."},
    "renameSession": {"title": "Evaporation revision"},
    "cancelTurn": {"idempotency_key": "turn-key-0001"},
    "solveMath": {"problem": "2x + 3 = 11", "language": "en"},
    "updateConnectPreferences": {"daily_quiz": True},
    "createStudyPlan": {
        "revision_id": "mock-revision",
        "chapter_ids": ["mock-chapter"],
        "exam_date": "2026-02-01",
        "daily_minutes": 60,
    },
    "updateStudyActivity": {"status": "done"},
    "createNote": {
        "id": "mock-note-0001",
        "revision_id": "mock-revision",
        "chapter_id": "mock-chapter",
        "page_id": "mock-page",
        "quote": QUOTE,
        "body": "Remember the marker.",
    },
    "updateNote": {"body": "Remember the marker is BLUE."},
    "createDeck": {"id": "mock-deck-0001", "title": "Synthetic deck"},
    "createCard": {
        "id": "mock-card-0001",
        "deck_id": "mock-deck-0001",
        "front": "What is the fixture marker?",
        "back": "BLUE",
    },
    "updateCard": {"back": "BLUE (synthetic)"},
    "reviewCard": {"rating": 3, "duration_ms": 4000},
    "cardsFromMistakes": {"revision_id": "mock-revision"},
    "readPhotoVision": {
        "image_base64": "iVBORw0KGgo=",
        "content_type": "image/png",
        "consent_external_processing": True,
    },
    "readPhotoText": {
        "image_base64": "iVBORw0KGgo=",
        "content_type": "image/png",
        "languages": "bn+en",
        "consent": True,
    },
}


def write(name, value):
    (OUT / f"{name}.json").write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")


def build():
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "synthetic-source.txt").write_text(TEXT)
    index = []
    for op in OPERATIONS:
        if op.body:
            op.body.model_validate(REQUESTS[op.name])
            write(f"request-{op.name}", REQUESTS[op.name])
        if op.name == "readTurnEvents":
            continue
        data = op.response.model_validate(envelope(DATA[op.fixture]))
        write(op.fixture, data.model_dump(mode="json"))
        index.append({"fixture": f"{op.fixture}.json", "operation": op.name, "status": "mock"})
    sequences = {
        "grounded": [
            event(1, "start", {"turn_id": "mock-turn"}),
            event(2, "status", {"stage": "retrieving"}),
            event(3, "citation", CITATION),
            event(4, "delta", {"text": QUOTE}),
            event(5, "quiz_prompt", {"assessment_id": "mock-assessment"}),
            event(6, "complete", ANSWER),
        ],
        "abstain": [
            event(1, "start", {"turn_id": "mock-turn"}),
            event(
                2,
                "complete",
                {
                    "answer_status": "not_found",
                    "text": "যাচাই করা পাঠ্যসূত্র পাওয়া যায়নি।",
                    "claims": [],
                    "citations": [],
                    "limitations": ["No verified NCTB corpus is installed."],
                },
            ),
        ],
        "error": [
            event(1, "start", {"turn_id": "mock-turn"}),
            event(
                2,
                "error",
                {
                    "code": "dependency_unavailable",
                    "message": "Synthetic provider failure.",
                    "retryable": True,
                },
            ),
        ],
    }
    for scenario, events in sequences.items():
        value = StreamFixture(status="mock", scenario=scenario, events=events)
        write(f"stream-{scenario}", value.model_dump(mode="json"))
    for code in [
        "unauthenticated",
        "forbidden",
        "not_found",
        "conflict",
        "validation_error",
        "quota_exceeded",
        "capability_disabled",
        "dependency_unavailable",
        "timeout",
        "version_mismatch",
        "internal_error",
    ]:
        error = ErrorResponse(
            status="mock",
            request_id=RID,
            error={
                "code": code,
                "message": f"Synthetic {code} example.",
                "retryable": code in {"quota_exceeded", "dependency_unavailable", "timeout"},
            },
        )
        write(f"error-{code}", error.model_dump(mode="json"))
    write("index", {"status": "mock", "contract_version": "1.0.0-draft.1", "responses": index})


if __name__ == "__main__":
    build()
