// F-05/F-06 on the wire: the app shows only what the server computed, and says when there
// is not enough evidence rather than showing a low score.
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/study/learning_repository.dart';
import 'package:adhyay/features/practice/presentation/study_screens.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> mastery(String id, double p, int n, String label) => {
  'concept_id': id,
  'revision_id': 'r',
  'chapter_id': 'c',
  'estimate': p,
  'observed_answers': n,
  'correct_answers': n ~/ 2,
  'label': label,
  'last_practised_at': null,
  'policy_version': 'bkt-uncalibrated-v1',
};

final analyticsJson = <String, Object?>{
  'practice_minutes': 12,
  'review_minutes': 3,
  'chapters_completed': 1,
  'answered': 10,
  'correct': 6,
  'by_kind': {
    'mcq': [6, 4],
    'fill_blank': [4, 2],
  },
  'attempts': [],
  'mastery': [
    mastery('bank-water-cycle', 0.91, 6, 'secure'),
    mastery('bank-fractions', 0.22, 4, 'needs_practice'),
    mastery('bank-tides', 0.3, 1, 'insufficient_data'),
  ],
  'weekly': [
    {'week_start': '2026-11-30', 'answered': 4, 'correct': 2},
    {'week_start': '2026-12-07', 'answered': 6, 'correct': 4},
  ],
  'next_activity': null,
  'reading_time_measured': false,
};

void main() {
  test('analytics, plans and concept names parse from the wire', () {
    final a = Analytics.fromJson(analyticsJson);
    expect(a.mastery.where((m) => m.enoughEvidence), hasLength(2));
    expect(a.byKind['fill_blank'], [4, 2]);
    expect(conceptName('bank-water-cycle'), 'Water cycle');
    final plan = StudyPlan.fromJson({
      'id': 'p',
      'revision_id': 'r',
      'chapter_ids': ['c'],
      'exam_date': '2026-12-20',
      'daily_minutes': 45,
      'weekday_minutes': null,
      'unscheduled_minutes': 15,
      'generated_at': '2026-12-09T00:00:00+00:00',
      'policy_version': 'greedy-constrained-v1',
      'activities': [
        {
          'id': 'a',
          'day': '2026-12-10',
          'kind': 'practice',
          'chapter_id': 'c',
          'concept_id': 'bank-tides',
          'minutes': 15,
          'status': 'planned',
          'reason_code': 'insufficient_data',
        },
      ],
    });
    expect(plan.activities.single.minutes, 15);
    expect(plan.unscheduledMinutes, 15);
  });

  testWidgets(
    'insights separate weak topics from topics without enough answers',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            analyticsProvider.overrideWith(
              (ref) async => Analytics.fromJson(analyticsJson),
            ),
            recommendationsProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const InsightsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fractions'), findsOneWidget);
      expect(find.textContaining('Needs practice'), findsOneWidget);
      expect(
        find.textContaining('Tides: 1 answered, at least 3 needed'),
        findsOneWidget,
      );
      expect(
        find.text('60%'),
        findsOneWidget,
      ); // 6 of 10, as the server counted
      expect(tester.takeException(), isNull);
    },
  );
}
