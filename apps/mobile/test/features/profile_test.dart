import 'package:adhyay/core/api/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

/// Profile is reached from the profile button on every primary screen (four-tab shell).
Future<void> openProfile(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Profile and settings').first);
  await tester.pumpAndSettle();
}

ThemeMode themeMode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

void main() {
  testWidgets('theme choice applies immediately and persists', (tester) async {
    final prefs = await pumpApp(tester);
    await openProfile(tester);
    expect(themeMode(tester), ThemeMode.system);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(themeMode(tester), ThemeMode.dark);
    expect(prefs.getString('settings.theme_mode'), 'dark');
  });

  testWidgets('saved theme is restored on launch', (tester) async {
    await pumpApp(tester, prefs: {'settings.theme_mode': 'light'});
    expect(themeMode(tester), ThemeMode.light);
  });

  testWidgets('language switch re-renders the app in Bangla and back', (
    tester,
  ) async {
    final prefs = await pumpApp(tester);
    await openProfile(tester);
    await tester.ensureVisible(find.text('বাংলা'));
    await tester.tap(find.text('বাংলা'));
    await tester.pumpAndSettle();
    expect(find.text('প্রোফাইল'), findsWidgets);
    expect(prefs.getString('settings.locale'), 'bn');

    await tester.tap(find.text('ডিভাইস'));
    await tester.pumpAndSettle();
    expect(prefs.getString('settings.locale'), isNull);
  });

  testWidgets('service status reports a live connection', (tester) async {
    await pumpApp(tester);
    await openProfile(tester);
    await tester.scrollUntilVisible(
      find.text('Connected · API 1.0.0-draft.1'),
      200,
    );
    expect(find.text('Connected · API 1.0.0-draft.1'), findsOneWidget);
  });

  testWidgets('service status shows a retryable offline error', (tester) async {
    var calls = 0;
    await pumpApp(
      tester,
      health: () async {
        calls++;
        throw const ApiException(ApiErrorCode.network, retryable: true);
      },
    );
    await openProfile(tester);
    final message = find.text(
      'Can’t reach Adhyay. Check your internet connection.',
    );
    await tester.scrollUntilVisible(message, 200);
    expect(message, findsOneWidget);
    final before = calls;
    final retry = find.text('Try again').hitTestable();
    await tester.scrollUntilVisible(retry, 180);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(calls, before + 1);
  });
}
