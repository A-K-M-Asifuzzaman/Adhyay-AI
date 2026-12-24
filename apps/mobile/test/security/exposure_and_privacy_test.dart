// How long protected content can stay visible after access ends, measured under a
// controlled clock, and the app-switcher privacy cover. Self-authored demonstration book;
// "revoked" is the server refusing it. Measurements print as `MEASURED …` lines.
import 'dart:io';

import 'package:adhyay/app/shell.dart';
import 'package:adhyay/core/content/access_refresh.dart';
import 'package:adhyay/features/account/presentation/profile_screen.dart';
import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/backend_mode_test.dart' show ask, pumpBackend, question;
import '../features/open_session_test.dart'
    show RevocableBackend, evaporation, openSection, text;
import '../features/reader_journey_test.dart' show tapNav, tapVisible;
import '../helpers.dart' show tapReaderAction;

const step = Duration(seconds: 1);
final cover = find.byKey(const Key('privacy-cover'));

/// Advances the clock one second at a time until [gone], and returns how long it took.
Future<Duration> timeUntil(WidgetTester tester, bool Function() gone) async {
  var elapsed = Duration.zero;
  while (!gone() && elapsed < const Duration(minutes: 10)) {
    await tester.pump(step);
    elapsed += step;
  }
  await tester.pumpAndSettle();
  return elapsed;
}

/// Waits for the next periodic access check, so a revocation lands right after one: the
/// worst case for content left open.
Future<void> justAfterACheck(
  WidgetTester tester,
  RevocableBackend backend,
) async {
  // A periodic check starts by asking for the book again.
  int checks() =>
      backend.requests.where((o) => o.uri.path == '/v1/catalog/books').length;
  final before = checks();
  for (var i = 0; i < accessFreshness.inSeconds + 2; i++) {
    await tester.pump(step);
    if (checks() > before) break;
  }
  await tester.pumpAndSettle();
}

/// Every label a screen reader reaches, in its traversal order.
List<String> spokenLabels(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    node.label,
];

void lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
  for (final s in states) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

const away = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const back = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

void main() {
  test('the freshness policy is shorter and bounded', () {
    expect(accessFreshness, const Duration(minutes: 2));
    expect(accessDeadline, const Duration(seconds: 10));
  });

  group('measured exposure after access ends', () {
    testWidgets('a section left open: at most the freshness interval', (
      tester,
    ) async {
      final backend = RevocableBackend();
      await pumpBackend(tester, backend);
      await openSection(tester, 'Evaporation');
      await justAfterACheck(tester, backend);
      backend.revoked = true;
      final exposed = await timeUntil(
        tester,
        () => text(evaporation).evaluate().isEmpty,
      );
      // ignore: avoid_print
      print('MEASURED section, server answers: ${exposed.inSeconds} s');
      expect(exposed, lessThanOrEqualTo(accessFreshness + step));
    });

    testWidgets('a hanging server cannot extend it past the deadline', (
      tester,
    ) async {
      final backend = RevocableBackend();
      await pumpBackend(tester, backend);
      await openSection(tester, 'Evaporation');
      await justAfterACheck(tester, backend);
      backend.hang = true; // every request from now on never completes
      final exposed = await timeUntil(
        tester,
        () => text(evaporation).evaluate().isEmpty,
      );
      // ignore: avoid_print
      print('MEASURED section, server hangs: ${exposed.inSeconds} s');
      expect(
        exposed,
        lessThanOrEqualTo(accessFreshness + accessDeadline + step),
      );
    });

    testWidgets(
      'an external answer whose replay hangs leaves within the deadline',
      (tester) async {
        final backend = RevocableBackend()..external = true;
        await pumpBackend(tester, backend);
        await tapNav(tester, 'AI Teacher');
        await ask(tester, question);
        await justAfterACheck(tester, backend);
        backend.hang = true;
        final exposed = await timeUntil(
          tester,
          () => find.text('From 2 pages of the book').evaluate().isEmpty,
        );
        // ignore: avoid_print
        print('MEASURED external answer, server hangs: ${exposed.inSeconds} s');
        expect(
          exposed,
          lessThanOrEqualTo(accessFreshness + accessDeadline + step),
        );
        expect(find.text('Checking access to this answer…'), findsOneWidget);
        await tester.pump(accessDeadline + step);
        expect(find.text('Checking access to this answer…'), findsNothing);
        expect(find.text('From 2 pages of the book'), findsNothing);
      },
    );

    testWidgets('on resume nothing is shown before access is checked', (
      tester,
    ) async {
      final backend = RevocableBackend();
      await pumpBackend(tester, backend);
      await openSection(tester, 'Evaporation');
      lifecycle(tester, away);
      await tester.pump();
      backend.revoked = true;
      lifecycle(tester, back);
      await tester.pump();
      expect(cover, findsOneWidget, reason: 'covered until the server answers');
      await tester.pumpAndSettle();
      expect(cover, findsNothing);
      expect(text(evaporation), findsNothing);
    });

    testWidgets(
      'on resume with a hanging server the cover lifts at the deadline',
      (tester) async {
        final backend = RevocableBackend();
        await pumpBackend(tester, backend);
        await openSection(tester, 'Evaporation');
        lifecycle(tester, away);
        await tester.pump();
        backend.hang = true;
        lifecycle(tester, back);
        final covered = await timeUntil(tester, () => cover.evaluate().isEmpty);
        // ignore: avoid_print
        print('MEASURED resume cover, server hangs: ${covered.inSeconds} s');
        expect(covered, lessThanOrEqualTo(accessDeadline + step));
        expect(
          text(evaporation),
          findsNothing,
          reason: 'not confirmed: not shown',
        );
      },
    );
  });

  testWidgets('a permitted external answer survives every refresh', (
    tester,
  ) async {
    final backend = RevocableBackend()..external = true;
    await pumpBackend(tester, backend);
    await tapNav(tester, 'AI Teacher');
    await ask(tester, question);
    lifecycle(tester, back); // a resume check
    for (var i = 0; i < 3; i++) {
      await tester.pump(
        accessFreshness + accessDeadline + step,
      ); // periodic checks
    }
    await tester.pumpAndSettle();
    final replays = backend.requests.where(
      (o) => o.uri.path.endsWith('/events'),
    );
    expect(replays.length, greaterThan(2), reason: 'it was really re-checked');
    expect(find.text('From 2 pages of the book'), findsOneWidget);
  });

  group('app-switcher privacy', () {
    testWidgets('account routes cannot animate an outgoing learner surface', (
      tester,
    ) async {
      await pumpBackend(tester, RevocableBackend());
      Duration transitionOf<T extends Widget>() =>
          ModalRoute.of(tester.element(find.byType(T)))!.transitionDuration;

      await tapNav(tester, 'AI Teacher');
      await ask(tester, question);
      expect(transitionOf<AppShell>(), Duration.zero);
      await tapVisible(tester, find.byTooltip('Profile and settings'));
      expect(transitionOf<ProfileScreen>(), Duration.zero);
      await tapVisible(tester, find.text('Sign out'));
      expect(transitionOf<SignInScreen>(), Duration.zero);
      expect(find.text('From 2 pages of the book'), findsNothing);
    });

    Future<void> covers(WidgetTester tester, Finder content) async {
      expect(content, findsWidgets);
      final semantics = tester.ensureSemantics();
      await tester.pump();
      for (final state in away) {
        lifecycle(tester, [state]);
        await tester.pump();
        expect(cover, findsOneWidget, reason: '$state');
      }
      // Nothing underneath reaches a screen reader while covered: only the app's name.
      final spoken = spokenLabels(tester).where((l) => l.isNotEmpty).toList();
      expect(spoken.join(' | '), isNot(contains('Evaporation')));
      expect(spoken, contains('Adhyay'));
      semantics.dispose();
      lifecycle(tester, back);
      await tester.pumpAndSettle();
      expect(cover, findsNothing);
      expect(content, findsWidgets, reason: 'normal reading resumes');
    }

    testWidgets('the reader', (tester) async {
      await pumpBackend(tester, RevocableBackend());
      await openSection(tester, 'Evaporation');
      await covers(tester, text(evaporation));
    });

    testWidgets('the original page', (tester) async {
      await pumpBackend(tester, RevocableBackend());
      await openSection(tester, 'Evaporation');
      await tapReaderAction(tester, 'Open original page');
      await covers(tester, find.byType(Scaffold));
    });

    testWidgets('the AI Teacher and its citations', (tester) async {
      await pumpBackend(tester, RevocableBackend()..external = true);
      await tapNav(tester, 'AI Teacher');
      await ask(tester, question);
      await covers(tester, find.text('From 2 pages of the book'));
    });

    testWidgets('a transient interruption (inactive only) is covered too', (
      tester,
    ) async {
      await pumpBackend(tester, RevocableBackend());
      await openSection(tester, 'Evaporation');
      lifecycle(tester, [AppLifecycleState.inactive]);
      await tester.pump();
      expect(cover, findsOneWidget);
      lifecycle(tester, [AppLifecycleState.resumed]);
      await tester.pumpAndSettle();
      expect(cover, findsNothing);
      expect(text(evaporation), findsWidgets);
    });

    test('Android hides the Recents snapshot without blocking screenshots', () {
      final activity = Directory('android/app/src/main')
          .listSync(recursive: true)
          .whereType<File>()
          .firstWhere((f) => f.path.endsWith('MainActivity.kt'))
          .readAsStringSync();
      expect(activity, contains('setRecentsScreenshotEnabled(false)'));
      expect(activity, contains('Build.VERSION_CODES.TIRAMISU'));
      expect(activity, isNot(contains('LayoutParams.FLAG_SECURE')));
    });

    test('iOS covers the window before the switcher snapshot', () {
      final scene = File('ios/Runner/SceneDelegate.swift').readAsStringSync();
      expect(scene, contains('override func sceneWillResignActive'));
      expect(scene, contains('window.addSubview(cover)'));
      expect(scene, contains('override func sceneDidBecomeActive'));
      expect(scene, contains('privacyCover?.removeFromSuperview()'));
    });
  });
}
