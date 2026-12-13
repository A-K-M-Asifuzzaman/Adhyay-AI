// Phase 0C journey: open chapter → read → ask → inspect evidence → open its exact page.
import 'package:adhyay/app/theme/palette.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:adhyay/features/reader/presentation/source_page_screen.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

const grounded = 'আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?';
const notInBook = 'মাশরুম কীভাবে খাদ্য পায়?';
const quoteA =
    'সবুজ উদ্ভিদ আলোর শক্তি ব্যবহার করে পানি ও কার্বন ডাইঅক্সাইড থেকে গ্লুকোজ তৈরি করে।';
const quoteB =
    'আলো খুব কম হলে সালোকসংশ্লেষণ ধীর হয়ে যায়, আর অন্ধকারে তা প্রায় থেমে যায়।';

/// Text spans painted with the cited-passage highlight.
List<String> highlighted(WidgetTester tester) => [
  for (final r in tester.widgetList<RichText>(find.byType(RichText)))
    ..._spans(r.text)
        .where((s) => s.style?.backgroundColor == AdhyayPalette.light.highlight)
        .map((s) => s.text!),
];

Iterable<TextSpan> _spans(InlineSpan span) sync* {
  if (span is TextSpan) {
    if (span.text != null) yield span;
    for (final child in span.children ?? const <InlineSpan>[]) {
      yield* _spans(child);
    }
  }
}

Future<void> tapNav(WidgetTester tester, String label) async {
  await tester.tap(
    find
        .descendant(
          of: find.byWidgetPredicate(
            (w) => w is AuroraV3NavigationBar || w is AuroraV3NavigationRail,
          ),
          matching: find.text(label),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> askQuestion(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.pump();
  await tester.tap(find.byTooltip('Send question'));
  await tester.pumpAndSettle();
}

/// Replays the demo tutor but lets a test rewrite the answer it returns.
class RewritingTutor implements TutorRepository {
  // I-01B conversation/feedback/capability calls are not used here: any call fails loudly.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  RewritingTutor(this.rewrite);

  final TutorAnswer Function(TutorAnswer) rewrite;
  final _demo = DemoTutorRepository(
    () async => demoBundle,
    step: Duration.zero,
  );

  @override
  Future<TutorAnswer?> recheck(TutorAttempt attempt) async => null;

  @override
  Stream<TutorEvent> ask(TutorAttempt attempt) => _demo
      .ask(attempt)
      .map(
        (e) => e is TutorCompleted
            ? TutorCompleted(rewrite(e.answer), isMock: true)
            : e,
      );
}

/// Fails with a transport error until [online] is set.
class FlakyTutor implements TutorRepository {
  // I-01B conversation/feedback/capability calls are not used here: any call fails loudly.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  bool online = false;
  final _demo = DemoTutorRepository(
    () async => demoBundle,
    step: Duration.zero,
  );

  final attempts = <TutorAttempt>[];

  @override
  Future<TutorAnswer?> recheck(TutorAttempt attempt) async => null;

  @override
  Stream<TutorEvent> ask(TutorAttempt attempt) {
    attempts.add(attempt);
    return online
        ? _demo.ask(attempt)
        : Stream.error(
            const ApiException(ApiErrorCode.network, retryable: true),
          );
  }
}

void main() {
  testWidgets('Home → chapter → Reader opens the section with its provenance', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapVisible(tester, find.text('১.২ সালোকসংশ্লেষণ').last);
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(find.textContaining('সবুজ উদ্ভিদ আলোর শক্তি'), findsOneWidget);
    expect(find.text('Original page 2'), findsOneWidget, reason: 'page marker');
    expect(find.textContaining('Demonstration book'), findsOneWidget);
    expect(find.text('Demonstration'), findsWidgets);
  });

  testWidgets(
    'a section with only original pages shows the PDF page, not invented text',
    (tester) async {
      final pdf = FakePdfRenderer();
      await pumpApp(tester, pdf: pdf);
      await tapNav(tester, 'Learn');
      await tapVisible(tester, find.text('২.১ উদ্ভিদের অংশ ও তাদের কাজ'));
      expect(find.text('Shown on the original page'), findsOneWidget);
      expect(pdf.requests, contains(4), reason: 'table page is PDF index 4');
    },
  );

  testWidgets(
    'Reader → Ask scopes the teacher to the chapter, and Back returns to the same place',
    (tester) async {
      await pumpApp(tester, size: smallPhone);
      await tapNav(tester, 'Learn');
      await tapVisible(tester, find.text('১.৩ আলো কম হলে কী হয়'));
      final reader = find.descendant(
        of: find.byType(ReaderScreen),
        matching: find.byType(Scrollable),
      );
      await tester.drag(reader, const Offset(0, -260));
      await tester.pumpAndSettle();
      final offset = tester.state<ScrollableState>(reader).position.pixels;
      expect(offset, greaterThan(100));

      await tester.tap(find.byTooltip('Ask about this section'));
      await tester.pumpAndSettle();
      expect(
        find.text('আলো ও উদ্ভিদ: প্রদর্শনী পাঠ, উদ্ভিদের খাদ্য তৈরি'),
        findsOneWidget,
      );

      await tapVisible(tester, find.text('Back to reading'));
      // Same reader, still scrolled where the learner left it (title is above the fold).
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(tester.state<ScrollableState>(reader).position.pixels, offset);
    },
  );

  testWidgets('saved reading position resumes after a restart', (tester) async {
    await pumpApp(
      tester,
      prefs: {
        'private.demo.reader':
            '{"chapter":"demo-ch-1","section":"demo-sec-1-3","offset":120}',
      },
    );
    expect(find.text('Continue reading'), findsOneWidget);
    await tapVisible(tester, find.text('Continue'));
    final reader = find.descendant(
      of: find.byType(ReaderScreen),
      matching: find.byType(Scrollable),
    );
    expect(tester.state<ScrollableState>(reader).position.pixels, 120);
  });

  testWidgets(
    'a typed question survives tab switches but is never written to disk',
    (tester) async {
      final store = await pumpApp(
        tester,
        prefs: {'teacher.draft': 'Phase 0C draft left on the device'},
      );
      expect(
        store.getKeys(),
        isNot(contains('teacher.draft')),
        reason: 'the old device-wide draft is deleted at start-up',
      );
      await tapNav(tester, 'AI Teacher');
      await tester.enterText(find.byType(TextField), 'ক্লোরোফিল কোথায় থাকে?');
      await tapNav(tester, 'Learn');
      await tapNav(tester, 'Home');
      await tapNav(tester, 'AI Teacher');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'ক্লোরোফিল কোথায় থাকে?',
      );
      expect(
        store.getKeys().where(
          (k) => store.get(k).toString().contains('ক্লোরোফিল'),
        ),
        isEmpty,
        reason: 'question text stays in memory only',
      );

      await pumpApp(tester, prefs: {'teacher.draft': 'ক্লোরোফিল কোথায় থাকে?'});
      await tapNav(tester, 'AI Teacher');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    },
  );

  testWidgets(
    'grounded answer lists claims, numbered sources and the pages they come from',
    (tester) async {
      await pumpApp(tester);
      await tapNav(tester, 'AI Teacher');
      await askQuestion(tester, grounded);
      expect(find.text('From 2 pages of the book'), findsOneWidget);
      expect(
        find.text('Prepared demonstration answer, not generated live'),
        findsOneWidget,
      );
      expect(find.text('Sources'), findsOneWidget);
      expect(find.byType(EvidencePlate), findsNWidgets(3));
      expect(find.text('Page 2, PDF page 3'), findsOneWidget);
      expect(find.text('Page 3, PDF page 4'), findsNWidgets(2));
      expect(find.text('Evidence ID demo-cit-q2-1'), findsNothing);
      await tapVisible(tester, find.text('Read the excerpt').first);
      expect(find.text(quoteA), findsOneWidget);
      expect(find.text('Quote matches the page text'), findsNWidgets(3));
      expect(find.byTooltip('Send question'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    },
  );

  testWidgets(
    'citation A opens page A with its span highlighted; back keeps the answer',
    (tester) async {
      final pdf = FakePdfRenderer();
      await pumpApp(tester, pdf: pdf);
      await tapNav(tester, 'AI Teacher');
      await askQuestion(tester, grounded);
      await tapVisible(tester, find.text('Open page 2'));

      expect(find.byType(SourcePageScreen), findsOneWidget);
      expect(find.text('Page 2, PDF page 3'), findsOneWidget);
      expect(find.text('Evidence ID demo-cit-q2-1'), findsOneWidget);
      expect(pdf.requests.last, 2);
      expect(
        find.text('The quote matches this page\'s text exactly.'),
        findsOneWidget,
      );
      expect(highlighted(tester), everyElement(quoteA));
      expect(highlighted(tester), isNotEmpty);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Sources'), findsOneWidget);
      expect(find.text(grounded), findsOneWidget);
    },
  );

  testWidgets('citation B opens page B, not the page of citation A', (
    tester,
  ) async {
    final pdf = FakePdfRenderer();
    await pumpApp(tester, pdf: pdf);
    await tapNav(tester, 'AI Teacher');
    await askQuestion(tester, grounded);
    await tapVisible(tester, find.text('Open page 3').first);

    expect(find.text('Page 3, PDF page 4'), findsOneWidget);
    expect(pdf.requests.last, 3);
    expect(highlighted(tester), everyElement(quoteB));
    expect(highlighted(tester), isNotEmpty);
  });

  testWidgets(
    'an unverified citation is labelled and opens its page without a highlight',
    (tester) async {
      await pumpApp(
        tester,
        tutor: RewritingTutor(
          (a) => a.withCitations([
            for (final c in a.citations) c.withStatus(Citation.unverified),
          ]),
        ),
      );
      await tapNav(tester, 'AI Teacher');
      await askQuestion(tester, grounded);
      expect(find.text('Quote matches the page text'), findsNothing);
      expect(find.text('Not verified against the page'), findsNWidgets(3));

      await tapVisible(tester, find.text('Open page 2'));
      expect(
        find.text('This quote has not been verified against the page.'),
        findsOneWidget,
      );
      expect(
        find.text('The quote matches this page\'s text exactly.'),
        findsNothing,
      );
      expect(highlighted(tester), isEmpty);
    },
  );

  testWidgets(
    'a "verified" citation whose quote disagrees with the page is refused',
    (tester) async {
      await pumpApp(
        tester,
        tutor: RewritingTutor(
          (a) => a.withCitations([
            for (final c in a.citations)
              Citation(
                id: c.id,
                sourcePageId: c.sourcePageId,
                bookId: c.bookId,
                editionId: c.editionId,
                spanStart: c.spanStart + 3,
                spanEnd: c.spanEnd + 3,
                quote: c.quote,
                verificationStatus: Citation.verifiedExcerpt,
                pdfPageIndex: c.pdfPageIndex,
                printedPageLabel: c.printedPageLabel,
              ),
          ]),
        ),
      );
      await tapNav(tester, 'AI Teacher');
      await askQuestion(tester, grounded);
      await tapVisible(tester, find.text('Open page 2'));
      expect(
        find.text(
          'This quote does not match the page text, so nothing is highlighted.',
        ),
        findsOneWidget,
      );
      expect(highlighted(tester), isEmpty);
    },
  );

  testWidgets('a question the book cannot answer gets an honest abstention', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapNav(tester, 'AI Teacher');
    await askQuestion(tester, notInBook);
    expect(find.text('Your book doesn\'t answer this'), findsOneWidget);
    expect(find.text('Sources'), findsNothing);
    expect(find.text('Open page 2'), findsNothing);

    await tapVisible(tester, find.text('Edit question'));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      notInBook,
    );
  });

  testWidgets(
    'offline keeps the question and Retry answers it once back online',
    (tester) async {
      final tutor = FlakyTutor();
      await pumpApp(tester, tutor: tutor);
      await tapNav(tester, 'AI Teacher');
      await askQuestion(tester, grounded);
      expect(find.text('You seem to be offline'), findsOneWidget);
      expect(find.text(grounded), findsOneWidget);

      tutor.online = true;
      await tapVisible(tester, find.text('Try again'));
      expect(find.text('Sources'), findsOneWidget);
    },
  );

  testWidgets('the demo tutor shows each contract stage before the answer', (
    tester,
  ) async {
    await pumpApp(
      tester,
      tutor: DemoTutorRepository(
        () async => demoBundle,
        step: const Duration(milliseconds: 300),
      ),
    );
    await tapNav(tester, 'AI Teacher');
    await tester.enterText(find.byType(TextField), grounded);
    await tester.pump();
    await tester.tap(find.byTooltip('Send question'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Searching the book'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.arrow_upward),
          )
          .onPressed,
      isNull,
      reason: 'no duplicate send while a turn runs',
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Sources'), findsOneWidget);
  });

  testWidgets(
    'paragraphs with no, repeated or overlapping glossary terms all render',
    (tester) async {
      const glossary = [
        GlossaryEntry('ক্লোরোফিল', 'রঞ্জক'),
        GlossaryEntry('ক্লোরো', 'অংশ'),
        GlossaryEntry('', 'ফাঁকা'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [AdhyayPalette.light]),
          home: const Column(
            children: [
              GlossaryText('এটি অন্য একটি পাঠ।', glossary: glossary),
              GlossaryText('ক্লোরোফিল আর ক্লোরোফিল।', glossary: glossary),
              GlossaryText('', glossary: glossary),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.text('এটি অন্য একটি পাঠ।', findRichText: true),
        findsOneWidget,
      );
    },
  );
}
