# Adhyay mobile (Flutter)

Android/iOS client for Adhyay. S1 status: the app shell, design system and API client are in place. Sign-in, the textbook catalogue, the reader, the tutor and practice arrive in later slices. Those tabs show honest empty states, never sample content.

## Stack

| Concern | Choice |
|---|---|
| Framework | Flutter 3.44 / Dart 3.12 |
| State | Riverpod 3 (`flutter_riverpod`), used everywhere |
| Routing | `go_router` 18, `StatefulShellRoute.indexedStack` (each tab keeps its own stack) |
| HTTP | Dio 5 behind `core/api/api_client.dart` (typed v1 envelope + `ApiException`) |
| Local settings | `shared_preferences` (theme, language) |
| i18n | `flutter_localizations` + ARB (`lib/l10n/app_en.arb`, `app_bn.arb`) |
| Fonts | Inter + Noto Sans Bengali, bundled (SIL OFL 1.1, listed on the in-app licences page) |

## Layout

```text
lib/
  app/        app.dart, router.dart, shell.dart, theme/ (palette tokens, ThemeData)
  core/       api/ (Dio client, envelope, errors), settings/
  features/   home, curriculum (Learn), tutor (AI Teacher), practice, account (Profile)
  shared/     widgets/ (AdhyayButton, AdhyayCard, AdhyayTextField, SectionHeader,
              EmptyState, ErrorState, LoadingState, AsyncValueView, TabPage)
  l10n/       ARB sources; generated/ is produced by `flutter gen-l10n`
```

## Design system

Daylight Scholar (light) and Night Sky (dark) live in `lib/app/theme/palette.dart` as a `ThemeExtension`. Widgets read `context.palette` and never use raw hex values. `test/theme/contrast_test.dart` enforces WCAG contrast: 4.5:1 for text and 3:1 for component boundaries. Rules that come out of it:

- Science teal is for illustrations and charts only, never body text.
- Action-violet text sits on canvas or surface only, never on the muted fill.

Spacing uses a 4px scale (`Space`), touch targets are at least 48dp, and content is capped at 720dp on tablets. From 600dp wide the bottom bar becomes a navigation rail. Motion uses `motion(context)`, which drops to zero when the OS requests reduced motion.

## Run

```sh
flutter pub get
flutter run                                   # debug: talks to http://127.0.0.1:8000 (iOS)
                                              # or http://10.0.2.2:8000 (Android emulator)
flutter run --dart-define=ADHYAY_API_BASE_URL=https://api.example.org   # any other origin
```

Start the API first: from the repo root run `make migrate && make api`. Release builds accept only an `https://` origin; without one, the app reports that no server is configured. Debug-only cleartext is limited to local networking: `NSAllowsLocalNetworking` on iOS, and the debug manifest on Android.

Deep links: `adhyay://app/home|learn|teacher|practice|profile`.

## Test

```sh
flutter analyze
flutter test                                   # unit + widget tests
flutter test integration_test -d <device-id>   # on-device journey through all tabs, both themes
tool/capture_screenshots.sh <simulator-udid> docs-out/   # same journey, saves simulator screenshots
```

`test/core/api_client_test.dart` decodes the shared contract fixtures in `../../contracts/examples`, so client parsing breaks if the API contract changes.
