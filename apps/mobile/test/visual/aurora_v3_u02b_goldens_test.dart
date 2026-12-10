// Aurora 3.0 (U-02B) AI Teacher & Intelligent Learning Workspace verification screenshots.
// Rendered by Flutter with the real bundled Inter + Hind Siliguri + Noto Sans Bengali
// fonts and real demo PDF page images. All captures here are clearly identified test
// fixture demonstrations (not live production LLM calls).
//
//   flutter test -j 1 --update-goldens test/visual/aurora_v3_u02b_goldens_test.dart
//   flutter test -j 1 test/visual/aurora_v3_u02b_goldens_test.dart
@Tags(['golden'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:adhyay/app/app.dart';
import 'package:adhyay/app/router.dart';
import 'package:adhyay/core/content/models.dart';
import 'package:adhyay/core/photo/photo_questions.dart';
import 'package:adhyay/core/study/study_tools.dart';
import 'package:adhyay/design/aurora/aurora_v3_components.dart';
import 'package:adhyay/features/tutor/application/teacher_controller.dart';
import 'package:adhyay/features/tutor/data/tutor_repository.dart';
import 'package:adhyay/features/tutor/presentation/math_solver_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import '../features/aurora_teacher_test.dart' show ControlledTutor;
import '../features/math_solver_test.dart' show FakeStudyTools;
import 'journey_goldens_test.dart' show loadFonts;

class _GoldenPhotoSource implements PhotoSource {
  _GoldenPhotoSource(this.file);
  final File file;

  static Future<File> renderSample(Directory dir) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    // Ivory textbook page with ruled lines and an equation to demonstrate OCR
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 640, 360),
      Paint()..color = const Color(0xFFF6F8F3),
    );
    final linePaint = Paint()
      ..color = const Color(0xFFD5DFD9)
      ..strokeWidth = 2;
    for (var y = 64.0; y < 340; y += 52) {
      canvas.drawLine(Offset(32, y), Offset(608, y), linePaint);
    }
    canvas.drawRect(
      const Rect.fromLTWH(32, 32, 576, 296),
      Paint()
        ..color = const Color(0xFF092E28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    final header =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(fontSize: 22, fontFamily: 'Inter'),
          )
          ..pushStyle(ui.TextStyle(color: const Color(0xFF4B635C)))
          ..addText('NCTB Algebra • Exercise 4.1 (Q. 3)');
    final p1 = header.build()
      ..layout(const ui.ParagraphConstraints(width: 540));
    canvas.drawParagraph(p1, const Offset(52, 54));

    final eq =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(fontSize: 38, fontFamily: 'Inter'),
          )
          ..pushStyle(
            ui.TextStyle(
              color: const Color(0xFF092E28),
              fontWeight: FontWeight.w700,
            ),
          )
          ..addText('Solve:  2x + 3 = 11');
    final p2 = eq.build()..layout(const ui.ParagraphConstraints(width: 540));
    canvas.drawParagraph(p2, const Offset(52, 146));

    final image = await recorder.endRecording().toImage(640, 360);
    final bytes = (await image.toByteData(
      format: ui.ImageByteFormat.png,
    ))!.buffer.asUint8List();
    image.dispose();
    final file = File('${dir.path}/sample_exercise.png');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  @override
  Future<File?> take({required bool camera}) async => file;

  @override
  Future<File?> recover() async => null;
}

const _out = '../../../../docs/v2/u02b/screenshots';

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find
        .descendant(
          of: find.byWidgetPredicate(
            (w) => w is AuroraV3NavigationBar || w is AuroraV3NavigationRail,
          ),
          matching: find.text(label),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> _sendQuestion(
  WidgetTester tester,
  String question, {
  String sendTooltip = 'Send question',
  bool settle = true,
}) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.pump();
  await tester.tap(find.byTooltip(sendTooltip));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  setUpAll(loadFonts);

  final cit1 = demoBundle.citations['demo-cit-demo-sec-1-2-b1']!;
  final cit2 = demoBundle.citations['demo-cit-demo-sec-1-2-b2']!;
  final cit3 = demoBundle.citations['demo-cit-demo-sec-1-3-b1']!;

  // 1. AI Teacher welcome state (EN Light)
  testWidgets('01 welcome en light 393x852', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('u02b-welcome-');
    addTearDown(() => tmp.deleteSync(recursive: true));
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        photoStorageProvider.overrideWithValue(tmp),
        studyToolsProvider.overrideWithValue(FakeStudyTools()),
      ],
    );
    await _tapTab(tester, 'AI Teacher');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/01_welcome_en_light_393x852.png'),
    );
  });

  // 2. English conversation (checked AI explanation with verified sources)
  testWidgets('02 conversation en light 393x852', (tester) async {
    final tutor = ControlledTutor();
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      tutor: tutor,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
    );
    await _tapTab(tester, 'AI Teacher');
    await _sendQuestion(
      tester,
      'How do green plants make food using sunlight?',
      settle: false,
    );
    tutor.streams.single.add(
      TutorCompleted(
        TutorAnswer(
          status: 'grounded',
          text: '',
          claims: [
            Claim(
              text:
                  'Green plants capture sunlight energy in chlorophyll to convert water and carbon dioxide into glucose.',
              citationIds: [cit1.id],
              supportStatus: 'model_cited',
            ),
            Claim(
              text:
                  'Oxygen is released as a by-product during photosynthesis in the presence of light.',
              citationIds: [cit2.id],
              supportStatus: 'model_cited',
            ),
          ],
          citations: [cit1, cit2],
          limitations: const [],
        ),
        isMock: false,
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/02_conversation_en_light_393x852.png'),
    );
  });

  // 3. Bangla conversation (real demo grounded Bangla answer + Bangla citations)
  testWidgets('03 conversation bn light 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'bn', 'settings.theme_mode': 'light'},
    );
    await _tapTab(tester, 'এআই শিক্ষক');
    await _sendQuestion(
      tester,
      'আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?',
      sendTooltip: 'প্রশ্ন পাঠাও',
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/03_conversation_bn_light_393x852.png'),
    );
  });

  // 4. Detailed educational answer with equation highlight and structured claims
  testWidgets('04 detailed educational answer 393x852', (tester) async {
    final tutor = ControlledTutor();
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      tutor: tutor,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
    );
    await _tapTab(tester, 'AI Teacher');
    await _sendQuestion(
      tester,
      'Explain the chemical equation of photosynthesis step by step.',
      settle: false,
    );
    tutor.streams.single.add(
      TutorCompleted(
        TutorAnswer(
          status: 'grounded',
          text: '',
          claims: [
            Claim(
              text:
                  '1. Inputs: Plants absorb water through roots and carbon dioxide through leaf stomata.',
              citationIds: [cit1.id],
              supportStatus: 'model_cited',
            ),
            Claim(
              text: '6CO₂ + 6H₂O → C₆H₁₂O₆ + 6O₂',
              citationIds: [cit2.id],
              supportStatus: 'model_cited',
            ),
            Claim(
              text:
                  '2. Low light slows photosynthesis, and in complete darkness food production stops.',
              citationIds: [cit3.id],
              supportStatus: 'model_cited',
            ),
          ],
          citations: [cit1, cit2, cit3],
          limitations: const [],
        ),
        isMock: false,
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/04_detailed_educational_answer_393x852.png'),
    );
  });

  // 5. Answer with multiple citations (expanded evidence excerpts)
  testWidgets('05 multiple citations 393x852', (tester) async {
    final tutor = ControlledTutor();
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      tutor: tutor,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
    );
    await _tapTab(tester, 'AI Teacher');
    await _sendQuestion(
      tester,
      'How does light affect photosynthesis?',
      settle: false,
    );
    tutor.streams.single.add(
      TutorCompleted(
        TutorAnswer(
          status: 'grounded',
          text: '',
          claims: [
            Claim(
              text:
                  'Chlorophyll absorbs sunlight to drive glucose formation [1], while reduced light slows the reaction [2].',
              citationIds: [cit1.id, cit3.id],
              supportStatus: 'model_cited',
            ),
          ],
          citations: [cit1, cit3],
          limitations: const [],
        ),
        isMock: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(CustomScrollView).hitTestable().first,
      const Offset(0, -340),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read the excerpt').first);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/05_multiple_citations_393x852.png'),
    );
  });

  // 6. False-premise / misconception correction
  testWidgets('06 false premise correction 393x852', (tester) async {
    final tutor = ControlledTutor();
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      tutor: tutor,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
    );
    await _tapTab(tester, 'AI Teacher');
    await _sendQuestion(
      tester,
      'Why do plants make most of their food in total darkness?',
      settle: false,
    );
    tutor.streams.single.add(
      TutorCompleted(
        TutorAnswer(
          status: 'grounded',
          text: '',
          notice: 'misconception',
          claims: [
            Claim(
              text:
                  'Photosynthesis slows when light is dim and nearly stops in darkness; sunlight is required to produce glucose.',
              citationIds: [cit3.id],
              supportStatus: 'excerpt_only',
            ),
          ],
          citations: [cit3],
          limitations: const [],
        ),
        isMock: false,
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/06_false_premise_correction_393x852.png'),
    );
  });

  // 7. Insufficient-evidence response (honest abstention)
  testWidgets('07 insufficient evidence 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
    );
    await _tapTab(tester, 'AI Teacher');
    await _sendQuestion(tester, 'How do black holes form in deep space?');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/07_insufficient_evidence_393x852.png'),
    );
  });

  // 8. Loading state (real contract SSE stage: verifying)
  testWidgets('08 loading stage 393x852', (tester) async {
    final tutor = ControlledTutor();
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      tutor: tutor,
      prefs: {
        'settings.locale': 'en',
        'settings.theme_mode': 'light',
        'settings.reduce_motion': true,
      },
    );
    await _tapTab(tester, 'AI Teacher');
    await _sendQuestion(tester, 'Why do leaves look green?', settle: false);
    tutor.streams.single.add(const TutorStage('verifying'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/08_loading_stage_393x852.png'),
    );
  });

  // 9. Keyboard-open composer on AI Teacher (bottom bar hidden, composer clear)
  testWidgets('09 keyboard composer 393x852', (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 520);
    addTearDown(tester.view.resetViewInsets);
    final tmp = Directory.systemTemp.createTempSync('u02b-kb-');
    addTearDown(() => tmp.deleteSync(recursive: true));
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        photoStorageProvider.overrideWithValue(tmp),
        studyToolsProvider.overrideWithValue(FakeStudyTools()),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container.read(routerProvider).go(Routes.teacher);
    container
        .read(teacherProvider.notifier)
        .setDraft('সালোকসংশ্লেষণের সমীকরণ কী? 6CO₂ + 6H₂O');
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/09_keyboard_composer_393x852.png'),
    );
  });

  // 10. Snap & Solve (PhotoQuestionScreen with photo preview & OCR text)
  testWidgets('10 snap and solve 393x852', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('u02b-photo-');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final sampleFile = await tester.runAsync(
      () => _GoldenPhotoSource.renderSample(tmp),
    );
    final source = _GoldenPhotoSource(sampleFile!);
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [
        photoStorageProvider.overrideWithValue(tmp),
        photoSourceProvider.overrideWithValue(source),
        studyToolsProvider.overrideWithValue(FakeStudyTools()),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container.read(routerProvider).push(Routes.photo);
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take photo'));
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Read the question').last,
      200,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.tap(find.text('Read the question').last);
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 85));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/10_snap_and_solve_393x852.png'),
    );
  });

  // 11. Math Solver (step-by-step deterministic SymPy workspace)
  testWidgets('11 math solver 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'en', 'settings.theme_mode': 'light'},
      overrides: [studyToolsProvider.overrideWithValue(FakeStudyTools())],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container.read(routerProvider).push(Routes.math, extra: '2x + 3 = 11');
    await tester.pumpAndSettle();
    expect(find.byType(MathSolverScreen), findsOneWidget);
    await tester.tap(find.text('Solve step by step'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/11_math_solver_393x852.png'),
    );
  });

  // 12. Source-page preview (verified match banner + real PDF page + highlight)
  testWidgets('12 source page preview 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      pdf: PageImageRenderer(),
      prefs: {'settings.locale': 'bn', 'settings.theme_mode': 'light'},
    );
    await _tapTab(tester, 'এআই শিক্ষক');
    await _sendQuestion(
      tester,
      'আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?',
      sendTooltip: 'প্রশ্ন পাঠাও',
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AdhyayApp)),
    );
    container.read(routerProvider).push(Routes.citation(cit3.id));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/12_source_page_preview_393x852.png'),
    );
  });

  // 13. Dark mode (Bangla AI Teacher conversation in Midnight Dark theme)
  testWidgets('13 dark mode bn 393x852', (tester) async {
    await pumpApp(
      tester,
      size: const Size(393, 852),
      dpr: 2,
      prefs: {'settings.locale': 'bn', 'settings.theme_mode': 'dark'},
    );
    await _tapTab(tester, 'এআই শিক্ষক');
    await _sendQuestion(
      tester,
      'আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?',
      sendTooltip: 'প্রশ্ন পাঠাও',
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/13_dark_mode_bn_393x852.png'),
    );
  });

  // 14. Tablet layout (1366x1024 extended rail + side-by-side answer & sources)
  testWidgets('14 tablet layout 1366x1024', (tester) async {
    await pumpApp(
      tester,
      size: const Size(1366, 1024),
      dpr: 1,
      prefs: {'settings.locale': 'bn', 'settings.theme_mode': 'light'},
    );
    await _tapTab(tester, 'এআই শিক্ষক');
    await _sendQuestion(
      tester,
      'আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?',
      sendTooltip: 'প্রশ্ন পাঠাও',
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/14_tablet_layout_1366x1024.png'),
    );
  });
}
