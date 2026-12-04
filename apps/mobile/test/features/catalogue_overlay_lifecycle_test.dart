import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/offline_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/api_client_test.dart' show FakeAdapter;
import '../helpers.dart';
import 'backend_mode_test.dart' show WidgetBackend;
import 'reader_journey_test.dart' show tapNav, tapVisible;

void main() {
  testWidgets('choosing an exact book resumes the covered Learn route', (
    tester,
  ) async {
    final storage = Directory.systemTemp.createTempSync('catalogue-overlay-');
    addTearDown(() => storage.deleteSync(recursive: true));
    final backend = WidgetBackend();
    await pumpApp(
      tester,
      apiMode: true,
      overrides: [
        authGatewayProvider.overrideWithValue(
          FakeAuthGateway(signedInAs: 'catalogue@example.test'),
        ),
        catalogueEditionProvider.overrideWithValue('demo-original-2026'),
        httpAdapterProvider.overrideWithValue(FakeAdapter(backend.handle)),
        offlineStorageProvider.overrideWithValue(storage),
      ],
    );

    await tapNav(tester, 'Learn');
    await tapVisible(tester, find.text('Choose class and subject'));
    await tester.tap(find.text('Class 6'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    final book = find.widgetWithText(
      ListTile,
      'DEMONSTRATION CONTENT - Water changes (not NCTB)',
    );
    await tester.ensureVisible(book);
    await tester.pump();
    await tester.tap(book);
    await tester.pump();
    // Complete the picker transition as a single frame to exercise the resume flush.
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Water changes (not NCTB)'), findsWidgets);
    expect(
      backend.requests
          .lastWhere((request) => request.uri.path == '/v1/catalog/books')
          .uri
          .queryParameters,
      {'grade': '6', 'medium': 'english', 'edition_id': 'demo-original-2026'},
    );

    await tapNav(tester, 'Home');
    await tapNav(tester, 'Learn');
    expect(find.textContaining('Water changes (not NCTB)'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
