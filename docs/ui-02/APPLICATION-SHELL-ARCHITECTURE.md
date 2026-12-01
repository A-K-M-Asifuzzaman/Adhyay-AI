# UI-02 application shell

`AdhyayApp` still hosts the production Riverpod and GoRouter graph. The router, the four branch navigators, the sign-in redirect, and the routes for Profile, Reader, source pages, Teacher, and Practice are unchanged. The shell calls `goBranch` with `initialLocation` only on a re-tap. The indexed stack stays in a keyed slot when the shell resizes.

- Below 600 logical pixels, use the labeled Material navigation bar inside an elevated Forest surface. The bar reserves its own layout space, grows for wrapped labels, and hides when the keyboard opens. It does not cover the reader or composer.
- From 600 logical pixels, use a labeled, scrollable Material rail. The rail can widen for large text; Home chooses one or two columns based on the remaining width and text size.
- Forest colour and glass tokens come from `design/aurora`. The opaque production palette adapts these tokens for reading, forms, permissions and warnings. The Home hero and Teacher entry use bounded glass. Navigation chrome intentionally does not filter the backdrop.
- Profile persists theme, locale, lightweight appearance and reduced motion independently of learner data. Flutter supplies system reduced motion and high contrast. iOS Reduce Transparency is read through UIKit on launch and on resume. Android learners can choose Lightweight in Profile. Lightweight removes blur and decorative motion.
- The privacy cover remains above the navigator, absorbs pointers, and excludes covered controls from keyboard and accessibility traversal. A newer inactive event invalidates a pending resume's ability to uncover. Covered content is not placed in a lower app shell or an animated outgoing overlay.

Home's decorative orb runs one cycle and settles. GoRouter mutes inactive branch tickers. The privacy cover asks its subtree to reduce motion without pausing authorization listeners. Protected catalogue text is replaced immediately on revalidation rather than animated out. There are no cross-screen Heroes for protected content.

The Aurora layer depends on Flutter and its own tokens, not feature widgets or repositories. The production dependency rule still forbids peer-feature imports. The former Practice data import re-exports the shared repository from `core/progress` so callers share the same providers.
