# Aurora Forest library architecture

The existing Learn route is the production library and book overview. The narrow layout is a compact cover, book details, resume/start, and chapter cards. At 610 logical pixels of usable content width and ordinary text size, the overview and chapters become two columns. At large text sizes they stack. There is no fake shelf, multi-book grid, search or invented catalogue entry.

| Existing capability | Preservation in UI-03 |
|---|---|
| Class, medium and subject selection | Existing `/learn/choose` route and account-scoped `catalogueSelectionProvider`; authenticated catalog grade/subject lists, exact selection and edition, no substitute book. |
| Authorized book, metadata and chapter/section navigation | Existing catalogue providers and route helpers. Current active book and outline must agree on book, revision and offline status. Pending/error states do not render retained previous data. |
| Book jacket | Original procedural lines and colour from the book's available subject identifier. Decorative only; no new image source or official cover implied. The title, class, medium and edition are drawn from the book record. |
| Resume reading | Same account-scoped bookmark. Chapter and section both have to be present in the confirmed outline before showing Continue. The position is not a completion estimate. |
| Attribution and demonstration content | Provenance disclosure remains above reading actions. Holder attribution is rendered exactly where provided by the section or page contract. No new publisher, author or book-level rights data is inferred. |
| Chapter actions and recorded learning | Existing exact section route, glossary, next section, record-open and mark-read paths. Book-wide completion and mastery are not derived from the current locator. |
| Original pages and download management | Same source page route, native PDF, checksum, zoom and offline storage mechanics. See the offline contract. |
| Teacher, privacy and auth | Existing scope handoff, offline semantics, authenticated branch and whole-app privacy cover. No alternate service or AI provider. |

The current catalogue contract supplies a selected authorized book and a class/medium/subject chooser. A collection-wide shelf requires an explicitly authorized listing contract. Stored titles from the offline ledger are never used to fill empty space in the library.
