import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show FramePhase, PlatformDispatcher;

import 'package:adhyay/app/app.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/features/account/presentation/sign_in_screen.dart';
import 'package:adhyay/features/curriculum/presentation/choose_book_screen.dart';
import 'package:adhyay/features/practice/presentation/result_screen.dart';
import 'package:adhyay/features/tutor/application/teacher_controller.dart';
import 'package:adhyay/main.dart' as app;
import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show debugProfileLayoutsEnabled;
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const capture = bool.fromEnvironment('ADHYAY_UI06_CAPTURE');
const trace = bool.fromEnvironment('ADHYAY_UI06_TRACE');
const traceStage = String.fromEnvironment('ADHYAY_UI06_TRACE_STAGE');
const nativeLifecycle = bool.fromEnvironment('ADHYAY_UI06_NATIVE_LIFECYCLE');
const visualQa = bool.fromEnvironment('ADHYAY_UI07_VISUAL_QA');
const practiceBenchmark = bool.fromEnvironment('ADHYAY_UI06_PRACTICE_BENCH');
const benchmarkLightweight = bool.fromEnvironment(
  'ADHYAY_UI06_BENCH_LIGHTWEIGHT',
);
const profileWidgets = bool.fromEnvironment('ADHYAY_UI06_PROFILE_WIDGETS');

/// Run against the seeded loopback API and Firebase emulator on a disposable device.
/// Use the same defines and test body on either side of a performance change.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('authorized Aurora motion and rendering journey', (tester) async {
    expect(const String.fromEnvironment('ADHYAY_DATA_SOURCE'), 'api');
    expect(
      const String.fromEnvironment('ADHYAY_API_BASE_URL'),
      startsWith('http://127.0.0.1:'),
    );
    expect(
      const String.fromEnvironment('ADHYAY_AUTH_EMULATOR'),
      startsWith('127.0.0.1:'),
    );
    expect(
      const String.fromEnvironment('ADHYAY_EDITION_ID'),
      'demo-original-2026',
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('settings.locale', 'en');
    await prefs.setString('settings.theme_mode', 'dark');
    final frames = <FrameTiming>[];
    final steps = <({String name, int start, int end, int rss})>[];
    Object? frameworkError;
    SchedulerBinding.instance.addTimingsCallback(frames.addAll);
    addTearDown(
      () => SchedulerBinding.instance.removeTimingsCallback(frames.addAll),
    );

    Future<void> traceAction(Future<void> Function() action) async {
      final oldBuilds = debugProfileBuildsEnabledUserWidgets;
      final oldLayouts = debugProfileLayoutsEnabled;
      final timeline = await binding.traceTimeline(() async {
        debugProfileBuildsEnabledUserWidgets = profileWidgets;
        debugProfileLayoutsEnabled = profileWidgets;
        try {
          await action();
        } finally {
          debugProfileBuildsEnabledUserWidgets = oldBuilds;
          debugProfileLayoutsEnabled = oldLayouts;
        }
      }, streams: ['Dart', 'Embedder', 'GC']);
      final file = File(
        '${Directory.systemTemp.path}/adhyay-ui06-timeline.json',
      );
      await file.writeAsString(jsonEncode(timeline.toJson()));
      debugPrint('ADHYAY_UI06_TRACE:${file.path}');
    }

    Future<void> phase(String name, Future<void> Function() action) async {
      final start = Timeline.now;
      final task = TimelineTask()
        ..start('Aurora journey', arguments: {'step': name});
      try {
        debugPrint('ADHYAY_UI06_STEP:$name');
        if (trace && name == traceStage) {
          await traceAction(action);
        } else {
          await action();
        }
      } finally {
        final error = tester.takeException();
        if (error != null) {
          debugPrint('ADHYAY_UI06_FRAMEWORK_ERROR:$name');
          frameworkError ??= error;
        }
        task.finish();
        steps.add((
          name: name,
          start: start,
          end: Timeline.now,
          rss: ProcessInfo.currentRss,
        ));
      }
    }

    Future<void> waitFor(Finder target) async {
      for (var i = 0; target.evaluate().isEmpty && i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(target, findsWidgets);
    }

    Future<void> tap(Finder target) async {
      await waitFor(target);
      await tester.ensureVisible(target.first);
      await tester.pump();
      await waitFor(target.hitTestable());
      await tester.tap(target.hitTestable().first);
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
    }

    Future<void> nav(String label) => tap(
      find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is NavigationBar || w is NavigationRail,
        ),
        matching: find.text(label),
      ),
    );
    Future<void> back() async {
      await tap(find.byType(BackButton).hitTestable());
    }

    Future<void> shot(String name) async {
      if (!capture) return;
      debugPrint('ADHYAY_UI06_SHOT:$name');
      await Future<void>.delayed(const Duration(milliseconds: 1400));
    }

    Future<void> createLearner() async {
      await waitFor(find.byType(SignInScreen));
      final fields = find.byType(TextFormField);
      await waitFor(fields);
      if (visualQa && !practiceBenchmark) await shot('sign-in');
      final learner = Random.secure().nextInt(1 << 32).toRadixString(16);
      await tester.enterText(fields.first, 'motion-$learner@example.test');
      await tester.enterText(fields.at(1), 'demo-pass-$learner');
      FocusManager.instance.primaryFocus?.unfocus();
      await tap(find.text('Create account'));
      await waitFor(find.text('Choose your class'));
    }

    Future<void> selectCatalogue() async {
      await tap(find.text('Choose class and subject'));
      if (visualQa && !practiceBenchmark) await shot('class-selection');
      await tap(find.text('Class 6'));
      await tap(find.text('English'));
      final subjects = find.descendant(
        of: find.byType(ChooseBookScreen),
        matching: find.byType(ListTile),
      );
      if (visualQa && !practiceBenchmark) {
        await waitFor(subjects);
        await shot('book-selection');
      }
      await tap(subjects);
      await waitFor(find.text('Open chapter'));
    }

    Future<void> practiceRounds() async {
      for (var run = 0; run <= 5; run++) {
        final label = run == 0 ? 'warmup' : 'round-$run';
        await nav('Home');
        await phase('$label/practice', () async {
          await phase('$label/tab', () => nav('Practice'));
          await phase('$label/entry', () async {
            await tap(find.text('Start practice'));
            await waitFor(find.textContaining('Question 1 of'));
          });
          expect(
            find.text(
              'In this demonstration, what does condensation change water vapour into?',
            ),
            findsOneWidget,
          );
          await phase('$label/answer-1', () {
            return tap(find.byType(RadioListTile<String>).first);
          });
          await phase('$label/next', () => tap(find.text('Next')));
          expect(
            find.text(
              'In this demonstration, what does evaporation change liquid water into?',
            ),
            findsOneWidget,
          );
          await phase('$label/answer-2', () {
            return tap(find.byType(RadioListTile<String>).at(1));
          });
          await phase('$label/review', () => tap(find.text('Review answers')));
          await phase('$label/edit', () => tap(find.text('Question 1')));
          await phase('$label/review-again', () {
            return tap(find.text('Review answers'));
          });
        });
        await phase('$label/open-confirmation', () async {
          await tap(find.text('Submit answers'));
          expect(find.byType(AlertDialog), findsOneWidget);
        });
        await phase('$label/submit', () async {
          await tester.tap(
            find
                .descendant(
                  of: find.byType(AlertDialog),
                  matching: find.text('Submit answers'),
                )
                .hitTestable(),
          );
          await waitFor(find.byType(ResultScreen));
        });
        await phase('$label/result', () async {
          await waitFor(find.textContaining(RegExp(r'^\d+ of \d+ correct$')));
          await tester.pumpAndSettle();
        });
        await tap(find.text('Back to practice'));
      }
    }

    var streamingUpdates = 0;
    Future<void> journey() async {
      await phase('launch-auth', () async {
        await app.main();
        await waitFor(
          find.byWidgetPredicate(
            (w) =>
                w is SignInScreen ||
                w is Tooltip && w.message == 'Profile and settings',
          ),
        );
        if (find.byType(SignInScreen).evaluate().isEmpty) {
          await tester.tap(find.byTooltip('Profile and settings'));
          final signOut = find.text('Sign out').hitTestable();
          await waitFor(signOut);
          await tester.tap(signOut);
        }
        await createLearner();
      });
      await phase('dashboard', () async => nav('Learn'));
      await phase('catalogue', selectCatalogue);
      if (practiceBenchmark) {
        if (benchmarkLightweight) {
          final container = ProviderScope.containerOf(
            tester.element(find.byType(AdhyayApp)),
          );
          await container.read(settingsProvider.notifier).setLightweight(true);
          await tester.pumpAndSettle();
        }
        await practiceRounds();
        return;
      }
      await shot('library');
      await phase('primary-navigation', () async {
        await nav('Home');
        await shot('dashboard');
        await nav('Practice');
        await shot('practice');
        await nav('AI Teacher');
        await shot('teacher');
        await nav('Learn');
      });
      await phase('reader-open-scroll', () async {
        await tap(find.text('Open chapter'));
        await waitFor(find.byTooltip('Table of contents'));
        await tester.fling(
          find.byType(ListView).hitTestable().first,
          const Offset(0, -230),
          650,
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 16));
      });
      await shot('reader');
      await phase('chapter-and-paper', () async {
        await tap(find.byTooltip('Table of contents'));
        await shot('chapter-sheet');
        await tap(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Condensation'),
          ),
        );
        await tap(find.byTooltip('Show menu'));
        await tap(find.text('Reading appearance'));
        await tap(find.text('Warm paper'));
        await tap(find.text('Close'));
      });
      await phase('teacher-submit-stream', () async {
        await tap(find.byTooltip('Ask about this section'));
        final container = ProviderScope.containerOf(
          tester.element(find.byType(AdhyayApp)),
        );
        final subscription = container.listen(
          teacherProvider.select(
            (state) => switch (state.turn) {
              TurnSending(:final partial) => partial,
              _ => null,
            },
          ),
          (_, value) {
            if (value != null && value.isNotEmpty) streamingUpdates++;
          },
        );
        try {
          if (capture) await tap(find.byType(TextField));
          await tester.enterText(
            find.byType(TextField),
            'Describe the two changes of state.',
          );
          await tester.pump();
          if (capture) await tester.pumpAndSettle();
          await shot('teacher-keyboard');
          await tap(find.byTooltip('Send question'));
          await waitFor(find.text('From 2 pages of the book'));
          await tester.pumpAndSettle();
        } finally {
          subscription.close();
        }
      });
      await shot('teacher-answer');
      await phase('teacher-evidence', () async {
        await tap(find.text('Read the excerpt'));
        await tester.ensureVisible(find.text('Sources'));
        await tester.pumpAndSettle();
        await shot('teacher-evidence');
        await tap(find.text('Open page D-8'));
        await waitFor(find.text("The quote matches this page's text exactly."));
        if (visualQa) await shot('source-page');
        await back();
      });
      if (visualQa) {
        await phase('photo-question', () async {
          await tap(find.byTooltip('Photo question'));
          await waitFor(find.text('Take photo'));
          await shot('photo');
          await back();
        });
      }

      await phase('practice-navigation', () async {
        Timeline.instantSync('Practice: open branch');
        await nav('Practice');
        Timeline.instantSync('Practice: start attempt');
        await tap(find.text('Start practice'));
        await waitFor(find.textContaining('Question 1 of'));
        Timeline.instantSync('Practice: choose first answer');
        await tap(find.byType(RadioListTile<String>).first);
        await shot('practice-choice');
        Timeline.instantSync('Practice: next');
        await tap(find.text('Next'));
        Timeline.instantSync('Practice: choose second answer');
        await tap(find.byType(RadioListTile<String>).at(1));
        Timeline.instantSync('Practice: review');
        await tap(find.text('Review answers'));
        Timeline.instantSync('Practice: edit');
        await tap(find.text('Question 1'));
        Timeline.instantSync('Practice: review again');
        await tap(find.text('Review answers'));
      });
      await shot('practice-review');
      await phase('submission-result-analytics', () async {
        await tap(find.text('Submit answers'));
        await tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Submit answers'),
          ),
        );
        await waitFor(find.textContaining(RegExp(r'^\d+ of \d+ correct$')));
        await shot('practice-result');
        final backToPractice = find.text('Back to practice');
        if (visualQa) {
          // Scroll the six outcomes as a learner would before using the footer.
          final visible = backToPractice.hitTestable();
          for (var page = 0; page < 16 && visible.evaluate().isEmpty; page++) {
            await tester.drag(
              find.byType(Scrollable).hitTestable().first,
              const Offset(0, -340),
            );
            await tester.pumpAndSettle();
          }
          expect(visible, findsOneWidget);
          await shot('result-footer');
          await tester.tap(visible);
          await tester.pumpAndSettle();
        } else {
          await tap(backToPractice);
        }
        await tap(find.text('Your progress'));
        await waitFor(find.text('Recent practice'));
        await shot('progress');
        await back();
      });

      await phase('appearance', () async {
        await tester.drag(
          find.byType(Scrollable).hitTestable().first,
          const Offset(0, 1600),
        );
        await tester.pumpAndSettle();
        await tap(find.byTooltip('Profile and settings'));
        if (visualQa) await shot('profile');
        await tap(find.text('Light'));
        await shot('light');
        await tap(find.text('Reduce motion'));
        await shot('reduced-motion');
        await tap(find.text('Lightweight appearance'));
        await shot('lightweight');
        await tester.scrollUntilVisible(
          find.byType(BackButton),
          -200,
          scrollable: find.byType(Scrollable).hitTestable().first,
        );
        await back();
        await nav('Home');
      });
      await shot('lightweight-dashboard');
      await tap(find.byTooltip('Profile and settings'));
      await tap(find.text('Lightweight appearance'));
      await tap(find.text('Reduce motion'));
      await tap(find.text('Dark'));
      await tester.scrollUntilVisible(
        find.byType(BackButton),
        -200,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await back();
      await nav('Learn');
      await phase('pdf', () async {
        await tap(find.byTooltip('Show menu'));
        await tap(find.text('Open original page'));
        final zoom = find.text('Zoom page');
        await tester.scrollUntilVisible(
          zoom,
          200,
          scrollable: find.byType(Scrollable).hitTestable().first,
        );
        await tap(zoom);
        await tap(find.byTooltip('Zoom in'));
        expect(find.text('150%'), findsOneWidget);
      });
      await shot('pdf-zoom');
      await phase('pdf-return', () async {
        await tester.drag(find.byType(InteractiveViewer), const Offset(80, 50));
        await tester.pumpAndSettle();
        expect(find.text('150%'), findsOneWidget);
        await tap(find.byType(CloseButton));
        await back();
        await waitFor(find.byTooltip('Table of contents'));
        expect(find.text('Condensation'), findsWidgets);
      });
    }

    Future<void> verifyAccountLifecycle() async {
      await phase('background-and-resume', () async {
        final resumed = Completer<void>();
        var sawBackground = false;
        final listener = AppLifecycleListener(
          onStateChange: (state) {
            if (state == AppLifecycleState.paused) {
              sawBackground = true;
              debugPrint('ADHYAY_UI06_BACKGROUND');
            } else if (state == AppLifecycleState.resumed &&
                sawBackground &&
                !resumed.isCompleted) {
              resumed.complete();
            }
          },
        );
        try {
          debugPrint('ADHYAY_UI06_REQUEST_BACKGROUND');
          await resumed.future.timeout(const Duration(seconds: 30));
          await waitFor(find.byTooltip('Table of contents').hitTestable());
          expect(find.byKey(const Key('privacy-cover')), findsNothing);
          await shot('authenticated-resume');
        } finally {
          listener.dispose();
        }
      });
      await phase('sign-out-and-isolation', () async {
        await nav('Home');
        await tap(find.byTooltip('Profile and settings'));
        await tap(find.text('Sign out'));
        await createLearner();
        await nav('Learn');
        await selectCatalogue();
        await nav('AI Teacher');
        expect(find.text('Describe the two changes of state.'), findsNothing);
        expect(find.text('From 2 pages of the book'), findsNothing);
        await nav('Practice');
        await tap(find.text('Your progress'));
        await waitFor(find.text('Nothing recorded yet'));
        expect(find.text('Recent practice'), findsNothing);
      });
      if (visualQa) {
        await phase('download-for-offline-run', () async {
          await nav('Learn');
          await tap(find.text('Download for offline reading'));
          await waitFor(find.textContaining('Downloaded on'));
          await shot('downloaded');
        });
      }
    }

    final hz = PlatformDispatcher.instance.views.first.display.refreshRate;
    final budget = 1000000 / hz;
    Map<String, double> stats(Iterable<Duration> durations) {
      final values =
          durations.map((duration) => duration.inMicroseconds).toList()..sort();
      double at(double p) => values[(values.length * p).ceil() - 1] / 1000;
      return {
        'mean': values.reduce((a, b) => a + b) / values.length / 1000,
        'p50': at(.50),
        'p95': at(.95),
        'p99': at(.99),
      };
    }

    try {
      if (trace && traceStage.isEmpty) {
        await traceAction(journey);
      } else {
        await journey();
      }
      if (nativeLifecycle && !practiceBenchmark) await verifyAccountLifecycle();
    } finally {
      await Future<void>.delayed(const Duration(seconds: 1));
      for (final step in steps) {
        final sample = frames.where((frame) {
          final at = frame.timestampInMicroseconds(FramePhase.vsyncStart);
          return at >= step.start && at < step.end;
        }).toList();
        debugPrintSynchronously(
          'ADHYAY_UI06_SAMPLE:${jsonEncode({'step': step.name, 'refresh_reported_hz': hz, 'frames': sample.length, if (sample.isNotEmpty) 'ui_ms': stats(sample.map((f) => f.buildDuration)), if (sample.isNotEmpty) 'raster_ms': stats(sample.map((f) => f.rasterDuration)), 'over_budget': sample.where((f) => f.buildDuration.inMicroseconds > budget || f.rasterDuration.inMicroseconds > budget).length, 'rss_bytes_after_step': step.rss})}',
        );
        if ((trace && step.name == traceStage) ||
            (practiceBenchmark && step.name.contains('/'))) {
          for (final frame in sample) {
            final timing = [
              frame.timestampInMicroseconds(FramePhase.vsyncStart),
              frame.buildDuration.inMicroseconds,
              frame.rasterDuration.inMicroseconds,
            ];
            debugPrintSynchronously(
              'ADHYAY_UI06_FRAME:${jsonEncode(practiceBenchmark ? [step.name, ...timing] : timing)}',
            );
          }
        }
      }
    }
    final beforeIdle = frames.length;
    await Future<void>.delayed(const Duration(seconds: 2));
    debugPrint('ADHYAY_UI06_IDLE:${frames.length - beforeIdle}');
    debugPrint('ADHYAY_UI06_STREAM_UPDATES:$streamingUpdates');
    expect(frames, isNotEmpty);
    if (!practiceBenchmark) expect(streamingUpdates, greaterThan(0));
    expect(frameworkError ?? tester.takeException(), isNull);
  });
}
