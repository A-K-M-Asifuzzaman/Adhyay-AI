// Phase 0F/0H F05: an answer's citation keeps its own immutable source identity after the
// learner chooses another class. The first test is the Phase 0H probe
// (phase0h_source_test.dart) unchanged in substance.
import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backend_mode_test.dart';
import 'reader_journey_test.dart' show tapNav;

const waterTitle = 'DEMONSTRATION CONTENT - Water changes (not NCTB)';
const unavailableClass = CatalogueSelection(
  grade: 7,
  medium: 'english',
  subjectId: 'demo-science',
);

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AdhyayApp)));

void main() {
  testWidgets(
    'a citation from the earlier class still opens, matched, after switching to an unavailable class',
    (tester) async {
      final backend = WidgetBackend();
      await pumpBackend(tester, backend);
      await tapNav(tester, 'AI Teacher');
      await ask(tester, question);
      final c = containerOf(tester);
      c.read(catalogueSelectionProvider.notifier).choose(unavailableClass);
      await tester.pumpAndSettle();
      c
          .read(routerProvider)
          .push(Routes.citation('demo-r1-cite-1-evaporation'));
      await tester.pumpAndSettle();

      final lookup = backend.requests.lastWhere(
        (o) => o.uri.path.contains('/citations/'),
      );
      expect(
        lookup.uri.queryParameters['revision_id'],
        'demo-water-r1',
        reason: 'resolved by the answer\'s own revision, not the new class',
      );
      expect(
        find.text("The quote matches this page's text exactly."),
        findsOneWidget,
      );
      expect(
        find.text(waterTitle),
        findsOneWidget,
        reason: 'its own book, by name',
      );
      expect(find.textContaining('revision demo-water-r1'), findsOneWidget);
    },
  );

  testWidgets('back in the Teacher, the old answer keeps naming its own book', (
    tester,
  ) async {
    final backend = WidgetBackend();
    await pumpBackend(tester, backend);
    await tapNav(tester, 'AI Teacher');
    await ask(tester, question);
    containerOf(
      tester,
    ).read(catalogueSelectionProvider.notifier).choose(unavailableClass);
    await tester.pumpAndSettle();
    expect(find.text('From 2 pages of the book'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(EvidencePlate),
        matching: find.text(waterTitle),
      ),
      findsNWidgets(2),
    );
    // The current class has no book: that is said plainly, with a way to change it.
    expect(find.text("This book isn't available"), findsOneWidget);
    expect(find.text('Change class or subject'), findsOneWidget);
  });

  testWidgets(
    'a deep link with no answer resolves without the selected class',
    (tester) async {
      final backend = WidgetBackend();
      await pumpBackend(tester, backend);
      containerOf(
        tester,
      ).read(catalogueSelectionProvider.notifier).choose(unavailableClass);
      await tester.pumpAndSettle();
      containerOf(tester)
          .read(routerProvider)
          .push(Routes.citation('demo-r1-cite-2-condensation'));
      await tester.pumpAndSettle();
      final lookup = backend.requests.lastWhere(
        (o) => o.uri.path.contains('/citations/'),
      );
      expect(
        lookup.uri.queryParameters.containsKey('revision_id'),
        isFalse,
        reason: 'the contract resolves a single approved revision',
      );
      expect(
        find.text("The quote matches this page's text exactly."),
        findsOneWidget,
      );
      expect(find.text(waterTitle), findsNothing, reason: 'no book is guessed');
      expect(find.text('demo-water'), findsOneWidget, reason: 'its id instead');
    },
  );

  testWidgets(
    'an open section of the earlier book is not shown under the new class',
    (tester) async {
      final backend = WidgetBackend();
      await pumpBackend(tester, backend);
      final c = containerOf(tester);
      c
          .read(routerProvider)
          .go(Routes.section('demo-r1-changes', 'demo-r1-section-0'));
      await tester.pumpAndSettle();
      expect(find.text('Evaporation'), findsWidgets);
      c.read(catalogueSelectionProvider.notifier).choose(unavailableClass);
      await tester.pumpAndSettle();
      expect(find.textContaining('changes liquid water'), findsNothing);
      expect(
        find.byType(FilledButton),
        findsWidgets,
        reason: 'a way out is offered',
      );
    },
  );
}
