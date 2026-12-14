# Workstream E: practice generated from the learner's own textbook

Branch `flagship/e-practice`. Status and resume notes at the end.

## Decision for owner confirmation: the rights boundary

`docs/v2/NCTB-PERMISSION-MATRIX.md` lists "derived questions" as pending. `services/api/content_policy.py`
grants **learner copy**: local processing of a copy the learner holds, shown only to that learner. The coordinator's
interpretation, implemented exactly here and **awaiting the owner's confirmation**:

| Covered by learner copy (implemented) | Not covered (not implemented; needs a recorded grant) |
|---|---|
| Questions generated **on demand**, **locally and deterministically** (no model writes text) from the learner's own copy of the exact file | Any question written by a hosted model (the D-02 pilot stays disabled; its files are not imported or reused) |
| Stored **per learner** (`practice_questions.owner_uid`) and shown **only to that learner** | Sharing generated questions with other learners, teachers, a shared bank, SMS/USSD, or publishing them |
| Labelled in the app: "Generated from your textbook — not official NCTB or teacher-reviewed" (`provenance_status = auto_generated`) | Presenting them as official NCTB or teacher-reviewed material |
| Served only while the learner still holds the book (every route re-checks `practice_shown`) | Generation for a book shown under a recorded grant or for the demonstration book (`learner_copy(r)` must hold) |

Enforcement: `POST /v1/assessments` with `generate` returns 404 unless `rights.learner_copy(r)` (the learner's library
holds that exact file); generated rows carry `review_status = auto_verified`, which is **not** in `LEARNER_READY`, so
the shared bank, the SMS/USSD channel (`applink/channel.py`) and concept maps (`learning.py`) never see them; a DB check
(`ck_practice_questions_owned`) ties `authorship = generated_learner_copy` to a non-null `owner_uid` and `provenance`.

## What was built

- `services/api/practice_generator.py` (`local-cloze-v1`): from a chapter's blocks, picks definitional sentences
  (`… is called X.`, `X is/are/means/refers to a|an|the …`, `…কে X বলে/বলা হয়।`, `X হলো/হল/হচ্ছে …`), blanks the term
  and makes a typed fill-in-the-blank and/or a 4-option MCQ with distractors that the same chapter defines in the same
  pattern (same script, ±1 word, same capitalisation, English article agreement). Rules reject: digits/formula symbols,
  mixed script, OCR garble (combining mark at word start, U+FFFD, odd-symbol ratio, single-letter-token ratio, vowelless
  Latin words, 4× repeated characters), questions/exclamations, <6 or >40 words, stop-word terms, a term occurring twice
  (would leak), duplicate stems/terms, distractors present in the evidence sentence or used by the chapter in the same
  frame (SequenceMatcher ≥ 0.85, the deterministic non-entailment rule), blanks another chapter term also fits
  (ambiguous), fewer than 3 distractors. Deterministic: SHA-256 orderings only.
- Local NLI gate (`nli_check`): when the server has its pinned local mDeBERTa model (`local_entailment_snapshot`),
  an item is kept only if its evidence sentence entails itself and, for an MCQ, entails no distractor-filled sentence.
  Without the model the rules alone decide; provenance records which (`deterministic_rules` vs
  `deterministic_rules+local_nli`). Why: a rules-only audit of 300 accepted MCQs found the evidence sentence entailed a
  distractor-filled sentence in 35/300 and did not entail itself in 25/300.
- Migration **0022**: `practice_questions.owner_uid` (indexed), `provenance` JSON (generator, basis, revision, page,
  printed page, block, citation id, sentence SHA-256, pattern, checks passed), authorship `generated_learner_copy`,
  review status `auto_verified`, check `owned`. Downgrade deletes generated rows and their answers/events.
- API: `POST /v1/assessments` gains `generate: mcq|fill_blank|mixed` (optional, excluded from the fingerprint when
  absent). Count = existing `item_count` (1–20, capped by the verified pool). Difficulty: generated items are not
  calibrated, so `difficulty` must be `any` (422 otherwise); stored difficulty is a by-format heuristic (MCQ easy,
  fill medium) used only by adaptive selection. `mode`/`selection` work unchanged. Questions are stored once per
  learner (deterministic ids `gen-<sha>`), then sampled by the existing engine. Answers, rationale and provenance are
  never in the assessment response; after submission each item shows the rationale (page) and the verified citation
  (existing `grade`). Duplicate submission, idempotency, quotas, ownership 404s: existing engine, unchanged.
- Flutter (`features/practice`, plus `core/progress/practice_repository.dart` for the wire model): on an official book,
  each chapter offers "Generate practice for this chapter" with a format choice (Multiple choice / Fill in the blank /
  Both) and the label; exam and adaptive chips generate too. The attempt and result screens show the label; the result
  offers "Practise similar questions" (a new generated set, same chapter and format). Strings: one contiguous block
  after `practiceAiNotice` in both arb files.
- Coverage: `scripts/practice_coverage.py` (read-only, counts only) → `E-COVERAGE.md`, `E-COVERAGE-chapters.csv`.
  With rules + NLI over all 160 official revisions: 1311 chapters, 1040 with at least one accepted item; accepted
  2884 MCQ and 5254 fill-in-the-blank from 522557 sentences; NLI rejected 854 (unclear) + 299 (entailed distractor).
  Generation per chapter: median 99 ms, max 17610 ms on this machine. The request path generates synchronously, so the
  slowest chapters make the learner's first request for that chapter slow; later requests reuse the stored rows.
  Determinism check: a rules-only run per class (4 batches) gave MCQ 345+501+603+2077 = 3526 and fill-in
  727+944+985+3109 = 5765, the same as the earlier rules-only run over all 160 revisions.

## Human review still needed

Rules and NLI check form, not educational correctness. Before any wider use the team must review a sample:
`E-REVIEW-FORM.csv` lists 40 accepted items (10 per class, deterministic sample, each passed rules + NLI) by ids only
(revision, chapter, page, printed page, block, kind, sentence hash). A reviewer holding the book opens that page, or runs locally (prints textbook text; humans only):
`python -m scripts.practice_coverage --database-url postgresql+psycopg:///adhyay_flagship --show <block_id>`, and fills
answer correct, distractors all wrong, sentence readable, usefulness 1–3. No accuracy figure is claimed until then.

## Known limits

- Fill-in-the-blank grading is exact after normalisation: an inflected Bangla form (e.g. with a case ending) is wrong.
- The frame rule is conservative: contrast pairs ("…পারে…" / "…পারে না…") reject each other.
- NLI on MPS is not bit-exact; an item at the 0.5 boundary could differ between machines.
- The first generating request for a chapter takes up to ~18 s for the largest chapter; later ones reuse stored rows.
  A chapter with no accepted item is regenerated on each request.
- B makes `Scope.chapter_ids` optional; practice still needs explicit chapter ids (unchanged behaviour expected).

## Files outside `practice*` touched (for the coordinator)

`services/api/schemas.py` (B's: one field on `AssessmentCreate`, one literal on `Question.provenance_status`, one
validator line), `contracts/openapi.yaml` (regenerated), `docs/data-model.md` (ER diagram regenerated),
`apps/mobile/lib/core/progress/practice_repository.dart`, arb block, `test_migration_safety.py` (HEAD 0022),
`test_practice_pilot.py` (PROVENANCE map), `test/features/practice_ai_notice_test.dart` (official-book notice).

## ShikkhaAI classification

| File | Class | Reason |
|---|---|---|
| backend/app/rag/agents/exam_agent.py | DO_NOT_USE | Hosted LLM writes questions; answers and explanations rendered with the questions; `confidence=1.0` whenever JSON parses |
| backend/app/services/quiz_service.py | ADHYAY_ALREADY_BETTER | LLM grades open answers; no idempotent submit or key withholding; Adhyay's engine keeps the key server-side, grades once, BKT mastery |
| backend/app/services/planner.py | REFERENCE_ONLY | Weak-first scheduling idea only; Adhyay already has adaptive/weak selection and study plans |
| backend/app/services/spaced_repetition.py | REFERENCE_ONLY | Textbook SM-2; useful for flashcards, outside E's scope; no license file, nothing copied |

## Resume

Coverage in batches (one class per heavy lock): `heavy.sh 600 python -m scripts.practice_coverage --database-url
postgresql+psycopg:///adhyay_flagship --grade grade-6 [--nli] [--sample-csv F --sample 10]`.

Test DB: `adhyay_fl_e_test` (created by E, disposable marker). Backend: `ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_fl_e_test`
with `PGHOST`/`PGPORT` from the contract, run `test_practice_generator.py`, `test_practice_generated_api.py`.
