# 09 Web information architecture

Pixel-level design belongs to W01. This document fixes the structure: who goes where, what each place is for, and how navigation adapts to the screen.

## Route map

Every route exists in both languages under a locale prefix. The locale is part of the URL so pages can be bookmarked and indexed per language. Signed-in routes ignore search engines (`noindex`).

### Public

| Route | Purpose | Rendering |
|---|---|---|
| `/{bn,en}` | What Adhyay is, for whom, what it can and cannot do | Static |
| `/{locale}/books` | Supported books by class, version and subject, with availability states | Static, rebuilt when the catalogue changes |
| `/{locale}/books/{class}/{subject}` | One subject's books and what is available for each | Static |
| `/{locale}/how-it-works` | Citations, verification, honest refusals, in plain language | Static |
| `/{locale}/schools` | For teachers and schools; how cohorts and consent work | Static |
| `/{locale}/privacy`, `/terms`, `/safeguarding`, `/accessibility` | Policies | Static |
| `/{locale}/sign-in`, `/sign-up`, `/reset` | Accounts | Client |

### Student workspace (`/{locale}/app/...`)

| Route | Purpose |
|---|---|
| `app` | Dashboard: continue reading, today's plan, to revise, recent practice and questions |
| `app/onboarding` | Class, version, language, books; consent steps where required |
| `app/library` | My books and their states; add books |
| `app/books/{book}/{revision}` | Book overview: chapters, objectives, progress |
| `app/read/{revision}/{page}` | Reader. Query: `?view=page|text|split&q=&cite=` |
| `app/teacher` | AI Teacher: new question with scope picker |
| `app/teacher/{session}` | One conversation; `?turn=` to focus an answer |
| `app/practice` | Practice home: assigned, recommended, by chapter |
| `app/practice/{attempt}` | Taking a set or a timed test |
| `app/practice/{attempt}/result` | Graded result with sources |
| `app/progress` | Concepts by band with evidence; history |
| `app/plan` | Study plan |
| `app/revise` | Flashcards and review queue |
| `app/notes` | Notes and highlights across books |
| `app/settings` | Profile, language, theme, devices, data export and deletion, consent |

### Teacher workspace (`/{locale}/teach/...`, W08)

| Route | Purpose |
|---|---|
| `teach` | My cohorts, things that need attention |
| `teach/cohorts/{cohort}` | Overview: activity, coverage, assignment status |
| `teach/cohorts/{cohort}/mastery` | Concept heatmap with evidence counts |
| `teach/cohorts/{cohort}/misconceptions` | Common wrong answers and their misconceptions |
| `teach/cohorts/{cohort}/students/{student}` | One student, within consent |
| `teach/assignments/new`, `teach/assignments/{id}` | Create and review assignments |
| `teach/reports` | Exportable reports |

### Administration (`/{locale}/admin/...`, W08)

`admin/content` (editions, review queues), `admin/rights`, `admin/concepts`, `admin/questions`, `admin/users`, `admin/schools`, `admin/evaluation`, `admin/operations`, `admin/audit`. Each section is visible only to roles that may use it, and the server checks every action.

## Navigation

| Screen | Student | Teacher and admin |
|---|---|---|
| Phone (< 600 px) | Bottom bar with five items: Home, Read, Ask, Practise, Me. The reader and the AI Teacher hide the bar while scrolling and bring it back on upward scroll | Top bar with a menu sheet; teacher views prioritise one cohort at a time |
| Tablet (600–1024 px) | Navigation rail on the left; reader and AI Teacher can split side by side in landscape | Rail plus content |
| Desktop (> 1024 px) | Collapsible side navigation; reader with a resizable side panel for the AI Teacher, citation inspector or notes | Side navigation, wide tables, multi-column dashboards |

Rules:

- The five student destinations are the same on every screen size; only their placement changes.
- Language and theme switches are always one tap away from the account menu, and the language switch keeps the current page.
- Back always returns to the previous place in the reader, including the scroll position and the open citation.
- Every page has one `h1`, a skip link and landmarks.

## The reader and the AI Teacher together

The central layout of the product is the reader with the AI Teacher beside it.

| Screen | Layout |
|---|---|
| Desktop | Page (original or text) on the left, panel on the right: AI Teacher, citation inspector or notes. Opening a citation scrolls the page and highlights the span without closing the conversation |
| Tablet landscape | Same split, panel narrower |
| Tablet portrait and phone | Full-screen reader. "Ask about this page" opens the AI Teacher as a sheet. Tapping a citation closes the sheet to half height and scrolls the page to the highlighted span |

Selecting text in the reader offers "Ask about this", "Highlight", "Add note" and "Copy" (copy only where the grant allows).

## Primary journeys

Each journey has an acceptance test in [18](18-ACCEPTANCE-CRITERIA.md).

| ID | Journey | Steps (happy path) | Must handle |
|---|---|---|---|
| J1 | First visit to first answer | Landing → sign up → onboarding (class, version, language, consent) → library → open a chapter → ask a question → open the citation | No books available for the chosen class; consent pending; slow network |
| J2 | Daily study | Dashboard → continue reading → ask a follow-up → practise five items → see what to revise | Offline mid-practice (answers kept locally until submit) |
| J3 | Exam preparation | Plan → timed chapter test → result → review wrong answers with sources → flashcards from mistakes | Tab closed mid-test (resume within the time window) |
| J4 | Banglish question | Type in Banglish → see the interpreted question → answer in the chosen language | Interpretation wrong: "Did you mean…?" with edit |
| J5 | Photo question (W05) | Take photo → quality check → transcription shown → confirm or correct → answer | Blurry photo; maths misread; consent not given |
| J6 | Honest refusal | Ask an off-book question → see what was searched → suggestion of where in the book to look or to rephrase | Repeated off-topic or unsafe questions |
| J7 | Teacher sets work | Create cohort → invite → assign practice → view results → see misconceptions → give feedback | Students not yet accepted; too few results to show |
| J8 | Reviewer approves content | Queue → open item with its source → approve or reject with reason | Source changed since the item was drafted |
| J9 | Account deletion | Settings → delete → confirm → signed out; data removed | Pending teacher assignments; guardian-managed account |

## States every screen must design

For each screen W01 and later phases design and test: loading (skeleton, not spinner, for content), empty (with the next useful action), partial (some data failed), error (plain language, retry, request ID for support), offline, permission denied (explains why), and, for AI answers, streaming, verified, extract fallback and refusal.
