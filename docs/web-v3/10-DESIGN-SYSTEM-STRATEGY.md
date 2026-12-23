# 10 Design system strategy

W01 builds the design system. This document sets its direction, its rules and how it will be judged.

## Character

Adhyay should feel like a well-made textbook and a patient teacher: calm, legible, warm, exact. It is a reading and thinking tool for children and teachers, not a dashboard product or a chatbot demo.

Design for the student on a small, inexpensive phone in the evening first, then scale up. A layout that works there works everywhere; the reverse is rarely true.

## Principles

| Principle | In practice |
|---|---|
| Text first | Body text is the main interface element. Line length 60 to 75 characters on large screens, generous line height for Bangla, real typographic hierarchy instead of boxes and badges |
| Evidence is visible | Citations, the "from your book" versus "explained by AI" label, and verification status are designed as primary elements, not footnotes |
| One clear action per view | Each screen has an obvious next step; secondary actions are quieter |
| Calm colour | A restrained palette. Colour carries meaning (AI Teacher, demonstration content, correctness, focus), not decoration |
| Motion explains | Motion shows where something came from or went (a citation opening at its page, an answer sentence appearing once verified). No decorative loops, parallax or attention-seeking animation |
| Honest states | Loading, partial, empty, error, offline and refusal states are designed with the same care as the happy path |

**Avoid:** gradient hero banners, glassmorphism, glowing borders, gradient text, sparkle emoji as AI indicators, "magic" language, chat-bubble UIs that hide sources, dense KPI dashboards for students, dark patterns (streak guilt, fake urgency).

## Tokens

One token source (JSON) generates CSS custom properties for the web. Values start from the app's Aurora system (`apps/mobile/lib/design/aurora/aurora_v3_tokens.dart`) so the brand is recognisably the same, and are then tuned for the web in W01 against contrast checks.

| Group | Starting values (from Aurora) | Web rule |
|---|---|---|
| Brand | deep forest `#092E28`, emerald `#10B981`, soft ivory `#F6F8F3`, midnight `#101815` | Emerald is too light for text on ivory; text uses darker action tones (Aurora's `#0A6649`) |
| Meaning | violet `#8B7CF6` for AI Teacher, amber `#F5BE62` for demonstration content | Never the only signal: always paired with a label or icon |
| Feedback | success, warning, danger, info scales | Colour-blind-safe pairs; text labels on every state |
| Surfaces | page, raised, sunken, overlay | Light and dark sets, same names |
| Space | 4-point scale | Layout spacing from a smaller set (8, 12, 16, 24, 32, 48, 64) |
| Radius | small, medium, large, full | Small radii for reading surfaces; larger only for touch controls |
| Elevation | at most three levels | Prefer borders and tone to shadows |
| Motion | durations 120, 200, 320 ms; standard and emphasised easing | Zero or cross-fade only under `prefers-reduced-motion` |
| Breakpoints | 600, 1024, 1440 px | Container queries for components |

Every text and background token pair used together is checked against WCAG 2.2 contrast (4.5:1 for body text, 3:1 for large text and UI boundaries) in a unit test, as the app already does for its own tokens.

## Typography

Bangla typography is a primary requirement.

| Use | Bangla | Latin | Notes |
|---|---|---|---|
| Interface | Hind Siliguri or Noto Sans Bengali | Inter | W01 chooses one Bangla interface face after testing conjunct rendering and size at 14 to 16 px |
| Headings | Anek Bangla | Inter (display weights) | Variable font; limit to two weights on the web |
| Reading (textbook text, answers) | Tiro Bangla | A matching serif or Inter, chosen in W01 | Longer passages read better in a text face |
| Mathematics | KaTeX fonts | KaTeX fonts | Bangla text inside formulas uses the interface Bangla face |

All five families above are under the SIL Open Font License and already bundled in the app with their licence files.

Rules:

- Body text at least 16 px on phones; Bangla body line height about 1.6 to 1.7 (Latin about 1.5). Final values set in W01 by reading tests with Bangla readers.
- Numerals follow the interface language: Bengali digits in Bangla, Western digits in English. Page numbers show as printed in the book.
- No letter-spacing on Bangla text. No all-caps styles in either language.
- Fonts are self-hosted as WOFF2, subset by script, `font-display: swap` for reading text and `optional` for decorative weights. Only the interface font for the current language is preloaded.
- Mixed-script lines (Banglish questions, English terms in Bangla text) are tested explicitly.

## Components

Built on headless, accessible primitives (W01 chooses between React Aria Components and Radix Primitives against the criteria below), styled only through tokens.

**Foundations:** button, link, icon button, text field, text area, select, checkbox, radio, switch, slider, tooltip, popover, dialog, sheet, tabs, accordion, toast, progress, skeleton, badge, avatar.

**Product patterns:**

| Pattern | Purpose |
|---|---|
| Citation chip and citation inspector | Page label, quoted span, verification state, "why this passage", open at page |
| Answer block | Sentence-by-sentence verified text with inline citations; label for source type (book's words, verified explanation, general guidance) |
| Progress-in-answer | Searching, found pages, writing, checking: compact, informative, not a spinner |
| Refusal block | What was searched, why nothing matched, what to try |
| Page viewer | Original page with highlight overlay, text view, split view, zoom, keyboard navigation |
| Question card | All practice item kinds, answer states, feedback with source |
| Evidence meter | Mastery band with evidence count; never a bare percentage |
| Concept heatmap | Teacher view: concepts by students or by band, with counts, colour-blind-safe |
| Language-aware input | Bangla, English and Banglish input with the interpreted question shown back |
| Consent step | Plain-language consent with what, why, who sees it, how to withdraw |

**Primitive library criteria (decided in W01):** full keyboard support and screen-reader behaviour tested with NVDA and VoiceOver; correct behaviour with Bangla input methods (composition events); bundle size for a phone on mobile data; licence; maintenance activity; works with server-rendered shells.

## Data visualisation

- Charts encode counts, not only proportions: "12 of 30 students" next to any bar.
- Uncertainty is shown (insufficient data is a distinct visual state, not zero).
- Every chart has a table alternative and a text summary for screen readers.
- Interactive explanations (number line, balance, graph of a function) are driven by verified solver output and are fully operable by keyboard.

## Dark theme

Designed, not inverted. Reading surfaces avoid pure black; highlight colours keep contrast; page images get an optional dim filter rather than inversion, because inverted textbook figures can mislead.

## Accessibility

Target: WCAG 2.2 AA for every student and teacher journey.

- Keyboard: every action reachable; visible focus; no traps; shortcuts in the reader (next page, previous page, find, open AI Teacher) with a help sheet.
- Screen readers: landmarks, headings, live regions for streaming answers (polite, announcing whole verified sentences, not tokens).
- Zoom and text size: usable at 200 % text size and at 320 px width without horizontal scrolling, except for page images.
- Touch targets at least 44 by 44 CSS px.
- Reduced motion and reduced transparency respected.
- Language attributes (`lang="bn"`, `lang="en"`) set on mixed content so screen readers switch voices.

## How the design system is judged

| Check | Method | Phase |
|---|---|---|
| Contrast | Token pair unit test | W01 |
| Component accessibility | axe in component tests; manual keyboard and screen-reader script per component | W01 |
| Visual regression | Playwright screenshots of every component state, light and dark, bn and en, rendered in CI on one fixed runner | W01 |
| Bangla legibility | Reading test with at least five Bangla-reading students or teachers on phone and desktop; issues logged and fixed | W01 |
| Performance | CSS and font weight budgets ([12](12-PERFORMANCE-AND-SCALABILITY.md#frontend-budgets)) | W01 |
| Coherence | Design review against these principles at the end of W01 and W03 | W01, W03 |
