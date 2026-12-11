// F-03: the maths solver shows the server's exact steps, explains refusals and needs the
// service (no fake answers offline).
import 'dart:typed_data';

import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/study/study_tools.dart';
import 'package:adhyay/features/tutor/presentation/math_solver_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeStudyTools implements StudyToolsRepository {
  final asked = <(String, String)>[];

  @override
  Future<MathSolution> solve(String problem, String language) async {
    asked.add((problem, language));
    if (problem.contains('^100')) {
      throw const ApiException('validation_error', statusCode: 422);
    }
    return const MathSolution(
      kind: 'linear_equation',
      problem: '2x + 3 = 11',
      steps: [
        '2x = 8 (move the constant to the right)',
        'Divide both sides by 2: x = 4',
      ],
      answer: 'x = 4',
    );
  }

  @override
  Future<PhotoText> readPhoto(Uint8List bytes, {required bool png}) async =>
      const PhotoText(text: '2x + 3 = 11', confidence: 90);
}

Future<void> pump(
  WidgetTester tester,
  StudyToolsRepository? tools, {
  Locale locale = const Locale('en'),
  String? initial,
}) => tester.pumpWidget(
  ProviderScope(
    overrides: [studyToolsProvider.overrideWithValue(tools)],
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: MathSolverScreen(initial: initial),
    ),
  ),
);

void main() {
  testWidgets('a problem is solved with numbered steps and the answer', (
    tester,
  ) async {
    final tools = FakeStudyTools();
    await pump(tester, tools, initial: '2x + 3 = 11');
    await tester.tap(find.text('Solve step by step'));
    await tester.pumpAndSettle();
    expect(tools.asked, [('2x + 3 = 11', 'en')]);
    expect(find.text('Divide both sides by 2: x = 4'), findsOneWidget);
    expect(find.text('Answer: x = 4'), findsOneWidget);
  });

  testWidgets('Bangla asks for Bangla steps', (tester) async {
    final tools = FakeStudyTools();
    await pump(
      tester,
      tools,
      locale: const Locale('bn'),
      initial: '২x + ৩ = ১১',
    );
    await tester.tap(find.text('ধাপে ধাপে সমাধান'));
    await tester.pumpAndSettle();
    expect(tools.asked.single.$2, 'bn');
  });

  testWidgets('an unsupported problem is explained, not answered', (
    tester,
  ) async {
    await pump(tester, FakeStudyTools(), initial: 'x^100');
    await tester.tap(find.text('Solve step by step'));
    await tester.pumpAndSettle();
    expect(find.textContaining("This can't be solved here"), findsOneWidget);
    expect(find.textContaining('Answer:'), findsNothing);
  });

  testWidgets('without the service nothing is pretended', (tester) async {
    await pump(tester, null, initial: '1 + 1');
    expect(
      find.text(
        'Step-by-step solving needs a connection to the Adhyay service.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Solve step by step'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Answer:'), findsNothing);
  });
}
