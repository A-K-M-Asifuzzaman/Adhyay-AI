# Reader design specification

The library uses Forest atmosphere and a procedural jacket. The reading workspace uses solid paper, Anek Bangla headings and Tiro Bangla prose. The toolbar keeps back, appearance, contents, contextual Ask and original-page actions. The untruncated section heading stays in the reading body. On wide layouts, the table of contents can be pinned next to the reading column, with the existing original-page preview alongside when width allows.

Reading appearance is device presentation data: `settings.reader.paper`, `settings.reader.larger` and `settings.reader.spacing`. Follow-app uses the application theme. Light, Dark and Warm apply to the reader only. System text scaling remains active on top of the 19/22 logical-pixel prose sizes. Optional open spacing changes the prose line-height multiplier from 1.75 to 2.02. The app's lightweight choice still applies; the reader uses no backdrop blur.

Prose uses canonical Unicode text and ordinary line breaking, including mathematical operators, subscripts, superscripts, Bengali numerals and mixed-script strings. It never substitutes operators, rewrites source text, or inserts NBSPs into reading or screen-reader text. The existing Aurora math decoration helper is not used for authorized prose. Unknown block kinds, unsupported figures and tables use their existing page fallback and text equivalent.

## Protected controls

The section content and its actions require a current outline and fresh same-revision section. Protected contents is an instant root-navigator sheet on mobile and an inline panel on large tablets. It reads current data rather than taking a copy of the outline. The appearance sheet contains no protected text and uses reduced-motion-aware Material transitions. No protected Hero snapshots are created.

Original pages retain canonical attribution and exact citation matching. The full-screen zoom route reuses the source query, checks the same book, edition, revision, page, PDF digest and index, and removes the canvas during refresh. When authorization changes it only renders the newly authorized result. Pinch, pan, fit and accessible zoom steps still use PDFKit or Android PdfRenderer and verified bytes. There is no whole-book PDF export or alternate access path.

Design references: [Apple Books reading controls](https://support.apple.com/en-ca/guide/iphone/iphc1af7c57/ios) and [Kindle type and layout preferences](https://digprjsurvey.amazon.com/csad/help/node/T5Y94BzSCGwm0vd75W). References informed the grouping of paper, typography and navigation controls. No proprietary source, artwork or layout was copied. The public Sorvo page could not be rendered by the review tool; the project's own Forest renders remained the primary visual reference.
