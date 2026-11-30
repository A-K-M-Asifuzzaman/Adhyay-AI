import 'package:flutter/material.dart';

import '../design/aurora/aurora.dart';
import 'fixtures.dart';
import 'showcase_app.dart';

/// Concept A, Aurora Forest: immersive and calm. Content floats over a landscape in a
/// single generous column; one large hero per screen; rounded, organic shapes; warm gold
/// marks what matters; a floating pill navigation.
class ForestLayouts extends ConceptLayouts {
  const ForestLayouts();

  Widget _page(BuildContext context, bool wide, List<Widget> children) =>
      ListView(
        padding: screenPadding(context, wide),
        children: [
          for (var i = 0; i < children.length; i++)
            AuroraReveal(index: i, child: children[i]),
          const FixtureNotice(),
        ],
      );

  Widget _greeting(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'শুভ সন্ধ্যা · Good evening',
                style: t.caption.copyWith(color: t.highlight),
              ),
              SizedBox(height: t.space[1]),
              Text(DesignFixtures.learner, style: t.display),
            ],
          ),
        ),
        AuroraIconButton(
          icon: Icons.notifications_none_rounded,
          tooltip: 'Notifications',
          badge: true,
          onPressed: () {},
        ),
      ],
    );
  }

  Widget _hero(BuildContext context) {
    final t = AuroraTokens.of(context);
    return AuroraGlassPanel(
      strong: true,
      raised: true,
      radius: t.radiusXl,
      padding: EdgeInsets.all(t.space[6]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_stories_rounded,
                size: AuroraTokens.iconSm,
                color: t.highlight,
              ),
              SizedBox(width: t.space[2]),
              Flexible(
                child: Text(
                  'Continue reading',
                  style: t.label.copyWith(color: t.highlight),
                ),
              ),
            ],
          ),
          SizedBox(height: t.space[4]),
          Builder(
            builder: (context) {
              final title = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(DesignFixtures.continueTitle, style: t.headline),
                  SizedBox(height: t.space[2]),
                  Text(DesignFixtures.continueMeta, style: t.caption),
                ],
              );
              final ring = AuroraProgressRing(
                value: DesignFixtures.continueProgress,
                label: 'Chapter progress',
                size: 78,
                center: Text('30%', style: t.title),
              );
              // Large text: the ring moves above the title, which then has the full width.
              if (auroraLargeText(context)) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ring,
                    SizedBox(height: t.space[4]),
                    title,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: title),
                  SizedBox(width: t.space[4]),
                  ring,
                ],
              );
            },
          ),
          SizedBox(height: t.space[5]),
          AuroraGlassButton(
            label: 'Resume chapter',
            icon: Icons.play_arrow_rounded,
            onPressed: () {},
            expand: true,
          ),
        ],
      ),
    );
  }

  Widget _subjects(BuildContext context, {bool grid = false}) {
    final t = AuroraTokens.of(context);
    final cards = [
      for (var i = 0; i < DesignFixtures.subjects.length; i++)
        AuroraSubjectCard(
          title: DesignFixtures.subjects[i].title,
          subtitle: DesignFixtures.subjects[i].titleBn,
          icon: DesignFixtures.subjects[i].icon,
          progress: DesignFixtures.subjects[i].progress,
          color: t.chart[i % t.chart.length],
          onTap: () {},
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AuroraSectionHeader(title: 'Your subjects', action: 'All'),
        SizedBox(height: t.space[3]),
        if (grid)
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth > 900 ? 3 : 2;
              final w = (box.maxWidth - t.space[3] * (columns - 1)) / columns;
              return Wrap(
                spacing: t.space[3],
                runSpacing: t.space[3],
                children: [for (final c in cards) SizedBox(width: w, child: c)],
              );
            },
          )
        else
          for (final c in cards.take(3))
            Padding(
              padding: EdgeInsets.only(bottom: t.space[3]),
              child: c,
            ),
      ],
    );
  }

  Widget _path(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AuroraSectionHeader(eyebrow: '27 minutes', title: "Today's path"),
        SizedBox(height: t.space[3]),
        AuroraGlassPanel(
          child: Column(
            children: [
              for (var i = 0; i < DesignFixtures.path.length; i++)
                _PathRow(
                  DesignFixtures.path[i],
                  last: i == DesignFixtures.path.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _ask(BuildContext context) {
    final t = AuroraTokens.of(context);
    return AuroraGlassPanel(
      tint: t.accent,
      child: Row(
        children: [
          AuroraAssistantOrb(size: 58, onPressed: () {}),
          SizedBox(width: t.space[4]),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Ask your AI Teacher', style: t.title),
                SizedBox(height: t.space[1]),
                Text('“Why does sweat cool us down?”', style: t.caption),
              ],
            ),
          ),
          Icon(Icons.arrow_forward_rounded, color: t.inkMuted),
        ],
      ),
    );
  }

  @override
  Widget home(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    if (!wide) {
      return _page(context, wide, [
        _greeting(context),
        SizedBox(height: t.space[6]),
        _hero(context),
        SizedBox(height: t.space[7]),
        _ask(context),
        SizedBox(height: t.space[7]),
        _path(context),
        SizedBox(height: t.space[7]),
        _subjects(context),
      ]);
    }
    return _page(context, wide, [
      _greeting(context),
      SizedBox(height: t.space[6]),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 6,
            child: Column(
              children: [
                _hero(context),
                SizedBox(height: t.space[5]),
                _ask(context),
              ],
            ),
          ),
          SizedBox(width: t.space[6]),
          Expanded(flex: 5, child: _path(context)),
        ],
      ),
      SizedBox(height: t.space[7]),
      _subjects(context, grid: true),
    ]);
  }

  @override
  Widget library(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    Widget shelf(String title, List<Book> books) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraSectionHeader(title: title, action: 'See all'),
        SizedBox(height: t.space[3]),
        SizedBox(
          height: 300,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: books.length,
            separatorBuilder: (_, _) => SizedBox(width: t.space[4]),
            itemBuilder: (_, i) => AuroraBookCard(
              title: books[i].title,
              subtitle: books[i].meta,
              coverSeed: books[i].seed,
              progress: books[i].progress,
              badge: i == 0 ? 'Offline' : null,
              heroTag: 'forest-$title-$i',
              onTap: () {},
            ),
          ),
        ),
      ],
    );
    return _page(context, wide, [
      Text('Library', style: t.display),
      SizedBox(height: t.space[1]),
      Text('Your books, ready on and offline', style: t.caption),
      SizedBox(height: t.space[5]),
      const AuroraSearchField(hint: 'Search books, chapters, topics'),
      SizedBox(height: t.space[6]),
      shelf('Continue', DesignFixtures.books.take(3).toList()),
      SizedBox(height: t.space[5]),
      shelf('বিজ্ঞান · Science', DesignFixtures.books.skip(2).toList()),
    ]);
  }

  @override
  Widget teacher(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    final conversation = [
      Row(
        children: [
          const AuroraAssistantOrb(size: 44),
          SizedBox(width: t.space[3]),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('AI Teacher', style: t.title),
                Text(
                  'Grounded in your book · Science, Class 6',
                  style: t.caption,
                ),
              ],
            ),
          ),
        ],
      ),
      SizedBox(height: t.space[6]),
      Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: AuroraGlassPanel(
            tint: t.accent,
            radius: t.radiusLg,
            child: Text(DesignFixtures.question, style: t.body),
          ),
        ),
      ),
      SizedBox(height: t.space[4]),
      AuroraGlassPanel(
        strong: true,
        radius: t.radiusLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(DesignFixtures.answer, style: t.body),
            SizedBox(height: t.space[4]),
            for (final claim in DesignFixtures.answerClaims)
              Padding(
                padding: EdgeInsets.only(bottom: t.space[2]),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Icon(Icons.circle, size: 7, color: t.highlight),
                    ),
                    SizedBox(width: t.space[2]),
                    Expanded(child: Text(claim, style: t.body)),
                  ],
                ),
              ),
            SizedBox(height: t.space[2]),
            Wrap(
              spacing: t.space[2],
              runSpacing: t.space[2],
              children: [
                for (final c in DesignFixtures.citations)
                  Chip(
                    avatar: Icon(
                      Icons.bookmark_outline_rounded,
                      size: 16,
                      color: t.accent,
                    ),
                    label: Text(
                      'Source · $c',
                      style: t.caption.copyWith(color: t.ink),
                    ),
                    backgroundColor: t.accentSoft,
                    side: BorderSide(color: t.hairline),
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
          ],
        ),
      ),
      SizedBox(height: t.space[6]),
      Row(
        children: [
          const Expanded(
            child: AuroraSearchField(hint: 'Ask about this chapter…'),
          ),
          SizedBox(width: t.space[3]),
          AuroraIconButton(
            icon: Icons.arrow_upward_rounded,
            tooltip: 'Send',
            onPressed: () {},
          ),
        ],
      ),
    ];
    return _page(context, wide, [
      if (wide)
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(children: conversation),
          ),
        )
      else
        ...conversation,
    ]);
  }

  @override
  Widget practice(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    final rings = AuroraGlassPanel(
      strong: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (var i = 0; i < 3; i++)
            Column(
              children: [
                AuroraProgressRing(
                  value: DesignFixtures.subjects[i].progress,
                  label: DesignFixtures.subjects[i].title,
                  size: 76,
                  color: t.chart[i],
                  center: Icon(
                    DesignFixtures.subjects[i].icon,
                    color: t.chart[i],
                  ),
                ),
                SizedBox(height: t.space[2]),
                Text(DesignFixtures.subjects[i].titleBn, style: t.caption),
              ],
            ),
        ],
      ),
    );
    final stats = Row(
      children: [
        Expanded(
          child: AuroraStatCard(
            value: DesignFixtures.streakBn,
            caption: 'Learning streak',
            icon: Icons.local_fire_department_rounded,
            color: t.highlight,
          ),
        ),
        SizedBox(width: t.space[3]),
        Expanded(
          child: AuroraStatCard(
            value: '${(DesignFixtures.mastery * 100).round()}%',
            caption: 'Average mastery',
            icon: Icons.school_rounded,
            delta: '+6%',
          ),
        ),
      ],
    );
    const chart = AuroraChartCard(
      title: 'Minutes this week',
      summary: '291 minutes over 7 days; highest on Friday (60).',
      values: DesignFixtures.weekMinutes,
      labels: DesignFixtures.weekLabels,
    );
    return _page(context, wide, [
      Text('Practice', style: t.display),
      SizedBox(height: t.space[1]),
      Text('Small steps, every day', style: t.caption),
      SizedBox(height: t.space[5]),
      rings,
      SizedBox(height: t.space[4]),
      stats,
      SizedBox(height: t.space[4]),
      chart,
      SizedBox(height: t.space[5]),
      AuroraGlassButton(
        label: 'Start a 5-question practice',
        icon: Icons.bolt_rounded,
        onPressed: () {},
        expand: true,
      ),
    ]);
  }
}

class _PathRow extends StatelessWidget {
  const _PathRow(this.step, {required this.last});

  final PathStep step;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Semantics(
      label: '${step.title}, ${step.duration}, ${step.done ? 'done' : 'to do'}',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: step.done ? t.accent : Colors.transparent,
                    border: Border.all(
                      color: step.done ? t.accent : t.inkMuted,
                      width: 1.5,
                    ),
                  ),
                  child: step.done
                      ? Icon(Icons.check_rounded, size: 14, color: t.onAccent)
                      : null,
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      color: t.hairline.withValues(alpha: 0.6),
                    ),
                  ),
              ],
            ),
            SizedBox(width: t.space[3]),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : t.space[4]),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        step.title,
                        style: t.body.copyWith(
                          color: step.done ? t.inkMuted : t.ink,
                        ),
                      ),
                    ),
                    Text(step.duration, style: t.caption),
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
