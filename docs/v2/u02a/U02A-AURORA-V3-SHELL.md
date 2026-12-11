# ADHYAY AI V2 — U-02A: Premium Aurora 3.0 Application Shell & Navigation

**Worktree**: `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-ui`  
**Branch**: `feature/aurora-v3-ui`  
**U-01 Verified Baseline**: `c6f267e47c5c9dcf7201dc421bd35d84d8065e7a`

---

## 1. Navigation Architecture

U-02A upgrades the Adhyay AI application shell from a 4-tab Material bar (with Profile as a detached pushed route + repeated header buttons) to a unified 5-destination Aurora 3.0 stateful shell:

| Index | Destination | English | Bangla (`bn`) | Role |
| :---: | :--- | :--- | :--- | :--- |
| `0` | `/home` | Home | হোম | Personalized study grove & daily plan |
| `1` | `/learn` | Learn | শেখা | NCTB textbook library & reader stack |
| `2` | `/teacher` | AI Teacher | এআই শিক্ষক | **Centrally featured** Violet destination |
| `3` | `/practice` | Practice | অনুশীলন | Chapter practice, exams, flashcards & progress |
| `4` | `/profile` | Profile | প্রোফাইল | Account, appearance, language, accessibility & build status |

### Shell & Routing Invariants Preserved
- **Independent navigation stacks**: `StatefulShellRoute` with `AuroraBranchDeck` (`IndexedStack` + per-branch `TickerMode`) keeps scroll positions, open reader chapters, practice lists, and AI Teacher drafts intact across tab switches and viewport resizes.
- **Re-tap to root**: Tapping the active destination returns that branch cleanly to its root (`shell.goBranch(index, initialLocation: index == shell.currentIndex)`).
- **Deep links & auth guards**: Direct deep links (`/home`, `/learn`, `/teacher`, `/practice`, `/profile`, and nested sub-routes) remain intact behind `sessionOwnerProvider` redirect guards, and sign-out disposes all shell branches cleanly.
- **Android system back**: `PopScope` intercepts system back on non-Home tab roots (`Learn`, `AI Teacher`, `Practice`, `Profile`) to return smoothly to `Home`, while nested pushed sub-routes (`ReaderScreen`, `SourcePageScreen`, `AttemptScreen`, etc.) pop normally first.
- **Header deduplication**: Removed duplicate top-right Profile icon buttons from `HomeScreen` and `TabPage` (default `showProfile = false`), and suppressed the back button on `ProfileScreen` when it is opened as the 5th tab root (`context.canPop()`).
- **Security & exam timing contracts**: Rights-checked routes (`source/:citationId`, `page/:pageId`, `chapter/:chapterId/section/:sectionId`) and timed assessments (`attempt/:attemptId`, `result/:attemptId`) keep instant `NoTransitionPage` timing so revoked sources and exam countdowns mount on the very first frame; navigation/tool sub-routes (`choose`, `official`, `photo`, `math`, `progress`, `insights`, `plan`, `cards`, `connect`, `notes`) use `_auroraPage` (`CustomTransitionPage`).

---

## 2. Motion & Interaction System

- **Sliding active indicator**: `AuroraV3NavigationBar` glides a 3dp rounded top accent bar across destinations via `AnimatedAlign` (`AuroraV3Motion.easeSpatial`, 240ms), dynamically shifting color to Violet when AI Teacher is active and Deep Forest / Emerald on other tabs.
- **Spring selection feedback**: `_AuroraV3NavTile` and `_AuroraV3ExtendedRailItem` drive subtle spring scale pulses using `SpringSimulation(AuroraV3Motion.springSnappy)` on an eagerly initialized unbounded `AnimationController`.
- **Smooth icon swap**: `AnimatedSwitcher` cross-fades and subtly scales outlined ↔ rounded icons on selection.
- **Subtle haptics**: `AuroraHaptics.trigger(...)` fires `lightImpact` on the featured AI Teacher tab and `selectionClick` on standard tabs and Android back-to-Home.
- **Branch deck transitions**: `AuroraBranchDeck` applies a calm 150ms fade (0.72 → 1.0) and 5px vertical settle when switching primary tabs while pausing off-screen tickers with `TickerMode`.
- **Reduced motion & lightweight appearance**: When `settings.reduce_motion`, `settings.lightweight`, high contrast, or OS `disableAnimations` is active, all implicit containers (`AnimatedAlign`, `AnimatedContainer`, `AnimatedSwitcher`), spring controllers, `AuroraBranchDeck`, and `_auroraPage` collapse instantaneously to static `Duration.zero` widgets with zero ongoing tickers.

---

## 3. Responsive & Context-Aware Layout

| Breakpoint | Shell Chrome | Behavior |
| :--- | :--- | :--- |
| `< 600dp` (phones & compact 320–430dp) | Floating `AuroraV3NavigationBar` (`minHeight: 72dp`) | Safe-area bottom inset, soft-wrapping Bengali/200% labels (never clipped), 48dp minimum touch targets |
| `600–1119dp` (tablets) or `>= 1120dp` at large text (`>130%`) | Compact `AuroraV3NavigationRail` (`94dp`, `132dp` at large text) | Scrollable vertical column with `অধ্যায়` mark and 48×48dp minimum target floor on every destination |
| `>= 1120dp` at standard text | Extended `AuroraV3NavigationRail` (`216dp`) | `অধ্যায় Adhyay` brand mark, vertical left active bar, distinct Violet AI Teacher row |
| Keyboard open (`viewInsets.bottom > 0`) or timed exam (`/attempt/`) | Bottom bar hidden (`null`) | Composer on AI Teacher sits directly above the keyboard with zero obstruction; timed exams stay distraction-free |

---

## 4. Verification Summary

- **Formatting (`dart format --output=none --set-exit-if-changed`)**: 0 diffs across all 14 modified files.
- **Static analysis (`flutter analyze`)**: 0 issues.
- **Full non-golden regression suite (`flutter test -j 1 --exclude-tags golden`)**: **557 passed, 4 skipped (live backend tests), 0 failed** (including architecture layering, WCAG contrast, F1–F6 accessibility, 320dp/200% text scaling, offline reading, rights revocation, practice arena, and `official_books` / `connect` goldens).
- **U-02A Shell Goldens (`test/visual/aurora_v3_shell_goldens_test.dart`)**: **11 / 11 passed**.
- **Baseline Golden Audit (baselines preserved untouched)**:
  - `docs/v2/u01/screenshots/after/`: 2.17% diff on 393×852 phones and 0.69% diff on 1024×1366 tablets, strictly localized to the 4-tab → 5-tab Aurora 3.0 bar/rail upgrade and top-right Profile icon deduplication.
  - `test/visual/goldens/` (pre-U-01 legacy baselines): preserved untouched; expected diffs stem from U-01 Hind Siliguri + Aurora 3.0 Home and U-02A floating 5-tab bar.
- **Media deliverables**:
  - `docs/v2/u02a/screenshots/` (11 real-font PNG screenshots across EN/BN, Light/Dark, phone/compact/tablet/wide/keyboard-open)
  - `docs/v2/u02a/navigation_demo.mp4` (588×1278 H.264, 30fps, 5.73s, 421 KB)
  - `docs/v2/u02a/navigation_demo.gif` (392×852, 15fps, 1.0 MB)

---

## 5. Performance Observations

- Off-screen shell branches run inside `TickerMode(enabled: i == currentIndex)`, eliminating background animation work on inactive tabs.
- Under reduced motion or lightweight mode, switching tabs renders static containers instead of `AnimatedContainer` / `AnimatedAlign` / `AnimatedSwitcher`, verified to produce **0 running animations** after 0ms clock advancement.
- All tests and captures were executed single-threaded (`flutter test -j 1`) without interfering with running textbook embedding, Qdrant, AppLink, Cloudflare, or `caffeinate`.

---

## 6. Remaining Items (Scoped for Next Phases)

- `Learn`, `AI Teacher`, `Practice`, and `Profile` interior screens still use their existing pre-migration Aurora layouts (intentionally deferred to U-02B+ per phase scope).
- Legacy `test/visual/goldens/` and U-01 `docs/v2/u01/screenshots/after/` remain intentionally preserved as historical checkpoints until all primary screens finish migration.
