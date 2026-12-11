// Rights-aware source credit: the rules, the credit line itself, and the reader and
// citation journeys against the captured backend re-labelled as an external source.
// Every "external" record here is the self-authored demonstration book with test wording;
// no real rights holder or textbook text is represented.
import 'dart:convert';

import 'package:adhyay/app/theme/palette.dart';
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/core/content/source_credit.dart';
import 'package:adhyay/features/reader/presentation/reader_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:adhyay/shared/widgets/source_credit.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'backend_mode_test.dart' show WidgetBackend, ask, pumpBackend, question;
import 'reader_journey_test.dart' show tapNav, tapVisible;

const credit = 'Test rights holder (test wording only), used with permission.';

/// The captured demonstration backend, re-labelled as an external source: every record
/// says `official_pdf` and carries [attribution] (or none).
class ExternalBackend extends WidgetBackend {
  ExternalBackend({this.attribution = credit});

  final String? attribution;

  /// While set, pages and citations are refused (permission revoked or expired).
  bool revoked = false;

  @override
  Future<ResponseBody> handle(RequestOptions o) async {
    final path = o.uri.path;
    if (revoked && (path.contains('/pages/') || path.contains('/citations/'))) {
      requests.add(o);
      return ResponseBody.fromString(
        jsonEncode({
          'status': 'error',
          'request_id': 'r',
          'error': {'code': 'not_found', 'retryable': false},
        }),
        404,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    final body = await super.handle(o);
    final bytes = await body.stream.fold<List<int>>([], (a, b) => a..addAll(b));
    final text = utf8
        .decode(bytes)
        .replaceAll('"synthetic_fixture"', '"official_pdf"')
        .replaceAll(
          '"provenance_status":"mock"',
          '"provenance_status":"unverified"',
        )
        .replaceAll('"rights_status":"synthetic"', '"rights_status":"unknown"')
        .replaceAll(
          '"attribution":null',
          '"attribution":${jsonEncode(attribution)}',
        );
    return ResponseBody.fromString(
      text,
      body.statusCode,
      headers: body.headers,
    );
  }
}

Finder creditText() => find.textContaining(credit, findRichText: true);

void main() {
  group('rules', () {
    test('demonstration, credited or unavailable', () {
      expect(
        creditFor(sourceKind: 'synthetic_fixture', attribution: null),
        Credit.demonstration,
      );
      expect(
        creditFor(sourceKind: 'official_pdf', attribution: credit),
        Credit.credited,
      );
      for (final bad in [null, '', '   ', 'bell\u0007', 'x' * 501]) {
        expect(
          creditFor(sourceKind: 'official_pdf', attribution: bad),
          Credit.unavailable,
          reason: 'external text without a valid credit is never shown',
        );
      }
      // A record with no kind is demonstration only inside a known demonstration book.
      expect(
        creditFor(sourceKind: null, attribution: null, demonstrationBook: true),
        Credit.demonstration,
      );
      expect(
        creditFor(sourceKind: null, attribution: null),
        Credit.unavailable,
      );
    });

    test('no page image for an external page whose PDF is not permitted', () {
      SourcePage page(String kind, String? path) => SourcePage(
        id: 'p',
        bookId: 'b',
        editionId: 'e',
        originalText: 't',
        provenanceStatus: 'unverified',
        sourceKind: kind,
        pdfAssetPath: path,
      );
      expect(pdfPermitted(page('official_pdf', null)), isFalse);
      expect(pdfPermitted(page('official_pdf', '/v1/x.pdf')), isTrue);
      expect(pdfPermitted(page('synthetic_fixture', null)), isTrue);
    });
  });

  group('the credit line', () {
    Future<void> show(
      WidgetTester tester,
      String text, {
      Brightness brightness = Brightness.light,
      Locale locale = const Locale('en'),
      double scale = 1,
      Size size = phone,
    }) async {
      setScreen(tester, size);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(brightness),
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: SourceCredit(text),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    final long = List.filled(
      12,
      'Reproduced with the permission of the test rights holder.',
    ).join(' ');
    const bangla = 'পরীক্ষার জন্য লেখা স্বীকৃতি, অনুমতিসহ ব্যবহৃত।';

    for (final (name, text, brightness, locale, scale, size) in [
      ('light, English, phone', credit, Brightness.light, 'en', 1.0, phone),
      ('dark, English, phone', credit, Brightness.dark, 'en', 1.0, phone),
      (
        'Bangla wording, Bangla app',
        bangla,
        Brightness.light,
        'bn',
        1.0,
        phone,
      ),
      (
        'long wording at 200% on a small phone',
        long,
        Brightness.light,
        'en',
        2.0,
        smallPhone,
      ),
      ('long wording on a tablet', long, Brightness.dark, 'bn', 1.0, tablet),
    ]) {
      testWidgets('$name: shown whole, one semantic phrase, no overflow', (
        tester,
      ) async {
        await show(
          tester,
          text,
          brightness: brightness,
          locale: Locale(locale),
          scale: scale,
          size: size,
        );
        expect(tester.takeException(), isNull);
        expect(find.textContaining(text, findRichText: true), findsOneWidget);
        final label = locale == 'bn' ? 'উৎসের স্বীকৃতি' : 'Source credit';
        expect(find.bySemanticsLabel('$label: $text'), findsOneWidget);
        // The wording is the holder's, unchanged: nothing is appended to it.
        final rich = tester.widget<RichText>(
          find.textContaining(text, findRichText: true),
        );
        expect(rich.text.toPlainText(), '$label  $text');
      });
    }

    testWidgets('legible: wording uses the primary text colour', (
      tester,
    ) async {
      for (final b in Brightness.values) {
        await show(tester, credit, brightness: b);
        final rich = tester.widget<RichText>(creditText());
        // Text.rich wraps the widget's own span in the inherited style.
        final own = (rich.text as TextSpan).children!.single as TextSpan;
        final spans = own.children!;
        final context = tester.element(find.byType(SourceCredit));
        expect(
          (spans.last as TextSpan).style!.color,
          context.palette.textPrimary,
        );
      }
    });
  });

  group('reader', () {
    testWidgets("an external section shows its holder's credit with it", (
      tester,
    ) async {
      await pumpBackend(tester, ExternalBackend());
      await tapNav(tester, 'Learn');
      await tapVisible(tester, find.text('Condensation').first);
      expect(creditText(), findsOneWidget);
      expect(find.bySemanticsLabel('Source credit: $credit'), findsOneWidget);
      // Reopening the section (as after navigating away) shows it again.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Condensation').first);
      expect(creditText(), findsOneWidget);
    });

    testWidgets('external text that arrives without its credit is not shown', (
      tester,
    ) async {
      await pumpBackend(tester, ExternalBackend(attribution: null));
      await tapNav(tester, 'Learn');
      await tapVisible(tester, find.text('Condensation').first);
      expect(find.text("This source can't be shown"), findsOneWidget);
      expect(
        find.textContaining('Condensation changes water vapour'),
        findsNothing,
      );
    });

    testWidgets('the credit is readable at 200% text on a small phone', (
      tester,
    ) async {
      await pumpBackend(
        tester,
        ExternalBackend(),
        size: smallPhone,
        textScale: 2,
      );
      await tapNav(tester, 'Learn');
      await tapVisible(tester, find.text('Condensation').first);
      // At 200% the credit is below the first screen, directly under the title.
      await tester.scrollUntilVisible(
        creditText(),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ReaderScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(creditText(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the credit fits in the tablet reader', (tester) async {
      await pumpBackend(tester, ExternalBackend(), size: tablet);
      // Tablets navigate with a rail rather than a bottom bar.
      await tester.tap(
        find.descendant(
          of: find.byType(AuroraV3NavigationRail),
          matching: find.text('Learn'),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Condensation').first);
      expect(creditText(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('citations', () {
    testWidgets(
      "each source plate and the cited page carry that revision's credit",
      (tester) async {
        await pumpBackend(tester, ExternalBackend());
        await tapNav(tester, 'AI Teacher');
        await ask(tester, question);
        expect(creditText(), findsNWidgets(2));
        await tapVisible(tester, find.text('Open page D-8'));
        expect(
          find.text("The quote matches this page's text exactly."),
          findsOneWidget,
        );
        expect(creditText(), findsOneWidget);
        expect(find.text('Page D-8, PDF page 2'), findsOneWidget);
      },
    );

    testWidgets('an answer whose sources lack their credit is withheld', (
      tester,
    ) async {
      await pumpBackend(tester, ExternalBackend(attribution: null));
      await tapNav(tester, 'AI Teacher');
      await ask(tester, question);
      expect(find.text("This source can't be shown"), findsOneWidget);
      expect(find.text('Sources'), findsNothing);
      expect(find.textContaining('Open page'), findsNothing);
    });

    testWidgets('a source revoked after the answer cannot be opened from it', (
      tester,
    ) async {
      final backend = ExternalBackend();
      await pumpBackend(tester, backend);
      await tapNav(tester, 'AI Teacher');
      await ask(tester, question);
      backend.revoked = true;
      await tapVisible(tester, find.text('Open page D-8'));
      expect(find.text('This source is no longer available'), findsOneWidget);
      expect(find.textContaining('matches this page'), findsNothing);
      expect(
        backend.requests.last.uri.path,
        contains('/citations/'),
        reason: 'the answer’s cached copy was checked with the server',
      );
    });
  });
}
