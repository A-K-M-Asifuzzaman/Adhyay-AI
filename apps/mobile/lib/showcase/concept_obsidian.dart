import 'package:flutter/material.dart';

import '../design/aurora/aurora.dart';
import 'fixtures.dart';
import 'showcase_app.dart';

/// Concept B, Obsidian Intelligence: a precise instrument. Dense, architectural, data-led:
/// a bento grid of tiles, uppercase micro-labels, tight radii, a docked bar, numbered
/// evidence in the AI Teacher, and crisp, short motion.
class ObsidianLayouts extends ConceptLayouts {
  const ObsidianLayouts();

  Widget _page(BuildContext context, bool wide, List<Widget> children) =>
      ListView(
        padding: screenPadding(
          context,
          wide,
        ).copyWith(left: wide ? 8 : 16, right: wide ? 32 : 16),
        children: [
          for (var i = 0; i < children.length; i++)
            AuroraReveal(index: i, child: children[i]),
          const FixtureNotice(),
        ],
      );

  Widget _topBar(BuildContext context, String section) {
    final t = AuroraTokens.of(context);
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle),
        ),
        SizedBox(width: t.space[2]),
        Expanded(
          child: Text(
            'ADHYAY  /  ${section.toUpperCase()}',
            style: t.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        AuroraIconButton(
          icon: Icons.search_rounded,
          tooltip: 'Search',
          onPressed: () {},
        ),
        SizedBox(width: t.space[2]),
        AuroraIconButton(
          icon: Icons.notifications_none_rounded,
          tooltip: 'Notifications',
          badge: true,
          onPressed: () {},
        ),
      ],
    );
  }

  /// Tiles laid out in [columns]; a tile may span several.
  Widget _bento(
    BuildContext context,
    int columns,
    List<(int span, Widget tile)> tiles,
  ) {
    final t = AuroraTokens.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final gap = t.space[3];
        final unit = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (span, tile) in tiles)
              SizedBox(width: unit * span + gap * (span - 1), child: tile),
          ],
        );
      },
    );
  }

  Widget _nextAction(BuildContext context) {
    final t = AuroraTokens.of(context);
    return AuroraGlassPanel(
      strong: true,
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3, color: t.accent),
            Expanded(
              child: Padding(
                padding: EdgeInsets.all(t.space[4]),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NEXT BEST ACTION',
                      style: t.label.copyWith(color: t.accent),
                    ),
                    SizedBox(height: t.space[2]),
                    Text(DesignFixtures.continueTitle, style: t.headline),
                    SizedBox(height: t.space[1]),
                    Text(DesignFixtures.continueMeta, style: t.caption),
                    SizedBox(height: t.space[3]),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: DesignFixtures.continueProgress,
                        minHeight: 3,
                        color: t.accent,
                        backgroundColor: t.hairline,
                      ),
                    ),
                    SizedBox(height: t.space[4]),
                    Wrap(
                      spacing: t.space[2],
                      runSpacing: t.space[2],
                      children: [
                        AuroraGlassButton(
                          label: 'Resume',
                          icon: Icons.play_arrow_rounded,
                          onPressed: () {},
                        ),
                        AuroraGlassButton(
                          label: 'Ask about it',
                          kind: AuroraButtonKind.glass,
                          onPressed: () {},
                        ),
                      ],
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

  List<(int, Widget)> _kpis(BuildContext context) {
    final t = AuroraTokens.of(context);
    return [
      (
        1,
        AuroraStatCard(
          value: DesignFixtures.streak,
          caption: 'Streak',
          icon: Icons.local_fire_department_outlined,
          color: t.highlight,
          trend: DesignFixtures.weekMinutes,
        ),
      ),
      (
        1,
        AuroraStatCard(
          value: '${(DesignFixtures.mastery * 100).round()}%',
          caption: 'Mastery',
          icon: Icons.track_changes_rounded,
          delta: '+6%',
          trend: DesignFixtures.accuracy,
        ),
      ),
    ];
  }

  Widget _subjectRows(BuildContext context) {
    final t = AuroraTokens.of(context);
    return AuroraGlassPanel(
      padding: EdgeInsets.symmetric(
        horizontal: t.space[4],
        vertical: t.space[2],
      ),
      child: Column(
        children: [
          for (var i = 0; i < DesignFixtures.subjects.length; i++)
            _MeterRow(
              label: DesignFixtures.subjects[i].title,
              sublabel: DesignFixtures.subjects[i].titleBn,
              value: DesignFixtures.subjects[i].progress,
              color: t.chart[i % t.chart.length],
              divider: i > 0,
            ),
        ],
      ),
    );
  }

  @override
  Widget home(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Good evening, ${DesignFixtures.learner}.', style: t.display),
        SizedBox(height: t.space[2]),
        Text('2 sessions planned · 27 min · Science first', style: t.caption),
      ],
    );
    const chart = AuroraChartCard(
      title: 'Study minutes',
      summary: '291 min this week · peak Friday',
      values: DesignFixtures.weekMinutes,
      labels: DesignFixtures.weekLabels,
    );
    final ask = AuroraGlassPanel(
      child: Row(
        children: [
          const AuroraAssistantOrb(size: 40),
          SizedBox(width: t.space[3]),
          Expanded(
            child: Text(
              'Ask the AI Teacher…',
              style: t.body.copyWith(color: t.inkMuted),
            ),
          ),
          Text('⌘K', style: t.label),
        ],
      ),
    );
    final kpis = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (_, tile)) in _kpis(context).indexed) ...[
            if (i > 0) SizedBox(width: t.space[3]),
            Expanded(child: tile),
          ],
        ],
      ),
    );
    Widget gap() => SizedBox(height: t.space[3]);
    if (wide) {
      return _page(context, wide, [
        _topBar(context, 'Home'),
        SizedBox(height: t.space[6]),
        title,
        SizedBox(height: t.space[5]),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                children: [
                  _nextAction(context),
                  gap(),
                  chart,
                  gap(),
                  _subjectRows(context),
                ],
              ),
            ),
            SizedBox(width: t.space[3]),
            Expanded(
              flex: 2,
              child: Column(
                children: [kpis, gap(), ask, gap(), _topics(context)],
              ),
            ),
          ],
        ),
      ]);
    }
    return _page(context, wide, [
      _topBar(context, 'Home'),
      SizedBox(height: t.space[6]),
      title,
      SizedBox(height: t.space[5]),
      _nextAction(context),
      gap(),
      kpis,
      gap(),
      chart,
      gap(),
      ask,
      gap(),
      _subjectRows(context),
    ]);
  }

  Widget _topics(BuildContext context) {
    final t = AuroraTokens.of(context);
    return AuroraGlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('MASTERY BY TOPIC', style: t.label),
          SizedBox(height: t.space[2]),
          for (var i = 0; i < DesignFixtures.topics.length; i++)
            _MeterRow(
              label: DesignFixtures.topics[i].title,
              value: DesignFixtures.topics[i].mastery,
              color: DesignFixtures.topics[i].mastery < 0.5
                  ? t.warning
                  : t.accent,
              divider: i > 0,
            ),
        ],
      ),
    );
  }

  @override
  Widget library(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    final filters = ['All', 'Science', 'বাংলা', 'Mathematics', 'Offline'];
    return _page(context, wide, [
      _topBar(context, 'Library'),
      SizedBox(height: t.space[5]),
      Text('Library', style: t.display),
      SizedBox(height: t.space[4]),
      const AuroraSearchField(hint: 'Search 6 books · chapters · topics'),
      SizedBox(height: t.space[3]),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < filters.length; i++)
              Padding(
                padding: EdgeInsets.only(right: t.space[2]),
                child: FilterChip(
                  label: Text(
                    filters[i],
                    style: t.caption.copyWith(
                      color: i == 0 ? t.onAccent : t.ink,
                    ),
                  ),
                  selected: i == 0,
                  onSelected: (_) {},
                  showCheckmark: false,
                  selectedColor: t.accent,
                  backgroundColor: t.glassFill,
                  side: BorderSide(color: t.hairline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(t.radiusSm),
                  ),
                ),
              ),
          ],
        ),
      ),
      SizedBox(height: t.space[5]),
      LayoutBuilder(
        builder: (context, box) {
          final columns = wide ? (box.maxWidth > 1000 ? 5 : 4) : 2;
          final gap = t.space[4];
          final w = (box.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: t.space[5],
            children: [
              for (var i = 0; i < DesignFixtures.books.length; i++)
                AuroraBookCard(
                  title: DesignFixtures.books[i].title,
                  subtitle: DesignFixtures.books[i].meta,
                  coverSeed: DesignFixtures.books[i].seed,
                  progress: DesignFixtures.books[i].progress,
                  badge: i.isEven ? 'OFFLINE' : null,
                  width: w,
                  heroTag: 'obsidian-book-$i',
                  onTap: () {},
                ),
            ],
          );
        },
      ),
    ]);
  }

  @override
  Widget teacher(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    final status = AuroraGlassPanel(
      child: Row(
        children: [
          const AuroraAssistantOrb(size: 48, state: AuroraOrbState.thinking),
          SizedBox(width: t.space[3]),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GROUNDED ANSWER',
                  style: t.label.copyWith(color: t.success),
                ),
                Text('2 sources · Science, Class 6', style: t.title),
              ],
            ),
          ),
        ],
      ),
    );
    final question = Text(DesignFixtures.question, style: t.headline);
    final answer = AuroraGlassPanel(
      strong: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(DesignFixtures.answer, style: t.body),
          SizedBox(height: t.space[4]),
          for (var i = 0; i < DesignFixtures.answerClaims.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: t.space[3]),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: t.accent),
                      borderRadius: BorderRadius.circular(t.radiusSm),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: t.caption.copyWith(color: t.accent),
                    ),
                  ),
                  SizedBox(width: t.space[3]),
                  Expanded(
                    child: Text(DesignFixtures.answerClaims[i], style: t.body),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    final sources = AuroraGlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('SOURCES', style: t.label),
          SizedBox(height: t.space[3]),
          for (var i = 0; i < DesignFixtures.citations.length; i++)
            _MeterRow(
              label:
                  '[${i + 1}] Changes of State, ${DesignFixtures.citations[i]}',
              sublabel: 'Exact quote verified',
              value: 1,
              color: t.success,
              divider: i > 0,
              showValue: false,
            ),
        ],
      ),
    );
    final composer = Row(
      children: [
        const Expanded(child: AuroraSearchField(hint: 'Follow-up question')),
        SizedBox(width: t.space[2]),
        AuroraIconButton(
          icon: Icons.arrow_upward_rounded,
          tooltip: 'Send',
          onPressed: () {},
        ),
      ],
    );
    if (wide) {
      return _page(context, wide, [
        _topBar(context, 'AI Teacher'),
        SizedBox(height: t.space[5]),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  question,
                  SizedBox(height: t.space[4]),
                  answer,
                  SizedBox(height: t.space[4]),
                  composer,
                ],
              ),
            ),
            SizedBox(width: t.space[4]),
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  status,
                  SizedBox(height: t.space[3]),
                  sources,
                ],
              ),
            ),
          ],
        ),
      ]);
    }
    return _page(context, wide, [
      _topBar(context, 'AI Teacher'),
      SizedBox(height: t.space[5]),
      status,
      SizedBox(height: t.space[5]),
      question,
      SizedBox(height: t.space[4]),
      answer,
      SizedBox(height: t.space[3]),
      sources,
      SizedBox(height: t.space[4]),
      composer,
    ]);
  }

  @override
  Widget practice(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    final topics = _topics(context);
    return _page(context, wide, [
      _topBar(context, 'Practice'),
      SizedBox(height: t.space[5]),
      Text('Practice', style: t.display),
      SizedBox(height: t.space[5]),
      _bento(context, wide ? 4 : 2, [
        (
          1,
          const AuroraStatCard(
            value: DesignFixtures.answered,
            caption: 'Answered',
            icon: Icons.task_alt_rounded,
            delta: '+12',
          ),
        ),
        (
          1,
          AuroraStatCard(
            value: '72%',
            caption: 'Accuracy today',
            icon: Icons.ads_click_rounded,
            color: t.highlight,
          ),
        ),
        (
          2,
          const AuroraChartCard(
            title: 'Accuracy',
            summary: '52% → 72% over 7 days',
            values: DesignFixtures.accuracy,
            labels: DesignFixtures.weekLabels,
            kind: AuroraChartKind.line,
          ),
        ),
        (2, topics),
        (
          2,
          AuroraGlassButton(
            label: 'Start adaptive practice',
            icon: Icons.bolt_rounded,
            onPressed: () {},
            expand: true,
          ),
        ),
      ]),
    ]);
  }
}

class _MeterRow extends StatelessWidget {
  const _MeterRow({
    required this.label,
    required this.value,
    required this.color,
    this.sublabel,
    this.divider = false,
    this.showValue = true,
  });

  final String label;
  final String? sublabel;
  final double value;
  final Color color;
  final bool divider, showValue;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Semantics(
      label: '$label${showValue ? ', ${(value * 100).round()}%' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: t.space[3]),
        decoration: BoxDecoration(
          border: divider ? Border(top: BorderSide(color: t.hairline)) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(label, style: t.title.copyWith(fontSize: 14.5)),
                ),
                if (showValue)
                  Text(
                    '${(value * 100).round()}%',
                    style: t.label.copyWith(color: color),
                  ),
                if (!showValue)
                  Icon(
                    Icons.verified_rounded,
                    size: AuroraTokens.iconSm,
                    color: color,
                  ),
              ],
            ),
            if (sublabel != null) Text(sublabel!, style: t.caption),
            if (showValue) ...[
              SizedBox(height: t.space[2]),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 3,
                  color: color,
                  backgroundColor: t.hairline,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
