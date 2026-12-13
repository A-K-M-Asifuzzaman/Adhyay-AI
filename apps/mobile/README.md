# Adhyay mobile (Flutter)

Android/iOS client for Adhyay. Phase 0C adds the Living Atlas journey on top of S1: open a chapter, read it, ask the AI teacher, inspect cited evidence and open the exact original PDF page. By default it runs on a bundled, self-authored **demonstration book** (not an NCTB textbook) and a deterministic demonstration tutor; both are labelled in the UI and neither is live AI. Sign-in and practice arrive in later slices.

## Stack

| Concern | Choice |
|---|---|
| Framework | Flutter 3.44 / Dart 3.12 |
| State | Riverpod 3 (`flutter_riverpod`), used everywhere |
| Routing | `go_router` 18, `StatefulShellRoute.indexedStack` (each tab keeps its own stack) |
| HTTP | Dio 5 behind `core/api/api_client.dart` (typed v1 envelope + `ApiException`) |
| Local settings | `shared_preferences` (theme, language) |
| i18n | `flutter_localizations` + ARB (`lib/l10n/app_en.arb`, `app_bn.arb`) |
| Fonts | Inter + Noto Sans Bengali for UI, Tiro Bangla for headings and reading, bundled (SIL OFL 1.1, listed on the in-app licences page) |
| Original pages | Platform PDF engines over the `adhyay/pdf` channel (PDFKit on iOS, `PdfRenderer` on Android), one page at a time |

## Layout

```text
lib/
  app/        app.dart, router.dart, shell.dart, theme/ (palette tokens, ThemeData)
  core/       api/ (Dio client, envelope, errors, SSE), content/ (models, repositories,
              code-point spans and evidence check, PDF page renderer), settings/
  features/   home (Atlas map), curriculum (Learn), reader (reader, original page),
              tutor (AI Teacher: data, controller, screen), practice, account (Profile)
  shared/     widgets/ (AdhyayButton, AdhyayCard, AdhyayTextField, SectionHeader,
              EmptyState, ErrorState, LoadingState, AsyncValueView, TabPage)
  l10n/       ARB sources; generated/ is produced by `flutter gen-l10n`
```

## Design system

Daylight (light) and Night Sky (dark) live in `lib/app/theme/palette.dart` as a `ThemeExtension`, using the Living Atlas semantic colours (monsoon paper, river teal, shapla pink for source marks). Widgets read `context.palette` and never use raw hex values. `test/theme/contrast_test.dart` enforces WCAG contrast: 4.5:1 for text and 3:1 for component boundaries. Rules that come out of it:

- Science teal is for illustrations and charts only, never body text.
- Accent-coloured text uses `actionInk`; `action` is a fill.

Text follows the operating-system size. Display and headline styles stop growing at 1.5x (`headingScaler`); reading text, labels and controls always take the full factor.

Spacing uses a 4px scale (`Space`), touch targets are at least 48dp, and content is capped at 720dp on tablets. Four primary destinations (Home, Learn, AI Teacher, Practice); Profile opens from the profile button on each of them. From 600dp wide the bottom bar becomes a navigation rail. Motion uses `motion(context)`, which drops to zero when the OS requests reduced motion.

## Run

```sh
flutter pub get
flutter run                                   # bundled demonstration book, no network
```

Against the local backend (see the root README for starting it and the Firebase Auth Emulator on loopback):

```sh
adb reverse tcp:8000 tcp:8000 && adb reverse tcp:9099 tcp:9099   # Android only
flutter run \
  --dart-define=ADHYAY_DATA_SOURCE=api \
  --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 \
  --dart-define=ADHYAY_EDITION_ID=demo-original-2026
```

Debug builds talk to `http://127.0.0.1:8000` on every platform (`ADHYAY_API_BASE_URL` overrides it); the backend accepts only loopback peers, so Android reaches it through `adb reverse`, not `10.0.2.2`. Sign-in uses Firebase email/password. The Auth Emulator is honoured only in debug and profile builds, only on a loopback host and a `demo-` project; release builds ignore it, and no production Firebase project is configured yet, so a release build reports sign-in as unavailable. Accounts created against the emulator are throwaway test accounts.

The app never holds an AI provider key and never calls a model provider; every AI feature goes through the Adhyay API (ADR 0003 on the design branch). The demonstration book is generated, PDF and fixtures together, by `tool/demo_content/build_demo_textbook.py`.

Release builds accept only an `https://` origin; without one, the app reports that no server is configured. Debug-only cleartext is limited to local networking: `NSAllowsLocalNetworking` on iOS, and the debug manifest on Android.

Deep links: `adhyay://app/home|learn|teacher|practice|profile`, plus `learn/chapter/<id>/section/<id>`, `learn/page/<id>` and `teacher/source/<citation-id>`.

## Test

```sh
flutter analyze
flutter test                                   # unit, widget, journey, accessibility and golden tests
flutter test integration_test -d <device-id>   # on-device shell and reader-to-evidence journeys
tool/capture_screenshots.sh <simulator-udid> docs-out/ [integration_test/<file>]   # saves simulator frames
```

`test/core/api_client_test.dart` decodes the shared contract fixtures in `../../contracts/examples`, so client parsing breaks if the API contract changes.

Goldens in `test/visual/goldens` are compared, not regenerated: inspect the images before running `--update-goldens`. Their page images are the demo PDF rasterised once with PDFKit (`test/fixtures/pdf_pages`).

**Canonical golden environment: the CI `macos-15` runner** (Flutter 3.44.6). Text rasterization differs slightly between macOS versions, so a newer Mac can show differences of up to about 0.5% on goldens that pass in CI. CI is the gate, and no tolerance is applied. To change baselines, push the change to a `feature/**` or `fix/**` branch whose name ends in `/golden-baselines`. The `golden-baselines` job renders every golden on that runner and uploads the changed files. Review them, then commit them.
