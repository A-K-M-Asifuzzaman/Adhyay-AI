# ADHYAY AI V2 — U-02C: Premium NCTB Library & Intelligent Reading Experience

**Branch:** `feature/aurora-v3-ui`  
**Worktree:** `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-ui`  
**Baseline Checkpoint:** `13402b70f800a0f5275e6863617d46b44c5e9f52` (U-02B verified AI Teacher workspace)  
**Scope:** Aurora 3.0 redesign of the Learn Dashboard & Book Detail (`LearnScreen`, `BookIdentity`, `OfflineCard`, `BookSearchButton`, `SectionTile`), My Library Bookshelf (`ChooseBookScreen`), Official NCTB 2026 Discovery Catalogue (`OfficialBooksScreen`), Personal PDF Import & Local Reader (`PersonalPdfImportSheet`, `LocalPdfReader`), and Immersive Textbook Reader (`ReaderScreen`, `ReaderAppearance`). Backend APIs, PostgreSQL, Qdrant, RAG, embeddings, and independent worktrees were **not modified**.

---

## 1. Pre-U-02C Library & Reader Audit

Inspecting the pre-U-02C library and reading stack surfaced six product and UX gaps:

1. **Flat catalogue and bookshelf navigation:** `OfficialBooksScreen` rendered a plain Material `Card`/`ListTile` list with no search, availability filtering, or subject-family filtering across large 198-book NCTB catalogues; `ChooseBookScreen` offered only vertical chip lists without search, cover-grid browsing, offline indicators, or access to private on-device PDFs.
2. **Unstructured PDF import:** `ImportPdfButton` launched the file picker directly with only a snackbar outcome, lacked a clear visual distinction between official AI-enabled matches and private local-only PDFs, and stored local PDFs in a shared `personal-pdfs/` folder rather than learner-scoped buckets.
3. **Dense Learn & Book Detail hierarchy:** `LearnScreen` relied on legacy `AuroraGlassPanel` + flat `AdhyayCard` containers with unstyled chapter blocks, no reading-position progress bar, and no direct book-level shortcut to ask the AI Teacher.
4. **Reader immersion and tablet split-pane:** `ReaderScreen` lacked distraction-free focus mode, live scroll-progress feedback, and quick page-note capture from inline page markers; tablet chapter TOC pinning only activated at `>= 1200px` rather than standard `1024px` tablets.
5. **Visual & accessibility edge cases fixed in U-02C:**
   - Wrapping `ListTile` inside `AuroraLearningCard`'s `DecoratedBox` triggered Flutter's missing-`Material` splash/background warning (fixed by explicit transparent `Material` wrappers in `SectionTile`, `ChooseBookScreen`, and `LearnScreen`).
   - Selected subject `ChoiceChip`/`FilterChip` labels lacked `chipLabel(context, selected)`, producing dark text on Deep Forest backgrounds (fixed to high-contrast white-on-deep-forest).
   - Fixed 200%-text-scale flex overflows in `AuroraBookJacket` grade pills and `_ChapterCard` headers on `320dp` viewports.

---

## 2. Implemented Changes

### 2.1 Reusable Aurora 3.0 Library & Reading Components (`aurora_v3_components.dart`, `section_tile.dart`)
- **`AuroraBookJacket`**: Tasteful, unmistakably generic subject-tinted textbook cover illustration (Science Emerald, Mathematics Teal, ICT Violet, Literature Warm Umber, Social Studies Forest) with subtle spine band, botanical rings, and subject glyph — never mimics or fabricates official NCTB printed covers.
- **`AuroraAvailabilityPill` & `AuroraBookAccessStatus`**: Truthful semantic capability pill distinctly separating `aiEnabled` ("In your library"), `readyToAdd` ("Ready to add"), `localOnly` ("On this device only"), `officialExternal` ("On nctb.gov.bd"), and `unavailable`.
- **`AuroraReadingProgressBar`**: Calm linear reading-position bar showing real section-stop or scroll progress (`0ms` settlement under reduced motion; never fabricates mastery or percentages).
- **`SectionTile`**: Aurora 3.0 numbered/waypoint section tile preserving `ListTile` (`56dp+` touch target and screen-reader tap semantics).

### 2.2 Learn Dashboard, Book Detail, Offline & Search (`learn_screen.dart`, `offline_card.dart`, `book_search.dart`)
- **`LearnScreen` & `BookIdentity`**: Hero `AuroraBookJacket`, truthful class/edition/medium/offline pills, saved reading-position card with `AuroraReadingProgressBar`, `Continue` / `Open chapter` CTA, contextual `Ask the teacher` handoff, quick actions (`Change class or subject`, `Official textbooks`, `Search in book`, `Import a PDF`), redesigned `OfflineCard` preserving every rights/revalidation/withdrawal invariant, bookmarks card, learner-scoped personal PDFs card, real server `NextActivityCard` + study shortcuts (`Practice`, `Notes`, `Flashcards`, `Study plan`) when connected, structured numbered `_ChapterCard`s, and compact `AtlasMap` chapter journey.
- **`BookSearchButton`**: Aurora 3.0 search dialog with elevated page result rows and cursor pagination.

### 2.3 My Library & Official NCTB Discovery (`choose_book_screen.dart`, `official_books_screen.dart`)
- **`ChooseBookScreen` (My Library)**: Elevated Class (`6–10`) / Medium (`Bangla`/`English`) / Academic Year / Subject filter workspace, live title search, **Grid / List view toggle**, truthful `"Available offline"` badges from `offlineEntriesProvider`, quick links to Official NCTB books and Personal PDF import, and a learner-scoped **Personal PDF collection** shelf.
- **`OfficialBooksScreen` (NCTB 2026 Catalogue)**: Discovery summary header with class/medium/year/count badges and `ImportPdfButton`, live Bangla/English title search, availability filters (`All`, `Library`, `Addable`, `NCTB link`), subject-family chips, and Aurora 3.0 book cards with `AuroraBookJacket`, truthful `AuroraAvailabilityPill`, and verified per-book action (`Open`, SHA-256-checked `Add`, or external `nctb.gov.bd` launch).

### 2.4 Personal PDF Import & Local Reader (`personal_pdf.dart`)
- **`PersonalPdfImportSheet` & `ImportPdfButton`**: Guided Aurora 3.0 bottom sheet explaining on-device SHA-256 verification ("Personal PDFs are never uploaded"), distinguishing official AI-enabled matches from private local-only reading, displaying truthful hashing/verification progress, error recovery, and one-tap `"Open imported PDF"`.
- **Learner-Scoped Privacy (`personalPdfsProvider`)**: Private PDFs are stored under a per-learner hashed bucket (`personal-pdfs/<sha256(uid)[:16]>/`) so no learner can see another learner's local documents.
- **`LocalPdfReader`**: Distraction-free focus mode toggle, jump-to-page dialog, `1 / N` progress indicator, authentic undistorted `InteractiveViewer` zoom (`1×–4×`), and `On this device only` badge.

### 2.5 Immersive Textbook Reader (`reader_screen.dart`, `reader_appearance.dart`)
- **Authentic Page & Typography Fidelity**: Retains `TiroBangla` for textbook prose (`readingStyle(p)`), `Inter` + `Hind Siliguri` for chrome, and renders `PdfPageImage` without any distorting color filters.
- **Distraction-Free Focus Mode & Scroll Progress**: ValueNotifier-driven 3px top reading progress bar (zero full-body rebuilds while scrolling) and one-tap `Focus mode` (`Exit focus` 48dp pill) hiding the AppBar cleanly.
- **Reader-to-AI Teacher & Study Integration**: Preserves single-tap section Ask, inline `_PageMarker` (`Original page X`, `Ask about this page`, and `savePageNote` when connected), exact UTF-16 `_SelectableParagraph` highlights + `Ask about this selection` + copyright copy protection, bookmarks (`_BookmarkButton`), `Words in this section` glossary card, Previous/Next section navigation, `_MarkRead`, and contextual `Practice` / `Notes` / `Flashcards` links.
- **Tablet Split-Pane Reading**: Pinned chapter-navigation TOC sidebar (`>= 960dp`) + reading pane + side-by-side original textbook PDF page panel (`>= 900dp`).
- **`ReaderAppearanceSheet`**: Visual paper swatches (`Follow app`, `Light`, `Warm paper`, `Dark`) + `Larger reading text` & `More space between lines` persisted outside learner data.

---

## 3. Backend & Multi-Branch Compatibility Matrix

No FastAPI, PostgreSQL, Qdrant, or RAG code was modified during U-02C, and no other branch was merged or cherry-picked.

| Capability | Status in UI Worktree (`feature/aurora-v3-ui`, baseline `48325d6`) | Status on NCTB (`feature/n01-nctb-corpus`) / RAG (`feature/v2-next-phase`) Branches | Integration Requirement |
| :--- | :--- | :--- | :--- |
| **Per-learner official library (`POST /v1/library`, `DELETE /v1/library/{book_id}`)** | **Supported & active** (merged at baseline `48325d6`) | Live with 160 embedded NCTB books & Qdrant server (`e9a5ae5`) | Zero mobile contract change; point API build at integrated N-01 + R-02 backend deployment. |
| **Official 2026 NCTB catalogue (`GET /v1/nctb/official-books`)** | **Supported & active** (198 listings, `available` / `add_to_library` / `official_link`) | Populated against live 160 processed books on N-01 branch | Controlled deployment of N-01 corpus DB + Qdrant index; mobile already honors server-driven `availability`. |
| **SHA-256 personal PDF match (`POST /v1/library` `{ source_sha256 }`) & local private PDFs** | **Supported & active** (never uploads arbitrary PDFs; learner-scoped local storage) | Supported identically on N-01 branch | None for local reading. Sandboxed server-side arbitrary PDF ingestion would require a separate opt-in backend security phase before advertising AI Teacher for personal PDFs. |
| **Catalog discovery, sections, original pages, citations, offline packs, page search** | **Supported & active** (`/v1/catalog/...`, `/v1/catalog/books/{id}/offline`, `/source.pdf`, `/availability`, `/search`) | Active across full NCTB corpus on N-01 branch | Controlled branch integration of N-01/R-02 corpus + UI worktree during release assembly. |
| **Curriculum-aware multi-page RAG & Banglish retrieval** | Baseline retrieval in UI worktree | Enhanced in `feature/v2-next-phase` (`f868327`) | Backend-only upgrade; mobile `TeacherScreen` and `ReaderScreen` `askAboutProvider` contracts are already compatible. |
| **Recently opened books list across multiple textbooks** | Single active book position stored locally (`readerPositionProvider`) | No dedicated `GET /v1/library/recent` endpoint yet | Future backend work: `GET /v1/library` returning learner's added books with `last_opened_at` and `chapters_completed` to power cross-book recent shelves without fabricating data. |
| **Authentic cover image URLs per official book** | Not provided by catalogue API (`OfficialBook` has no `cover_url`); UI uses tasteful generic `AuroraBookJacket` | Not yet in `nctb-official-2026.json` | Future backend work (optional): verified cover asset metadata if officially permitted; never fabricate covers. |
| **Arbitrary passage-offset Ask API** | Currently passes selected text via `question: readerExplainSelection(excerpt)` + `page_id` scope | Same contract | Optional R-02 enhancement: accept `selected_excerpt` + `source_page_id` + `utf16_range` on `POST /v1/tutor/sessions/{id}/turns` for tighter passage grounding. |

---

## 4. Visual Evidence & Fixture Transparency

All 16 screenshots in `docs/v2/u02c/screenshots/` and the real Flutter animation (`docs/v2/u02c/library_reader_journey.mp4` and `.gif`) are **fixture-driven Flutter visual verification captures** using bundled Inter + Hind Siliguri + Noto Sans Bengali + TiroBangla fonts, real demo PDF page renders (`PageImageRenderer`), and the public 2026 NCTB catalogue JSON (`services/api/data/nctb-official-2026.json`) with test fixtures rather than live production backend calls.

1. `01_learn_dashboard_en_light_393x852.png` — Premium Learn dashboard (EN Light)
2. `02_my_library_en_light_393x852.png` — My Library cover grid & subject filters
3. `03_official_catalogue_en_light_393x852.png` — Official NCTB 2026 catalogue with search & availability filters
4. `04_class_selection_393x852.png` — Classes 6–10, medium, and academic year selection
5. `05_subject_selection_393x852.png` — Subject-filtered bookshelf
6. `06_book_detail_393x852.png` — Active book detail with hero jacket, reading progress, Ask AI Teacher, and library controls
7. `07_chapter_navigation_393x852.png` — Structured chapter cards, active section stop, and `AtlasMap` journey
8. `08_immersive_reader_393x852.png` — Immersive textbook reader with `TiroBangla` prose, glossary underlines, and authentic PDF page render
9. `09_reader_highlights_bookmarks_393x852.png` — Reader with saved UTF-16 highlight span, filled bookmark icon, and inline page-note action
10. `10_personal_pdf_import_393x852.png` — Guided Personal PDF Import sheet (on-device SHA-256 verification)
11. `11_offline_reading_393x852.png` — Offline reading mode with truthful `Offline reading` badge
12. `12_reader_to_ai_teacher_393x852.png` — Reader-to-AI Teacher handoff with chapter context and `Back to reading`
13. `13_bangla_interface_393x852.png` — Full Bangla Learn dashboard & Bengali numerals
14. `14_dark_mode_bn_393x852.png` — Midnight Dark Bangla immersive reader (un-inverted textbook page render)
15. `15_tablet_split_pane_reader_1366x1024.png` — Tablet `1366×1024` 4-column split-pane reader (Rail + Pinned TOC + Prose + Original PDF page)
16. `16_compact_phone_layout_360x800.png` — Compact `360×800` phone Bangla Learn dashboard
- `library_reader_journey.mp4` & `.gif` — Real 30fps Flutter frame recording (184 frames, 6.13s): `Home → Learn → Library → Book → Chapter → Reader → Ask AI Teacher → Return to Reader`

---

## 5. Historical Golden Baseline Preservation

- All historical baselines (`docs/v2/u01/`, `docs/v2/u02a/`, `docs/v2/u02b/`, `docs/v2/nctb/screens/`, and `apps/mobile/test/visual/goldens/`) remain **100% preserved untouched**.
- `apps/mobile/test/visual/official_books_goldens_test.dart` (the historical N-01 baseline comparison against `docs/v2/nctb/screens/official-books-*.png`) was tagged `@Tags(['golden'])` to match every other golden test file in `test/visual/`, keeping historical N-01 PNGs intact for Before-vs-After visual review.
