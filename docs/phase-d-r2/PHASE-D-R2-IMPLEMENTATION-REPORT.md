# Attribution and rights-aware reading: implementation report

Date: 2026-11-29. Scope: attribution in the reader and on every citation screen, and an independent check that the permission rules hold through the reader, citation, offline and download paths. Everything was built and tested on the self-authored demonstration books and labelled test fixtures. No NCTB content was accessed, processed or sent, and no NCTB permission record was created or changed.

## 1. Executive summary

- **Attribution is complete.** The reader, citation plates, the cited page, offline packs and AI Teacher answers all show the rights holder's credit. The wording is exactly as recorded, belongs to the exact revision, and sits with the text it covers. Self-authored books keep their demonstration labels and show no credit.
- **Fail closed, twice over.** The server never shows an external book without valid attribution wording. The app, as defence in depth, also refuses to show external text whose credit did not arrive.
- **Two real rights defects found and fixed:**
  1. **Online reads of downloaded books.** The app read a downloaded book from its local copy even when online, so a revoked or narrowed permission never reached a device that had downloaded it. Citations from earlier answers also opened from that copy. Reads now go to the server first; the copy is used only when the server cannot be reached, and is deleted when the server no longer serves it.
  2. **Cached PDFs.** A PDF kept for rendering pages online stayed on disk after its permission ended. It is now deleted.
- **Offline packs and PDF download are now separate permissions** (migration `0010`). In D-R1 a PDF permission implied offline packs, so the brief's case "download permitted, offline not permitted" could not even be expressed.
- **Tests.** Backend 530 passed (512 before). Flutter 359 passed, 3 opt-in skipped (338 before). No golden image changed.
- **Verdict:** `PHASE_D_R2_READY_FOR_INDEPENDENT_REVIEW`.

## 2. Starting commit and branch

| | |
|---|---|
| Checkout | `Adhyay-AI-publish`, remote `A-K-M-Asifuzzaman/Adhyay-AI` (**PRIVATE**) |
| Start | `feature/phase-d-r1` at `1e5bf61`, clean worktree |
| Baseline measured before changes | backend **512 passed** (exit 0); Flutter **338 passed, 3 skipped** (exit 0) |
| Branch | `feature/phase-d-r2-attribution`, local only; `feature/phase-d-r1` preserved |

Differences from the brief's description:

- there is no `AGENTS.md`; `CONTRIBUTING.md` and `docs/architecture/` were used;
- the response guide is `docs/phase-d/PERMISSION-RESPONSE-GUIDE.md`, without the `NCTB-` prefix.

## 3. Exact files changed

**Backend**

| File | Change |
|---|---|
| `services/api/rights.py` | `valid_attribution`; external books need valid attribution to be visible; `offline_packs` term; `may_offline` and `may_download_pdf` checked separately; `presented()` (attribution and PDF link applied after verification); `apply_display_terms(..., pdf=)` |
| `services/api/migrations/versions/0010_offline_packs.py` | new `offline_packs` column; existing redistribution grants keep their meaning |
| `services/api/reader.py` | page `pdf_asset_path` only when the PDF is permitted; sections carry `source_kind`; citation and pack citations via `presented()`; `rights_status` reflects whether a full offline copy is possible |
| `services/api/schemas.py` | `source_kind` on `Section` and `Citation` (optional, additive) |
| `services/api/grounding.py` | `make_citation` sets `source_kind` (stable, so stored citations still verify) |
| `services/api/tutor.py` | replays apply the current PDF term |
| `services/ingestion/review.py` | `--offline-packs`; an official book's display grant requires attribution |
| `contracts/openapi.yaml`, `docs/data-model.md` | regenerated |
| `contracts/http/examples/{citation,events-grounded,page-0,page-1,sections}.json` | the fields the server sends (`attribution`, `source_kind`) |

**App**

| File | Change |
|---|---|
| `lib/core/content/models.dart` | `attribution` and `sourceKind` on `Section`, `SourcePage` and `Citation` |
| `lib/core/content/source_credit.dart` (new) | `Credit` states, `creditFor`, `validAttribution`, `pdfPermitted` |
| `lib/shared/widgets/source_credit.dart` (new) | `SourceCredit` colophon line; `SourceUnavailable` state |
| `lib/features/reader/presentation/reader_screen.dart` | credit under each section title; fail-closed state |
| `lib/features/reader/presentation/source_page_screen.dart` | the page's own credit under its header; fail-closed state; no page image when the PDF is not permitted |
| `lib/features/reader/presentation/pdf_page_image.dart` | "not part of this book's permission" instead of a broken image |
| `lib/features/tutor/presentation/teacher_screen.dart` | credit on each source plate; an answer built on uncredited external text is withheld whole |
| `lib/core/content/offline_library.dart` | `OfflineAwareRepository`: catalogue first, copy only when unreachable, withdrawn copies deleted |
| `lib/core/content/content_repository.dart` | refusals and PDF-less external pages evict the cached PDF; withdrawal callback |
| `lib/core/content/pdf_page_renderer.dart` | `PdfCache.evict` |
| `lib/l10n/app_{en,bn}.arb` (+ generated) | five strings, English and Bangla |

**Tests**

| File | |
|---|---|
| `services/api/tests/test_attribution_rights.py` | new, 18 tests |
| `test_real_books.py`, `test_rights_conditions.py`, `test_source_authorization.py`, `test_pilot_rehearsal.py` | test external books now carry attribution; redistribution grants name their terms |
| `apps/mobile/test/features/source_credit_test.dart` | new, 15 tests |
| `apps/mobile/test/features/offline_reading_test.dart` | 6 new tests, 1 updated (below) |
| `apps/mobile/test/features/backend_mode_test.dart` | `pumpBackend(textScale:)` |
| `apps/mobile/test/fixtures/phase0e/*.json` | same field additions as the captured examples |

**Documentation**: this report; `docs/adr/0005-source-rights-and-attribution.md` (decision log); `docs/architecture/mobile.md` (offline reading and source credit rows).

## 4. Attribution data flow

```mermaid
flowchart LR
  G["source_grants<br/>display grant: attribution"] --> R["rights.display_terms(r)<br/>per request"]
  R --> V{"official book and<br/>valid attribution?"}
  V -- no --> X["not visible: 404 everywhere"]
  V -- yes --> P["reader.page_payload / sections_of<br/>rights.presented(citation)<br/>apply_display_terms(answer)"]
  P --> W["JSON: attribution, source_kind,<br/>pdf_asset_path only if PDF permitted"]
  W --> M["Dart models"]
  M --> C{"creditFor()"}
  C -- demonstration --> D["demo badge and notice"]
  C -- credited --> S["SourceCredit line"]
  C -- unavailable --> U["SourceUnavailable: no text"]
```

- The wording is never composed or edited. The server copies the grant's `attribution`, and the app shows it verbatim, after a localised "Source credit" label.
- Each record carries its own credit. Nothing is cached per book, so another edition or book can never lend its credit.

## 5. Reader implementation

- **Placement.** The credit appears once per section, directly under the section title: a hair rule, a library icon, the "Source credit" label and the wording. It doesn't repeat per paragraph, and it doesn't look like a warning.
- **Persistence.** The credit comes with the section record, so it survives chapter navigation, opening a page, reopening the book and restored reading positions. Theme and size changes only restyle it (tested in light and dark, phone and tablet).
- **The three cases are distinct:**
  - self-authored demonstration: the existing demonstration badge and notice, no credit;
  - authorised external source: the credit line;
  - missing authorisation: the server returns 404 and the reader's existing "missing" state appears; external text without valid credit gets "This source can't be shown", with no title, text or page images.
- **Audience and dates.** These are the server's decision. The app only shows what it receives.

## 6. Citation implementation

- **Source plates** (AI Teacher). Each plate shows its own citation's credit under the quote. The plate still names its exact book, page, PDF page and evidence ID.
- **Withheld answers.** If any citation of an answer is external without valid credit, the whole answer is withheld: its claims quote that text. No plates are shown.
- **Cited page.** The page's credit is read from the catalogue when the page opens, not from the answer's copy. The page keeps its identity: printed and PDF page, revision, and the quote highlight only if it matches.
- **Revocation after the answer.** Opening a citation fetches its canonical record from the server, which applies the current permission, and the app now never substitutes the downloaded copy while online. A revoked source shows "This source is no longer available" and no quote (tested). No other source is substituted.
- **Page images** need the PDF. When the permission excludes it, the server sends no PDF link and the page shows "The original page image isn't part of this book's permission."

## 7. Permission enforcement verification

Each restriction is enforced by the backend (`services/api/rights.py` and `reader.py`, `tutor.py`), not by the app.

| Restriction | Enforcement | Test |
|---|---|---|
| Exact book | grants match `book_id` | `test_one_book_approved_never_opens_another`, `test_each_revision_carries_only_its_own_attribution` |
| Exact revision (file) | grants match `source_sha256` | `test_a_new_edition_or_another_file_has_no_rights` |
| Audience | `covers(grant, deployment)` | `test_audiences_nest…`, `test_whole_book_routes_close…[wrong_audience]` |
| Start and end dates, expiry | `active_at` | `test_absent_future_expired…`, `[not_yet_effective]`, `[expired]` |
| Revocation | `revoked_at`; fresh re-check after generation | `test_expiry_revocation_and_renewal…`, `test_a_revocation_during_a_turn…`, `[revoked]` |
| Permitted AI services | `processors` | `test_absent_future_expired…` (processor), `test_an_external_ai_provider…` |
| Excerpt limit, **whole answer** | `visible_excerpt_chars` = all quotes in one response; whole claims kept while they fit | `test_excerpt_limits_cover_the_whole_answer…` |
| Attribution wording | required and validated for external books | `test_an_external_book_without_valid_attribution_is_never_shown` |
| Whole-page permission | `require_full_pages` on page and sections; offline packs | `test_excerpt_limits…`, `test_pdf_download_and_offline_packs…` |
| Full-PDF download | `may_download_pdf` | `test_offline_packs_and_pdf_download_are_permitted_separately` |
| Offline distribution | `may_offline` | same, 4 cases |

**Excerpt accounting** was re-read. The limit is the sum of every citation quote in one answer; verbatim claims equal their quote and count once. A single citation is served only if its quote fits. Pages and sections, which are whole text, need whole-page permission. No route returns more text than its permission allows.

## 8. Offline and PDF verification

Backend, per state. Every case uses the self-made test book with test grants.

| State | Offline pack | PDF |
|---|---|---|
| No redistribution grant (display only) | 404 | 404 |
| Offline packs only | **200** | 404, and no PDF link on pages or citations |
| PDF download only | 404 | **200** |
| Both | 200 | 200 |
| Not yet effective | 404 | 404 |
| Expired | 404 | 404 |
| Revoked | 404 | 404 |
| Wrong audience | 404 | 404 |
| Limited excerpts only (no whole pages) | 404 | 404 |
| Attribution required but missing | book not visible at all | book not visible at all |
| Revoked after a download | new packs and PDF 404; PDF link removed | |

- There is no other route that returns whole pages or the PDF: the pack and `source.pdf` are the only two, each with its own check.
- **App.** A download is offered only when both are permitted, because the app's offline copy is records plus PDF. Tests confirm:
  - online, the server's current record wins over the copy;
  - a copy the server refuses is deleted (records and PDF), and nothing of it can be read afterwards;
  - the cached rendering PDF is deleted on refusal, or when a page arrives without a PDF link.
- **Unavoidable limitation.** A device that stays disconnected keeps reading its copy, and this cannot be recalled (tested). The copy is deleted the first time the device reads it online and the server refuses it.

## 9. Security findings and fixes

| # | Finding | Severity | Fix | Regression test |
|---|---|---|---|---|
| 1 | Online reads of a downloaded book bypassed revocation, expiry and narrowed terms; cached citations opened from the copy | **High** | catalogue first; copy only when unreachable; withdrawn copies deleted | `online, the catalogue decides…`, `a downloaded copy the server no longer serves is deleted…`, `a source revoked after the answer cannot be opened from it` |
| 2 | The PDF kept for rendering online pages stayed on disk after its permission ended | Medium | evicted on refusal, on a PDF-less external page, and on withdrawal | `the PDF kept for rendering…` (3 tests) |
| 3 | "PDF permitted but offline not" could not be expressed: a PDF grant implied offline packs | Medium | separate `offline_packs` term (migration 0010) | `test_offline_packs_and_pdf_download_are_permitted_separately` |
| 4 | An external book could be displayed with no attribution recorded | Medium | visible only with valid attribution; `review grant` refuses without it | `test_an_external_book_without_valid_attribution_is_never_shown` |
| 5 | Page and citation payloads linked the PDF even when it was not permitted (the endpoint refused, but the app showed a broken image) | Low | link only when permitted, applied after verification | `test_new_downloads_stop…`, `test_a_stored_answer_follows_the_pdf_terms…` |
| 6 | The captured API examples the app's tests use had drifted from the live responses | Low | updated; drift test | `test_captured_examples_carry_every_field_the_server_sends` |
| 7 | (Found by the full suite after fix 2) An asynchronous cache delete could leave a refused citation's screen waiting | Low | synchronous single-file delete | the full Flutter suite (the revoked-citation journey) |

Also checked and found sound:

- no authorisation exists only in the app;
- permission caches are per request, with forced reload on re-checks;
- stored answers and idempotent replays re-check;
- revocation during delivery is re-checked after generation;
- no cross-book or cross-revision credit leaks (tested);
- refusals are a generic 404 "not found in this scope" with no text or credit (tested).

## 10. Accessibility and visual testing

| Check | Evidence |
|---|---|
| Light and dark | `the credit line: light…`, `dark…`; colour is the palette's primary text token in both |
| Narrow phone, 200% text | widget test at 320 dp and 200%; reader journey at 320 dp and 200% (credit reached by scrolling, no overflow) |
| Tablet | widget test; reader journey on the tablet layout |
| Long attribution | 12-sentence wording wraps with no overflow at 200% and on tablet |
| Bangla and English | Bangla wording in the Bangla UI ("উৎসের স্বীকৃতি"), English in the English UI |
| Screen readers | one semantic node per credit, "Source credit: <wording>", tested by semantics label |
| Unavailable, loading, error | the "can't be shown" state uses the app's `EmptyState`; existing loading and error states unchanged |
| Design | Jamdani tokens only (`border`, `textSecondary`, `textPrimary`, spacing scale); no new colours or components beyond the credit line |

**Goldens.** No golden image changed, and none was regenerated. The demonstration content in the goldens shows no credit line by design, so it is visually identical. There is no golden of a credited external page; credit rendering is covered by widget and semantics tests instead.

## 11. Backend test results

| Run | Result | Exit code |
|---|---|---|
| Baseline (before changes) | 512 passed | 0 |
| Final (`pytest`, fresh PostgreSQL database, all migrations) | **530 passed**, 0 failed | 0 |
| `ruff check .`, `ruff format --check services` | clean | 0 |

## 12. Flutter test results

| Run | Result | Exit code |
|---|---|---|
| Baseline | 338 passed, 3 skipped | 0 |
| Final (`flutter test`) | **359 passed, 3 skipped** | 0 |
| `flutter analyze` | no issues | 0 |

The 3 skipped tests are the pre-existing opt-in live-backend tests in `test/live/live_isolation_test.dart` (they run only against a running backend), unchanged.

One existing test changed its expectation, deliberately: `after a restart the book reads with no backend at all`. It asserted that downloaded reads never try the network, which is exactly behaviour 1 in §9. It now asserts that each read tries the catalogue first and falls back to the copy because the catalogue is unreachable.

## 13. Migration results

`0010_offline_packs` adds `offline_packs`. Existing redistribution grants are set to `true`, because under 0009 a redistribution grant always allowed offline packs. This is the only change ever made to existing grant rows: the permanence trigger is paused for that one statement inside the migration and re-enabled.

| Database (copy) | Upgrade | Grants after | Downgrade to 0009, upgrade |
|---|---|---|---|
| demo | 0010 | 3 self-authored redistribution grants with offline packs and PDF; 0 grants for any NCTB book | pass |
| local books | 0010 | 0 grants (2 imported NCTB books stay without rights) | pass |

The fresh-database suite (all migrations up, down and up; model-drift check) passes.

## 14. API and UI behaviour changes

**API (additive except where noted)**

- `Section` and `Citation` gain `source_kind`; `Section`, `SourcePage` and `Citation` already had `attribution` (since D-R1).
- `pdf_asset_path` is `null` on pages and citations when the PDF is not permitted. Before, it was always set.
- `rights_status` is `rehosting_authorized` only when both offline packs and PDF download are permitted.
- Official books are invisible without valid attribution in their display grant.
- Redistribution grants must name `offline_packs`, `pdf_download` or both (`review grant --offline-packs`, `--pdf-download`).

**App**

- Credit lines in the reader, citation plates and the cited page.
- "This source can't be shown" for uncredited external text, and withheld answers built on it.
- "The original page image isn't part of this book's permission" where applicable.
- Downloaded books are read from the server when online. The copy is used offline and deleted once the server refuses it.

## 15. Known limitations

1. **Copies on a disconnected device** cannot be recalled until the device reads them online.
2. **Content already open in a running session.** Sections and pages loaded into the app stay on screen until the catalogue is refreshed: next launch, "Try again", or a class change. Citations are re-checked every time they are opened.
3. **Text already sent to a third-party AI service**, and what learners have already read, cannot be recalled (documented in `PERMISSION-RESPONSE-GUIDE.md` §6).
4. **No text-only offline mode.** The app's offline copy includes the PDF, so it is offered only when both offline packs and PDF download are permitted.
5. **Page images need the whole PDF** on the device, so they appear only when PDF download is permitted.
6. **Chapter titles** come from the chapters list, which carries no credit; the credit is shown with each section's content.
7. **Generated wording is not counted** towards an excerpt limit; only quoted textbook text is (unchanged from D-R1).

## 16. Open issues

- A text-only offline mode, so "offline packs without PDF" is usable in the app.
- Refreshing an open session's catalogue when the app resumes, to narrow limitation 2.
- A golden image of a credited external page, once a design review of the credit line is done.
- Independent review of this branch.

## 17. Cost and API usage

| Item | Value |
|---|---|
| OpenAI API calls | **0** |
| Embedding calls | **0** |
| Other paid APIs | **0** |
| Spend-ledger changes | none outside rolled-back test fixtures |
| NCTB data accessed | **none**: no NCTB file, OCR text, chunk or database row was read, processed or sent in this phase |
| NCTB permission records | unchanged: no NCTB book holds any grant |

## 18. Final verdict

`PHASE_D_R2_READY_FOR_INDEPENDENT_REVIEW`

Reader and citation attribution work and are tested. Exact source and revision identity is preserved, and every permission check is enforced by the backend. Expiry and revocation are respected online, including for downloaded books and cached citations. Excerpt limits hold for whole answers, and offline and download permissions are separate. No NCTB content was processed or sent, no paid API was used, and all suites pass. This is not a production approval.
