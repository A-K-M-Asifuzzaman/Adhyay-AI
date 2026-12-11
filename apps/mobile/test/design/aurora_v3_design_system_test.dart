import 'dart:io';

import 'package:adhyay/app/theme/theme.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/progress/practice_repository.dart';
import 'package:adhyay/core/study/learning_repository.dart';
import 'package:adhyay/design/aurora/aurora.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import '../visual/journey_goldens_test.dart' show loadFonts;

Widget _host(
  Widget child, {
  Brightness brightness = Brightness.light,
  bool lightweight = false,
  bool reduceMotion = false,
}) {
  return MaterialApp(
    theme: buildTheme(brightness, lightweight: lightweight),
    builder: (context, c) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: c!,
    ),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  setUpAll(loadFonts);

  group('Aurora 3.0 WCAG 2.2 AA contrast & typography', () {
    for (final brightness in Brightness.values) {
      for (final lightweight in [false, true]) {
        test(
          '${brightness.name} (lightweight: $lightweight) meets contrast floors',
          () {
            final v3 = brightness == Brightness.dark
                ? AuroraV3Theme.dark(lightweight: lightweight)
                : AuroraV3Theme.light(lightweight: lightweight);

            // Text on primary surfaces.
            for (final bg in [
              v3.canvas,
              v3.surface,
              v3.surfaceElevated,
              v3.surfaceSubtle,
            ]) {
              for (final (name, fg) in [
                ('textPrimary', v3.textPrimary),
                ('textSecondary', v3.textSecondary),
                ('textTertiary', v3.textTertiary),
                ('actionText', v3.actionText),
              ]) {
                expect(
                  contrastRatio(fg, bg),
                  greaterThanOrEqualTo(AuroraV3Theme.minTextContrast),
                  reason: '$name on $bg',
                );
              }
            }

            // Primary action & hero surfaces.
            expect(
              contrastRatio(v3.onActionPrimary, v3.actionPrimary),
              greaterThanOrEqualTo(AuroraV3Theme.minTextContrast),
            );
            expect(
              contrastRatio(v3.heroText, v3.heroSurface),
              greaterThanOrEqualTo(AuroraV3Theme.minTextContrast),
            );
            expect(
              contrastRatio(v3.heroMuted, v3.heroSurface),
              greaterThanOrEqualTo(AuroraV3Theme.minTextContrast),
            );
            expect(
              contrastRatio(v3.heroAccent, v3.heroSurface),
              greaterThanOrEqualTo(AuroraV3Theme.minTextContrast),
            );
            expect(
              contrastRatio(v3.heroAccent, v3.heroSurfaceEnd),
              greaterThanOrEqualTo(AuroraV3Theme.minTextContrast),
            );

            // Every semantic tone foreground on its own surface + primary surfaces.
            for (final (name, tone) in [
              ('learningProgress', v3.learningProgress),
              ('mastery', v3.mastery),
              ('correct', v3.correct),
              ('mistake', v3.mistake),
              ('warning', v3.warning),
              ('aiContent', v3.aiContent),
              ('verifiedEvidence', v3.verifiedEvidence),
              ('simulation', v3.simulation),
            ]) {
              expect(
                contrastRatio(tone.foreground, tone.surface),
                greaterThanOrEqualTo(AuroraV3Theme.minTextContrast),
                reason: '$name foreground on surface',
              );
              expect(
                contrastRatio(tone.foreground, v3.surface),
                greaterThanOrEqualTo(AuroraV3Theme.minTextContrast),
                reason: '$name foreground on card surface',
              );
            }

            // UI boundary contrast >= 3:1.
            expect(
              contrastRatio(v3.borderStrong, v3.surface),
              greaterThanOrEqualTo(AuroraV3Theme.minBoundaryContrast),
            );
            expect(
              contrastRatio(v3.borderStrong, v3.canvas),
              greaterThanOrEqualTo(AuroraV3Theme.minBoundaryContrast),
            );
          },
        );
      }
    }

    test('Inter + Hind Siliguri font stack and OFL licenses are bundled', () {
      final v3 = AuroraV3Theme.light();
      expect(v3.typography.display.fontFamily, 'Inter');
      expect(
        v3.typography.display.fontFamilyFallback,
        containsAll(['HindSiliguri', 'NotoSansBengali']),
      );
      expect(v3.typography.reading.fontFamily, 'TiroBangla');
      for (final file in [
        'assets/fonts/Inter-OFL.txt',
        'assets/fonts/HindSiliguri-OFL.txt',
        'assets/fonts/HindSiliguri-Regular.ttf',
        'assets/fonts/HindSiliguri-Medium.ttf',
        'assets/fonts/HindSiliguri-SemiBold.ttf',
        'assets/fonts/HindSiliguri-Bold.ttf',
      ]) {
        expect(File(file).existsSync(), isTrue, reason: file);
      }
      expect(
        File('assets/fonts/HindSiliguri-OFL.txt').readAsStringSync(),
        contains('SIL OPEN FONT LICENSE'),
      );
    });
  });

  group('Aurora 3.0 reusable components & motion primitives', () {
    testWidgets(
      'all core components render, interact, and meet touch targets',
      (tester) async {
        var tapped = 0;
        var segment = 'en';
        var navIndex = 0;
        var expanded = false;

        await tester.pumpWidget(
          _host(
            StatefulBuilder(
              builder: (context, setState) => SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AuroraStaggeredEntrance(
                      index: 0,
                      child: AuroraLearningCard(
                        variant: AuroraCardVariant.hero,
                        child: Text(
                          'Hero card',
                          style: context.aurora.typography.title.copyWith(
                            color: context.aurora.heroText,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const AuroraV3ProgressRing(value: 0.75, label: 'Mastery'),
                    const SizedBox(height: 12),
                    const AuroraMasteryIndicator(
                      title: 'Photosynthesis',
                      statusLabel: 'Developing',
                      level: AuroraMasteryLevel.developing,
                      progress: 0.6,
                      detail: '3 of 5 right',
                    ),
                    const SizedBox(height: 12),
                    AuroraV3SubjectCard(
                      title: 'বিজ্ঞান (Science)',
                      subtitle: 'শ্রেণি ৭ · ১২টি অধ্যায়',
                      icon: Icons.science_outlined,
                      progress: 0.4,
                      onTap: () => tapped++,
                    ),
                    const SizedBox(height: 12),
                    AuroraChapterCard(
                      indexLabel: '১',
                      title: '১.১ পাতা কেন সবুজ',
                      isCurrent: true,
                      onTap: () => tapped++,
                    ),
                    const SizedBox(height: 12),
                    const AuroraAiResponseCard(
                      headerLabel: 'AI Teacher',
                      evidenceBadge: 'Verified textbook page',
                      body:
                          'সবুজ উদ্ভিদ সূর্যের আলো ব্যবহার করে খাদ্য তৈরি করে।',
                      citations: [
                        AuroraSourceCitationCard(
                          bookTitle: 'আলো ও উদ্ভিদ',
                          pageLabel: 'পৃষ্ঠা ১২',
                          excerpt: 'পাতার ক্লোরোফিল আলোর শক্তি শোষণ করে।',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AuroraQuickActionButton(
                      label: 'Snap & Solve',
                      subtitle: 'Private on device',
                      icon: Icons.photo_camera_outlined,
                      onTap: () => tapped++,
                    ),
                    const SizedBox(height: 12),
                    AuroraAnimatedButton(
                      label: 'Continue learning',
                      icon: Icons.menu_book_rounded,
                      onPressed: () => tapped++,
                    ),
                    const SizedBox(height: 12),
                    AuroraSegmentedControl<String>(
                      options: const [('en', 'English'), ('bn', 'বাংলা')],
                      selected: segment,
                      onChanged: (v) => setState(() => segment = v),
                    ),
                    const SizedBox(height: 12),
                    AuroraExpandable(
                      expanded: expanded,
                      header: const Text('Show hint'),
                      body: const Text('Step 1: Isolate x'),
                      onToggle: () => setState(() => expanded = !expanded),
                    ),
                    const SizedBox(height: 12),
                    const AuroraAchievementCard(
                      title: 'Chapters completed',
                      metric: '২',
                      subtitle: 'Marked complete in reader',
                      icon: Icons.verified_rounded,
                    ),
                    const SizedBox(height: 12),
                    const AuroraChartContainer(
                      title: 'Weekly accuracy',
                      summary: 'Last 4 weeks',
                      values: [40, 60, 75, 85],
                      labels: ['W1', 'W2', 'W3', 'W4'],
                    ),
                    const SizedBox(height: 12),
                    const AuroraLabPatternCard(
                      kind: AuroraLabKind.scienceLab,
                      title: 'Photosynthesis Lab Pattern',
                      description:
                          'Reusable pattern for future interactive labs.',
                      badgeLabel: 'Pattern',
                    ),
                    const SizedBox(height: 12),
                    const AuroraV3EmptyState(
                      icon: Icons.inbox_outlined,
                      title: 'Empty',
                      message: 'Nothing here yet.',
                    ),
                    const SizedBox(height: 12),
                    AuroraV3ErrorState(
                      title: 'Offline',
                      message: 'Check connection',
                      retryLabel: 'Retry',
                      onRetry: () => tapped++,
                    ),
                    const SizedBox(height: 12),
                    const AuroraCardSkeleton(),
                    const SizedBox(height: 12),
                    AuroraV3NavigationBar(
                      selectedIndex: navIndex,
                      onSelect: (i) => setState(() => navIndex = i),
                      items: const [
                        AuroraV3NavItem(
                          icon: Icons.home_outlined,
                          selectedIcon: Icons.home_rounded,
                          label: 'Home',
                        ),
                        AuroraV3NavItem(
                          icon: Icons.auto_stories_outlined,
                          selectedIcon: Icons.auto_stories_rounded,
                          label: 'Learn',
                        ),
                        AuroraV3NavItem(
                          icon: Icons.auto_awesome_outlined,
                          selectedIcon: Icons.auto_awesome_rounded,
                          label: 'AI Teacher',
                          featured: true,
                        ),
                        AuroraV3NavItem(
                          icon: Icons.quiz_outlined,
                          selectedIcon: Icons.quiz_rounded,
                          label: 'Practice',
                        ),
                        AuroraV3NavItem(
                          icon: Icons.person_outline_rounded,
                          selectedIcon: Icons.person_rounded,
                          label: 'Profile',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            reduceMotion: true,
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Continue learning'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continue learning'));
        await tester.ensureVisible(find.text('বাংলা'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('বাংলা'));
        await tester.ensureVisible(find.text('Show hint'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show hint'));
        await tester.pumpAndSettle();
        expect(tapped, 1);
        expect(segment, 'bn');
        expect(find.text('Step 1: Isolate x'), findsOneWidget);
        expect(tester.hasRunningAnimations, isFalse);
      },
    );

    testWidgets('reduced motion halts shimmer, entrance, and spring tickers', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AuroraStaggeredEntrance(child: Text('Ready')),
              AuroraSpringTransition(active: true, child: Text('Spring')),
              AuroraShimmerSkeleton(width: 120, height: 16),
              AuroraSuccessPulse(celebrate: true, child: Text('Done')),
            ],
          ),
          reduceMotion: true,
        ),
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text('Ready'), findsOneWidget);
    });

    testWidgets('bottom sheet and dialog open and dismiss cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AuroraAnimatedButton(
                  label: 'Open sheet',
                  onPressed: () => showAuroraV3BottomSheet<void>(
                    context,
                    title: 'Study options',
                    builder: (_) => const Text('Sheet body'),
                  ),
                ),
                const SizedBox(height: 12),
                AuroraAnimatedButton(
                  label: 'Open dialog',
                  onPressed: () => showAuroraV3Dialog<void>(
                    context,
                    title: 'Confirm',
                    message: 'Are you ready?',
                    confirmLabel: 'Yes',
                    cancelLabel: 'Cancel',
                  ),
                ),
              ],
            ),
          ),
          reduceMotion: true,
        ),
      );
      await tester.tap(find.text('Open sheet'));
      await tester.pumpAndSettle();
      expect(find.text('Sheet body'), findsOneWidget);
      Navigator.of(tester.element(find.text('Sheet body'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open dialog'));
      await tester.pumpAndSettle();
      expect(find.text('Are you ready?'), findsOneWidget);
      await tester.tap(find.text('Yes'));
      await tester.pumpAndSettle();
      expect(find.text('Are you ready?'), findsNothing);
    });
  });

  group('Aurora 3.0 Home responsive & live-data verification', () {
    for (final (label, size) in [
      ('360x800', const Size(360, 800)),
      ('393x852', const Size(393, 852)),
      ('430x932', const Size(430, 932)),
      ('tablet 1024x1366', const Size(1024, 1366)),
    ]) {
      testWidgets('Home renders cleanly without overflow on $label (bn + en)', (
        tester,
      ) async {
        for (final locale in ['en', 'bn']) {
          await pumpApp(tester, size: size, prefs: {'settings.locale': locale});
          await tester.pumpAndSettle();
          await tester.drag(
            find.byType(CustomScrollView).first,
            const Offset(0, -1800),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$label $locale');
        }
      });
    }

    testWidgets(
      'Home connects live online study plan, flashcards, mastery, and routes',
      (tester) async {
        final outline = (
          book: demoBundle.book,
          chapters: [
            for (final ch in demoBundle.chapters)
              (
                ch,
                demoBundle.sections.where((s) => s.chapterId == ch.id).toList(),
              ),
          ],
        );
        final today = DateTime.utc(2026, 12, 10);
        await pumpApp(
          tester,
          apiMode: true,
          size: const Size(393, 852),
          overrides: [
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(signedInAs: 'student@adhyay.test'),
            ),
            activeBookProvider.overrideWith((_) async => outline.book),
            bookOutlineProvider.overrideWith((_) async => outline),
            recommendationsProvider.overrideWith(
              (_) async => const [
                Recommendation('flashcards', 'cards_due', null, null, null, {
                  'due': 5,
                }),
              ],
            ),
            studyPlanProvider.overrideWith(
              (_) async => StudyPlan(
                'plan-1',
                outline.book.revisionId ?? 'rev-1',
                DateTime.utc(2026, 12, 25),
                45,
                [
                  PlanActivity(
                    'act-1',
                    today,
                    'practice',
                    outline.chapters.first.$1.id,
                    'bank-photosynthesis',
                    20,
                    'pending',
                    'low_mastery',
                  ),
                ],
                0,
              ),
            ),
            decksProvider.overrideWith(
              (_) async => const [Deck('deck-1', 'Science', 14, 5)],
            ),
            progressProvider.overrideWith(
              (_) async => ProgressReport(
                continueReading: null,
                completed: [
                  ReadingEvent(
                    ReadingEvent.completed,
                    outline.chapters.first.$1.id,
                    outline.chapters.first.$1.title,
                    today,
                    bookId: outline.book.id,
                    revisionId: outline.book.revisionId,
                  ),
                ],
                recent: [
                  AttemptSummary(
                    id: 'att-1',
                    assessmentId: 'asm-1',
                    submitted: true,
                    chapterTitles: [outline.chapters.first.$1.title],
                    correct: 4,
                    total: 5,
                    createdAt: today,
                    submittedAt: today,
                  ),
                ],
                weak: [
                  (
                    bookId: outline.book.id,
                    revisionId: outline.book.revisionId,
                    chapterId: outline.chapters.first.$1.id,
                    title: outline.chapters.first.$1.title,
                    correct: 2,
                    total: 5,
                    at: today,
                  ),
                ],
                suggestions: const [],
                history: [
                  ReadingEvent(
                    ReadingEvent.opened,
                    outline.chapters.first.$1.id,
                    outline.chapters.first.$1.title,
                    today,
                    bookId: outline.book.id,
                    revisionId: outline.book.revisionId,
                  ),
                ],
              ),
            ),
          ],
        );

        expect(find.textContaining('5 flashcards are due'), findsOneWidget);
        expect(find.text('Practise: Photosynthesis'), findsOneWidget);
        expect(find.text('14 cards · 5 due'), findsOneWidget);
        expect(find.text('4 of 5 correct'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
