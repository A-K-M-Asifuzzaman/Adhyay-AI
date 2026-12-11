# Live end-to-end test plan: real Flutter client ↔ real FastAPI backend (I-01A)

Repeatable on the iOS Simulator and an Android emulator.

- **Setup:** the integrated build (owner-approved procedure, [INTEGRATION-READINESS.md](INTEGRATION-READINESS.md) §6) against the library API from `scripts/ops/start_integration_stack.sh` (:8301, Auth Emulator :9099).
- **Build:**
  ```sh
  flutter run --dart-define=ADHYAY_DATA_SOURCE=api --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8301 \
    --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 --dart-define=ADHYAY_EDITION_ID=nctb-2026
  ```
  On Android, also: `adb reverse tcp:8301 tcp:8301 && adb reverse tcp:9099 tcp:9099`.

**Status key:**
- **Verified-API:** verified in I-01A against the real backend over HTTP (`scripts/eval/i01a_live_api.py`, 38/38).
- **Verified-Flutter-live:** the app's own client over real HTTP (`test/live`, 4/4).
- **UI-pending:** needs the integrated build and a person or driver to tap through.
- **Fixture:** covered only by Flutter widget/golden tests with fakes.

## Authentication

| Step | Expected | Status |
|---|---|---|
| Sign up and sign in (Auth Emulator) | Home shows the learner; token accepted | Verified-API (emulator tokens); UI-pending |
| Session restoration after app restart | Still signed in; last screen restored | UI-pending |
| Sign out | Back to sign-in; API calls refused (401) | UI-pending |
| Account switching | Second account sees none of the first's library or conversations | Verified-API (isolation, 404 everywhere); UI-pending |
| Disabled account | Refused | Verified-Flutter-live |

## Textbook learning

| Step | Expected | Status |
|---|---|---|
| Choose class and subject | Official NCTB list for that class | Verified-API (162 PDF books, 160 add-to-library, 2 official link) |
| Add a permitted textbook | Device downloads the official PDF from NCTB, hashes it; server matches SHA-256 → "available" | Verified-API (server side, hash supplied); device download UI-pending |
| Wrong file | Refused | Verified-API |
| Open a chapter, read a page | Chapters and pages of that book only | Verified-API (page opens); UI-pending |
| Ask the AI Teacher about the page | Answer with citations to that book | Verified-API |
| Follow a citation, return to the reader | Source page with the quote; back keeps position | Verified-API (quote is on the page); UI-pending |
| Revoked book | Refused everywhere | Verified-Flutter-live |

## Advanced AI Teacher

| Step | Expected | Status |
|---|---|---|
| Mode selector shows only advertised modes | 8 available; legacy ids hidden | Verified-API (capabilities); UI-pending (selector binding) |
| English, Bangla, Banglish questions | Answers from the right pages | Verified-API |
| Multi-part question | Both parts cited | Verified-API |
| Follow-up ("explain that more simply") | Same page, Explain Simply | Verified-API |
| Guide Me: hints, another hint, show answer | Answer withheld until asked | Verified-API |
| Test Me: question, reply, grading | Correct and wrong replies graded | Verified-API (Bangla) |
| Correct My Understanding | "The book disagrees" for a false statement | Verified-API (Bangla) |
| Step-by-Step maths | Engine steps and answer | Verified-API |
| Stop a running request | Server cancels; nothing saved; can ask again | Verified-API (server cancel); Verified-Flutter-live (client Stop); UI-pending (server cancel call from the app) |
| Restore an earlier conversation | Questions, modes and answers come back | Verified-API; UI-pending (history screen not built) |
| Rename, delete a conversation | Title changes; deleted one is gone | Verified-API; UI-pending |
| Answer feedback | One rating per answer, editable | Verified-API; UI-pending (feedback control not built) |

## Existing learning tools (demonstration question bank, not NCTB)

| Tool | Status |
|---|---|
| Snap & Solve (local OCR), maths solver | Fixture (UI tests); the maths engine is Verified-API |
| Chapter practice, timed exam, grading, results | Fixture (U-02D tests); backend tests pass. **NCTB books have no practice questions.** |
| Study planner, flashcards, notes and highlights, learning analytics | Fixture (U-02D tests); backend tests pass |

## Pass criteria for the UI run

Every **UI-pending** row passes on the iOS Simulator and an Android emulator with real backend responses. Screenshots are kept for each step, and the run is reported separately from fixture tests.
