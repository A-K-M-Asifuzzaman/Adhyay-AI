import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On-device Phase 0C journey in the Bangla UI, on the real app: bundled demonstration
/// book from the asset bundle, original pages rendered by the platform PDF engine.
///
/// Home → section → reader (with an original-page slot) → ask → grounded answer →
/// source 1 (page ২) → back → source 2 (page ৩) → back → abstention → Dark theme.
/// Prints `ADHYAY_SHOT:<name>` for tool/capture_screenshots.sh.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester, [int ms = 800]) async {
    await tester.pumpAndSettle();
    // Native PDF rendering and image decoding finish outside the frame loop.
    await Future<void>.delayed(Duration(milliseconds: ms));
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) async {
    debugPrint('ADHYAY_SHOT:$name');
    await Future<void>.delayed(const Duration(milliseconds: 2200));
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }

  /// The source page shows a PDF image rendered on device, not the failure message.
  void expectRenderedPage(WidgetTester tester, String page) {
    final images = tester.widgetList<Image>(find.byType(Image));
    expect(
      images.where(
        (i) => i.semanticLabel?.contains('মূল পৃষ্ঠা $page') ?? false,
      ),
      isNotEmpty,
      reason: 'page $page image',
    );
    expect(
      find.text('পৃষ্ঠার ছবি দেখানো গেল না। লেখা নিচে আছে।'),
      findsNothing,
    );
  }

  testWidgets('reader to evidence journey on device', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('settings.locale', 'bn');
    await app.main();
    await settle(tester);
    await shot('journey-home');

    await tapVisible(tester, find.text('১.২ সালোকসংশ্লেষণ').last);
    expect(find.text('মূল পৃষ্ঠা ২'), findsOneWidget);
    await shot('journey-reader');

    await tapVisible(tester, find.text('লেখায় পড়ো'));
    await settle(tester, 1200);
    await shot('journey-reader-figure');

    await tester.tap(find.byTooltip('এই অংশ নিয়ে প্রশ্ন করো'));
    await settle(tester);
    await tapVisible(
      tester,
      find.text('আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?'),
    );
    await tester.tap(find.byTooltip('প্রশ্ন পাঠাও'));
    await tester.pump(const Duration(milliseconds: 200));
    await shot('journey-teacher-stages');
    await settle(tester, 1200);
    expect(find.text('বইয়ের ২টি পৃষ্ঠা থেকে'), findsOneWidget);
    await shot('journey-teacher-answer');

    await tapVisible(tester, find.text('পৃষ্ঠা ২ খোলো'));
    await settle(tester, 1500);
    expect(find.text('পৃষ্ঠা ২, PDF-এর ৩ নম্বর পাতা'), findsOneWidget);
    expectRenderedPage(tester, '২');
    await shot('journey-source-a');

    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.text('উৎস'), findsOneWidget);
    await tapVisible(tester, find.text('পৃষ্ঠা ৩ খোলো').first);
    await settle(tester, 1500);
    expect(find.text('পৃষ্ঠা ৩, PDF-এর ৪ নম্বর পাতা'), findsOneWidget);
    expectRenderedPage(tester, '৩');
    await shot('journey-source-b');

    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'মাশরুম কীভাবে খাদ্য পায়?');
    await tester.pump();
    await tester.tap(find.byTooltip('প্রশ্ন পাঠাও'));
    await settle(tester, 1500);
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    expect(find.text('তোমার বইয়ে এর উত্তর পাইনি'), findsOneWidget);
    await shot('journey-teacher-abstain');

    // Profile lives in the header: back to the top first.
    await tester.drag(
      find.byType(Scrollable).hitTestable().first,
      const Offset(0, 3000),
    );
    await settle(tester);
    await tester.tap(find.byTooltip('প্রোফাইল ও সেটিংস').hitTestable().first);
    await settle(tester);
    // Aurora's Appearance setting: সিস্টেম / আলো / অন্ধকার (the old Night Sky theme was removed).
    await tester.tap(find.text('অন্ধকার'));
    await settle(tester);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.tap(find.text('শেখা'));
    await settle(tester);
    await shot('journey-dark-reader');
    await tester.tap(find.text('এআই শিক্ষক'));
    await settle(tester);
    await shot('journey-dark-teacher');
  });
}
