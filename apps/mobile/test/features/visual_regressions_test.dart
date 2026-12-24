// Layout defects that golden images recorded but could not judge (VR-1 to VR-3).
import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import '../visual/journey_goldens_test.dart' show loadFonts;

/// Words of [text] that a line break cuts in two.
List<String> brokenWords(WidgetTester tester, Finder text) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)),
  );
  final plain = paragraph.text.toPlainText();
  double top(int offset) =>
      paragraph.getOffsetForCaret(TextPosition(offset: offset), Rect.zero).dy;
  return [
    for (final word in RegExp(r'\S+').allMatches(plain))
      if (paragraph
              .getBoxesForSelection(
                TextSelection(baseOffset: word.start, extentOffset: word.end),
              )
              .map((box) => box.top.round())
              .toSet()
              .length >
          1)
        '${word[0]} at ${top(word.start)}',
  ];
}

Future<void> go(WidgetTester tester, String location) async {
  ProviderScope.containerOf(
    tester.element(find.byType(AdhyayApp)),
  ).read(routerProvider).go(location);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts); // real glyph widths, or the measurements mean nothing

  const labels = {
    'en': ['Home', 'Learn', 'AI Teacher', 'Practice', 'Profile'],
    'bn': ['হোম', 'শেখা', 'এআই শিক্ষক', 'অনুশীলন', 'প্রোফাইল'],
  };
  for (final MapEntry(key: language, value: names) in labels.entries) {
    for (final size in const [smallPhone, Size(360, 640), phone]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        testWidgets('tab labels keep whole words: $language, '
            '${size.width.toInt()} dp, ${(scale * 100).toInt()}%', (
          tester,
        ) async {
          await pumpApp(
            tester,
            size: size,
            textScale: scale,
            prefs: {'settings.locale': language},
          );
          final bar = find.byType(AuroraV3NavigationBar);
          final scales = <double>{};
          for (final name in names) {
            final label = find.descendant(of: bar, matching: find.text(name));
            expect(label, findsOneWidget);
            expect(brokenWords(tester, label), isEmpty, reason: name);
            expect(
              tester.getRect(bar).contains(tester.getRect(label).bottomRight),
              isTrue,
            );
            final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(of: label, matching: find.byType(RichText)),
            );
            scales.add(paragraph.textScaler.scale(100) / 100);
          }
          expect(scales, hasLength(1), reason: 'all tabs share one size');
          // Larger system text still means larger labels, and normal text is untouched.
          expect(scales.single, scale == 1 ? 1 : greaterThan(1.1));
          expect(scales.single, lessThanOrEqualTo(scale));
        });
      }
    }
  }

  testWidgets('a long press shows a tab name at the full system size', (
    tester,
  ) async {
    await pumpApp(tester, size: smallPhone, textScale: 2);
    await tester.longPress(
      find.descendant(
        of: find.byType(AuroraV3NavigationBar),
        matching: find.text('Practice'),
      ),
    );
    await tester.pumpAndSettle();
    final shown = tester.renderObjectList<RenderParagraph>(
      find.descendant(
        of: find.text('Practice'),
        matching: find.byType(RichText),
      ),
    );
    expect(shown.map((p) => p.textScaler.scale(10)), contains(20));
  });

  for (final language in ['en', 'bn']) {
    testWidgets('the reader title has room on a phone: $language', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, prefs: {'settings.locale': language});
      await go(tester, Routes.section('demo-ch-1', 'demo-sec-1-1'));
      final title = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(RichText),
      );
      final paragraph = tester
          .renderObjectList<RenderParagraph>(title)
          .reduce((a, b) => a.size.width > b.size.width ? a : b);
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
        tester.getSize(find.byType(AppBar)).height,
        greaterThanOrEqualTo(paragraph.size.height),
      );
      // The buttons that made way are still one tap away, named and big enough.
      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuItem<VoidCallback>), findsNWidgets(3));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.tap(find.byIcon(Icons.fullscreen_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing, reason: 'focus mode');
      await tester.tap(find.byIcon(Icons.fullscreen_exit_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      semantics.dispose();
    });
  }

  for (final (route, title) in [
    (Routes.practice, 'Practice'),
    (Routes.profile, 'Profile'),
  ]) {
    testWidgets('$title has a gap between its heading and the first card', (
      tester,
    ) async {
      await pumpApp(tester);
      await go(tester, route);
      final heading = find.text(title).first;
      final card = find.byType(AuroraLearningCard).first;
      expect(
        tester.getRect(card).top - tester.getRect(heading).bottom,
        greaterThanOrEqualTo(12),
      );
    });
  }
}
