# Phase F-05: learner model, adaptive practice, planner and analytics (implementation report)

## Bayesian Knowledge Tracing (`services/api/learning.py`)
- **State per learner × revision × concept** (`knowledge_states`): mastery estimate, answers, correct answers, chapter, last update.
- **Every graded answer is logged** (`knowledge_events`) with question, kind, difficulty, correctness, time, and the estimate before and after.
- **Update:** the standard BKT posterior, then the learning transition.

  | Parameter | Value |
  |---|---|
  | P(L₀) | 0.25 |
  | P(T) | 0.12 |
  | Guess | by kind: MCQ 0.25, true/false 0.5, numeric 0.05, typed 0.1 |
  | Slip | by difficulty: 0.05, 0.10, 0.15 |

- **These parameters are labelled `bkt-uncalibrated-v1`:** interpretable defaults, not fitted. No learner data exists to fit them, and no student histories were fabricated.
- **Labels:**

  | Label | Rule |
  |---|---|
  | `insufficient_data` | fewer than 3 answers (never shown as "weak") |
  | `needs_practice` | below 0.5 |
  | `developing` | below 0.85 |
  | `secure` | otherwise |

- **Isolation:** every query is filtered by owner. Another learner's record answers as missing (404). Tested in API tests and under load.

## Adaptive selection (interface for practice and the planner)
The score is the mastery gap plus bonuses:

| Bonus | Weight |
|---|---|
| Concept never practised (coverage) | +0.3 |
| Last answer to this question was wrong | +0.4 |
| Difficulty matches the estimate (below 0.4 easy, below 0.7 medium, else hard) | +0.2 |
| Concept is a weak prerequisite | +0.25 |

Other rules:
- questions answered in the last 24 hours are held back while others remain;
- at most two questions per concept;
- a stable daily tie-break.

The reasons are returned with each question.

## Recommendations
The planned activity for today, weak concepts, recent mistakes, due flashcards, concepts with too little evidence, the unfinished chapter, or "all secure, take a timed test". Each comes with its evidence counts. The app phrases these in Bangla or English.

## Study planner (deterministic greedy constrained scheduling, `greedy-constrained-v1`)
- **Inputs:** exam date (up to 180 days ahead), daily minutes or minutes per weekday, chapters, chapter completion, mastery estimates.
- **Tasks per concept:**
  - read it if its chapter is unfinished and it has never been practised;
  - practise it 3, 2, 1 or 0 times, depending on the estimate;
  - revise it once in the final quarter.
- **Fixed sessions:** a weekly mock exam, plus one two days before the exam. A mock on a no-study day moves to the nearest earlier day with room.
- **Constraints:**
  - learning comes before practice;
  - practice of the same concept is spaced at least 2 days apart;
  - no day exceeds its minutes;
  - ties follow book order.
- **Work that does not fit** is reported as unscheduled minutes, not crammed in.
- **Learner actions:** done, skip, or move to another day before the exam. Skipping or moving replans from today; done and skipped history is kept. Each learner's plan is stored separately.

## Analytics (`GET /v1/learning/analytics`)
- **Measured activity:**
  - practice minutes (graded attempts, capped at 60 minutes each) and flashcard review minutes;
  - chapters completed;
  - answered and correct, by question kind;
  - last 20 attempts (practice or timed);
  - mastery by concept;
  - 8 weekly points.
- **Next activity:** the first recommendation.
- **Not measured:** reading time is reported as not measured, not estimated. "Not enough answers" is shown separately from low mastery.

## Evidence
- **Tests:** `test_learning.py` (BKT, planner, selection, isolation, notes, flashcards); Flutter `learning_test.dart`.
- **Native journeys:** iOS and Android (`../device/`).
- **Load:** [20 simultaneous learners](v2-load-20-learners.json): 0 unexpected statuses, 20/20 cross-account denials. Below 35 ms p99 for every request except OCR, which is 1.8 s p99 because 2 run at a time.
- These are **algorithm-correctness** results on fixtures. **No claim about learning outcomes:** that needs real learners over time.
