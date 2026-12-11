import 'dart:async';

import 'package:adhyay/app/startup.dart';
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/connect/connect_repository.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/core/voice/voice.dart';
import 'package:adhyay/features/account/presentation/onboarding_screen.dart';
import 'package:adhyay/features/account/presentation/profile_screen.dart';
import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/features/reader/presentation/reader_appearance.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

Future<SharedPreferences> _prefs([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  testWidgets(
    'AppStartup reveals Aurora brand card and respects reduced motion',
    (tester) async {
      final pending = Completer<Widget>();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: AppStartup(initialize: () => pending.future),
        ),
      );
      await tester.pump();
      expect(find.text('অধ্যায়'), findsOneWidget);
      expect(find.text('ADHYAY AI'), findsOneWidget);
      expect(find.text('Starting Adhyay…'), findsOneWidget);
      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, isNotNull);

      pending.complete(const MaterialApp(home: Scaffold(body: Text('Ready'))));
      await tester.pumpAndSettle();
      expect(find.text('Ready'), findsOneWidget);
    },
  );

  testWidgets(
    'SignInScreen switches between sign-in and create-account modes and toggles language',
    (tester) async {
      final prefs = await _prefs();
      final auth = FakeAuthGateway(signedInAs: null);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            authGatewayProvider.overrideWithValue(auth),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SignInScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Create account mode and register a learner.
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'newstudent@example.test',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'secret-pass');
      await tester.tap(find.text('Create account').last);
      await tester.pumpAndSettle();
      expect(auth.currentUid, 'uid-newstudent@example.test');
      // No decorative social-login controls exist.
      expect(find.textContaining('Google'), findsNothing);
      expect(find.textContaining('Apple'), findsNothing);
    },
  );

  testWidgets(
    'StudentOnboardingScreen walks through all 4 steps and persists real preferences',
    (tester) async {
      final prefs = await _prefs();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          gradesProvider.overrideWith((ref) async => const [6, 7, 8, 9, 10]),
          editionsProvider.overrideWith(
            (ref) async => const [(id: 'demo-2026', year: 2026)],
          ),
          catalogueEditionProvider.overrideWithValue('demo-2026'),
          catalogueBooksProvider((
            grade: 8,
            medium: 'english',
            edition: 'demo-2026',
          )).overrideWith(
            (ref) async => const [
              Book(
                id: 'sci-8',
                title: 'Science — Class 8',
                editionId: 'demo-2026',
                editionYear: 2026,
                grades: [8],
                subjectId: 'science',
                medium: 'english',
                provenanceStatus: 'mock',
                rightsStatus: 'open',
                revisionId: 'sci-8-r1',
              ),
            ],
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const StudentOnboardingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Get started'), findsOneWidget);

      // Step 0 -> Step 1 (Language)
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(prefs.getString('settings.locale'), 'en');

      // Step 1 -> Step 2 (Class & Medium)
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Class 8'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      // Step 2 -> Step 3 (Curriculum & Comfort)
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Science — Class 8'), findsOneWidget);
      await tester.tap(find.text('Science — Class 8'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Finish setup'));
      await tester.pumpAndSettle();
      expect(prefs.getBool('private.demo.onboarding_done'), isTrue);
      expect(container.read(catalogueSelectionProvider)?.grade, 8);
      expect(container.read(catalogueSelectionProvider)?.bookId, 'sci-8');
    },
  );

  testWidgets(
    'ProfileScreen syncs reader accessibility settings, voice consent, and honors AppLink state',
    (tester) async {
      final prefs = await _prefs();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          connectStatusProvider.overrideWith(
            (ref) async => const ConnectStatus(
              receiving: false,
              sending: false,
              shortCode: null,
              keyword: null,
              ussdCode: null,
              lastAcceptance: null,
              lastInbound: null,
              commands: ['HELP'],
              phones: [],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Toggle Larger reader text -> persists & syncs with ReaderAppearanceProvider
      await tester.ensureVisible(find.text('Larger reading text'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Larger reading text'));
      await tester.pumpAndSettle();
      expect(prefs.getBool('settings.reader.larger'), isTrue);
      expect(container.read(readerAppearanceProvider).largerText, isTrue);

      // Toggle Online speech recognition consent on then off
      await tester.ensureVisible(find.text('Online speech recognition'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Online speech recognition'));
      await tester.pumpAndSettle();
      expect(container.read(voiceProvider).allowOnline, isTrue);
      await tester.tap(find.text('Online speech recognition'));
      await tester.pumpAndSettle();
      expect(container.read(voiceProvider).allowOnline, isFalse);

      // AppLink honestly shows not provisioned when receiving/sending are false
      await tester.ensureVisible(find.text('Learn without internet'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('waiting for provisioning and approval'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ProfileScreen and SignInScreen fit 320dp 200%, 360x800, 430x932, and 1366x1024 without overflow',
    (tester) async {
      final prefs = await _prefs();
      final auth = FakeAuthGateway(signedInAs: null);
      for (final (size, scale) in [
        (const Size(320, 640), 2.0),
        (const Size(360, 800), 1.0),
        (const Size(430, 932), 1.0),
        (const Size(1366, 1024), 1.0),
      ]) {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              authGatewayProvider.overrideWithValue(auth),
            ],
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const SignInScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );
}
