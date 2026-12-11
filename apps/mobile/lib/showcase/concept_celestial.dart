import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/aurora/aurora.dart';
import 'fixtures.dart';
import 'showcase_app.dart';

/// Concept C, Celestial Scholar: an editorial night sky. Serif headlines set like a book,
/// generous air, a constellation as the day's study path, footnoted sources, a quiet
/// floating navigation with a single light for the current place, and slow, soft motion.
class CelestialLayouts extends ConceptLayouts {
  const CelestialLayouts();

  Widget _page(BuildContext context, bool wide, List<Widget> children) =>
      ListView(
        padding: screenPadding(
          context,
          wide,
        ).copyWith(left: wide ? 16 : 24, right: wide ? 40 : 24),
        children: [
          for (var i = 0; i < children.length; i++)
            AuroraReveal(index: i, child: children[i]),
          const FixtureNotice(),
        ],
      );

  Widget _masthead(
    BuildContext context,
    String kicker,
    String title, {
    String? lede,
    String? kickerBn,
  }) {
    final t = AuroraTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              // Tracking for Latin capitals only: spacing breaks Bangla letterforms.
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: kicker.toUpperCase(),
                      style: t.caption.copyWith(
                        color: t.highlight,
                        letterSpacing: 2,
                      ),
                    ),
                    if (kickerBn != null)
                      TextSpan(
                        text: '  ·  $kickerBn',
                        style: t.caption.copyWith(color: t.highlight),
                      ),
                  ],
                ),
              ),
            ),
            AuroraIconButton(
              icon: Icons.person_outline_rounded,
              tooltip: 'Profile',
              onPressed: () {},
            ),
          ],
        ),
        SizedBox(height: t.space[3]),
        Text(title, style: t.display),
        if (lede != null) ...[
          SizedBox(height: t.space[3]),
          Text(lede, style: t.body.copyWith(color: t.inkMuted)),
        ],
      ],
    );
  }

  Widget _constellation(BuildContext context) {
    final t = AuroraTokens.of(context);
    final steps = DesignFixtures.path;
    return Semantics(
      container: true,
      label:
          "Today's path: ${[for (final s in steps) '${s.title}, ${s.done ? 'done' : 'to do'}'].join('; ')}",
      excludeSemantics: true,
      child: AuroraGlassPanel(
        radius: t.radiusXl,
        padding: EdgeInsets.all(t.space[5]),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Tonight's constellation", style: t.headline),
            SizedBox(height: t.space[1]),
            Text('4 stars · about 27 minutes', style: t.caption),
            SizedBox(height: t.space[4]),
            SizedBox(
              height: 210,
              width: double.infinity,
              child: CustomPaint(
                painter: _ConstellationPainter(
                  [for (final s in steps) s.done],
                  t.highlight,
                  t.accent,
                  t.inkMuted,
                ),
                child: LayoutBuilder(
                  builder: (context, box) => Stack(
                    children: [
                      for (var i = 0; i < steps.length; i++)
                        Positioned(
                          // Labels in one clean column beside the stars.
                          left: box.maxWidth * 0.30,
                          right: 0,
                          top: _nodeAt(i, box.biggest).dy - 9,
                          child: Text(
                            steps[i].title,
                            style: t.caption.copyWith(
                              color: steps[i].done ? t.inkMuted : t.ink,
                              fontWeight: i == 2
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _continue(BuildContext context) {
    final t = AuroraTokens.of(context);
    return AuroraGlassPanel(
      strong: true,
      radius: t.radiusXl,
      padding: EdgeInsets.all(t.space[6]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CHAPTER 3  ·  PAGE 12 OF 40',
            style: t.caption.copyWith(letterSpacing: 1.6),
          ),
          SizedBox(height: t.space[3]),
          Text(DesignFixtures.continueTitle, style: t.headline),
          SizedBox(height: t.space[2]),
          Text(
            'Why a puddle disappears on a sunny afternoon, and where the water goes.',
            style: t.body.copyWith(color: t.inkMuted),
          ),
          SizedBox(height: t.space[5]),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(1),
                  child: LinearProgressIndicator(
                    value: DesignFixtures.continueProgress,
                    minHeight: 2,
                    color: t.highlight,
                    backgroundColor: t.hairline,
                  ),
                ),
              ),
              SizedBox(width: t.space[3]),
              Text('30%', style: t.caption),
            ],
          ),
          SizedBox(height: t.space[5]),
          AuroraGlassButton(
            label: 'Continue reading',
            icon: Icons.arrow_forward_rounded,
            onPressed: () {},
          ),
        ],
      ),
    );
  }

  Widget _invite(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Column(
      children: [
        AuroraAssistantOrb(size: 92, onPressed: () {}),
        SizedBox(height: t.space[3]),
        Text('Ask anything', style: t.headline, textAlign: TextAlign.center),
        SizedBox(height: t.space[1]),
        Text(
          'in Bangla or English',
          style: t.caption,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _thought(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.space[2]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(width: 32, height: 1, color: t.highlight),
          SizedBox(height: t.space[3]),
          Text(
            'জল কখনো হারায় না, শুধু রূপ বদলায়।',
            style: t.headline.copyWith(fontSize: 22),
          ),
          SizedBox(height: t.space[1]),
          Text('Water is never lost; it only changes form.', style: t.caption),
        ],
      ),
    );
  }

  @override
  Widget home(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    final masthead = _masthead(
      context,
      'Tuesday',
      'Good evening,\n${DesignFixtures.learner}.',
      lede: "Tonight's path is short: two quiet sessions, about 27 minutes.",
      kickerBn: '১\u00a0ডিসেম্বর',
    );
    if (wide) {
      return _page(context, wide, [
        masthead,
        SizedBox(height: t.space[7]),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  _continue(context),
                  SizedBox(height: t.space[7]),
                  _thought(context),
                ],
              ),
            ),
            SizedBox(width: t.space[6]),
            Expanded(
              child: Column(
                children: [
                  _constellation(context),
                  SizedBox(height: t.space[7]),
                  _invite(context),
                ],
              ),
            ),
          ],
        ),
      ]);
    }
    return _page(context, wide, [
      masthead,
      SizedBox(height: t.space[6]),
      _constellation(context),
      SizedBox(height: t.space[5]),
      _continue(context),
      SizedBox(height: t.space[8]),
      _invite(context),
      SizedBox(height: t.space[8]),
      _thought(context),
    ]);
  }

  @override
  Widget library(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    final featured = DesignFixtures.books.first;
    final feature = AuroraGlassPanel(
      radius: t.radiusXl,
      padding: EdgeInsets.all(t.space[5]),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuroraBookCard(
            title: featured.title,
            subtitle: featured.meta,
            coverSeed: featured.seed,
            progress: featured.progress,
            width: wide ? 160 : 120,
            heroTag: 'celestial-feature',
            onTap: () {},
          ),
          SizedBox(width: t.space[5]),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'NOW READING',
                  style: t.caption.copyWith(
                    color: t.highlight,
                    letterSpacing: 1.6,
                  ),
                ),
                SizedBox(height: t.space[2]),
                Text(featured.title, style: t.headline),
                SizedBox(height: t.space[2]),
                Text(
                  'A short, self-authored text about evaporation, condensation and the '
                  'water around us.',
                  style: t.body.copyWith(color: t.inkMuted),
                ),
                SizedBox(height: t.space[4]),
                AuroraGlassButton(
                  label: 'Open',
                  onPressed: () {},
                  kind: AuroraButtonKind.glass,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final rows = [
      for (var i = 1; i < DesignFixtures.books.length; i++)
        _BookRow(DesignFixtures.books[i]),
    ];
    return _page(context, wide, [
      _masthead(context, 'Your shelf', 'Library'),
      SizedBox(height: t.space[5]),
      const AuroraSearchField(hint: 'Find a book or a chapter'),
      SizedBox(height: t.space[6]),
      feature,
      SizedBox(height: t.space[6]),
      if (wide)
        LayoutBuilder(
          builder: (context, box) {
            final w = (box.maxWidth - t.space[5]) / 2;
            return Wrap(
              spacing: t.space[5],
              children: [for (final r in rows) SizedBox(width: w, child: r)],
            );
          },
        )
      else
        ...rows,
    ]);
  }

  @override
  Widget teacher(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: AuroraAssistantOrb(size: 104)),
        SizedBox(height: t.space[3]),
        Text(
          'Reading Chapter 3 with you',
          style: t.caption,
          textAlign: TextAlign.center,
        ),
        SizedBox(height: t.space[7]),
        Text('“', style: t.display.copyWith(color: t.highlight, height: 0.6)),
        Text(DesignFixtures.question, style: t.headline),
        SizedBox(height: t.space[6]),
        AuroraGlassPanel(
          strong: true,
          radius: t.radiusXl,
          padding: EdgeInsets.all(t.space[5]),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(DesignFixtures.answer, style: t.body),
              SizedBox(height: t.space[4]),
              for (var i = 0; i < DesignFixtures.answerClaims.length; i++)
                Padding(
                  padding: EdgeInsets.only(bottom: t.space[2]),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: DesignFixtures.answerClaims[i],
                          style: t.body,
                        ),
                        TextSpan(
                          text: ' ${i + 1}',
                          style: t.caption.copyWith(
                            color: t.highlight,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              SizedBox(height: t.space[3]),
              Container(height: 1, color: t.hairline),
              SizedBox(height: t.space[3]),
              for (var i = 0; i < DesignFixtures.citations.length; i++)
                Text(
                  '${i + 1}  Changes of State, ${DesignFixtures.citations[i]} · quoted exactly',
                  style: t.caption,
                ),
            ],
          ),
        ),
        SizedBox(height: t.space[6]),
        const AuroraSearchField(hint: 'Ask a follow-up…'),
      ],
    );
    return _page(context, wide, [
      if (wide)
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: body,
          ),
        )
      else
        body,
    ]);
  }

  @override
  Widget practice(BuildContext context, bool wide) {
    final t = AuroraTokens.of(context);
    return _page(context, wide, [
      _masthead(context, 'This week', 'Practice'),
      SizedBox(height: t.space[6]),
      AuroraGlassPanel(
        radius: t.radiusXl,
        padding: EdgeInsets.all(t.space[6]),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Average mastery', style: t.caption),
            Text('68%', style: t.numeric.copyWith(fontSize: 64)),
            Text(
              'up 6 points since Saturday',
              style: t.caption.copyWith(color: t.success),
            ),
            SizedBox(height: t.space[5]),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 3; i++)
                  Expanded(
                    child: Column(
                      children: [
                        AuroraProgressRing(
                          value: DesignFixtures.topics[i].mastery,
                          label: DesignFixtures.topics[i].title,
                          size: 64,
                          stroke: 4,
                          color: t.chart[i],
                          center: Text(
                            '${(DesignFixtures.topics[i].mastery * 100).round()}',
                            style: t.title,
                          ),
                        ),
                        SizedBox(height: t.space[2]),
                        Text(
                          DesignFixtures.topics[i].title,
                          style: t.caption,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      SizedBox(height: t.space[4]),
      const AuroraChartCard(
        title: 'Accuracy',
        summary: 'From 52% on Saturday to 72% on Friday.',
        values: DesignFixtures.accuracy,
        labels: DesignFixtures.weekLabels,
        kind: AuroraChartKind.line,
      ),
      SizedBox(height: t.space[6]),
      Center(
        child: AuroraGlassButton(
          label: 'Begin five questions',
          icon: Icons.auto_awesome_rounded,
          onPressed: () {},
        ),
      ),
    ]);
  }
}

/// The stars zigzag in a narrow band at the left; their labels sit to the right of it.
Offset _nodeAt(int i, Size s) =>
    Offset(s.width * (i.isEven ? 0.06 : 0.20), s.height * (0.08 + i * 0.28));

class _ConstellationPainter extends CustomPainter {
  _ConstellationPainter(this.done, this.star, this.current, this.faint);

  final List<bool> done;
  final Color star, current, faint;

  @override
  void paint(Canvas canvas, Size size) {
    final nodes = [for (var i = 0; i < done.length; i++) _nodeAt(i, size)];
    for (var i = 1; i < nodes.length; i++) {
      canvas.drawLine(
        nodes[i - 1],
        nodes[i],
        Paint()
          ..strokeWidth = 1
          ..color = (done[i] ? star : faint).withValues(
            alpha: done[i] ? 0.7 : 0.35,
          ),
      );
    }
    final next = done.indexOf(false);
    for (var i = 0; i < nodes.length; i++) {
      final isNext = i == next;
      if (isNext) {
        canvas.drawCircle(
          nodes[i],
          18,
          Paint()
            ..shader = RadialGradient(
              colors: [
                current.withValues(alpha: 0.55),
                current.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromCircle(center: nodes[i], radius: 18)),
        );
      }
      final r = done[i] ? 4.5 : (isNext ? 5.5 : 3.5);
      canvas.drawCircle(
        nodes[i],
        r,
        Paint()..color = done[i] ? star : (isNext ? current : faint),
      );
      if (done[i]) {
        for (var k = 0; k < 4; k++) {
          final a = k * math.pi / 2;
          canvas.drawLine(
            nodes[i] + Offset(math.cos(a), math.sin(a)) * 6,
            nodes[i] + Offset(math.cos(a), math.sin(a)) * 10,
            Paint()
              ..strokeWidth = 1
              ..color = star.withValues(alpha: 0.6),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_ConstellationPainter old) =>
      old.done != done || old.star != star;
}

class _BookRow extends StatelessWidget {
  const _BookRow(this.book);

  final Book book;

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: t.space[5]),
      child: AuroraPressable(
        onPressed: () {},
        radius: BorderRadius.circular(t.radiusMd),
        semanticLabel:
            '${book.title}, ${book.meta}, ${(book.progress * 100).round()}% read',
        builder: (context, states) => Row(
          children: [
            SizedBox(
              width: 64,
              child: ExcludeSemantics(
                child: AuroraBookCard(
                  title: '',
                  subtitle: '',
                  coverSeed: book.seed,
                  progress: book.progress,
                  width: 64,
                ),
              ),
            ),
            SizedBox(width: t.space[4]),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(book.title, style: t.headline.copyWith(fontSize: 20)),
                  SizedBox(height: t.space[1]),
                  Text(book.meta, style: t.caption),
                  SizedBox(height: t.space[2]),
                  Text(
                    '${(book.progress * 100).round()}% read',
                    style: t.caption.copyWith(color: t.highlight),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
