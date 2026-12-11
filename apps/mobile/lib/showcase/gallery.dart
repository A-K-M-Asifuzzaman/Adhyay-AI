import 'package:flutter/material.dart';

import '../design/aurora/aurora.dart';
import 'fixtures.dart';
import 'showcase_app.dart';

/// Every Aurora component, in the current concept and appearance, with its states:
/// enabled, disabled, loading, selected, empty, error and permission.
class ComponentGallery extends StatelessWidget {
  const ComponentGallery({super.key, required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    Widget section(String title, List<Widget> children) => Padding(
      padding: EdgeInsets.only(bottom: t.space[7]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuroraSectionHeader(eyebrow: t.concept.title, title: title),
          SizedBox(height: t.space[4]),
          ...children,
        ],
      ),
    );
    Widget gap() => SizedBox(height: t.space[3], width: t.space[3]);
    final sections = [
      section('Typography', [
        AuroraGlassPanel(
          strong: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Display · অধ্যায়', style: t.display),
              Text('Headline · জলচক্র', style: t.headline),
              Text('Title · Evaporation', style: t.title),
              SizedBox(height: t.space[2]),
              Text(DesignFixtures.mixed, style: t.body),
              Text(DesignFixtures.conjuncts, style: t.body),
              Text(DesignFixtures.numerals, style: t.body),
              AuroraMathText(DesignFixtures.maths, style: t.body),
              SizedBox(height: t.space[2]),
              Text('LABEL · CAPTION', style: t.label),
              Text('Caption: secondary information', style: t.caption),
              Text('৮৫%  ·  146', style: t.numeric),
            ],
          ),
        ),
      ]),
      section('Buttons', [
        Wrap(
          spacing: t.space[3],
          runSpacing: t.space[3],
          children: [
            AuroraGlassButton(
              label: 'Primary',
              icon: Icons.play_arrow_rounded,
              onPressed: () {},
            ),
            AuroraGlassButton(
              label: 'Glass',
              onPressed: () {},
              kind: AuroraButtonKind.glass,
            ),
            AuroraGlassButton(
              label: 'Quiet',
              onPressed: () {},
              kind: AuroraButtonKind.quiet,
            ),
            const AuroraGlassButton(label: 'Disabled', onPressed: null),
            AuroraGlassButton(label: 'Saving', onPressed: () {}, loading: true),
          ],
        ),
        gap(),
        Wrap(
          spacing: t.space[3],
          children: [
            AuroraIconButton(
              icon: Icons.bookmark_add_outlined,
              tooltip: 'Save',
              onPressed: () {},
            ),
            AuroraIconButton(
              icon: Icons.favorite_rounded,
              tooltip: 'Favourite',
              selected: true,
              onPressed: () {},
            ),
            const AuroraIconButton(
              icon: Icons.share_outlined,
              tooltip: 'Share',
              onPressed: null,
            ),
          ],
        ),
      ]),
      section('Inputs and navigation', [
        const AuroraSearchField(hint: 'Search books, chapters, topics'),
        gap(),
        AuroraNavigationBar(
          destinations: showcaseDestinations.take(4).toList(),
          index: 1,
          onSelect: (_) {},
        ),
      ]),
      section('Data', [
        Row(
          children: [
            Expanded(
              child: AuroraStatCard(
                value: '146',
                caption: 'Questions answered',
                icon: Icons.task_alt_rounded,
                delta: '+12',
                trend: DesignFixtures.accuracy,
              ),
            ),
            gap(),
            Expanded(
              child: AuroraGlassPanel(
                child: Center(
                  child: AuroraProgressRing(
                    value: 0.68,
                    label: 'Mastery',
                    size: 96,
                    center: Text('68%', style: t.title),
                  ),
                ),
              ),
            ),
          ],
        ),
        gap(),
        const AuroraChartCard(
          title: 'Accuracy',
          summary: 'Rising from 52% to 72% over the week.',
          values: DesignFixtures.accuracy,
          labels: DesignFixtures.weekLabels,
          kind: AuroraChartKind.line,
        ),
      ]),
      section('Content', [
        AuroraSubjectCard(
          title: DesignFixtures.subjects[4].title,
          subtitle: DesignFixtures.subjects[4].titleBn,
          icon: DesignFixtures.subjects[4].icon,
          progress: DesignFixtures.subjects[4].progress,
          color: t.chart[4],
          onTap: () {},
        ),
        gap(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final b in DesignFixtures.books.take(2)) ...[
              Expanded(
                child: AuroraBookCard(
                  title: b.title,
                  subtitle: b.meta,
                  coverSeed: b.seed,
                  progress: b.progress,
                  width: double.infinity,
                  onTap: () {},
                ),
              ),
              gap(),
            ],
          ],
        ),
        gap(),
        Row(
          children: [
            const AuroraAssistantOrb(
              size: 72,
              semanticLabel: 'AI Teacher, idle',
            ),
            gap(),
            const AuroraAssistantOrb(
              size: 72,
              state: AuroraOrbState.thinking,
              semanticLabel: 'AI Teacher, thinking',
            ),
            gap(),
            Expanded(
              child: AuroraGlassButton(
                label: 'Open a sheet',
                kind: AuroraButtonKind.glass,
                onPressed: () => showAuroraModalSheet<void>(
                  context,
                  title: 'Download for offline reading',
                  builder: (context) => Text(
                    'Design preview: the production download flow keeps its own '
                    'permission checks.',
                    style: AuroraTokens.of(context).body,
                  ),
                ),
              ),
            ),
          ],
        ),
      ]),
      section('States', [
        const AuroraLoadingState(label: 'Preparing your answer'),
        gap(),
        const AuroraEmptyState(
          title: 'No downloads yet',
          message: 'Books you save for offline reading appear here.',
        ),
        gap(),
        AuroraErrorState(
          title: "Can't reach Adhyay",
          message: 'Check your connection. Downloaded books still open.',
          onRetry: () {},
        ),
        gap(),
        const AuroraPermissionState(
          title: "This book can't be shown",
          message:
              'Its publisher has not permitted it here. The decision comes from '
              'the server; this panel only presents it.',
        ),
      ]),
      section('Colour tokens', [_Swatches(t)]),
    ];
    return ListView(
      padding: screenPadding(context, wide),
      children: [
        Text('Components', style: t.display),
        SizedBox(height: t.space[6]),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Column(children: sections.take(4).toList())),
              SizedBox(width: t.space[6]),
              Expanded(child: Column(children: sections.skip(4).toList())),
            ],
          )
        else
          ...sections,
        const FixtureNotice(),
      ],
    );
  }
}

class _Swatches extends StatelessWidget {
  const _Swatches(this.t);

  final AuroraTokens t;

  @override
  Widget build(BuildContext context) {
    final swatches = {
      'ink': t.ink,
      'muted': t.inkMuted,
      'accent': t.accent,
      'highlight': t.highlight,
      'success': t.success,
      'warning': t.warning,
      'danger': t.danger,
      'info': t.info,
      for (var i = 0; i < t.chart.length; i++) 'chart ${i + 1}': t.chart[i],
    };
    return Wrap(
      spacing: t.space[2],
      runSpacing: t.space[2],
      children: [
        for (final e in swatches.entries)
          Semantics(
            label: '${e.key} colour',
            child: Container(
              width: 76,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: t.glassSolid,
                borderRadius: BorderRadius.circular(t.radiusSm),
                border: Border.all(color: t.hairline),
              ),
              child: Column(
                children: [
                  Container(
                    height: 28,
                    decoration: BoxDecoration(
                      color: e.value,
                      borderRadius: BorderRadius.circular(t.radiusSm / 2),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    e.key,
                    style: t.caption.copyWith(fontSize: 10.5),
                    maxLines: 1,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
