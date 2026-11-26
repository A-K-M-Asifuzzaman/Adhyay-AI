# State management plan (Riverpod 3)

**One rule:** all app state lives in Riverpod providers. Widgets hold only ephemeral UI state, such as a text controller or a "busy" flag on a button. Screens read state with `ref.watch` and act through notifiers. No other state library is used.

## Layers

```
Screens (ConsumerWidget)           watch providers, call notifier methods
  │
Controllers (Notifier)             teacherProvider, attemptProvider(id), offlineDownloadsProvider,
  │                                catalogueSelectionProvider, settingsProvider
Data providers (FutureProvider)    activeBook, chapters/sections/page (by revision),
  │                                bookOutline, practiceSet(id), practiceResult(id),
  │                                practiceHistory, progress, offlineEntries, photoQuestions
Repositories (Provider)            contentRepository, tutorRepository, practiceRepository,
  │                                offlineLibrary, photoStore
Infrastructure (Provider)          apiClient (Dio + AuthInterceptor), authGateway,
                                   sharedPreferences, pdfPageRenderer, offline/photo storage
Cross-feature state (core)         askAboutProvider, citedSourcesProvider, readerPositionProvider,
                                   readingRecorderProvider (+ readingSyncProvider)
```

## Ownership: the rule that prevents leaks between learners

`sessionOwnerProvider` is the signed-in UID: `demo` for the bundled demonstration, and null when nobody is signed in.

- Every provider that holds learner state **watches** it, directly or through `apiClientProvider`.
- When the account changes, all of them rebuild empty:
  - the API client is closed, which aborts its requests;
  - drafts, answers and sessions are dropped;
  - the offline and photo stores are re-rooted to the new learner's folder.
- Saved state uses keys under `private.<uid>.`. Sign-out (`signOutAndForget`) deletes those keys and the learner's download and photo folders.

## Patterns

| Situation | Pattern | Example |
|---|---|---|
| Server data | `FutureProvider` (`autoDispose` when per-screen) plus `AsyncValueView` for loading/error/data; "Try again" invalidates the whole chain | `bookOutlineProvider`, `retryCatalogue` |
| Immutable content | Provider family keyed by `(id, revisionId)`, so a new revision is a new key, never stale | `chaptersProvider(Pinned)` |
| A user action with network side effects | `Notifier` holding the action state and a key fixed for the logical action, so a retry is idempotent | `AttemptController` (`_submitKey`), `TeacherController` (`TutorAttempt.turnKey`) |
| Per-object state | `NotifierProvider.family` | `attemptProvider(attemptId)` |
| Rebuild only when a resource changes | Watch `provider.future`, not the value | `contentRepositoryProvider` watches `offlineEntriesProvider.future` |
| Device capability present or not | Provider overridden in `main`, null in tests and builds without it | `offlineStorageProvider`, `photoStorageProvider` |
| Test seams | `overrideWithValue` / `overrideWith` | HTTP adapter, auth gateway, PDF renderer, photo source |

## Talking across features without importing them

Features never import each other (`test/architecture/layering_test.dart`). When one feature needs to tell another something, it goes through a `core` provider:

- Home and the reader set `askAboutProvider` when the learner taps "ask"; the teacher starts from it and follows changes.
- The teacher publishes its current answer's citations to `citedSourcesProvider`; the source page reads them. It publishes only on real turn changes, never during a build.
- The reader records reading through `readingRecorderProvider` (an offline-safe queue). Each delivery bumps `readingSyncProvider`, which the progress screen watches.

## What is persisted where

| State | Persistence |
|---|---|
| Theme, language | `shared_preferences` (device-wide, not learner data) |
| Class choice, reading position, undelivered reading events | `shared_preferences` under `private.<uid>.` |
| Downloads, photos | Files in application-support storage, per learner |
| Everything else | Memory, or the server |

## Testing the plan

Widget tests run the real provider graph with overridden infrastructure. Unit tests use `ProviderContainer`, for example the per-learner folder tests in `offline_reading_test.dart` and `photo_question_test.dart`. Account-switch tests assert that a second learner sees none of the first learner's state (`backend_mode_test.dart`, `practice_test.dart`).
