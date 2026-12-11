import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/design/aurora/aurora_motion.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'system, lightweight and branch visibility all remove optional motion',
    (tester) async {
      Duration? observed;
      double? loading;
      for (final (system, lightweight, visible, expected) in [
        (false, false, true, const Duration(milliseconds: 160)),
        (true, false, true, Duration.zero),
        (false, true, true, Duration.zero),
        (false, false, false, Duration.zero),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.dark, lightweight: lightweight),
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: system),
              child: TickerMode(
                enabled: visible,
                child: Builder(
                  builder: (context) {
                    observed = AuroraMotion.navigation.duration(context);
                    loading = auroraLoadingValue(context);
                    return const SizedBox();
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(observed, expected);
        expect(loading, expected == Duration.zero ? .4 : null);
      }
    },
  );

  testWidgets(
    'a hidden reveal settles and does not play again when the branch returns',
    (tester) async {
      final theme = buildTheme(Brightness.dark);
      Widget host(bool visible) => MaterialApp(
        theme: theme,
        home: TickerMode(
          enabled: visible,
          child: const Center(child: AuroraReveal(child: Text('Welcome'))),
        ),
      );
      final opacity = find.descendant(
        of: find.byType(AuroraReveal),
        matching: find.byType(Opacity),
      );

      await tester.pumpWidget(host(true));
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.widget<Opacity>(opacity).opacity, lessThan(1));
      final content = tester.element(find.text('Welcome'));
      await tester.pumpWidget(host(false));
      expect(tester.widget<Opacity>(opacity).opacity, 1);
      await tester.pumpWidget(host(true));
      expect(tester.widget<Opacity>(opacity).opacity, 1);
      expect(tester.element(find.text('Welcome')), same(content));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'the privacy cover stops painting while retaining navigator subtree state',
    (tester) async {
      var paints = 0;
      var updates = 0;
      final signal = ValueNotifier(0);
      addTearDown(signal.dispose);
      final child = ValueListenableBuilder<int>(
        valueListenable: signal,
        builder: (_, value, _) {
          updates++;
          return CustomPaint(
            painter: _PaintCounter(() => paints++),
            child: Text('Protected $value'),
          );
        },
      );
      Widget host(bool covered) => MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: PrivacyCover(covered: covered, child: child),
      );
      await tester.pumpWidget(host(false));
      expect(paints, greaterThan(0));
      await tester.pumpWidget(host(true));
      final count = paints;
      final builds = updates;
      signal.value++;
      await tester.pump();
      expect(paints, count);
      expect(updates, greaterThan(builds));
      expect(find.text('Protected 1').hitTestable(), findsNothing);
      expect(find.byKey(const Key('privacy-cover')), findsOneWidget);
    },
  );
}

class _PaintCounter extends CustomPainter {
  const _PaintCounter(this.onPaint);

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_PaintCounter oldDelegate) => true;
}
