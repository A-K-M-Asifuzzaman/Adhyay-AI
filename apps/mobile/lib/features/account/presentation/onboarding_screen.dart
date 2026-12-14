import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/settings/settings.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';

/// Per-learner onboarding completion flag stored under `private.<owner>.onboarding_done`
/// so sign-out removes it automatically along with all other learner-scoped records.
Future<void> markOnboardingComplete(WidgetRef ref) async {
  final owner = ref.read(sessionOwnerProvider);
  if (owner == null) return;
  await ref
      .read(sharedPreferencesProvider)
      .setBool('private.$owner.onboarding_done', true);
}

bool isOnboardingComplete(WidgetRef ref) {
  final owner = ref.read(sessionOwnerProvider);
  if (owner == null) return false;
  return ref
          .read(sharedPreferencesProvider)
          .getBool('private.$owner.onboarding_done') ??
      false;
}

/// Progressive 4-step Aurora 3.0 student setup flow:
///   0. Welcome & Adhyay AI identity
///   1. Preferred language (Bangla / English / Device)
///   2. Academic class (6–10) & education medium
///   3. Curriculum textbook selection & display comfort
///
/// Only persists real application settings and curriculum selections.
/// Collects zero unnecessary personal details.
class StudentOnboardingScreen extends ConsumerStatefulWidget {
  const StudentOnboardingScreen({super.key, this.initialStep = 0});

  final int initialStep;

  @override
  ConsumerState<StudentOnboardingScreen> createState() =>
      _StudentOnboardingScreenState();
}

class _StudentOnboardingScreenState
    extends ConsumerState<StudentOnboardingScreen> {
  static const _totalSteps = 4;

  late int _step;
  int? _grade;
  String? _medium;
  Book? _selectedBook;

  @override
  void initState() {
    super.initState();
    _step = widget.initialStep.clamp(0, _totalSteps - 1);
    final current = ref.read(catalogueSelectionProvider);
    _grade = current?.grade ?? 7;
    _medium = current?.medium ?? 'bangla';
  }

  void _next() {
    AuroraHaptics.trigger(AuroraHapticKind.selection);
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
    } else {
      _finish();
    }
  }

  void _back() {
    final router = GoRouter.maybeOf(context);
    if (_step > 0) {
      AuroraHaptics.trigger(AuroraHapticKind.selection);
      setState(() => _step--);
    } else if (router != null && router.canPop()) {
      router.pop();
    }
  }

  Future<void> _finish() async {
    final editions = ref.read(editionsProvider).asData?.value ?? const [];
    final preferredEdition = ref.read(catalogueEditionProvider);
    final edition = editions.any((e) => e.id == preferredEdition)
        ? preferredEdition
        : editions.firstOrNull?.id ?? preferredEdition;

    if (_selectedBook != null && _grade != null && _medium != null) {
      ref
          .read(catalogueSelectionProvider.notifier)
          .choose(
            CatalogueSelection(
              grade: _grade!,
              medium: _medium!,
              subjectId: _selectedBook!.subjectId,
              editionId: edition,
              bookId: _selectedBook!.id,
              revisionId: _selectedBook!.revisionId,
            ),
          );
    } else if (_grade != null && _medium != null) {
      final existing = ref.read(catalogueSelectionProvider);
      if (existing == null ||
          existing.grade != _grade ||
          existing.medium != _medium) {
        // The old book belongs to the old class or version: only its subject carries over,
        // and the catalogue looks that subject up in the new class.
        ref
            .read(catalogueSelectionProvider.notifier)
            .choose(
              CatalogueSelection(
                grade: _grade!,
                medium: _medium!,
                subjectId: existing?.subjectId,
                editionId: existing?.editionId ?? edition,
              ),
            );
      }
    }

    await markOnboardingComplete(ref);
    AuroraHaptics.trigger(AuroraHapticKind.success);
    if (!mounted) return;
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(Routes.home);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    final bottom = MediaQuery.paddingOf(context).bottom;

    final stepContent = switch (_step) {
      0 => _WelcomeStep(bn: bn),
      1 => _LanguageStep(bn: bn),
      2 => _ClassMediumStep(
        bn: bn,
        selectedGrade: _grade,
        selectedMedium: _medium,
        onGrade: (g) {
          AuroraHaptics.trigger(AuroraHapticKind.selection);
          setState(() {
            _grade = g;
            _selectedBook = null;
          });
        },
        onMedium: (m) {
          AuroraHaptics.trigger(AuroraHapticKind.selection);
          setState(() {
            _medium = m;
            _selectedBook = null;
          });
        },
      ),
      _ => _CurriculumComfortStep(
        bn: bn,
        grade: _grade ?? 7,
        medium: _medium ?? 'bangla',
        selectedBook: _selectedBook,
        onBook: (b) {
          AuroraHaptics.trigger(AuroraHapticKind.selection);
          setState(() => _selectedBook = b);
        },
      ),
    };

    final stepTitles = bn
        ? const [
            'স্বাগতম',
            'ভাষা নির্বাচন',
            'শ্রেণি ও মাধ্যম',
            'পাঠ্যবই ও পছন্দ',
          ]
        : const [
            'Welcome',
            'Language',
            'Class & medium',
            'Curriculum & comfort',
          ];

    return Scaffold(
      backgroundColor: v3.canvas,
      appBar: AppBar(
        backgroundColor: v3.canvas,
        surfaceTintColor: Colors.transparent,
        leading: _step > 0 || (GoRouter.maybeOf(context)?.canPop() ?? false)
            ? BackButton(onPressed: _back)
            : null,
        title: Text(stepTitles[_step], style: v3.typography.titleLarge),
        actions: [
          TextButton(
            onPressed: _finish,
            child: Text(bn ? 'এড়িয়ে যাও' : 'Skip'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final measure = constraints.maxWidth >= Breakpoints.wide
                ? 760.0
                : 540.0;
            final side = math.max(
              AuroraSpace.md,
              (constraints.maxWidth - measure) / 2,
            );
            return Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    AuroraSpace.xs,
                    side,
                    AuroraSpace.sm,
                  ),
                  child: AuroraReadingProgressBar(
                    progress: (_step + 1) / _totalSteps,
                    label: stepTitles[_step],
                    trailingLabel:
                        '${localDigits(context, _step + 1)} / ${localDigits(context, _totalSteps)}',
                    tone: v3.learningProgress,
                    height: 6,
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      side,
                      AuroraSpace.sm,
                      side,
                      AuroraSpace.xl,
                    ),
                    children: [
                      AnimatedSwitcher(
                        duration: AuroraV3Motion.resolve(
                          context,
                          AuroraV3Motion.standard,
                        ),
                        child: KeyedSubtree(
                          key: ValueKey(_step),
                          child: stepContent,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    AuroraSpace.sm,
                    side,
                    bottom + AuroraSpace.md,
                  ),
                  decoration: BoxDecoration(
                    color: v3.surfaceElevated,
                    border: Border(top: BorderSide(color: v3.borderSubtle)),
                  ),
                  child: Row(
                    children: [
                      if (_step > 0) ...[
                        OutlinedButton.icon(
                          onPressed: _back,
                          icon: const Icon(
                            Icons.chevron_left_rounded,
                            size: 20,
                          ),
                          label: Text(l10n.practicePrevious),
                        ),
                        const SizedBox(width: AuroraSpace.sm),
                      ],
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _next,
                          icon: Icon(
                            _step == _totalSteps - 1
                                ? Icons.check_rounded
                                : Icons.chevron_right_rounded,
                            size: 20,
                          ),
                          label: Text(
                            _step == 0
                                ? (bn ? 'শুরু করি' : 'Get started')
                                : _step == _totalSteps - 1
                                ? (bn ? 'পড়া শুরু করো' : 'Finish setup')
                                : l10n.practiceNext,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _WelcomeStep extends StatelessWidget {
  const _WelcomeStep({required this.bn});

  final bool bn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final pillars = [
      (
        icon: Icons.auto_awesome_rounded,
        tone: v3.aiContent,
        title: bn
            ? 'পাঠ্যবইভিত্তিক এআই শিক্ষক'
            : 'Curriculum-grounded AI Teacher',
        body: bn
            ? 'প্রতিটি উত্তরের সাথে তোমার পাঠ্যবইয়ের নির্দিষ্ট পৃষ্ঠার প্রমাণ ও উদ্ধৃতি।'
            : 'Every explanation cites the exact page and passage from your textbook.',
      ),
      (
        icon: Icons.menu_book_rounded,
        tone: v3.verifiedEvidence,
        title: bn
            ? 'শ্রেণি ৬–১০ পাঠ্যবই ও রিডার'
            : 'Classes 6–10 Library & Reader',
        body: bn
            ? 'অধ্যায় অনুযায়ী পড়া, বুকমার্ক, নোট এবং অফলাইনে পড়ার সুবিধা।'
            : 'Read by chapter with bookmarks, highlights, notes, and offline copies.',
      ),
      (
        icon: Icons.quiz_rounded,
        tone: v3.learningProgress,
        title: bn
            ? 'অনুশীলন, পরীক্ষা ও পরিকল্পনা'
            : 'Practice, Exams & Study Plan',
        body: bn
            ? 'অধ্যায়ভিত্তিক অনুশীলন, সময়বদ্ধ পরীক্ষা, ফ্ল্যাশকার্ড এবং পরীক্ষার প্রস্তুতি পরিকল্পনা।'
            : 'Chapter practice, timed tests, spaced-repetition flashcards, and exam schedules.',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraLearningCard(
          variant: AuroraCardVariant.hero,
          padding: const EdgeInsets.all(AuroraSpace.xl),
          radius: AuroraRadius.xl,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AuroraBadge(
                label: bn
                    ? 'অধ্যায় এআই · শ্রেণি ৬–১০'
                    : 'Adhyay AI · Classes 6–10',
                icon: Icons.auto_stories_rounded,
                onHero: true,
              ),
              const SizedBox(height: AuroraSpace.md),
              Text(
                'অধ্যায়',
                style: v3.typography.display.copyWith(
                  color: v3.heroText,
                  fontFamily: 'HindSiliguri',
                ),
              ),
              const SizedBox(height: AuroraSpace.xs),
              Text(
                l10n.homeHeadline,
                style: v3.typography.titleLarge.copyWith(color: v3.heroText),
              ),
              const SizedBox(height: AuroraSpace.xs),
              Text(
                bn
                    ? 'কয়েক সেকেন্ডে তোমার ভাষা, শ্রেণি এবং পাঠ্যবই বেছে নাও।'
                    : 'Set up your language, class, and textbook in under a minute.',
                style: v3.typography.body.copyWith(color: v3.heroMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: AuroraSpace.lg),
        for (final (i, p) in pillars.indexed) ...[
          if (i > 0) const SizedBox(height: AuroraSpace.sm),
          AuroraLearningCard(
            variant: AuroraCardVariant.elevated,
            padding: const EdgeInsets.all(AuroraSpace.md),
            radius: AuroraRadius.lg,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: p.tone.surface,
                    borderRadius: BorderRadius.circular(AuroraRadius.sm),
                    border: Border.all(color: p.tone.border),
                  ),
                  child: Icon(p.icon, color: p.tone.foreground, size: 22),
                ),
                const SizedBox(width: AuroraSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.title, style: v3.typography.titleSmall),
                      const SizedBox(height: 2),
                      Text(p.body, style: v3.typography.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _LanguageStep extends ConsumerWidget {
  const _LanguageStep({required this.bn});

  final bool bn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final selected = settings.locale?.languageCode ?? 'system';

    final options = [
      (
        code: 'bn',
        title: 'বাংলা',
        subtitle: 'বাংলা ভাষায় মেনু, পাঠ্যবই ও এআই শিক্ষক',
        badge: 'Hind Siliguri',
      ),
      (
        code: 'en',
        title: 'English',
        subtitle: 'Menus, textbooks, and AI Teacher in English',
        badge: 'Inter',
      ),
      (
        code: 'system',
        title: l10n.languageSystem,
        subtitle: bn
            ? 'ফোনের ভাষার সাথে স্বয়ংক্রিয়ভাবে মিল রাখো'
            : 'Follow your device language automatically',
        badge: bn ? 'স্বয়ংক্রিয়' : 'Auto',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.languageTitle, style: v3.typography.headline),
        ),
        const SizedBox(height: AuroraSpace.xs),
        Text(
          bn
              ? 'তুমি যেকোনো সময় প্রোফাইল থেকে ভাষা পরিবর্তন করতে পারবে।'
              : 'You can switch between Bangla and English anytime in Profile.',
          style: v3.typography.body,
        ),
        const SizedBox(height: AuroraSpace.lg),
        for (final (i, opt) in options.indexed) ...[
          if (i > 0) const SizedBox(height: AuroraSpace.sm),
          Builder(
            builder: (context) {
              final active = selected == opt.code;
              return AuroraLearningCard(
                variant: active
                    ? AuroraCardVariant.tinted
                    : AuroraCardVariant.elevated,
                tone: active ? v3.learningProgress : null,
                padding: const EdgeInsets.all(AuroraSpace.lg),
                radius: AuroraRadius.lg,
                onTap: () {
                  AuroraHaptics.trigger(AuroraHapticKind.selection);
                  controller.setLocale(
                    opt.code == 'system' ? null : Locale(opt.code),
                  );
                },
                semanticLabel: '${opt.title}. ${opt.subtitle}',
                child: Row(
                  children: [
                    Icon(
                      active
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: active
                          ? v3.learningProgress.foreground
                          : v3.textTertiary,
                      size: 24,
                    ),
                    const SizedBox(width: AuroraSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: AuroraSpace.xs,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(opt.title, style: v3.typography.title),
                              AuroraBadge(
                                label: opt.badge,
                                tone: active
                                    ? v3.learningProgress
                                    : v3.verifiedEvidence,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(opt.subtitle, style: v3.typography.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _ClassMediumStep extends ConsumerWidget {
  const _ClassMediumStep({
    required this.bn,
    required this.selectedGrade,
    required this.selectedMedium,
    required this.onGrade,
    required this.onMedium,
  });

  final bool bn;
  final int? selectedGrade;
  final String? selectedMedium;
  final ValueChanged<int> onGrade;
  final ValueChanged<String> onMedium;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final liveGrades = ref.watch(gradesProvider).asData?.value;
    final grades = (liveGrades != null && liveGrades.isNotEmpty)
        ? liveGrades
        : const [6, 7, 8, 9, 10];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.chooseClass, style: v3.typography.headline),
        ),
        const SizedBox(height: AuroraSpace.xs),
        Text(l10n.chooseBody, style: v3.typography.body),
        const SizedBox(height: AuroraSpace.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols =
                constraints.maxWidth >= 340 && !auroraLargeText(context)
                ? 2
                : 1;
            final width =
                (constraints.maxWidth - AuroraSpace.sm * (cols - 1)) / cols;
            return Wrap(
              spacing: AuroraSpace.sm,
              runSpacing: AuroraSpace.sm,
              children: [
                for (final g in grades)
                  SizedBox(
                    width: width,
                    child: AuroraLearningCard(
                      variant: selectedGrade == g
                          ? AuroraCardVariant.tinted
                          : AuroraCardVariant.elevated,
                      tone: selectedGrade == g ? v3.learningProgress : null,
                      padding: const EdgeInsets.all(AuroraSpace.md),
                      radius: AuroraRadius.md,
                      onTap: () => onGrade(g),
                      semanticLabel: l10n.chooseClassValue(
                        localDigits(context, g),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selectedGrade == g
                                  ? v3.learningProgress.accent
                                  : v3.surfaceSubtle,
                              borderRadius: BorderRadius.circular(
                                AuroraRadius.xs,
                              ),
                            ),
                            child: Text(
                              localDigits(context, g),
                              style: v3.typography.title.copyWith(
                                color: selectedGrade == g
                                    ? AuroraPalette.deepForest
                                    : v3.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: AuroraSpace.sm),
                          Expanded(
                            child: Text(
                              l10n.chooseClassValue(localDigits(context, g)),
                              style: v3.typography.titleSmall,
                            ),
                          ),
                          if (selectedGrade == g)
                            Icon(
                              Icons.check_circle_rounded,
                              size: 20,
                              color: v3.learningProgress.foreground,
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: AuroraSpace.xl),
        Semantics(
          header: true,
          child: Text(l10n.chooseMedium, style: v3.typography.titleLarge),
        ),
        const SizedBox(height: AuroraSpace.sm),
        AuroraSegmentedControl<String>(
          selected: selectedMedium ?? 'bangla',
          onChanged: onMedium,
          options: [
            ('bangla', l10n.mediumBangla),
            ('english', l10n.mediumEnglish),
          ],
        ),
      ],
    );
  }
}

class _CurriculumComfortStep extends ConsumerWidget {
  const _CurriculumComfortStep({
    required this.bn,
    required this.grade,
    required this.medium,
    required this.selectedBook,
    required this.onBook,
  });

  final bool bn;
  final int grade;
  final String medium;
  final Book? selectedBook;
  final ValueChanged<Book> onBook;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final settingsController = ref.read(settingsProvider.notifier);
    final editions = ref.watch(editionsProvider).asData?.value ?? const [];
    final preferred = ref.watch(catalogueEditionProvider);
    final edition = editions.any((e) => e.id == preferred)
        ? preferred
        : editions.firstOrNull?.id;
    final booksAsync = edition == null
        ? null
        : ref.watch(
            catalogueBooksProvider((
              grade: grade,
              medium: medium,
              edition: edition,
            )),
          );
    final books = booksAsync?.asData?.value ?? const <Book>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.chooseSubject, style: v3.typography.headline),
        ),
        const SizedBox(height: AuroraSpace.xs),
        Wrap(
          spacing: AuroraSpace.xs,
          runSpacing: AuroraSpace.xs,
          children: [
            AuroraBadge(
              label: l10n.chooseClassValue(localDigits(context, grade)),
              icon: Icons.school_outlined,
              tone: v3.learningProgress,
            ),
            AuroraBadge(
              label: medium == 'bangla'
                  ? l10n.mediumBangla
                  : l10n.mediumEnglish,
              icon: Icons.translate_rounded,
              tone: v3.verifiedEvidence,
            ),
          ],
        ),
        const SizedBox(height: AuroraSpace.md),
        if (booksAsync != null && booksAsync.isLoading)
          const AuroraCardSkeleton(lines: 2)
        else if (books.isEmpty)
          AuroraV3EmptyState(
            icon: Icons.menu_book_outlined,
            title: l10n.chooseNoSubjects,
            message: bn
                ? 'পরে শেখা ট্যাব থেকে যেকোনো সময় বই নির্বাচন বা ব্যক্তিগত পিডিএফ যোগ করতে পারবে।'
                : 'You can pick textbooks or import personal PDFs anytime from the Learn tab.',
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, b) in books.take(6).indexed) ...[
                if (i > 0) const SizedBox(height: AuroraSpace.xs),
                Builder(
                  builder: (context) {
                    final active = selectedBook?.id == b.id;
                    return AuroraLearningCard(
                      variant: active
                          ? AuroraCardVariant.tinted
                          : AuroraCardVariant.elevated,
                      tone: active ? v3.verifiedEvidence : null,
                      padding: const EdgeInsets.all(AuroraSpace.md),
                      radius: AuroraRadius.md,
                      onTap: () => onBook(b),
                      child: Row(
                        children: [
                          Icon(
                            active
                                ? Icons.check_circle_rounded
                                : Icons.menu_book_rounded,
                            color: active
                                ? v3.verifiedEvidence.foreground
                                : v3.textSecondary,
                          ),
                          const SizedBox(width: AuroraSpace.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(b.title, style: v3.typography.titleSmall),
                                Text(
                                  l10n.bookMeta(
                                    localDigits(context, grade),
                                    localDigits(context, b.editionYear),
                                  ),
                                  style: v3.typography.caption,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        const SizedBox(height: AuroraSpace.xl),
        Semantics(
          header: true,
          child: Text(l10n.appearanceTitle, style: v3.typography.titleLarge),
        ),
        const SizedBox(height: AuroraSpace.sm),
        AuroraLearningCard(
          variant: AuroraCardVariant.outlined,
          padding: const EdgeInsets.all(AuroraSpace.md),
          radius: AuroraRadius.lg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuroraSegmentedControl<ThemeMode>(
                selected: settings.themeMode,
                onChanged: settingsController.setThemeMode,
                options: [
                  (ThemeMode.system, l10n.themeSystem),
                  (ThemeMode.light, l10n.themeLight),
                  (ThemeMode.dark, l10n.themeDark),
                ],
              ),
              const SizedBox(height: AuroraSpace.xs),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.appearanceLightweight,
                    style: v3.typography.titleSmall,
                  ),
                  subtitle: Text(
                    l10n.appearanceLightweightDetails,
                    style: v3.typography.caption,
                  ),
                  value: settings.lightweight,
                  onChanged: settingsController.setLightweight,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
