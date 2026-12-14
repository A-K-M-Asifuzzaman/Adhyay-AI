// D: the visualization card renders every contract type, its controls change the
// described state, reduced motion shows the finished state, and invalid payloads fall
// back to their alt text.
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/features/visual/visualization_view.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> payload(String type, Map<String, dynamic> params) => {
  'type': type,
  'params': params,
  'alt_text': 'Alt text for $type',
};

Future<void> pump(
  WidgetTester tester,
  Map<String, dynamic> payload, {
  bool reduced = false,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(brightness),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(child: VisualizationView(payload: payload)),
      ),
    ),
  );
  await tester.pump();
}

Finder described(Pattern text) => find.bySemanticsLabel(
  text is RegExp ? text : RegExp(RegExp.escape(text as String)),
);

void main() {
  final all = {
    'number_line': {
      'min': -5,
      'max': 5,
      'marks': [-3, 0, 2],
      'interval': [-1, 4],
    },
    'fraction': {
      'fractions': [
        [3, 4],
        [5, 4],
      ],
    },
    'linear_equation': {'a': 2, 'b': 3, 'c': 7},
    'coordinate_graph': {'m': 2, 'c': 1, 'x_min': -5, 'x_max': 5},
    'pythagoras': {'a': 3, 'b': 4},
    'motion': {'u': 2, 'a': 1.5, 't_max': 6},
    'wave': {'amplitude': 1, 'frequency': 2, 'wavelength': 1.5},
  };

  for (final brightness in Brightness.values) {
    testWidgets('every type renders with controls ($brightness)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      for (final entry in all.entries) {
        await pump(
          tester,
          payload(entry.key, entry.value),
          reduced: true,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull, reason: entry.key);
        expect(find.byType(CustomPaint), findsWidgets);
        expect(find.byTooltip('Play'), findsOneWidget, reason: entry.key);
        expect(find.byTooltip('Step forward'), findsOneWidget);
        expect(find.byTooltip('Step back'), findsOneWidget);
        expect(find.byTooltip('Replay'), findsOneWidget);
        expect(find.text('Alt text for ${entry.key}'), findsNothing);
      }
      semantics.dispose();
    });
  }

  testWidgets('invalid payloads show only the alt text, or nothing', (
    tester,
  ) async {
    await pump(tester, payload('pythagoras', {'a': 0, 'b': 4}));
    expect(find.text('Alt text for pythagoras'), findsOneWidget);
    expect(find.byTooltip('Play'), findsNothing);

    await pump(tester, {'type': 'chart', 'params': <String, dynamic>{}});
    expect(find.byType(Text), findsNothing);
    expect(find.byTooltip('Play'), findsNothing);
  });

  testWidgets('the equation balances step by step to the exact answer', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, payload('linear_equation', all['linear_equation']!));
    expect(described('Start: 2x + 3 = 7'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(described('Solution: x = 2'), findsOneWidget);
    expect(find.text('Step 5 of 5'), findsOneWidget);

    await tester.tap(find.byTooltip('Step back'));
    await tester.pumpAndSettle();
    expect(described('Divide both sides by 2: 2x ÷ 2 = 4 ÷ 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Replay'));
    await tester.pump();
    expect(find.byTooltip('Pause'), findsOneWidget);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    expect(find.byTooltip('Play'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('reduced motion starts on the finished state', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      payload('linear_equation', all['linear_equation']!),
      reduced: true,
    );
    expect(described('Solution: x = 2'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    semantics.dispose();
  });

  testWidgets('the graph point steps along the line with a live readout', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, payload('coordinate_graph', all['coordinate_graph']!));
    expect(described('Line y = 2x + 1. At x = 0, y = 1.'), findsOneWidget);
    await tester.tap(find.byTooltip('Step forward'));
    await tester.pumpAndSettle();
    expect(described('At x = 1, y = 3.'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(-1000, 0));
    await tester.pumpAndSettle();
    expect(described('At x = −5, y = −9.'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('changing a side recomputes the hypotenuse', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      payload('pythagoras', all['pythagoras']!),
      reduced: true,
    );
    expect(described('= 25, so the hypotenuse c = 5.'), findsOneWidget);
    await tester.drag(find.byType(Slider).first, const Offset(-1000, 0));
    await tester.pump();
    // a = 1, b = 4: c = √17.
    expect(described('= 17, so the hypotenuse c = 4.12.'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('fraction numerators step within bounds', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      payload('fraction', {
        'fractions': [
          [11, 4],
        ],
      }),
      reduced: true,
    );
    expect(described('11/4 is 11 parts'), findsOneWidget);
    await tester.tap(find.byTooltip('Increase Numerator of 11/4'));
    await tester.pump();
    await tester.tap(find.byTooltip('Increase Numerator of 12/4'));
    await tester.pump();
    expect(described('12/4 is 12 parts'), findsOneWidget); // 3·d is the limit
    semantics.dispose();
  });

  testWidgets('the wave plays and pauses, and v = fλ follows the sliders', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, payload('wave', all['wave']!));
    expect(described('Speed v = fλ = 3 m/s.'), findsOneWidget);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    // A repeating wave never settles: settling proves it stopped.
    await tester.pumpAndSettle();
    expect(find.byTooltip('Play'), findsOneWidget);
    // Frequency to its maximum (4 × 2 Hz): v = 8 × 1.5.
    await tester.drag(find.byType(Slider).at(1), const Offset(1000, 0));
    await tester.pump();
    expect(described('Speed v = fλ = 12 m/s.'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Bangla describes the state with Bangla digits', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      payload('motion', all['motion']!),
      reduced: true,
      locale: const Locale('bn'),
    );
    // t = 6: s = 2·6 + ½·1.5·36 = 39, v = 2 + 1.5·6 = 11.
    expect(
      described(
        't = ৬ সেকেন্ডে: অবস্থান s = ৩৯ মিটার, বেগ v = ১১ মিটার/সেকেন্ড।',
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('চালাও'), findsOneWidget);
    semantics.dispose();
  });
}
