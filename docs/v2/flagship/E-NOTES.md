# Workstream E: practice generated from the learner's own textbook

Branch `flagship/e-practice`. Status and resume notes at the end.

## Rights status (owner decision 1): NCTB generation is OFF

The owner authorised building and testing local, learner-scoped generation. That is **not** an
NCTB rights grant: `content_policy.py` lists local processing, display, offline text, search and
the AI Teacher (local models) under learner copy; derived assessment questions are not listed,
and everything not listed is denied. `NCTB-PERMISSION-MATRIX.md` lists derived questions as
Pending. No grant row is created.

- Server: `ADHYAY_GENERATED_PRACTICE` (default off). Off: generating from an official book is 404,
  exactly as before E. App: `--dart-define=ADHYAY_GENERATED_PRACTICE=true` (default off). Off:
  official chapters look as before E.
- Basis rule (`practice.generation_basis`): the project's own books (display grant held by the
  self-authored holder) always generate (`provenance.basis = own_work`); an official book only
  with the flag on and the learner holding the exact file (`learner_copy`).
- **Permission required before turning it on:** NCTB's permission to generate assessment items
  locally from the official textbooks, store them per learner, and display them to that learner,
  stating the attribution to show and how long generated items and answers may be kept.
- Still never allowed: sharing generated items with other learners, teachers, SMS/USSD or a
  shared bank, and any hosted-model generation (the D-02 pilot stays disabled).

`local-cloze-v1` manifest (deterministic; not regenerated): over the 160 official revisions
1311 chapters, 9291 rules-accepted items (3526 MCQ, 5765 fill-in), of which 8138 pass the NLI
gate (2884 MCQ, 5254 fill-in; 1040 chapters). The per-class audit scans reproduced 8138
exactly (941 + 1250 + 1397 + 4550). The demonstration chapter yields 0 items (4 sentences, none
definitional); the API test adds a page of self-written definitions to it.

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

## Audit (`E-AUDIT.md`) and human review

Automated checks over the 8138 gate-passing items (counts only): answer term in only one chapter
sentence 2723 (33.5%); generic term (>10% of the chapter's sentences) 350; same term in 3+ items
of one book 144; MCQ distractor sharing a word with the answer 343/2884 (11.9%); **distractor
reused in more than half of its chapter's MCQs 1182/2884 (41.0%)**, because chapters have small
term pools; non-numeric printed page label 105; evidence from whole-page `pdf_fallback` blocks
2054 (25.2%). NLI-rejected share is highest for religious_language (32.7%) and language (20.9%).

271 chapters with no accepted item, by first cause: no definitional sentence 86, front matter 62,
candidates all rejected 61, OCR quality 30, maths/formula-heavy 26, very short 6. Fixable:
no_definitional (more patterns, e.g. "is defined as", further Bangla forms) and
candidates_all_rejected (distractors from neighbouring chapters of the same book) are cheap but
change what learners see, so they wait for the review results. Front matter and very short
chapters should stay empty. OCR needs re-OCR; maths needs a separate generator with symbolic
checks. No fix was implemented.

### Human review sample

Rules and NLI check form, not educational correctness. `E-REVIEW-SAMPLE.csv` (120 items, ids
only; replaces the earlier 40-item form): one or more per class, version and subject family, both
kinds, plus 10 items just accepted and 10 just rejected by the NLI gate. Guide:
`E-REVIEW-GUIDE.md` (correct / ambiguous / OCR error / scientifically wrong / trivial). A reviewer holding the book opens that page, or runs locally (prints textbook text; humans only):
`python -m scripts.practice_coverage --database-url postgresql+psycopg:///adhyay_flagship --show <block_id>`, and fills
`verdict` per the guide. No accuracy figure is claimed until then.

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
