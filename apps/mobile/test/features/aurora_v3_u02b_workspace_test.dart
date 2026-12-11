// U-02B AI Teacher & Intelligent Learning Workspace verification tests:
// reusable Aurora 3.0 tutor/math/learning-mode components, citation preview sheet,
// copy-answer action, and compact-to-tablet responsive layouts.
import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:adhyay/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'reader_journey_test.dart' show grounded, tapNav, tapVisible;

Widget _wrap(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: buildTheme(brightness),
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SafeArea(
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    );

void main() {
  testWidgets(
    'AuroraTeacherIdentity settles instantaneously under reduced motion',
    (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: _wrap(const AuroraTeacherIdentity(size: 64, active: true)),
        ),
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byType(AuroraTeacherIdentity), findsOneWidget);
    },
  );

  testWidgets(
    'AuroraLearningModeSelector selects available modes and ignores unavailable ones',
    (tester) async {
      String selected = 'explain';
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) => AuroraLearningModeSelector(
              selectedId: selected,
              modes: const [
                AuroraLearningModeOption(
                  id: 'explain',
                  label: 'Explain Simply',
                  icon: Icons.auto_awesome_outlined,
                  available: true,
                ),
                AuroraLearningModeOption(
                  id: 'step_by_step',
                  label: 'Step-by-Step',
                  icon: Icons.format_list_numbered_rounded,
                  available: true,
                ),
                AuroraLearningModeOption(
                  id: 'guide_me',
                  label: 'Guide Me',
                  icon: Icons.explore_outlined,
                  available: false,
                ),
              ],
              onSelected: (id) => setState(() => selected = id),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Step-by-Step'));
      await tester.pumpAndSettle();
      expect(selected, 'step_by_step');

      await tester.tap(find.text('Guide Me'));
      await tester.pumpAndSettle();
      expect(selected, 'step_by_step');

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    },
  );

  testWidgets(
    'AuroraMathSymbolBar inserts symbols and math components render Bangla + English cleanly',
    (tester) async {
      final controller = TextEditingController(text: '২x');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuroraMathExpressionView(
                expression: '২x + ৩ = ১১',
                label: 'Problem',
                prominent: true,
              ),
              const SizedBox(height: 8),
              const AuroraMathStepCard(stepNumber: '১', text: '২x = ৮'),
              const SizedBox(height: 8),
              AuroraMathSymbolBar(controller: controller),
            ],
          ),
        ),
      );
      await tester.tap(find.text('+'));
      await tester.pump();
      expect(controller.text, '২x+');
      expect(find.text('২x + ৩ = ১১'), findsOneWidget);
      expect(find.text('২x = ৮'), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    },
  );

  testWidgets(
    'EvidencePlate opens Aurora source preview bottom sheet and TeacherScreen copies answer',
    (tester) async {
      String? copied;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await pumpApp(tester, size: const Size(393, 852));
      await tapNav(tester, 'AI Teacher');
      await tester.enterText(find.byType(TextField), grounded);
      await tester.pump();
      await tester.tap(find.byTooltip('Send question'));
      await tester.pumpAndSettle();

      // Copy answer copies real claims text cleanly.
      await tapVisible(tester, find.text('Copy'));
      expect(copied, isNotNull);
      expect(copied, contains('সবুজ উদ্ভিদ'));

      // Source preview bottom sheet opens directly from EvidencePlate.
      await tapVisible(tester, find.text('Cited passage').first);
      expect(find.byType(AuroraAnimatedButton), findsOneWidget);
    },
  );

  testWidgets(
    'AI Teacher welcome fits cleanly across compact 320dp, 360dp, 430dp, and tablet viewports',
    (tester) async {
      for (final (size, locale) in [
        (const Size(320, 640), 'bn'),
        (const Size(360, 800), 'bn'),
        (const Size(430, 932), 'en'),
        (const Size(1024, 1366), 'bn'),
      ]) {
        await pumpApp(tester, size: size, prefs: {'settings.locale': locale});
        await tapNav(tester, locale == 'bn' ? 'এআই শিক্ষক' : 'AI Teacher');
        expect(find.byType(TeacherScreen), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size $locale');
      }
    },
  );
}
