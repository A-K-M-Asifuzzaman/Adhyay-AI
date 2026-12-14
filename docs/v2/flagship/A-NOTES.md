# Workstream A: universal textbook access in the app

Branch `flagship/a-app`, worktree `Adhyay-AI-fl-a-app`. Status: first increment committed
(see the bottom of this file for tests and how to resume).

## Root causes: why only the guided-setup book reached the AI Teacher

Line numbers are from `2aa1e12` (before this branch).

1. **The official catalogue follows the saved selection, with no class or version
   control.** `officialBooksProvider` builds its query from `catalogueSelectionProvider`
   (`apps/mobile/lib/core/content/official_books.dart:57-69`) and returns an empty list when
   nothing is saved. `OfficialBooksScreen` only shows the saved class and version as badges
   (`official_books_screen.dart:51-56,135-149`). The chooser's class and version chips are
   local widget state (`choose_book_screen.dart:34-49,185-219`) that only reach the saved
   selection when a held book is tapped (`:58-81`), so picking Class 8 in the chooser and
   opening "Official catalogue" still listed the guided-setup class (or nothing at all).
2. **The chooser lists only books the learner already holds.** `catalogueBooksProvider` →
   `ApiContentRepository.booksFor` (`content_repository.dart:380-395`) calls
   `/v1/catalog/books`, which the server filters to held books (`services/api/reader.py:270-281`
   via `student_visible`). For any other class the chooser showed "no subjects"
   (`choose_book_screen.dart:401-409`) and had no add action. Editions also list only held
   editions (`reader.py:284-295`), so a learner holding no NCTB book had no edition chip and
   `filter == null` (`choose_book_screen.dart:104-112`): no list at all.
3. **Class 10 never matches.** NCTB Classes 9–10 share books; the server stores them as
   `grade-9` (`reader.py:187,275`; official listing groups `9-10`, `nctb_links.py:41`). The app
   asks `/v1/catalog/books?grade=10` and re-filters `b.grades.contains(grade)`
   (`content_repository.dart:390`), so Class 10 always came back empty and a Class 10 selection
   could never resolve an active book (`_activeBook`, `:439-461`).
4. **Adding a book did not make it reachable.** After "Add", the card's "Open in Adhyay" goes to
   the chooser (`official_books_screen.dart:377`), which reopens on the saved class/version,
   not the added book's; the added book is never selected. `addToLibraryProvider`
   invalidates editions but not `catalogueBooksProvider` (`official_books.dart:113-114`), so an
   already-loaded shelf stayed stale.
5. **The AI Teacher is pinned to the single active book and to one chapter.**
   `TeacherScreen` scopes only `currentOutlineProvider` (`teacher_screen.dart:100`), and
   `_scopeIn` drops any scope whose book is not the active book (`:368-387`); there was no way to
   switch books from the teacher. `TutorScope` required a chapter and always sent
   `chapter_ids` (`core/content/scope.dart:14,34`), and a book without chapters gave no scope at
   all (`teacher_screen.dart:381`), so whole-book questions were impossible.
6. Side issues seen while tracing (not fixed here, other owners):
   - Guided setup kept the old `bookId`/`revisionId` when the class or version changed
     (`features/account/presentation/onboarding_screen.dart:114-129`), so the saved selection
     named a book outside the new class. Fixed in the second round (below).
   - `scopeFor` used the saved class even when the book does not cover it
     (`scope.dart:67`); fixed in this branch (falls back to the book's own class).

## What changed

- `features/curriculum/presentation/choose_book_screen.dart`: the chooser now also shows
  "Add from NCTB 2026" for the chosen class and version, from its own
  `officialBooksForProvider(grade, medium)` (independent of the saved selection). "Add" reuses
  G's `addToLibraryProvider` (download from NCTB + SHA-256 + `POST /v1/library`), refreshes the
  shelves, finds the held revision in any edition (`findHeldBookProvider`) and makes it the
  current book, then returns (to Learn, or to the AI Teacher when opened from there). Class 10
  shows the combined 9–10 books, with a note (see round 2).
  Rights are unchanged: only books the server lists as held can be selected.
- Router/routes: `/teacher/books` opens the same chooser from the AI Teacher ("Change book" in
  the teacher toolbar); choosing pops back to the teacher.
- AI Teacher: "Whole book" in the learning-context list (no `chapter_ids`, contract 4.1),
  chapters as before, page scope from the reader. A book with no chapters gets a whole-book
  scope. Restored conversations with no stored chapters reopen as whole-book.
- Original page view (`SourcePageScreen.page`): "Ask about this page" (book + page, no chapter).
  The reader's per-page "Ask about this page" already existed and is unchanged.
- Answer UI (contract 4.2): verification badges (Source verified / Calculation verified /
  Calculation check failed / Evidence insufficient / Verification unavailable; no
  percentages), a worked-maths card (concept, given, formula, steps, final answer, check), a
  visualization slot, and a `needs_clarification` card whose candidates re-ask about exactly
  that page, with "Choose a page in the book" falling back to Learn (reader page selection).
  Guide Me / Test Me withholding also hides the maths and the visualization.
- l10n: one contiguous block at the end of `app_en.arb` / `app_bn.arb` (22 keys).

## Edits to files owned by other workstreams (coordinator please confirm)

Both are small and additive; I could not ask before editing.
- `core/content/scope.dart` (G): `TutorScope.chapter` is now nullable; `toJson` omits
  `chapter_ids` when it is null; `scopeFor` takes `Chapter?` and only uses the saved class
  when the book covers it. Practice always passes a chapter, so its requests are unchanged.
- `core/content/models.dart` (G): `TutorAnswer.extras` keeps the raw 4.2 objects
  (`verification`, `reference`, `math`, `visualization`) and survives `withCitations`. Typed
  reading lives in `features/tutor/data/answer_extras.dart`.

Not edited (G owns): `official_books.dart` and `official_books_screen.dart`. Suggested for G:
make `officialBooksProvider` a family on (grade, medium) and give the screen the same class and
version chips, invalidate `catalogueBooksProvider` in `addToLibraryProvider`, and select the
added book. Until then the chooser is the path that works for every class.

## Visualization stub (coordinator swap)

`features/tutor/presentation/visualization_view_stub.dart` defines
`VisualizationView({required Map<String, dynamic> payload})` and renders only `alt_text`.
When D's widget is merged: in `features/tutor/presentation/answer_extras_view.dart` replace
`import 'visualization_view_stub.dart';` with
`import '../../visual/visualization_view.dart';` (D's branch has the same constructor,
`VisualizationView({super.key, required Map<String, dynamic> payload})`), and delete the stub.

## Dependency on B

Whole-book and page-only scopes need B's contract 4.1 (`chapter_ids` optional). The schema on
`2aa1e12` requires at least one chapter (`services/api/schemas.py:250`), so against the old API
(:8303) a whole-book question would be rejected as invalid (not tried live). Chapter scope stays
the default and works as before.

## Tests and how to resume

`apps/mobile/test/features/flagship_a_test.dart`: 8/8 pass (incl. the AI Teacher whole-book + clarification flow). Regression (targeted):
i01b_advanced_tutor, aurora_teacher, answer_kind: 58/58; teacher_wide,
catalogue_overlay_lifecycle, aurora_v3_u02c_library_reader, open_session, core/content,
core/backend_contract, reader_journey, core/official_books: 127/127. `flutter analyze lib test`:
no issues. Goldens not run (contract). `aurora_teacher_test.dart:68` now reads `chapter?.id`.
Run through the lock from `apps/mobile`:
`heavy.sh 900 flutter test test/features/flagship_a_test.dart` and
`heavy.sh 600 flutter analyze lib test/features/flagship_a_test.dart`.

## Round 2 (owner's conditional pass)

1. Guided setup: when the class or version changes without a book being chosen, the saved
   selection keeps only class, version, subject and edition; `bookId`/`revisionId` are cleared.
   The catalogue then looks the same subject up in the new class (or asks the learner to
   choose). A selection can no longer name a book outside its class and version.
2. Class 10 stays Class 10. The saved selection, the chooser chips and the official listing all
   use 10. `catalogueGrade` in `core/content/content_repository.dart` (G's file, one helper +
   two call sites in `booksFor`/`subjects`) maps 10 to the shelf the catalogue files the 9–10
   books under. The round-1 chooser-only alias (`shelfGrade`) is gone.
   - Server note: B's 8d36e1d matches Class 10 only in reference resolution
     (`reference.py`). `/v1/catalog/books` (`reader.py:275`) and `validate_scope`
     (`reader.py:89`) still compare `grade-{grade}` with the stored `grade-9`. So the catalogue
     query goes out as 9, and the tutor/practice `Scope.grade` is the book's own class (9;
     `scopeFor` already does this). Sending 10 there would get a 404 until B also applies
     `grade_of` in those two places; then the alias can be deleted.
   - Tests (round 2): `flagship_a_test.dart` now 10 tests (adds "Class 10 reads the combined 9–10
     books and keeps Class 10" and "guided setup drops a book that is not in the new class"; the
     chooser test now expects Class 10 kept). With aurora_v3_u02e_auth_profile,
     catalogue_overlay_lifecycle and core/content: 36/36 pass; `flutter analyze lib` clean.

## Round 3: scanned maths exercises

- `answer.transcription` (provisional / failed) replaces the answer view with a check card: "Read
  from the page image — please check", the read checks, the original page (`/teacher/page/:id`),
  an editable field prefilled with `math_expression` (else `problem_text`), and Confirm (only when
  unedited) / Edit and solve (only when edited). Failed shows "type it" + Solve. Each sends the
  text itself as a follow-up turn (`follow_up_to` = previous turn); B should read it as the
  confirmed problem. Confirmed answers show "Problem confirmed" above the maths card, plus
  "Practise similar" (opens Practice) when `action.intent == "practice"`.
- Class 10 alias kept: after 4ee1f35 `/v1/catalog/books?grade=10` works, but books still report
  `grades: [9]` (`reader.py:187`), so dropping the alias needs the client filter changed too.
- Tests: `flagship_a_transcription_test.dart` 4/4; with `flagship_a_test` and
  `aurora_teacher_test` 21/21; `flutter analyze lib` clean.

## Round 4

- l10n: `chooseAddFromNctb`/`chooseAdding` renamed `officialChooseAddFromNctb`/`officialChooseAdding`
  (source_claims_test allows NCTB only in `official…` strings).
- stop_lifecycle 9 and 10: root cause was `NetworkStatus.reached` (`core/network/network_status.dart`):
  after a lost connection, the next response started `refreshAccessWith(ref.read)` unawaited; it read
  providers after an await, when the status provider was already disposed, and the throw surfaced
  as an uncaught error. The refresh now drops silently once its provider is disposed (other
  errors still surface). Tests unchanged; stop_lifecycle + source_claims + flagship_a: 26/26.
