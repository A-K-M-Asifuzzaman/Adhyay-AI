import 'dart:math';

import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/features/curriculum/presentation/choose_book_screen.dart';
import 'package:adhyay/features/curriculum/presentation/learn_screen.dart';
import 'package:adhyay/features/curriculum/presentation/official_books_screen.dart';
import 'package:adhyay/features/home/presentation/home_screen.dart';
import 'package:adhyay/features/reader/presentation/source_page_screen.dart';
import 'package:adhyay/features/tutor/presentation/teacher_screen.dart';
import 'package:adhyay/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// D-02 student journey on a real NCTB book against the single demo API (:8303) and the
/// Firebase Auth Emulator. Run with tool/capture_screenshots.sh and:
///
///   --dart-define=ADHYAY_DATA_SOURCE=api
///   --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8303
///   --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099
///   --dart-define=ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local
///   --dart-define=ADHYAY_EDITION_ID=demo-original-2026
///
/// Learner A picks Class 7 English, adds the official Class 7 Science book (the device
/// downloads it from NCTB and checks its SHA-256), reads Chapter Fourteen, asks the AI
/// Teacher, opens a citation, uses Guide me, reopens the conversation from History,
/// practises (NCTB chapter if it has questions, else the demonstration book), checks
/// Progress, then signs out; learner B sees none of it. System back is the binding's
/// popRoute, the path Android's back key takes. Prints ADHYAY_SHOT / ADHYAY_NOTE lines.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final run = Random.secure().nextInt(1 << 32).toRadixString(16);
  String password() => List.generate(
    16,
    (_) => Random.secure().nextInt(36).toRadixString(36),
  ).join();
  String email(String who) => 'd02-$who-$run@example.test';

  const question = 'What is global warming?';
  const guideQuestion = 'Why is the earth getting warmer?';
  const chapterTitle = 'Chapter Fourteen Change of Climate';

  Future<void> settle(WidgetTester tester, [int ms = 800]) async {
    await tester.pumpAndSettle();
    await Future<void>.delayed(Duration(milliseconds: ms));
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) async {
    debugPrint('ADHYAY_SHOT:$name');
    await Future<void>.delayed(const Duration(milliseconds: 2200));
  }

  void note(String text) => debugPrint('ADHYAY_NOTE:$text');

  Future<void> waitFor(
    WidgetTester tester,
    Finder finder, {
    int seconds = 20,
  }) async {
    for (var i = 0; i < seconds * 4; i++) {
      if (finder.evaluate().isNotEmpty) return;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await tester.pump();
    }
    await shot('zz-timed-out');
    expect(finder, findsWidgets, reason: 'timed out waiting');
  }

  /// Matches whatever any of [finders] matches.
  Finder anyOf(List<Finder> finders) => find.byElementPredicate(
    (e) => finders.any((f) => f.evaluate().contains(e)),
  );

  /// Scrolls the visible page (either direction) until [finder] is on screen, then taps.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle();
    for (final delta in [250.0, -250.0]) {
      if (finder.evaluate().isNotEmpty) break;
      try {
        await tester.scrollUntilVisible(
          finder,
          delta,
          maxScrolls: 60,
          scrollable: find.byType(Scrollable).hitTestable().first,
        );
      } on Object {
        // Not below: try above.
      }
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await settle(tester);
  }

  Future<void> tapNav(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(AuroraV3NavigationBar),
        matching: find.text(label),
      ),
    );
    await settle(tester);
  }

  /// Android's back key: the engine sends popRoute, which the binding hands to the router.
  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  Future<void> openProfile(
    WidgetTester tester, [
    String tip = 'Profile and settings',
  ]) async {
    await tester.tap(find.byTooltip(tip).first);
    await settle(tester);
  }

  Finder submit(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is FilledButton),
    matching: find.text(label),
  );

  Future<void> createAccount(WidgetTester tester, String who) async {
    await waitFor(tester, find.byType(SignInScreen));
    await tester.tap(find.text('Create account'));
    await settle(tester);
    for (final (i, value) in [email(who), password()].indexed) {
      // The emulator IME can drop text set right after focus changes: tap, wait, set.
      await tester.ensureVisible(find.byType(TextFormField).at(i));
      await settle(tester, 300);
      await tester.tap(find.byType(TextFormField).at(i));
      await settle(tester, 1000);
      await tester.enterText(find.byType(TextFormField).at(i), value);
      await settle(tester, 300);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await tapVisible(tester, submit('Create account'));
    await waitFor(tester, find.byType(AuroraV3NavigationBar), seconds: 30);
    await settle(tester);
  }

  Future<void> signOut(WidgetTester tester) async {
    await openProfile(tester);
    await tapVisible(tester, find.text('Sign out'));
    await waitFor(tester, find.byType(SignInScreen));
  }

  Future<void> ask(WidgetTester tester, String text) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      await tester.tap(find.byType(TextField));
      await settle(tester, 1000);
      await tester.enterText(find.byType(TextField), text);
      await settle(tester, 300);
      final field = tester.widget<TextField>(find.byType(TextField));
      if (field.controller!.text == text) break;
      note('text-input-reentered');
    }
    await tester.tap(find.byTooltip('Send question'));
    await tester.pump();
    await waitFor(tester, find.text(text), seconds: 10);
  }

  /// Waits for [done]. A failed turn (the API's tutor gateway can time out) is shown,
  /// reported and retried with the app's own Try again, at most twice.
  Future<void> awaitTurn(WidgetTester tester, Finder done, String tag) async {
    final failed = find.text("Couldn't get an answer");
    for (var attempt = 0; ; attempt++) {
      await waitFor(
        tester,
        anyOf([done, failed, find.text("Your book doesn't answer this")]),
        seconds: 120,
      );
      await settle(tester);
      if (failed.evaluate().isEmpty || attempt == 2) return;
      note('tutor-failed-retry:$tag:${attempt + 1}');
      await shot('$tag-failed-${attempt + 1}');
      await tapVisible(tester, find.text('Try again'));
    }
  }

  final answered = find.textContaining(
    RegExp(r'^From (one|\d+) pages? of the book$'),
  );

  testWidgets('D-02 NCTB journey on Android', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('settings.locale', 'en');
    await app.main();
    await settle(tester);
    if (find.byType(SignInScreen).evaluate().isEmpty) {
      await waitFor(tester, find.byTooltip('Profile and settings'));
      await signOut(tester);
    }
    await waitFor(tester, find.byType(SignInScreen));
    await shot('n01-sign-in');

    // 1. Throwaway account on the Auth Emulator.
    await createAccount(tester, 'a');
    await waitFor(tester, find.text('Choose your class'));
    await shot('n02-signed-in-home');

    // 2. Class 7, English. First the Choose screen's own path to the official list.
    await tapVisible(tester, find.text('Choose class and subject'));
    await waitFor(tester, find.text('Class 7'));
    await tester.tap(find.text('Class 7'));
    await tester.tap(find.text('English'));
    await settle(tester);
    await shot('n03-choose-class7-english');
    await tapVisible(
      tester,
      find.text("Your class's official textbooks on nctb.gov.bd"),
    );
    await waitFor(tester, find.byType(OfficialBooksScreen));
    await settle(tester, 1500);
    final needsSaved = find
        .text('Choose your class first')
        .evaluate()
        .isNotEmpty;
    note(
      'official-from-unsaved-choice:${needsSaved ? 'empty-choose-your-class-first' : 'listed'}',
    );
    await shot('n04-official-from-choose');
    await systemBack(tester); // official -> choose
    expect(find.byType(OfficialBooksScreen), findsNothing);
    await systemBack(tester); // choose -> home
    expect(find.byType(ChooseBookScreen), findsNothing);

    // Guided setup saves class and medium without a book.
    await openProfile(tester);
    await tapVisible(tester, find.text('Guided study setup'));
    await tapVisible(tester, find.text('Get started'));
    await tapVisible(tester, find.text('Next'));
    await waitFor(tester, find.text('Class 7'));
    await tapVisible(tester, find.text('Class 7'));
    await tapVisible(tester, find.text('English'));
    await shot('n05-setup-class7-english');
    await tapVisible(tester, find.text('Next'));
    await settle(tester, 1500);
    await tapVisible(tester, find.text('Finish setup'));

    // 3. Home.
    await tapNav(tester, 'Home');
    await shot('n06-home');

    // 4. Learn -> official NCTB books -> Science -> Add (download from NCTB + SHA-256).
    await tapNav(tester, 'Learn');
    await settle(tester, 1500);
    await shot('n07-learn-empty');
    // Android back on a non-home tab root returns to Home.
    await systemBack(tester);
    final backHome =
        find.byType(LearnScreen).evaluate().isEmpty &&
        find.byType(HomeScreen).evaluate().isNotEmpty;
    expect(backHome, isTrue, reason: 'back on the Learn root should go Home');
    note('back-from-learn-root:${backHome ? 'home' : 'stayed'}');
    await tapNav(tester, 'Learn');
    final official = find.text(
      "Your class's official textbooks on nctb.gov.bd",
    );
    if (official.evaluate().isEmpty) {
      final choose = find.text('Choose class and subject');
      await tapVisible(
        tester,
        choose.evaluate().isNotEmpty
            ? choose
            : find.text('Change class or subject'),
      );
    }
    await tapVisible(tester, official);
    await waitFor(tester, find.text('Ready to add'), seconds: 30);
    await tester.tap(find.byType(TextField));
    await settle(tester, 1000);
    await tester.enterText(find.byType(TextField), 'Science');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    // "Science" also matches "Home Science": take the card whose title is exactly Science.
    final scienceCard = find
        .ancestor(
          of: find.descendant(
            of: find.byType(AuroraLearningCard),
            matching: find.text('Science'),
          ),
          matching: find.byType(AuroraLearningCard),
        )
        .first;
    final add = find.descendant(of: scienceCard, matching: find.text('Add'));
    expect(add, findsOneWidget);
    await shot('n08-official-science');
    final addStarted = DateTime.now();
    await tester.tap(add);
    await tester.pump(const Duration(milliseconds: 300));
    await shot('n09-adding');
    await waitFor(
      tester,
      find.descendant(of: scienceCard, matching: find.text('In your library')),
      seconds: 300,
    );
    note(
      'nctb-download-seconds:${DateTime.now().difference(addStarted).inSeconds}',
    );
    expect(
      find.text("Couldn't download this book from NCTB. Try again."),
      findsNothing,
    );
    await shot('n10-added');

    // 5. Open the book in the NCTB edition, Chapter Fourteen, the reader and its PDF page.
    await tapVisible(
      tester,
      find.descendant(of: scienceCard, matching: find.text('Open')),
    );
    await waitFor(tester, find.byType(ChooseBookScreen));
    await waitFor(tester, find.text('2026 · nctb-2026'));
    await tapVisible(tester, find.text('2026 · nctb-2026'));
    final science = find.descendant(
      of: find.byType(ChooseBookScreen),
      matching: find.widgetWithText(ListTile, 'Science'),
    );
    await waitFor(tester, science);
    await shot('n11-choose-nctb-edition');
    await tapVisible(tester, science);
    await waitFor(tester, find.text(chapterTitle), seconds: 60);
    await tapVisible(tester, find.text(chapterTitle));
    await shot('n12-learn-nctb-chapter14');
    await tapVisible(tester, find.text('Page 167'));
    await waitFor(
      tester,
      find.byTooltip('Ask about this section'),
      seconds: 30,
    );
    await waitFor(
      tester,
      find.textContaining('Change of climate 167'),
      seconds: 30,
    );
    await shot('n13-reader');
    await tapVisible(tester, find.textContaining('Original page').first);
    await waitFor(tester, find.byType(SourcePageScreen));
    final pageImage = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          (w.semanticLabel?.startsWith('Image of original page') ?? false),
    );
    await waitFor(tester, pageImage, seconds: 60);
    expect(
      find.text("Couldn't show the page image. Its text is below."),
      findsNothing,
    );
    await shot('n14-pdf-page');
    await systemBack(tester); // page -> reader
    expect(find.byType(SourcePageScreen), findsNothing);
    expect(find.byTooltip('Ask about this section'), findsOneWidget);

    // 6. AI Teacher.
    await tester.tap(find.byTooltip('Ask about this section'));
    await settle(tester);
    await waitFor(tester, find.byType(TeacherScreen));
    // Keyboard overlap: the composer must stay above the soft keyboard.
    await tester.tap(find.byType(TextField));
    await settle(tester, 1500);
    final view = tester.view;
    final inset = view.viewInsets.bottom / view.devicePixelRatio;
    final screenH = view.physicalSize.height / view.devicePixelRatio;
    final fieldBottom = tester.getRect(find.byType(TextField)).bottom;
    note(
      'keyboard-inset:${inset.toStringAsFixed(0)} field-bottom:${fieldBottom.toStringAsFixed(0)} visible-height:${(screenH - inset).toStringAsFixed(0)}',
    );
    expect(fieldBottom, lessThanOrEqualTo(screenH - inset + 0.5));
    await shot('n15-composer-keyboard');
    final asked = DateTime.now();
    await ask(tester, question);
    await tester.pump(const Duration(milliseconds: 500));
    await shot('n16-answer-loading');
    await awaitTurn(tester, answered, 'n17');
    note('answer-seconds:${DateTime.now().difference(asked).inSeconds}');
    await settle(tester);
    await shot('n17-answer');
    expect(answered, findsWidgets, reason: 'expected a cited answer');
    note(
      'answer-kind:${find.text('AI explanation, checked against the cited pages').evaluate().isNotEmpty
          ? 'ai-checked'
          : find.text("The textbook's own words").evaluate().isNotEmpty
          ? 'textbook'
          : 'other'}',
    );
    expect(
      find.text('Prepared demonstration answer, not generated live'),
      findsNothing,
    );

    // 7. Citation -> source page -> back.
    await tapVisible(tester, find.textContaining(RegExp(r'^Open page ')));
    await waitFor(tester, find.byType(SourcePageScreen));
    await waitFor(tester, pageImage, seconds: 60);
    note(
      'citation-match:${find.text("The quote matches this page's text exactly.").evaluate().isNotEmpty}',
    );
    await shot('n18-citation-source');
    await systemBack(tester);
    expect(find.byType(SourcePageScreen), findsNothing);
    expect(find.byType(TeacherScreen), findsOneWidget);
    expect(answered, findsWidgets);
    await shot('n19-back-to-answer');

    // 8. Guide me: answer withheld, hints shown, then Show me the answer.
    await tapVisible(tester, find.text('Guide me'));
    await ask(tester, guideQuestion);
    final withheld = find.text(
      "The book's answer stays hidden until you ask for it or reply.",
    );
    await awaitTurn(tester, withheld, 'n20');
    await shot('n20-guide-me-hint');
    expect(withheld, findsOneWidget);
    expect(find.byKey(const ValueKey('tutor-show-answer')), findsOneWidget);
    note('guide-hints:${find.text('Hint').evaluate().length}');
    final before = answered.evaluate().length;
    await tapVisible(tester, find.byKey(const ValueKey('tutor-show-answer')));
    for (var i = 0; i < 480 && answered.evaluate().length <= before; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await tester.pump();
    }
    await settle(tester);
    await shot('n21-guide-me-revealed');
    expect(answered.evaluate().length, greaterThan(before));

    // 9. History: start a new conversation, then reopen the old one.
    await tapVisible(
      tester,
      find.byKey(const ValueKey('teacher-new-chat-btn')),
    );
    expect(find.text(question), findsNothing);
    await tapVisible(tester, find.byKey(const ValueKey('teacher-history-btn')));
    final entry = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('tutor-history-') &&
          !(w.key! as ValueKey<String>).value.startsWith(
            'tutor-history-menu',
          ) &&
          (w.key! as ValueKey<String>).value != 'tutor-history-more',
    );
    await waitFor(tester, entry);
    await shot('n22-history');
    await tester.tap(entry.first);
    await settle(tester);
    await waitFor(tester, find.text(question), seconds: 30);
    await waitFor(tester, answered, seconds: 30);
    await shot('n23-history-reopened');

    // Bangla rendering, once: Home and AI Teacher.
    await openProfile(tester);
    await tapVisible(tester, find.text('বাংলা'));
    await tapNav(tester, 'হোম');
    await shot('n24-bn-home');
    await tapNav(tester, 'এআই শিক্ষক');
    await shot('n25-bn-teacher');
    await openProfile(tester, 'প্রোফাইল ও সেটিংস');
    await tapVisible(tester, find.text('English'));
    await tapNav(tester, 'Home');

    // 10. Practice: the NCTB chapter first, honestly.
    await tapNav(tester, 'Practice');
    await waitFor(tester, find.text(chapterTitle), seconds: 30);
    final chapterCard = find
        .ancestor(
          of: find.text(chapterTitle),
          matching: find.byType(AuroraLearningCard),
        )
        .first;
    await tapVisible(
      tester,
      find.descendant(of: chapterCard, matching: find.text('Start practice')),
    );
    await waitFor(
      tester,
      anyOf([
        find.text('No practice questions for this chapter yet.'),
        find.textContaining(RegExp(r'^Question 1 of')),
      ]),
      seconds: 30,
    );
    final nctbHasQuestions = find
        .textContaining(RegExp(r'^Question 1 of'))
        .evaluate()
        .isNotEmpty;
    note('nctb-chapter14-practice:${nctbHasQuestions ? 'questions' : 'none'}');
    await shot('n26-nctb-practice-state');

    // The demonstration book (Class 6 English) only when the NCTB chapter has none.
    if (!nctbHasQuestions) {
      await tapNav(tester, 'Learn');
      // The book chooser, as the official catalogue's Open reaches it.
      GoRouter.of(
        tester.element(find.byType(Scaffold).first),
      ).push('/learn/choose');
      await settle(tester);
      await waitFor(tester, find.byType(ChooseBookScreen));
      await waitFor(tester, find.text('Class 6'));
      await tester.tap(find.text('Class 6'));
      await settle(tester);
      await tapVisible(tester, find.text('2026 · demo-original-2026'));
      final demo = find.descendant(
        of: find.byType(ChooseBookScreen),
        matching: find.widgetWithText(
          ListTile,
          'DEMONSTRATION CONTENT - Water changes (not NCTB)',
        ),
      );
      await waitFor(tester, demo);
      await tapVisible(tester, demo);
      await tapNav(tester, 'Practice');
      await tapVisible(tester, find.text('Start practice'));
      await waitFor(
        tester,
        find.textContaining(RegExp(r'^Question 1 of')),
        seconds: 30,
      );
    }
    await shot('n27-attempt');
    // D-02 pilot: NCTB questions are labelled as AI-generated, never as the demo book's.
    void expectPilotNotice() {
      expect(
        find.textContaining('AI-generated practice questions'),
        findsWidgets,
      );
      expect(find.textContaining("Adhyay's demonstration book"), findsNothing);
    }

    if (nctbHasQuestions) expectPilotNotice();
    // Answer every question but the last: first option each time.
    for (var q = 0; q < 10; q++) {
      final hasNext = find.text('Next').evaluate().isNotEmpty;
      if (!hasNext) break;
      final options = find.byType(RadioListTile<String>);
      if (options.evaluate().isNotEmpty) {
        await tapVisible(tester, options.first);
      } else if (find.byType(TextField).evaluate().isNotEmpty) {
        await tester.tap(find.byType(TextField));
        await settle(tester, 1000);
        await tester.enterText(find.byType(TextField), '4');
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(tester);
      }
      await tapVisible(tester, find.text('Next'));
    }
    await tapVisible(tester, find.text('Review answers'));
    await shot('n28-review');
    await tapVisible(tester, find.text('Submit answers'));
    await waitFor(tester, find.byType(AlertDialog));
    await shot('n29-submit-dialog');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Submit answers'),
      ),
    );
    await settle(tester);
    await waitFor(
      tester,
      find.textContaining(RegExp(r'^\d+ of \d+ correct$')),
      seconds: 30,
    );
    await settle(tester);
    if (nctbHasQuestions) expectPilotNotice();
    expect(find.textContaining(RegExp(r'^Correct · \d+$')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Incorrect · \d+$')), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'^Not answered · \d+$')),
      findsOneWidget,
    );
    await shot('n30-result');
    await tapVisible(tester, find.text('Explanation').first);
    await tapVisible(tester, find.text('Source evidence').first);
    await shot('n31-explanation-evidence');
    await tapVisible(
      tester,
      find.textContaining(RegExp(r'^Source: page ')).first,
    );
    await waitFor(tester, find.byType(SourcePageScreen));
    await settle(tester, 1500);
    await shot('n31b-practice-evidence-page');
    await systemBack(tester);
    expect(find.byType(SourcePageScreen), findsNothing);

    // 11. Progress: reading and score.
    await tapVisible(tester, find.text('Back to practice'));
    await tapVisible(tester, find.text('Your progress'));
    await waitFor(
      tester,
      find.textContaining(RegExp(r'\d+ of \d+ correct')),
      seconds: 30,
    );
    await shot('n32-progress');
    final reading = find.text(chapterTitle);
    if (reading.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        reading,
        250,
        scrollable: find.byType(Scrollable).hitTestable().first,
        maxScrolls: 30,
      );
    }
    expect(reading, findsWidgets);
    await settle(tester);
    await shot('n33-progress-reading');
    await systemBack(tester);

    // 12. Sign out; learner B sees nothing of A's.
    await tapNav(tester, 'Home');
    await signOut(tester);
    await createAccount(tester, 'b');
    await waitFor(tester, find.text('Choose your class'));
    await tapNav(tester, 'AI Teacher');
    expect(find.text(question), findsNothing);
    expect(find.text(guideQuestion), findsNothing);
    await tapVisible(tester, find.byKey(const ValueKey('teacher-history-btn')));
    await waitFor(tester, find.text('No conversations yet'));
    await shot('n34-b-history-empty');
    await systemBack(tester);
    await tapNav(tester, 'Practice');
    expect(find.textContaining(RegExp(r'\d+ of \d+ correct')), findsNothing);
    await tapVisible(tester, find.text('Your progress'));
    await waitFor(tester, find.text('Nothing recorded yet'));
    await shot('n35-b-progress-empty');
    await systemBack(tester);
    await tapNav(tester, 'Home');
    await tapVisible(tester, find.text('Choose class and subject'));
    await waitFor(tester, find.text('Class 7'));
    await tester.tap(find.text('Class 7'));
    await tester.tap(find.text('English'));
    await settle(tester, 1500);
    expect(find.textContaining('nctb-2026'), findsNothing);
    await shot('n36-b-library-no-nctb');
    await systemBack(tester);
    note('journey-complete');
  });
}
