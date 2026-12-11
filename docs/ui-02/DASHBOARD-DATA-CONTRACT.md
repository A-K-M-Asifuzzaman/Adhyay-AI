# UI-02 dashboard data contract

No API or database schema change. Home uses the same data graph as the library, reader and practice views.

| Section | Source and display rule |
|---|---|
| Welcome | Localized title and product identity. The bundled book is clearly labeled as self-authored demonstration content. No learner name is inferred from an email or fixture. |
| Continue or start | `activeBookProvider` plus `bookOutlineProvider`, joined by book identity, immutable revision and offline state. The private bookmark supplies chapter and section IDs only; titles and the navigation target must resolve through that outline. The reader still owns the scroll offset. Without a matching bookmark, offer the actual first section. |
| Atlas and section list | The same verified outline and bookmark. The non-interactive map has a semantic summary. Actual reading links are in the list. |
| Subject discovery | Opens the existing class, medium and subject chooser in API mode or the real library in bundled mode. No fake subjects or catalogue counts. |
| Teacher | Uses the existing Teacher route or the existing chapter-scoped ask action. Bundled mode discloses that answers are prepared; API mode does not claim live AI is enabled. |
| Completion and recent activity | `GET /v1/learning/progress`, delivered by the account-bound Practice repository. Reading events must match the current book and revision. Names always come from the current outline. Only actual opened and completed events are used. |
| Practice evidence | The latest valid submitted score, labeled correct out of total. Up to two current-revision topics use the server's weak-chapter evidence with the same correct/total label. A prior attempt's topic or book title is never displayed through the aggregate score. No mastery, streaks, invented percentages or estimates. |

Home hides all outline-derived content during loading and server refusal. It does not treat retained Riverpod data as a successful revalidation. Refused revisions and a mismatched session owner suppress the outline. Genuine offline fallback is owned by the existing repository, with installation-bound trust and its original reconciliation policy. When the repository supplies a trusted offline book, Home labels it and does not load progress over the network. Server refusal never becomes Home's offline fallback.

Legacy bookmarks are account-specific section locators, not proof of revision authorization. A matching ID can reopen the current authorized revision; the old scroll offset may be approximate if layouts or editions change. No stored title or quotation is read from a bookmark.

No NCTB content, permissions, external AI calls or embedding changes. When the existing controlled backend is configured for AI later, OpenAI remains backend-only; this phase adds no capability toggle or provider.
