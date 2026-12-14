# Workstream G: offline learning

Branch `flagship/g-offline`, worktree `Adhyay-AI-fl-g-offline`. Mobile only; no backend change.

## Status

| Goal | State |
|---|---|
| 1. Catalogue unbounded loading | Root-caused and fixed (below). Bounded error with Try again; reloads by itself on reconnection. |
| 2. Saved catalogue offline | Last successful listing per learner, class and medium; shown offline with a "Saved list from <date time>" badge; Add disabled with "Adding a book needs a connection." |
| 3. Network status + banner | `core/network/network_status.dart` (no new dependency), `core/network/offline_banner.dart` (AuroraBadge, warning tone, live region). |
| 4. Offline reading + progress queue | Existing `OfflineAwareRepository` and `ReadingRecorder` already do this; G adds the flush and access re-check on reconnection. |
| 5. Per-learner isolation, withdrawal | Saved listing lives under `private.<uid>.` (deleted by `signOutAndForget`). Downloads were already per-learner folders with a rights ledger. |
| AI Teacher offline | Already shows "You seem to be offline" (teacher_screen, owned by A); covered by existing tests. No offline AI claimed. |

## Root cause (goal 1)

The catalogue request is the ordinary API client (connect 8 s, receive 15 s), not the
5-minute NCTB download path. The spinner came from Riverpod's automatic retry: `main.dart`
installs `providerRetry`, which keeps `ProviderContainer.defaultRetry` for retryable errors
(network, timeout). That is up to 10 retries with backoff 0.2, 0.4, 0.8, 1.6, 3.2, then 6.4 s
(38.2 s of waiting alone, plus up to 8 s connect time per attempt when connections hang
rather than being refused). While a provider retries, Riverpod reports it as
`AsyncLoading`, and `AsyncValueView` shows the spinner, so the error state with Try again
never appeared within the check's window.

Fix (G-owned files only): `officialBooksProvider` has `retry: (_, _) => null` and an
end-to-end deadline of 15 s (`officialBooksDeadline`). An unreachable server gives the saved
listing at once or the error with Try again; the provider listens to `networkStatusProvider`
and invalidates itself when the server answers again.

**Same defect elsewhere (owner decision):** every other retryable provider (Home, library,
reader records) still spins for 38 s+ when the server is gone. A global fix is a one-line
change in `core/api/api_client.dart` `providerRetry`: return null when
`error is ApiException && error.serverUnreachable`, and rely on the network status to
refresh on reconnection (it already bumps `catalogueEpochProvider` via `refreshAccessWith`).
Not done here because it changes every screen's behaviour; the coordinator should decide.

## Network status design

No connectivity plugin is in `pubspec.lock`, and the question that matters is whether the
Adhyay server answers. `NetworkObserver` (a Dio interceptor added in `apiClientProvider`,
before `AuthInterceptor`) reports every outcome: any HTTP response means reachable, a request
with no response (`ApiException.serverUnreachable`) means unreachable. While unreachable,
`/health` is asked every 5 s (`networkProbeIntervalProvider`). On the first answer:

1. `readingRecorderProvider.flush()` sends queued reading events (server dedups by
   `(owner_uid, event_id)`; the client keeps each event's id and serializes flushes).
2. `refreshAccessWith(ref.read)` (same as on app resume): bumps the catalogue epoch,
   re-reads the active book, and reconciles downloads with the server, which deletes any
   copy the learner may no longer keep.
3. `officialBooksProvider` reloads itself.

Known ceiling: on a flaky network each offline-to-online flip triggers one access refresh
(at most one per probe interval). Demo mode makes no API calls and is always "online".

## Isolation and retention

- Saved listing key: `private.<uid>.official_books.<grade>.<medium>`, JSON
  `{saved_at, items}` of catalogue metadata only (titles, ids, availability, NCTB URLs). Never
  read for another account (key includes the uid); deleted by the existing sign-out sweep.
- A saved listing can show a stale "In your library" state; it is labelled as saved with its
  time, and reading is governed by the offline library, not by this listing.
- Downloads (existing): per-learner folder keyed by a hash of the uid, other accounts' folders
  deleted on start; withdrawn revisions never read again; a device that never reconnects keeps
  its copy (existing documented policy: it cannot be recalled). Reconnection now triggers the
  reconcile promptly instead of waiting for resume or the 120 s freshness timer.
- Reading events queued offline are under `private.<uid>.events`; signing out deletes unsent
  events (existing policy: privacy over sync).

## Hooks for other workstreams (not edited by G)

- **App shell (A / coordinator):** drop `const OfflineBanner()` at the top of the shell body
  (it renders nothing while online; it has no side margins of its own).
- **Global retry (coordinator):** see "Same defect elsewhere" above.

## Tests

`apps/mobile/test/core/offline_network_test.dart` (fake HTTP adapter that can refuse every
connection, real providers and Dio client):

- offline with nothing saved: an error with Try again at once, no retry loop
- Try again after reconnecting loads the catalogue
- reconnecting reloads the catalogue by itself
- offline, the saved listing is shown, labelled with its time, adding disabled
- reading recorded offline is sent once on reconnection, with no duplicates
- the saved listing is per learner: never read for another account

Results (d33aa28): these 6 pass (6/6); with the related existing files (official_books, reading_recorder, provider_retry, api_client, offline_reading, backend_mode, aurora_v3_u02c_library_reader) 81/81 pass. `flutter analyze lib test/core/offline_network_test.dart`: no issues. Removing `retry: (_, _) => null` makes the first test fail (checked).

## Manual disconnection test (coordinator, emulator)

Preconditions: debug or academic-demo APK built from the integration branch with this
branch merged; API running; `adb reverse tcp:8000 tcp:8000` (or the port the build uses)
active; learner signed in, class and medium chosen, at least one book downloaded for
offline reading (Library, book, "Download for offline reading") and one chapter opened online.

1. Open Library > official catalogue. Expect the list. (This saves it.)
2. Remove the tunnel: `adb reverse --remove tcp:8000`.
3. Pull to the catalogue again (back, then reopen the official catalogue). Expect within
   about 1 s (connection refused) and at most 15 s: the list with a "Saved list from <date
   time>" badge, the banner "You're offline. Downloaded books still open; ...", and on
   "Ready to add" books a disabled Add with "Adding a book needs a connection." No spinner
   longer than 15 s.
4. Isolation (separate pass, can run last): with the tunnel restored, sign out and sign in
   as a second learner who never opened the catalogue; choose the same class and medium;
   remove the tunnel; open the catalogue. Expect the error with Try again, never the first
   learner's saved list. (Sign-out deletes the first learner's saved list and downloads, so
   do this after steps 5-8.)
5. Open the downloaded book in the reader. Expect it to open with the offline notice
   ("You're offline. Showing the copy you downloaded on <date>..."). Open a chapter, mark it
   complete. Expect it to be accepted locally (not an error).
6. Open the AI Teacher and ask anything. Expect "You seem to be offline" and the question
   kept; no answer generated.
7. Restore the tunnel: `adb reverse tcp:8000 tcp:8000`. Without touching the app, wait up
   to 10 s. Expect the banner to disappear and the catalogue (if open) to reload without the
   "Saved list" badge; Add enabled again.
8. Check the server stored the offline reading once:
   `psql ... -d adhyay_flagship -c "select kind, chapter_id, count(*) from learning_events where owner_uid='<uid>' group by 1,2 order by 1,2;"`
   Expect one `chapter_completed` row for the chapter from step 5 (and at most one
   `chapter_opened` per chapter per app session).
9. Optional, withdrawal: while online, revoke the learner's hold on the downloaded book
   (remove it from the learner's library server-side), disconnect, reconnect. Expect the
   downloaded copy to disappear from the library within 10 s of reconnecting.
10. In the Teacher, Try again after step 7. Expect a normal answer.

Record pass/fail per step with times; do not record textbook text.

## ShikkhaAI

| File | Class | Reason |
|---|---|---|
| `frontend/public/sw.js` | REFERENCE_ONLY | Web service worker, network-first with cache fallback; same principle, not portable to Flutter. |
| `frontend/app/library/page.tsx` (offline branch) | ADHYAY_ALREADY_BETTER | Silently keeps whatever was shown; Adhyay labels the saved list with its time and disables actions. |
| `backend/app/services/cache.py` | DO_NOT_USE | Server-side answer cache / rate limiter; unrelated to client offline learning. |

## How to resume

`cd apps/mobile`; run the targeted tests through `heavy.sh` (see Tests). Files touched:
`lib/core/network/*`, `lib/core/content/official_books.dart`,
`lib/core/content/access_refresh.dart`, `lib/core/api/api_client.dart` (one interceptor),
`lib/features/curriculum/presentation/official_books_screen.dart`, arb block at the end of
`app_en.arb` / `app_bn.arb` (+ generated).
