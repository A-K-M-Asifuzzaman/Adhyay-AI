// Phase 0H F06: at 320dp and 200% text, the lesson must not be pushed below the first
// screen by notices and metadata, and Bengali navigation labels must not be clipped.
// Essential text keeps the full operating-system scale; nothing is shrunk to fit.
import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/shared/widgets/notices.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import '../visual/journey_goldens_test.dart' show loadFonts;

const bn = {'settings.locale': 'bn'};

Future<void> go(WidgetTester tester, String location) async {
  ProviderScope.containerOf(
    tester.element(find.byType(AdhyayApp)),
  ).read(routerProvider).go(location);
  await tester.pumpAndSettle();
}

void main() {
  // Real Bengali/Latin fonts: the default test font's glyph widths would make every
  // layout assertion here meaningless.
  setUpAll(loadFonts);

  testWidgets('a two-line Bengali tab label sits inside the navigation bar', (
    tester,
  ) async {
    await pumpApp(tester, size: smallPhone, textScale: 2, prefs: bn);
    final bar = tester.getRect(find.byType(AuroraV3NavigationBar));
    final label = find.descendant(
      of: find.byType(AuroraV3NavigationBar),
      matching: find.text('এআই শিক্ষক'),
    );
    final text = tester.renderObject<RenderParagraph>(
      find.descendant(of: label, matching: find.byType(RichText)),
    );
    expect(text.didExceedMaxLines, isFalse);
    expect(bar.height, greaterThan(72), reason: 'the bar grew instead');
    expect(tester.getRect(label).bottom, lessThanOrEqualTo(bar.bottom));
  });

  testWidgets('at normal size the bar keeps its compact base height', (
    tester,
  ) async {
    await pumpApp(tester, prefs: bn);
    final size = tester.getSize(find.byType(AuroraV3NavigationBar));
    expect(size.height, greaterThanOrEqualTo(AuroraV3NavigationBar.baseHeight));
    expect(size.height, lessThanOrEqualTo(96));
  });

  testWidgets(
    'the reader shows the lesson heading on the first screen at 320dp and 200%',
    (tester) async {
      await pumpApp(tester, size: smallPhone, textScale: 2, prefs: bn);
      await go(tester, Routes.section('demo-ch-2', 'demo-sec-2-1'));
      final heading = find.text('২.১ উদ্ভিদের অংশ ও তাদের কাজ').last;
      expect(tester.getRect(heading).top, lessThan(smallPhone.height));
      // The disclosure is still on screen, above the lesson.
      expect(find.byType(DemoNotice), findsOneWidget);
      expect(
        tester.getRect(find.byType(DemoNotice)).top,
        lessThan(tester.getRect(heading).top),
      );
    },
  );

  testWidgets(
    'the teacher\'s scope starts on the first screen at 320dp and 200%',
    (tester) async {
      await pumpApp(tester, size: smallPhone, textScale: 2, prefs: bn);
      await go(tester, Routes.teacher);
      final scope = find.text('পাঠের প্রসঙ্গ');
      expect(scope, findsOneWidget);
      // It begins on the first screen, above the question composer (the rest scrolls).
      // With the full notice it started below the composer, out of sight.
      expect(
        tester.getRect(scope).top,
        lessThan(tester.getRect(find.byType(TextField)).top),
      );
    },
  );

  testWidgets('the full disclosure is one accessible tap away', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, size: smallPhone, textScale: 2);
    await go(tester, Routes.teacher);
    expect(
      find.textContaining('Only a few questions have answers'),
      findsNothing,
    );
    final toggle = find.byTooltip('Show details');
    expect(
      tester.getSemantics(toggle),
      matchesSemantics(
        isButton: true,
        hasTapAction: true,
        hasExpandedState: true,
        isExpanded: false,
        isEnabled: true,
        hasEnabledState: true,
        isFocusable: true,
        hasFocusAction: true,
        tooltip: 'Show details',
      ),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Only a few questions have answers'),
      findsOneWidget,
    );
    expect(find.byTooltip('Hide details'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('summary text still takes the full 200% scale', (tester) async {
    await pumpApp(tester, textScale: 2);
    await go(tester, Routes.teacher);
    final summary = find.text('Demo: prepared answers, no live AI.');
    final style = tester.widget<Text>(summary).style!;
    final scaled = MediaQuery.textScalerOf(
      tester.element(summary),
    ).scale(style.fontSize!);
    expect(scaled, style.fontSize! * 2);
  });
}
