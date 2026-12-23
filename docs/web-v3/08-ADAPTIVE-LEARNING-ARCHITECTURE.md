# 08 Adaptive learning architecture

## Position

Adhyay has no learner data yet. Any model that claims to know how much a student has learned is, today, a set of reasonable defaults. The design therefore starts with transparent baselines, labels every estimate as an estimate, collects the right evidence, and upgrades a model only when an offline evaluation on held-out learner data shows it predicts better.

No mastery percentage is shown to a student or a teacher without its evidence count and a plain statement of what it means.

## What exists

`services/api/learning.py`:

- Bayesian Knowledge Tracing per (learner, revision, concept), with fixed parameters: prior knowledge 0.25, learning rate 0.12, guess by item kind (MCQ 0.25, true/false 0.5, numeric 0.05, short answer and fill-in 0.1), slip by difficulty (0.05, 0.10, 0.15).
- Labelled `bkt-uncalibrated-v1`. Fewer than three answers on a concept gives `insufficient_data`, never "weak". Thresholds: secure at 0.85, developing at 0.5.
- Adaptive question selection, recommendations with reasons, a deterministic study planner, analytics, and a flashcard spaced-repetition scheduler.
- Concept IDs come from the self-authored question bank; there is no concept table or prerequisite graph.

This is a sound starting point. Its limits are the lack of reviewed concepts, of calibration data and of an evaluation.

## Target components

```mermaid
flowchart LR
  E["Evidence<br/>graded answers, option chosen,<br/>time, hints, retries"] --> KT["Knowledge tracing<br/>per concept"]
  G["Reviewed concept graph<br/>prerequisites, objectives,<br/>misconceptions"] --> KT
  KT --> REC["Next-step policy<br/>explainable rules"]
  G --> REC
  E --> MIS["Misconception tracker"]
  MIS --> REC
  REC --> PLAN["Study plan and<br/>spaced revision"]
  KT --> T["Teacher views<br/>with evidence counts"]
  MIS --> T
```

### 1. Concept graph (W07)

- Concepts per subject and class, written in Bangla and English, reviewed by a subject teacher before use (`concepts`, `concept_edges`, [05](05-DATA-ARCHITECTURE.md#concepts-objectives-and-misconceptions)).
- Prerequisite edges must form an acyclic graph; checked on write.
- Concepts are linked to source blocks per revision, so a new edition re-links without losing mastery history.
- Every practice item is tagged with one primary concept by a reviewer. Items without a reviewed tag do not update mastery.

**Bootstrapping:** chapter structure and learning objectives give a first draft; a model may propose concept tags and prerequisite edges, but nothing is used until a reviewer approves it.

### 2. Knowledge tracing (W07)

**Baseline A: evidence counts.** For each concept: answers, correct answers, recent correct streak. Shown as "3 of 4 correct in the last two weeks". Always available, always honest.

**Baseline B: BKT with reviewed defaults.** The current model, with parameters per item kind and difficulty, kept labelled as uncalibrated.

**Upgrade candidates**, considered only once data exists:

| Candidate | When it becomes worth testing |
|---|---|
| BKT with parameters fitted per concept (expectation maximisation), with priors to avoid degenerate fits | About 50 learners with at least 5 attempts per concept, for the concepts being fitted [A] |
| Performance Factor Analysis or logistic models with item difficulty | Enough items per concept to estimate difficulty, from a few hundred attempts per item [A] |
| Deep knowledge tracing variants | Only with tens of thousands of attempts and a clear win in the offline evaluation; interpretability is required for teacher views, so any such model must still produce per-concept estimates and reasons |

The data thresholds marked [A] are planning assumptions to be replaced by a power analysis in W07.

**Evaluation of any upgrade:**

- Data: real, consented attempts, split by learner (not by attempt) into training and held-out sets, with time ordering kept.
- Task: predict correctness of the next attempt on a concept.
- Metrics: AUC, Brier score, log loss and calibration (reliability diagram, expected calibration error).
- Baselines to beat: evidence-count model (logistic on counts) and the default BKT.
- Promotion: better Brier score and calibration on held-out learners with confidence intervals that exclude no improvement, no worse calibration for any language or class group with enough data, and teacher review of a sample of the changed recommendations.
- The model version is stored with every estimate (`knowledge_states` gains `model_version`).

### 3. Misconception tracking (W07)

- Wrong options are tagged with reviewed misconceptions ([05](05-DATA-ARCHITECTURE.md#concepts-objectives-and-misconceptions)).
- A misconception is "observed" for a student when they choose tagged options for it at least twice on different items. One wrong answer is not a misconception.
- The AI Teacher's false-premise detection (RAG-17 in [07](07-ADVANCED-RAG-ARCHITECTURE.md)) may record a candidate misconception, which counts only as weak evidence and is never shown to a teacher on its own.

### 4. Next-step recommendations (W07)

Rules first, because they can be explained and checked:

1. A concept with "insufficient data" that the student's plan needs: practise it.
2. A concept below "developing" whose prerequisites are secure: practise it, with a link to its source passage.
3. A concept below "developing" whose prerequisite is weak: go to the prerequisite first.
4. An observed misconception: a targeted explanation and two items that test it.
5. Otherwise: spaced revision of secure concepts that are due.

Every recommendation carries the rule that produced it and the evidence ("you chose 'water vapour turns into ice' twice; this is about condensation"). A student can dismiss a recommendation, and the dismissal is recorded.

A learned recommendation policy is not planned for 3.0. It would need outcome data (did following recommendations improve later performance?) that the product will not have before a pilot runs for some time.

### 5. Spaced repetition and revision (exists; extended in W07)

- Flashcards keep their scheduler. Missed practice items become review items automatically, scheduled the same way.
- The scheduler's version is stored with each review.
- Evaluation: retention measured as correctness on scheduled reviews over time, compared with a fixed-interval baseline once enough data exists.

### 6. Adaptive difficulty (W06, W07)

- Items carry a reviewed difficulty label; after enough attempts, an estimated difficulty from real responses replaces it.
- Practice sets start at the student's estimated level and move one step after two consecutive correct or incorrect answers. Simple, explainable, and easy to evaluate against a fixed-order baseline.

### 7. Study plans (exists; extended in W07)

- The deterministic planner stays: exam date, available minutes per day, chapters in scope, concept priorities from rules 1 to 5.
- Re-planning after missed days is tested for feasibility (no day over the student's stated time).

## What is shown to whom

| Audience | Shown | Never shown |
|---|---|---|
| Student | Evidence counts, estimate band (not yet started, insufficient data, developing, secure), reason, next step | A precise percentage without its basis; comparisons with named classmates |
| Teacher (consented cohort) | Per concept: number of students in each band, with counts; per student, the same as the student sees if consent covers it | Estimates for groups too small to be non-identifying in aggregate views; conversations unless separately consented |
| Administrator | Aggregates for evaluation | Individual learner data outside the break-glass path |

## Research questions for the pilot

These need ethics approval and consent before any data is collected for them:

1. Do the estimates predict later performance better than the evidence counts alone?
2. Do students who follow recommendations improve faster on the targeted concepts than on comparable concepts they did not practise?
3. Which misconceptions are most common per chapter, and do targeted explanations reduce them?

No causal claim about learning gains will be made without a comparison design reviewed by an education researcher.
