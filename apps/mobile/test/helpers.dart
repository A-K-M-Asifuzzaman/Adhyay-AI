import 'package:adhyay/app/app.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const phone = Size(390, 844);
const smallPhone = Size(320, 640);
const tablet = Size(1024, 768);

void setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Pumps the real app with in-memory preferences and no network access.
Future<SharedPreferences> pumpApp(
  WidgetTester tester, {
  Size size = phone,
  Map<String, Object> prefs = const {},
  List<Override> overrides = const [],
  Future<ServiceHealth> Function()? health,
  double textScale = 1,
}) async {
  setScreen(tester, size);
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(store),
        serviceHealthProvider.overrideWith(
          (ref) =>
              health?.call() ??
              Future.value(
                const ServiceHealth(ok: true, contractVersion: '1.0.0-draft.1'),
              ),
        ),
        ...overrides,
      ],
      child: MediaQuery(
        data: MediaQueryData.fromView(
          tester.view,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: const AdhyayApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}
