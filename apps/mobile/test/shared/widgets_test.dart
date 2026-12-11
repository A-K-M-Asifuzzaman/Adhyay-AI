import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:adhyay/shared/widgets/adhyay_button.dart';
import 'package:adhyay/shared/widgets/adhyay_text_field.dart';
import 'package:adhyay/shared/widgets/states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: buildTheme(brightness),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  group('AdhyayButton', () {
    testWidgets('fires once when enabled and meets the 48dp target', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(AdhyayButton(label: 'Continue', onPressed: () => taps++)),
      );
      await tester.tap(find.text('Continue'));
      expect(taps, 1);
      expect(
        tester.getSize(find.byType(FilledButton)).height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('loading disables taps and shows progress', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          AdhyayButton(
            label: 'Continue',
            loading: true,
            onPressed: () => taps++,
          ),
        ),
      );
      await tester.tap(find.text('Continue'));
      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    });

    testWidgets('variants render in both themes', (tester) async {
      for (final brightness in Brightness.values) {
        for (final variant in AdhyayButtonVariant.values) {
          await tester.pumpWidget(
            host(
              AdhyayButton(
                label: 'Go',
                icon: Icons.east,
                variant: variant,
                onPressed: () {},
              ),
              brightness: brightness,
            ),
          );
          expect(find.text('Go'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    });
  });

  group('states', () {
    testWidgets('ErrorState shows localized copy and retries', (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        host(ErrorState(message: 'Offline', onRetry: () => retries++)),
      );
      expect(find.text('Couldn’t load'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      expect(retries, 1);
    });

    testWidgets('AsyncValueView maps loading, data and typed errors', (
      tester,
    ) async {
      Future<void> pump(AsyncValue<String> value) => tester.pumpWidget(
        host(AsyncValueView(value: value, onRetry: () {}, data: Text.new)),
      );
      await pump(const AsyncLoading());
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await pump(const AsyncData('ready'));
      expect(find.text('ready'), findsOneWidget);
      await pump(
        AsyncError(const ApiException(ApiErrorCode.network), StackTrace.empty),
      );
      expect(
        find.text('Can’t reach Adhyay. Check your internet connection.'),
        findsOneWidget,
      );
    });

    testWidgets('EmptyState exposes its title as a heading', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          const EmptyState(
            icon: Icons.book,
            title: 'Nothing yet',
            body: 'Why it is empty',
          ),
        ),
      );
      expect(
        tester.getSemantics(find.text('Nothing yet')),
        matchesSemantics(label: 'Nothing yet', isHeader: true),
      );
      handle.dispose();
    });
  });

  testWidgets('password field toggles visibility with an accessible label', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(const AdhyayTextField(label: 'Password', obscure: true)),
    );
    bool obscured() =>
        tester.widget<EditableText>(find.byType(EditableText)).obscureText;
    expect(obscured(), isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(obscured(), isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);
  });

  test('error copy never falls back to raw server text', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(
      describeError(l10n, const ApiException(ApiErrorCode.capabilityDisabled)),
      l10n.errorUnavailable,
    );
    expect(
      describeError(l10n, const ApiException('unexpected_code')),
      l10n.errorGeneric,
    );
    expect(describeError(l10n, StateError('boom')), l10n.errorGeneric);
  });
}
