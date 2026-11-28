// Phase 0D probes 18 and 19, ported from the verbatim copies in
// the original audit reproduction (only the repository interface was updated).
import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

/// Fails the first book lookup, then behaves like the demo repository.
class Flaky implements ContentRepository {
  final delegate = DemoContentRepository(() => Future.value(demoBundle));
  int calls = 0;

  @override
  Future<Book> activeBook() async {
    calls++;
    if (calls == 1) throw const ApiException(ApiErrorCode.network);
    return delegate.activeBook();
  }

  @override
  Future<List<Chapter>> chapters(String id, String? r) =>
      delegate.chapters(id, r);
  @override
  Future<List<Section>> sections(String id, String? r) =>
      delegate.sections(id, r);
  @override
  Future<SourcePage> page(String id, String? r) => delegate.page(id, r);
  @override
  Future<Citation> citation(String id, String? r) => delegate.citation(id, r);
  @override
  Future<Uint8List> sourcePdf(String path) => delegate.sourcePdf(path);
  @override
  Future<List<GlossaryEntry>> glossary() => delegate.glossary();
}

void main() {
  testWidgets('18: Try again retries the failed upstream book request', (
    tester,
  ) async {
    final repo = Flaky();
    await pumpApp(
      tester,
      overrides: [contentRepositoryProvider.overrideWithValue(repo)],
    );
    expect(repo.calls, 1);
    // The error card sits below the Home intro; scroll to it as a learner would.
    await tester.ensureVisible(find.text('Try again'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(repo.calls, 2);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('19: another section starts at its own scroll position', (
    tester,
  ) async {
    await pumpApp(tester, size: smallPhone);
    final router = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    ).read(routerProvider);
    router.go(Routes.section('demo-ch-1', 'demo-sec-1-2'));
    await tester.pumpAndSettle();
    Finder scroll() => find
        .descendant(
          of: find.byType(ReaderScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.drag(scroll(), const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(scroll()).position.pixels,
      greaterThan(100),
    );
    router.go(Routes.section('demo-ch-1', 'demo-sec-1-3'));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(scroll()).position.pixels, 0);
  });
}
