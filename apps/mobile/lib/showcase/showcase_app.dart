import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../design/aurora/aurora.dart';
import 'concept_celestial.dart';
import 'concept_forest.dart';
import 'concept_obsidian.dart';
import 'fixtures.dart';
import 'gallery.dart';

enum ShowcaseScreen { home, library, teacher, practice, gallery }

const showcaseDestinations = [
  AuroraDestination(Icons.home_outlined, Icons.home_rounded, 'Home'),
  AuroraDestination(Icons.auto_stories_outlined, Icons.auto_stories, 'Library'),
  AuroraDestination(Icons.forum_outlined, Icons.forum_rounded, 'Teacher'),
  AuroraDestination(
    Icons.insights_outlined,
    Icons.insights_rounded,
    'Practice',
  ),
  AuroraDestination(Icons.widgets_outlined, Icons.widgets_rounded, 'Kit'),
];

/// The screens of one concept. Each concept composes them its own way.
abstract class ConceptLayouts {
  const ConceptLayouts();

  Widget home(BuildContext context, bool wide);
  Widget library(BuildContext context, bool wide);
  Widget teacher(BuildContext context, bool wide);
  Widget practice(BuildContext context, bool wide);

  static ConceptLayouts of(AuroraConcept c) => switch (c) {
    AuroraConcept.forest => const ForestLayouts(),
    AuroraConcept.obsidian => const ObsidianLayouts(),
    AuroraConcept.celestial => const CelestialLayouts(),
  };
}

/// Phones below this width use bottom navigation; wider layouts use a rail.
const wideBreakpoint = 720.0;

/// One concept, one appearance, one screen: themed, on its backdrop, with adaptive
/// navigation. This is what the screenshots render.
class ConceptView extends StatelessWidget {
  const ConceptView({
    super.key,
    required this.concept,
    required this.brightness,
    required this.screen,
    this.lightweight = false,
    this.onScreen,
  });

  final AuroraConcept concept;
  final Brightness brightness;
  final ShowcaseScreen screen;
  final bool lightweight;
  final ValueChanged<ShowcaseScreen>? onScreen;

  @override
  Widget build(BuildContext context) {
    final tokens = auroraTokens(concept, brightness, lightweight: lightweight);
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(textScaler: AuroraTextScaler(media.textScaler)),
      child: Theme(
        data: auroraTheme(tokens),
        child: Builder(
          builder: (context) {
            final layouts = ConceptLayouts.of(concept);
            // Status bar icons follow the appearance (there is no app bar to set them).
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
              child: Scaffold(
                backgroundColor: tokens.canvas,
                body: AuroraBackdrop(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final wide = c.maxWidth >= wideBreakpoint;
                      final body = KeyedSubtree(
                        key: ValueKey(screen),
                        child: switch (screen) {
                          ShowcaseScreen.home => layouts.home(context, wide),
                          ShowcaseScreen.library => layouts.library(
                            context,
                            wide,
                          ),
                          ShowcaseScreen.teacher => layouts.teacher(
                            context,
                            wide,
                          ),
                          ShowcaseScreen.practice => layouts.practice(
                            context,
                            wide,
                          ),
                          ShowcaseScreen.gallery => ComponentGallery(
                            wide: wide,
                          ),
                        },
                      );
                      void select(int i) =>
                          onScreen?.call(ShowcaseScreen.values[i]);
                      if (wide) {
                        return SafeArea(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: AuroraNavigationRail(
                                  destinations: showcaseDestinations,
                                  index: screen.index,
                                  onSelect: select,
                                  extended: c.maxWidth >= 1200,
                                  leading: AuroraAssistantOrb(
                                    size: 52,
                                    onPressed: () =>
                                        select(ShowcaseScreen.teacher.index),
                                  ),
                                ),
                              ),
                              Expanded(child: body),
                            ],
                          ),
                        );
                      }
                      return Stack(
                        children: [
                          Positioned.fill(child: body),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: AuroraNavigationBar(
                              destinations: showcaseDestinations,
                              index: screen.index,
                              onSelect: select,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Padding that keeps content clear of the status bar and the floating navigation.
EdgeInsets screenPadding(BuildContext context, bool wide) {
  final pad = MediaQuery.paddingOf(context);
  return wide
      ? const EdgeInsets.fromLTRB(8, 24, 32, 32)
      : EdgeInsets.fromLTRB(20, pad.top + 16, 20, pad.bottom + 120);
}

/// The footer every preview screen carries.
class FixtureNotice extends StatelessWidget {
  const FixtureNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AuroraTokens.of(context);
    return Padding(
      padding: EdgeInsets.only(top: t.space[6]),
      child: Center(
        child: Text(
          DesignFixtures.notice,
          style: t.caption.copyWith(color: t.inkMuted),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

/// The interactive showcase: pick a concept, appearance and screen. Developer-only; the
/// production app never routes here (it has its own entry point, lib/showcase/main.dart).
class AuroraShowcaseApp extends StatefulWidget {
  const AuroraShowcaseApp({super.key, this.tour = false});

  /// Cycles through concepts, appearances and screens on a timer (for screen captures).
  final bool tour;

  @override
  State<AuroraShowcaseApp> createState() => _AuroraShowcaseAppState();
}

class _AuroraShowcaseAppState extends State<AuroraShowcaseApp> {
  var _concept = AuroraConcept.forest;
  var _brightness = Brightness.dark;
  var _screen = ShowcaseScreen.home;
  var _lightweight = const bool.fromEnvironment('AURORA_LIGHTWEIGHT');
  var _controls = true;
  Timer? _tour;
  final _timings = <FrameTiming>[];

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    if (widget.tour) {
      _controls = false;
      var step = 0;
      final steps = [
        for (final c in AuroraConcept.values)
          for (final b in Brightness.values.reversed)
            for (final s in ShowcaseScreen.values) (c, b, s),
      ];
      _tour = Timer.periodic(const Duration(seconds: 4), (_) {
        step = (step + 1) % steps.length;
        final (c, b, s) = steps[step];
        setState(() {
          _concept = c;
          _brightness = b;
          _screen = s;
        });
        debugPrint('AURORA_STEP $step ${c.name} ${s.name} ${b.name}');
      });
    }
  }

  void _onTimings(List<FrameTiming> timings) {
    _timings.addAll(timings);
    if (_timings.length >= 120) {
      double avg(Duration Function(FrameTiming) f) =>
          _timings.map((t) => f(t).inMicroseconds).reduce((a, b) => a + b) /
          _timings.length /
          1000;
      debugPrint(
        'AURORA_FRAMES concept=${_concept.name} screen=${_screen.name} '
        'lightweight=$_lightweight frames=${_timings.length} '
        'build_ms=${avg((t) => t.buildDuration).toStringAsFixed(2)} '
        'raster_ms=${avg((t) => t.rasterDuration).toStringAsFixed(2)}',
      );
      _timings.clear();
    }
  }

  @override
  void dispose() {
    _tour?.cancel();
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Adhyay Aurora showcase',
      debugShowCheckedModeBanner: false,
      home: Stack(
        children: [
          ConceptView(
            concept: _concept,
            brightness: _brightness,
            screen: _screen,
            lightweight: _lightweight,
            onScreen: (s) => setState(() => _screen = s),
          ),
          if (_controls)
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: _Controls(
                  concept: _concept,
                  dark: _brightness == Brightness.dark,
                  lightweight: _lightweight,
                  onConcept: (c) => setState(() => _concept = c),
                  onDark: (d) => setState(
                    () => _brightness = d ? Brightness.dark : Brightness.light,
                  ),
                  onLightweight: (v) => setState(() => _lightweight = v),
                  onHide: () => setState(() => _controls = false),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.concept,
    required this.dark,
    required this.lightweight,
    required this.onConcept,
    required this.onDark,
    required this.onLightweight,
    required this.onHide,
  });

  final AuroraConcept concept;
  final bool dark, lightweight;
  final ValueChanged<AuroraConcept> onConcept;
  final ValueChanged<bool> onDark, onLightweight;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white, fontSize: 12),
          child: IconTheme(
            data: const IconThemeData(color: Colors.white, size: 18),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PopupMenuButton<AuroraConcept>(
                  tooltip: 'Concept',
                  initialValue: concept,
                  onSelected: onConcept,
                  itemBuilder: (_) => [
                    for (final c in AuroraConcept.values)
                      PopupMenuItem(value: c, child: Text(c.title)),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(concept.title),
                  ),
                ),
                IconButton(
                  tooltip: dark ? 'Light appearance' : 'Dark appearance',
                  icon: Icon(dark ? Icons.light_mode : Icons.dark_mode),
                  onPressed: () => onDark(!dark),
                ),
                IconButton(
                  tooltip: lightweight
                      ? 'Full appearance'
                      : 'Lightweight appearance',
                  icon: Icon(lightweight ? Icons.blur_on : Icons.blur_off),
                  onPressed: () => onLightweight(!lightweight),
                ),
                IconButton(
                  tooltip: 'Hide controls',
                  icon: const Icon(Icons.close),
                  onPressed: onHide,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
