// Aurora 3.0 (U-02E) Launch, Welcome, Authentication, Onboarding & Profile screenshots.
// Rendered by Flutter with the real bundled Inter + Hind Siliguri + Noto Sans Bengali +
// TiroBangla fonts. All captures here are fixture-driven demonstrations (no real
// production Firebase credentials or private learner data).
//
//   flutter test -j 1 --update-goldens test/visual/aurora_v3_u02e_goldens_test.dart
//   flutter test -j 1 test/visual/aurora_v3_u02e_goldens_test.dart
@Tags(['golden'])
library;

import 'dart:async';

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/startup.dart';
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/connect/connect_repository.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/core/study/learning_repository.dart';
import 'package:adhyay/features/account/presentation/onboarding_screen.dart';
import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../features/backend_mode_test.dart' show WidgetBackend, selection;
import '../features/practice_test.dart' show tapNav;
import '../helpers.dart';
import 'journey_goldens_test.dart' show loadFonts;

const _out = '../../../../docs/v2/u02e/screenshots';

const _phone = Size(393, 852);
const _compact = Size(360, 800);
const _tablet = Size(1366, 1024);

final _analyticsFixture = Analytics.fromJson({
  'practice_minutes': 42,
  'review_minutes': 18,
  'chapters_completed': 4,
  'answered': 34,
  'correct': 26,
  'by_kind': {
    'mcq': [14, 12],
  },
  'attempts': <Object?>[],
  'mastery': <Object?>[],
  'weekly': <Object?>[],
  'next_activity': null,
  'reading_time_measured': false,
});

const _notProvisionedConnect = ConnectStatus(
  receiving: false,
  sending: false,
  shortCode: null,
  keyword: null,
  ussdCode: null,
  lastAcceptance: null,
  lastInbound: null,
  commands: ['HELP'],
  phones: [],
);

const _sampleBooks = [
  Book(
    id: 'sci-7',
    title: 'Science — Class 7',
    editionId: 'nctb-2026',
    editionYear: 2026,
    grades: [7],
    subjectId: 'science',
    medium: 'english',
    provenanceStatus: 'mock',
    rightsStatus: 'open',
    revisionId: 'sci-7-r1',
  ),
  Book(
    id: 'math-7',
    title: 'Mathematics — Class 7',
    editionId: 'nctb-2026',
    editionYear: 2026,
    grades: [7],
    subjectId: 'mathematics',
    medium: 'english',
    provenanceStatus: 'mock',
    rightsStatus: 'open',
    revisionId: 'math-7-r1',
  ),
  Book(
    id: 'bgs-7',
    title: 'Bangladesh & Global Studies — Class 7',
    editionId: 'nctb-2026',
    editionYear: 2026,
    grades: [7],
    subjectId: 'bgs',
    medium: 'english',
    provenanceStatus: 'mock',
    rightsStatus: 'open',
    revisionId: 'bgs-7-r1',
  ),
];

Future<void> _pumpStandalone(
  WidgetTester tester,
  Widget child, {
  Size size = _phone,
  double dpr = 2,
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
  Map<String, Object> prefsMap = const {},
  List<Object> overrides = const [],
}) async {
  tester.view
    ..physicalSize = size * dpr
    ..devicePixelRatio = dpr;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues(prefsMap);
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        ...overrides.cast(),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(brightness),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _pumpSignedInProfile(
  WidgetTester tester, {
  Size size = _phone,
  double dpr = 2,
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
}) async {
  final backend = WidgetBackend();
  final auth = FakeAuthGateway(signedInAs: 'student@adhyay.edu.bd');
  await pumpApp(
    tester,
    apiMode: true,
    size: size,
    dpr: dpr,
    prefs: {
      'private.uid-student@adhyay.edu.bd.catalogue': selection,
      'settings.locale': locale.languageCode,
      'settings.theme_mode': brightness == Brightness.dark ? 'dark' : 'light',
    },
    overrides: [
      authGatewayProvider.overrideWithValue(auth),
      catalogueEditionProvider.overrideWithValue('demo-original-2026'),
      httpAdapterProvider.overrideWithValue(FakeAdapter(backend.handle)),
      analyticsProvider.overrideWith((ref) async => _analyticsFixture),
      connectStatusProvider.overrideWith((ref) async => _notProvisionedConnect),
    ],
  );
  await tapNav(tester, locale.languageCode == 'bn' ? 'প্রোফাইল' : 'Profile');
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts);

  testWidgets('01 Application launch (en light)', (tester) async {
    tester.view
      ..physicalSize = _phone * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final pending = Completer<Widget>();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: AppStartup(initialize: () => pending.future),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(
      find.byType(AppStartup),
      matchesGoldenFile('$_out/01_app_launch_en_light_393x852.png'),
    );
  });

  testWidgets('02 Welcome experience (en light)', (tester) async {
    await _pumpStandalone(
      tester,
      const StudentOnboardingScreen(initialStep: 0),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/02_welcome_experience_en_light_393x852.png'),
    );
  });

  testWidgets('03 Sign-in (en light)', (tester) async {
    final auth = FakeAuthGateway(signedInAs: null);
    await _pumpStandalone(
      tester,
      const SignInScreen(),
      overrides: [authGatewayProvider.overrideWithValue(auth)],
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/03_sign_in_en_light_393x852.png'),
    );
  });

  testWidgets('04 Registration flow (en light)', (tester) async {
    final auth = FakeAuthGateway(signedInAs: null);
    await _pumpStandalone(
      tester,
      const SignInScreen(initialCreateMode: true),
      overrides: [authGatewayProvider.overrideWithValue(auth)],
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/04_registration_flow_en_light_393x852.png'),
    );
  });

  testWidgets('05 Authentication error state (en light)', (tester) async {
    final auth = FakeAuthGateway(signedInAs: null);
    await _pumpStandalone(
      tester,
      const SignInScreen(),
      overrides: [authGatewayProvider.overrideWithValue(auth)],
    );
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'student@adhyay.edu.bd',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'wrong');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('don\'t match an account'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/05_auth_error_state_en_light_393x852.png'),
    );
  });

  testWidgets('06 Language selection (en light)', (tester) async {
    await _pumpStandalone(
      tester,
      const StudentOnboardingScreen(initialStep: 1),
      prefsMap: {'settings.locale': 'bn'},
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/06_language_selection_en_light_393x852.png'),
    );
  });

  testWidgets('07 Class selection (en light)', (tester) async {
    await _pumpStandalone(
      tester,
      const StudentOnboardingScreen(initialStep: 2),
      overrides: [
        gradesProvider.overrideWith((ref) async => const [6, 7, 8, 9, 10]),
      ],
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/07_class_selection_en_light_393x852.png'),
    );
  });

  testWidgets('08 Curriculum selection (en light)', (tester) async {
    await _pumpStandalone(
      tester,
      const StudentOnboardingScreen(initialStep: 3),
      overrides: [
        editionsProvider.overrideWith(
          (ref) async => const [(id: 'nctb-2026', year: 2026)],
        ),
        catalogueEditionProvider.overrideWithValue('nctb-2026'),
        catalogueBooksProvider((
          grade: 7,
          medium: 'bangla',
          edition: 'nctb-2026',
        )).overrideWith((ref) async => _sampleBooks),
      ],
    );
    await tester.tap(find.text('Science — Class 7'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/08_curriculum_selection_en_light_393x852.png'),
    );
  });

  testWidgets('09 Student profile hero (en light)', (tester) async {
    await _pumpSignedInProfile(tester);
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/09_student_profile_en_light_393x852.png'),
    );
  });

  testWidgets('10 Learning preferences (en light)', (tester) async {
    await _pumpSignedInProfile(tester);
    await Scrollable.ensureVisible(
      tester.element(find.text('Learning')),
      alignment: 0.04,
      duration: Duration.zero,
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/10_learning_preferences_en_light_393x852.png'),
    );
  });

  testWidgets('11 Appearance settings (en light)', (tester) async {
    await _pumpSignedInProfile(tester);
    await Scrollable.ensureVisible(
      tester.element(find.text('Appearance')),
      alignment: 0.04,
      duration: Duration.zero,
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/11_appearance_settings_en_light_393x852.png'),
    );
  });

  testWidgets('12 Accessibility settings (en light)', (tester) async {
    await _pumpSignedInProfile(tester);
    await Scrollable.ensureVisible(
      tester.element(find.text('Accessibility')),
      alignment: 0.04,
      duration: Duration.zero,
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/12_accessibility_settings_en_light_393x852.png'),
    );
  });

  testWidgets('13 Privacy & connectivity settings (en light)', (tester) async {
    await _pumpSignedInProfile(tester);
    await Scrollable.ensureVisible(
      tester.element(find.text('Data & privacy')),
      alignment: 0.04,
      duration: Duration.zero,
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/13_privacy_settings_en_light_393x852.png'),
    );
  });

  testWidgets('14 Bangla dark mode profile (bn dark)', (tester) async {
    await _pumpSignedInProfile(
      tester,
      brightness: Brightness.dark,
      locale: const Locale('bn'),
    );
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/14_bangla_dark_mode_393x852.png'),
    );
  });

  testWidgets('15 Compact phone sign-in (360x800)', (tester) async {
    final auth = FakeAuthGateway(signedInAs: null);
    await _pumpStandalone(
      tester,
      const SignInScreen(),
      size: _compact,
      overrides: [authGatewayProvider.overrideWithValue(auth)],
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/15_compact_phone_360x800.png'),
    );
  });

  testWidgets('16 Tablet profile & settings workspace (1366x1024)', (
    tester,
  ) async {
    await _pumpSignedInProfile(tester, size: _tablet, dpr: 1);
    await expectLater(
      find.byType(AdhyayApp),
      matchesGoldenFile('$_out/16_tablet_layout_1366x1024.png'),
    );
  });
}
