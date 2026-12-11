// Phase E-02: the AI Teacher's labelled response states (checked AI explanation, textbook
// words, AI unavailable, limit reached) in light and dark, for review and the Figma package.
// Rendered in local-demo mode, so the demo banner shows; an API deployment has no banner.
//
//   flutter test --update-goldens test/visual/answer_kind_goldens_test.dart   # after review
@Tags(['golden'])
library;

import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/answer_kind_test.dart' show as;
import '../features/aurora_teacher_test.dart' show ControlledTutor;
import '../features/reader_journey_test.dart' show tapNav;
import '../helpers.dart';
import 'journey_goldens_test.dart' show loadFonts;

void main() {
  setUpAll(loadFonts);
  final states = {
    'checked': (as(support: 'model_cited'), false),
    'textbook': (as(), false),
    'unavailable': (as(notice: 'ai_unavailable'), true),
    'limit': (as(notice: 'usage_limit'), true),
  };
  for (final MapEntry(key: name, value: (reply, isMock)) in states.entries) {
    for (final dark in [false, true]) {
      final variant = dark ? '390-dark' : '390-light';
      testWidgets('teacher-$name $variant', (tester) async {
        final tutor = ControlledTutor();
        await pumpApp(
          tester,
          size: const Size(390, 844),
          dpr: 2,
          tutor: tutor,
          prefs: {
            'settings.reduce_motion': true,
            if (dark) 'settings.theme_mode': 'dark',
          },
        );
        await tapNav(tester, 'AI Teacher');
        await tester.enterText(find.byType(TextField), 'Explain evaporation.');
        await tester.pump();
        await tester.tap(find.byTooltip('Send question'));
        await tester.pump();
        tutor.streams.single.add(TutorCompleted(reply, isMock: isMock));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/teacher-$name-state_$variant.png'),
        );
      });
    }
  }
}
