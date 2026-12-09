import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/idempotency.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/study/learning_repository.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/states.dart';
import 'practice_screen.dart';
import '../../../shared/widgets/next_activity.dart';

String percent(BuildContext context, double value) =>
    '${localDigits(context, (value * 100).round())}%';

// --- The hub ------------------------------------------------------------------------------

/// Links from Practice to the rest of the learning loop.
class StudyHub extends StatelessWidget {
  const StudyHub({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tiles = [
      (
        Icons.insights_outlined,
        l10n.insightsTitle,
        l10n.insightsLink,
        Routes.insights,
      ),
      (Icons.event_note_outlined, l10n.planTitle, l10n.planLink, Routes.plan),
      (Icons.style_outlined, l10n.cardsTitle, l10n.cardsLink, Routes.cards),
      (
        Icons.sticky_note_2_outlined,
        l10n.notesTitle,
        l10n.notesLink,
        Routes.notes,
      ),
      (Icons.sms_outlined, l10n.connectTitle, l10n.connectLink, Routes.connect),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // One tile per row on phones, two side by side on wide screens.
        final width = constraints.maxWidth < 560
            ? constraints.maxWidth
            : (constraints.maxWidth - Space.sm) / 2;
        return Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final (icon, title, body, route) in tiles)
              SizedBox(
                width: width,
                child: AdhyayCard(
                  onTap: () => context.push(route),
                  semanticLabel: title,
                  padding: const EdgeInsets.all(Space.md),
                  child: Row(
                    children: [
                      Icon(icon, color: context.palette.actionInk),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              body,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// --- My learning (analytics + mastery) -----------------------------------------------------

class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PracticePage(
      title: l10n.insightsTitle,
      children: [
        ArenaIntro(
          title: l10n.insightsTitle,
          description: l10n.insightsBasis,
          icon: Icons.insights_outlined,
        ),
        const SizedBox(height: Space.lg),
        AsyncValueView(
          value: ref.watch(analyticsProvider),
          onRetry: () => ref.invalidate(analyticsProvider),
          data: (a) => a == null || a.answered == 0
              ? EmptyState(
                  icon: Icons.insights_outlined,
                  title: l10n.insightsEmptyTitle,
                  body: l10n.insightsEmptyBody,
                )
              : _Insights(a: a),
        ),
      ],
    );
  }
}

class _Insights extends StatelessWidget {
  const _Insights({required this.a});

  final Analytics a;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    String d(int v) => localDigits(context, v);
    final known = a.mastery.where((m) => m.enoughEvidence).toList()
      ..sort((x, y) => x.estimate.compareTo(y.estimate));
    final thin = a.mastery.where((m) => !m.enoughEvidence).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const NextActivityCard(),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            _Stat(
              l10n.insightsAccuracy,
              percent(context, a.correct / a.answered),
              l10n.insightsAnswered(d(a.correct), d(a.answered)),
            ),
            _Stat(
              l10n.insightsTime,
              l10n.minutes(d(a.practiceMinutes + a.reviewMinutes)),
              l10n.insightsTimeBasis,
            ),
            _Stat(
              l10n.insightsChapters,
              d(a.chaptersCompleted),
              l10n.insightsChaptersBasis,
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        Semantics(
          header: true,
          child: Text(l10n.insightsTrend, style: text.titleLarge),
        ),
        const SizedBox(height: Space.sm),
        WeeklyChart(points: a.weekly),
        const SizedBox(height: Space.lg),
        Semantics(
          header: true,
          child: Text(l10n.insightsMastery, style: text.titleLarge),
        ),
        Text(l10n.insightsMasteryBasis, style: text.bodySmall),
        const SizedBox(height: Space.sm),
        for (final m in known) MasteryBar(m: m),
        if (thin.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          Text(l10n.insightsNotEnough, style: text.titleMedium),
          for (final m in thin)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                l10n.insightsNotEnoughItem(
                  conceptName(m.conceptId),
                  d(m.answers),
                ),
                style: text.bodyMedium,
              ),
            ),
        ],
        const SizedBox(height: Space.lg),
        Semantics(
          header: true,
          child: Text(l10n.insightsByKind, style: text.titleLarge),
        ),
        for (final e in a.byKind.entries)
          ListTile(
            dense: true,
            title: Text(kindName(l10n, e.key)),
            trailing: Text(
              '${d(e.value[1])} / ${d(e.value[0])}',
              style: text.titleSmall,
            ),
          ),
        if (a.attempts.isNotEmpty) ...[
          const SizedBox(height: Space.lg),
          Semantics(
            header: true,
            child: Text(l10n.insightsHistory, style: text.titleLarge),
          ),
          for (final t in a.attempts.take(8))
            ListTile(
              dense: true,
              leading: Icon(
                t.exam ? Icons.timer_outlined : Icons.quiz_outlined,
              ),
              title: Text(t.exam ? l10n.insightsExam : l10n.insightsPractice),
              subtitle: Text(practiceDate(context, t.at)),
              trailing: Text(
                t.score == null ? '—' : '${d(t.score!)} / ${d(t.total)}',
                style: text.titleSmall,
              ),
            ),
        ],
      ],
    );
  }
}

String kindName(AppLocalizations l10n, String kind) => switch (kind) {
  'mcq' => l10n.kindMcq,
  'true_false' => l10n.kindTrueFalse,
  'numeric' => l10n.kindNumeric,
  'fill_blank' => l10n.kindFill,
  _ => l10n.kindShort,
};

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.basis);

  final String label, value, basis;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: 200,
      child: AdhyayCard(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.labelLarge),
            Text(value, style: text.headlineSmall),
            Text(basis, style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// One concept's estimate as a bar, its label and the evidence count, in words too.
class MasteryBar extends StatelessWidget {
  const MasteryBar({super.key, required this.m});

  final Mastery m;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final color = switch (m.label) {
      'secure' => p.success,
      'developing' => p.signal,
      _ => p.danger,
    };
    final label = switch (m.label) {
      'secure' => l10n.masterySecure,
      'developing' => l10n.masteryDeveloping,
      _ => l10n.masteryNeedsPractice,
    };
    final summary = l10n.masteryRow(
      conceptName(m.conceptId),
      percent(context, m.estimate),
      label,
      localDigits(context, m.correct),
      localDigits(context, m.answers),
    );
    return Semantics(
      label: summary,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(conceptName(m.conceptId), style: text.titleSmall),
                ),
                Text(
                  '$label · ${percent(context, m.estimate)}',
                  style: text.labelMedium,
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: m.estimate,
                minHeight: 8,
                color: color,
                backgroundColor: p.surfaceMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Answers and accuracy per week: bar height is answers, the filled part is correct.
class WeeklyChart extends StatelessWidget {
  const WeeklyChart({super.key, required this.points});

  final List<WeekPoint> points;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final most = points.fold<int>(1, (m, w) => w.answered > m ? w.answered : m);
    return Semantics(
      label: points
          .map(
            (w) => l10n.weekSummary(
              MaterialLocalizations.of(
                context,
              ).formatShortMonthDay(w.weekStart),
              localDigits(context, w.correct),
              localDigits(context, w.answered),
            ),
          )
          .join('; '),
      excludeSemantics: true,
      child: SizedBox(
        height: 120,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final w in points)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: FractionallySizedBox(
                          heightFactor: w.answered == 0
                              ? 0.02
                              : w.answered / most,
                          child: Stack(
                            alignment: Alignment.bottomCenter,
                            children: [
                              Container(color: p.surfaceMuted),
                              FractionallySizedBox(
                                heightFactor: w.answered == 0
                                    ? 0
                                    : w.correct / w.answered,
                                child: Container(color: p.action),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        localDigits(context, w.weekStart.day),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// --- Study plan ---------------------------------------------------------------------------

class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  DateTime? _exam;
  double _minutes = 45;
  final _chapters = <String>{};
  bool _busy = false;
  Object? _error;

  Future<void> _run(Future<void> Function(LearningRepository repo) work) async {
    final repo = ref.read(learningRepositoryProvider);
    if (repo == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work(repo);
      ref.invalidate(studyPlanProvider);
      ref.invalidate(recommendationsProvider);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PracticePage(
      title: l10n.planTitle,
      children: [
        ArenaIntro(
          title: l10n.planTitle,
          description: l10n.planBasis,
          icon: Icons.event_note_outlined,
        ),
        const SizedBox(height: Space.lg),
        if (_error case final e?)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Text(
              describeError(l10n, e),
              style: TextStyle(color: context.palette.danger),
            ),
          ),
        AsyncValueView(
          value: ref.watch(studyPlanProvider),
          onRetry: () => ref.invalidate(studyPlanProvider),
          data: (plan) => plan == null ? _form(context) : _plan(context, plan),
        ),
      ],
    );
  }

  Widget _form(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final outline = ref.watch(currentOutlineProvider).asData?.value;
    if (outline == null) return const SizedBox.shrink();
    final exam = _exam;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.planExamDate, style: text.titleMedium),
        OutlinedButton.icon(
          icon: const Icon(Icons.event),
          label: Text(
            exam == null ? l10n.planPickDate : practiceDate(context, exam),
          ),
          onPressed: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              firstDate: now.add(const Duration(days: 1)),
              lastDate: now.add(const Duration(days: 180)),
              initialDate: now.add(const Duration(days: 14)),
            );
            if (picked != null) setState(() => _exam = picked);
          },
        ),
        const SizedBox(height: Space.md),
        Text(
          l10n.planDailyMinutes(localDigits(context, _minutes.round())),
          style: text.titleMedium,
        ),
        Slider(
          value: _minutes,
          min: 15,
          max: 180,
          divisions: 11,
          label: l10n.minutes(localDigits(context, _minutes.round())),
          onChanged: (v) => setState(() => _minutes = v),
        ),
        Text(l10n.planChapters, style: text.titleMedium),
        for (final (chapter, _) in outline.chapters)
          CheckboxListTile(
            value: _chapters.contains(chapter.id),
            title: Text(chapter.title),
            onChanged: (on) => setState(
              () => on == true
                  ? _chapters.add(chapter.id)
                  : _chapters.remove(chapter.id),
            ),
          ),
        const SizedBox(height: Space.md),
        FilledButton(
          onPressed:
              _busy ||
                  exam == null ||
                  _chapters.isEmpty ||
                  outline.book.revisionId == null
              ? null
              : () => _run(
                  (repo) => repo.createPlan(
                    revisionId: outline.book.revisionId!,
                    chapterIds: _chapters.toList(),
                    examDate: exam,
                    dailyMinutes: _minutes.round(),
                  ),
                ),
          child: Text(l10n.planCreate),
        ),
      ],
    );
  }

  Widget _plan(BuildContext context, StudyPlan plan) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final today = DateUtils.dateOnly(DateTime.now());
    final days = <DateTime, List<PlanActivity>>{};
    for (final a in plan.activities) {
      if (!a.day.isBefore(today) || a.status == 'planned') {
        days.putIfAbsent(a.day, () => []).add(a);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.planSummary(
            practiceDate(context, plan.examDate),
            localDigits(context, plan.examDate.difference(today).inDays),
          ),
          style: text.titleMedium,
        ),
        if (plan.unscheduledMinutes > 0)
          Text(
            l10n.planUnscheduled(localDigits(context, plan.unscheduledMinutes)),
            style: text.bodyMedium!.copyWith(color: p.danger),
          ),
        Wrap(
          spacing: Space.sm,
          children: [
            TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run((repo) => repo.recalculate()),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.planRecalculate),
            ),
          ],
        ),
        for (final entry
            in (days.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
                .take(21)) ...[
          const SizedBox(height: Space.md),
          Semantics(
            header: true,
            child: Text(
              entry.key == today
                  ? l10n.planToday
                  : practiceDate(context, entry.key),
              style: text.titleSmall!.copyWith(
                color: entry.key == today ? p.actionInk : null,
              ),
            ),
          ),
          for (final a in entry.value)
            _ActivityTile(a: a, busy: _busy, run: _run),
        ],
      ],
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.a, required this.busy, required this.run});

  final PlanActivity a;
  final bool busy;
  final Future<void> Function(Future<void> Function(LearningRepository)) run;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final icon = switch (a.kind) {
      'learn' => Icons.menu_book_outlined,
      'practice' => Icons.quiz_outlined,
      'revise' => Icons.style_outlined,
      _ => Icons.timer_outlined,
    };
    final title = switch (a.kind) {
      'learn' => l10n.planLearn(conceptName(a.conceptId)),
      'practice' => l10n.planPractice(conceptName(a.conceptId)),
      'revise' => l10n.planRevise(conceptName(a.conceptId)),
      _ => l10n.planMock,
    };
    final reason = switch (a.reason) {
      'not_read_yet' => l10n.reasonNotRead,
      'low_mastery' => l10n.reasonLowMastery,
      'insufficient_data' => l10n.reasonInsufficient,
      'spaced_review' => l10n.reasonSpaced,
      'rescheduled' => l10n.reasonRescheduled,
      _ => l10n.reasonRehearsal,
    };
    final done = a.status == 'done';
    return Card(
      color: p.surface,
      child: ListTile(
        leading: Icon(
          done ? Icons.check_circle : icon,
          color: done ? p.success : p.actionInk,
        ),
        title: Text(
          title,
          style: a.status == 'skipped'
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: Text(
          '${l10n.minutes(localDigits(context, a.minutes))} · $reason',
        ),
        trailing: done
            ? null
            : PopupMenuButton<String>(
                tooltip: l10n.planActions,
                enabled: !busy,
                onSelected: (choice) => run(
                  (repo) => switch (choice) {
                    'done' => repo.updateActivity(a.id, status: 'done'),
                    'skip' => repo.updateActivity(a.id, status: 'skipped'),
                    _ => repo.updateActivity(
                      a.id,
                      day: a.day.add(const Duration(days: 1)),
                    ),
                  },
                ),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'done', child: Text(l10n.planDone)),
                  PopupMenuItem(value: 'skip', child: Text(l10n.planSkip)),
                  PopupMenuItem(value: 'move', child: Text(l10n.planTomorrow)),
                ],
              ),
      ),
    );
  }
}

// --- Flashcards ---------------------------------------------------------------------------

class CardsScreen extends ConsumerStatefulWidget {
  const CardsScreen({super.key});

  @override
  ConsumerState<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends ConsumerState<CardsScreen> {
  List<StudyCard>? _session;
  int _index = 0;
  bool _shown = false;
  final _clock = Stopwatch();
  String? _message;

  Future<void> _startReview() async {
    final repo = ref.read(learningRepositoryProvider);
    if (repo == null) return;
    final queue = await repo.queue();
    setState(() {
      _session = queue.cards;
      _index = 0;
      _shown = false;
      _message = queue.cards.isEmpty
          ? AppLocalizations.of(context).cardsNoneDue
          : null;
    });
    _clock.reset();
    _clock.start();
  }

  Future<void> _rate(int rating) async {
    final repo = ref.read(learningRepositoryProvider);
    final cards = _session;
    if (repo == null || cards == null) return;
    await repo.review(cards[_index].id, rating, _clock.elapsedMilliseconds);
    _clock.reset();
    setState(() {
      _shown = false;
      _index++;
      if (_index >= cards.length) {
        _session = null;
        _message = AppLocalizations.of(
          context,
        ).cardsSessionDone(localDigits(context, cards.length));
        ref.invalidate(decksProvider);
        ref.invalidate(recommendationsProvider);
      }
    });
  }

  Future<void> _fromMistakes() async {
    final repo = ref.read(learningRepositoryProvider);
    final revision = ref
        .read(currentOutlineProvider)
        .asData
        ?.value
        .book
        .revisionId;
    if (repo == null || revision == null) return;
    try {
      final made = await repo.cardsFromMistakes(revision);
      if (!mounted) return;
      setState(
        () => _message = AppLocalizations.of(
          context,
        ).cardsMade(localDigits(context, made)),
      );
      ref.invalidate(decksProvider);
    } on ApiException catch (e) {
      if (mounted) {
        setState(
          () => _message = describeError(AppLocalizations.of(context), e),
        );
      }
    }
  }

  Future<void> _newCard() async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(learningRepositoryProvider);
    if (repo == null) return;
    final front = TextEditingController(), back = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.cardsNew),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: front,
              decoration: InputDecoration(labelText: l10n.cardsFront),
            ),
            TextField(
              controller: back,
              decoration: InputDecoration(labelText: l10n.cardsBack),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.voiceCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.cardsSave),
          ),
        ],
      ),
    );
    if (ok != true || front.text.trim().isEmpty || back.text.trim().isEmpty) {
      return;
    }
    final decks = await repo.decks();
    final mine =
        decks.where((d) => !d.mistakes).firstOrNull ??
        await repo.addDeck(newIdempotencyKey('deck'), l10n.cardsMyDeck);
    await repo.addCard(
      newIdempotencyKey('card'),
      mine.id,
      front.text.trim(),
      back.text.trim(),
    );
    ref.invalidate(decksProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final session = _session;
    if (session != null && _index < session.length) {
      final card = session[_index];
      return PracticePage(
        title: l10n.cardsTitle,
        children: [
          Text(
            l10n.cardsProgress(
              localDigits(context, _index + 1),
              localDigits(context, session.length),
            ),
            style: text.labelLarge,
          ),
          if (card.weak)
            Text(
              l10n.cardsWeak,
              style: text.labelMedium!.copyWith(color: p.danger),
            ),
          const SizedBox(height: Space.sm),
          AdhyayCard(
            emphasis: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(card.front, style: text.titleLarge),
                if (_shown) ...[
                  const Divider(height: Space.xl),
                  Text(card.back, style: text.bodyLarge),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          if (!_shown)
            FilledButton(
              onPressed: () => setState(() => _shown = true),
              child: Text(l10n.cardsShow),
            )
          else
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              alignment: WrapAlignment.center,
              children: [
                for (final (rating, label) in [
                  (1, l10n.cardsAgain),
                  (2, l10n.cardsHard),
                  (3, l10n.cardsGood),
                  (4, l10n.cardsEasy),
                ])
                  OutlinedButton(
                    onPressed: () => _rate(rating),
                    child: Text(label),
                  ),
              ],
            ),
          TextButton(
            onPressed: () => setState(() => _session = null),
            child: Text(l10n.cardsStopSession),
          ),
        ],
      );
    }
    return PracticePage(
      title: l10n.cardsTitle,
      children: [
        ArenaIntro(
          title: l10n.cardsTitle,
          description: l10n.cardsBasis,
          icon: Icons.style_outlined,
        ),
        const SizedBox(height: Space.md),
        if (_message case final m?)
          Semantics(liveRegion: true, child: Text(m, style: text.bodyMedium)),
        const SizedBox(height: Space.sm),
        FilledButton.icon(
          onPressed: _startReview,
          icon: const Icon(Icons.play_arrow),
          label: Text(l10n.cardsReview),
        ),
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            OutlinedButton.icon(
              onPressed: _fromMistakes,
              icon: const Icon(Icons.replay),
              label: Text(l10n.cardsFromMistakes),
            ),
            OutlinedButton.icon(
              onPressed: _newCard,
              icon: const Icon(Icons.add),
              label: Text(l10n.cardsNew),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        AsyncValueView(
          value: ref.watch(decksProvider),
          onRetry: () => ref.invalidate(decksProvider),
          data: (decks) => decks.isEmpty
              ? EmptyState(
                  icon: Icons.style_outlined,
                  title: l10n.cardsEmptyTitle,
                  body: l10n.cardsEmptyBody,
                )
              : Column(
                  children: [
                    for (final d in decks)
                      Card(
                        color: p.surface,
                        child: ListTile(
                          leading: Icon(
                            d.mistakes ? Icons.replay : Icons.style_outlined,
                          ),
                          title: Text(
                            d.mistakes ? l10n.cardsMistakesDeck : d.title,
                          ),
                          subtitle: Text(
                            l10n.cardsDeckCounts(
                              localDigits(context, d.cards),
                              localDigits(context, d.due),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

// --- Notes --------------------------------------------------------------------------------

class NotesScreen extends ConsumerWidget {
  const NotesScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, {Note? note}) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(learningRepositoryProvider);
    final outline = ref.read(currentOutlineProvider).asData?.value;
    if (repo == null || outline == null) return;
    final body = TextEditingController(text: note?.body ?? '');
    var chapter = outline.chapters.firstOrNull?.$1.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(note == null ? l10n.notesNew : l10n.notesEdit),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (note == null)
                DropdownButton<String>(
                  isExpanded: true,
                  value: chapter,
                  items: [
                    for (final (c, _) in outline.chapters)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(c.title, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => chapter = v),
                ),
              TextField(
                controller: body,
                minLines: 3,
                maxLines: 8,
                decoration: InputDecoration(labelText: l10n.notesBody),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.voiceCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.cardsSave),
            ),
          ],
        ),
      ),
    );
    if (ok != true || body.text.trim().isEmpty) return;
    if (note == null) {
      await repo.addNote(
        id: newIdempotencyKey('note'),
        revisionId: outline.book.revisionId!,
        chapterId: chapter!,
        body: body.text.trim(),
      );
    } else {
      await repo.editNote(note.id, body.text.trim());
    }
    ref.invalidate(notesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l10n.notesNew),
      ),
      body: PracticePage(
        title: l10n.notesTitle,
        children: [
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText: l10n.notesSearch,
            ),
            onSubmitted: ref.read(notesQueryProvider.notifier).set,
          ),
          const SizedBox(height: Space.md),
          AsyncValueView(
            value: ref.watch(notesProvider),
            onRetry: () => ref.invalidate(notesProvider),
            data: (notes) => notes.isEmpty
                ? EmptyState(
                    icon: Icons.sticky_note_2_outlined,
                    title: l10n.notesEmptyTitle,
                    body: l10n.notesEmptyBody,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final n in notes)
                        AdhyayCard(
                          onTap: () => _edit(context, ref, note: n),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      n.pageLabel == null
                                          ? n.chapterTitle
                                          : l10n.notesWhere(
                                              n.chapterTitle,
                                              n.pageLabel!,
                                            ),
                                      style: text.labelLarge!.copyWith(
                                        color: p.actionInk,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: l10n.notesDelete,
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () async {
                                      await ref
                                          .read(learningRepositoryProvider)
                                          ?.deleteNote(n.id);
                                      ref.invalidate(notesProvider);
                                    },
                                  ),
                                ],
                              ),
                              if (n.quote case final q?)
                                Text(
                                  '“$q”',
                                  style: text.bodyMedium!.copyWith(
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              if (n.body.isNotEmpty)
                                Text(n.body, style: text.bodyLarge),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
