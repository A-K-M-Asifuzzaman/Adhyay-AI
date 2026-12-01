import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/content/models.dart';
import '../../../core/content/pdf_page_renderer.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/source_credit.dart';
import '../../../shared/widgets/notices.dart';
import '../../../design/aurora/aurora_motion.dart';

/// Zoom steps for the buttons; pinching moves freely between the ends.
const zoomSteps = [1.0, 1.5, 2.0, 3.0, 4.0, 6.0];

/// The part of the [page] (its rectangle within the zoomed scene) visible in a
/// [viewport] under [transform], as fractions of the page (0–1), or null when the whole
/// page is (nearly) visible and the base image is already sharp enough.
Rect? visibleRegion(Matrix4 transform, Size viewport, Rect page) {
  final scale = transform.getMaxScaleOnAxis();
  if (scale <= 1.05 || page.isEmpty) return null;
  final inverse = Matrix4.inverted(transform);
  final topLeft = MatrixUtils.transformPoint(inverse, Offset.zero);
  final bottomRight = MatrixUtils.transformPoint(
    inverse,
    viewport.bottomRight(Offset.zero),
  );
  final visible = Rect.fromPoints(topLeft, bottomRight).intersect(page);
  if (visible.isEmpty) return null;
  // Rounded so tiny jitters reuse the same tile.
  double r(double v) => (v * 1000).round() / 1000;
  return Rect.fromLTRB(
    r((visible.left - page.left) / page.width),
    r((visible.top - page.top) / page.height),
    r((visible.right - page.left) / page.width),
    r((visible.bottom - page.top) / page.height),
  );
}

/// The transform that shows [scale] around the viewport centre, kept inside the
/// viewport-sized scene the page is centred in.
Matrix4 zoomAroundCentre(Matrix4 current, double scale, Size viewport) {
  final child = viewport;
  final old = current.getMaxScaleOnAxis();
  final translation = current.getTranslation();
  final centre = viewport.center(Offset.zero);
  // The page point under the centre stays under the centre.
  final focus = (centre - Offset(translation.x, translation.y)) / old;
  double clamp(double t, double content, double room) => content <= room
      ? (room - content) / 2
      : t.clamp(room - content, 0.0).toDouble();
  final x = clamp(
    centre.dx - focus.dx * scale,
    child.width * scale,
    viewport.width,
  );
  final y = clamp(
    centre.dy - focus.dy * scale,
    child.height * scale,
    viewport.height,
  );
  return Matrix4.identity()
    ..translateByDouble(x, y, 0, 1)
    ..scaleByDouble(scale, scale, 1, 1);
}

/// One original page, full screen, zoomable. Pinch or use the buttons; drag to pan. When
/// a zoom settles, the visible part is rendered again at screen resolution by the native
/// engine (PDFKit or PdfRenderer) from the same verified PDF, so text stays sharp without
/// rasterising the whole page at the zoomed size. Zoom belongs to this page only.
class PdfZoomViewer extends StatefulWidget {
  const PdfZoomViewer({
    super.key,
    required this.page,
    required this.pageName,
    this.attribution,
    this.showDemo = false,
  });

  final SourcePage page;

  /// Localised page name ("D-8").
  final String pageName;
  final String? attribution;
  final bool showDemo;

  @override
  State<PdfZoomViewer> createState() => _PdfZoomViewerState();
}

class _PdfZoomViewerState extends State<PdfZoomViewer>
    with SingleTickerProviderStateMixin {
  late final TransformationController _transform;
  late final AnimationController _animation;
  Matrix4Tween? _tween;
  Duration _zoomDuration = Duration.zero;
  Curve _zoomCurve = Curves.linear;
  Size _viewport = Size.zero;
  Rect _page = Rect.zero;
  Rect? _region;

  double get _scale => _transform.value.getMaxScaleOnAxis();

  @override
  void initState() {
    super.initState();
    _transform = TransformationController();
    _animation = AnimationController(vsync: this)
      ..addListener(() {
        if (_tween case final tween?) {
          _transform.value = tween.transform(
            _zoomCurve.transform(_animation.value),
          );
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _zoomDuration = AuroraMotion.spatial.duration(context);
    _zoomCurve = AuroraMotion.spatial.curve(context);
    if (_zoomDuration == Duration.zero && _animation.isAnimating) {
      _animation.stop();
      _transform.value = _tween!.end!;
      _tween = null;
      _region = visibleRegion(_transform.value, _viewport, _page);
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    _transform.dispose();
    super.dispose();
  }

  /// A new view: drop the old detail tile, request one for what is visible now.
  void _settle() =>
      _setRegion(visibleRegion(_transform.value, _viewport, _page));

  void _setRegion(Rect? region) {
    if (_region != region) setState(() => _region = region);
  }

  Future<void> _zoomTo(double scale) async {
    final target = zoomAroundCentre(_transform.value, scale, _viewport);
    _setRegion(null);
    if (_zoomDuration == Duration.zero) {
      _transform.value = target;
    } else {
      _tween = Matrix4Tween(begin: _transform.value, end: target);
      _animation.duration = _zoomDuration;
      try {
        await _animation.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
      _tween = null;
    }
    if (mounted) _settle();
  }

  double? get _nextIn {
    for (final s in zoomSteps) {
      if (s > _scale + 0.01) return s;
    }
    return null;
  }

  double? get _nextOut {
    for (final s in zoomSteps.reversed) {
      if (s < _scale - 0.01) return s;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.pageLabel(widget.pageName))),
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                _viewport = box.biggest;
                return ColoredBox(
                  color: p.surfaceMuted,
                  child: _PageCanvas(
                    page: widget.page,
                    pageName: widget.pageName,
                    viewport: box.biggest,
                    transform: _transform,
                    region: _region,
                    onLaidOut: (page) => _page = page,
                    onStart: () => _setRegion(null),
                    onEnd: _settle,
                  ),
                );
              },
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: p.canvas,
              border: Border(top: BorderSide(color: p.border)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.md,
                  vertical: Space.xs,
                ),
                // InteractiveViewer owns the transform. Only the controls need
                // the live zoom value; the page and attribution do not rebuild.
                child: ValueListenableBuilder<Matrix4>(
                  valueListenable: _transform,
                  builder: (context, transform, _) {
                    final percent = localDigits(
                      context,
                      (transform.getMaxScaleOnAxis() * 100).round(),
                    );
                    return Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: Space.sm,
                      children: [
                        if (widget.showDemo) const DemoBadge(),
                        IconButton(
                          tooltip: l10n.zoomOut,
                          onPressed: _nextOut == null
                              ? null
                              : () => _zoomTo(_nextOut!),
                          icon: const Icon(Icons.zoom_out),
                        ),
                        Semantics(
                          liveRegion: true,
                          label: l10n.zoomLevelSemantics(percent),
                          child: ExcludeSemantics(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 56),
                              child: Text(
                                l10n.zoomLevel(percent),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.zoomIn,
                          onPressed: _nextIn == null
                              ? null
                              : () => _zoomTo(_nextIn!),
                          icon: const Icon(Icons.zoom_in),
                        ),
                        TextButton.icon(
                          onPressed: _scale > 1.01 ? () => _zoomTo(1) : null,
                          icon: const Icon(Icons.fit_screen_outlined),
                          label: Text(l10n.zoomReset),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          if (widget.attribution case final attribution?)
            SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .18,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.lg,
                    vertical: Space.sm,
                  ),
                  child: SourceCredit(attribution),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The page fitted inside the viewport, its sharp detail tile on top when zoomed.
class _PageCanvas extends ConsumerWidget {
  const _PageCanvas({
    required this.page,
    required this.pageName,
    required this.viewport,
    required this.transform,
    required this.region,
    required this.onLaidOut,
    required this.onStart,
    required this.onEnd,
  });

  final SourcePage page;
  final String pageName;
  final Size viewport;
  final TransformationController transform;
  final Rect? region;

  /// The page's rectangle within the viewport-sized scene.
  final ValueChanged<Rect> onLaidOut;
  final VoidCallback onStart;
  final VoidCallback onEnd;

  /// Native pixels for [logical] dp, in 100px steps, within the renderer's 2400px cap.
  static int _px(double logical, double dpr) =>
      ((logical * dpr / 100).ceil() * 100).clamp(100, 2400);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final base = pdfPageOf(page, _px(viewport.width, dpr));
    if (base == null) {
      return Center(child: Text(l10n.sourceImageFailed));
    }
    return switch (ref.watch(renderedPdfPageProvider(base))) {
      AsyncData(value: final image) => () {
        // Contain: the whole page fits at 100%.
        final aspect = image.height / image.width;
        final width = math.min(viewport.width, viewport.height / aspect);
        final child = Size(width, width * aspect);
        onLaidOut(
          Rect.fromCenter(
            center: viewport.center(Offset.zero),
            width: child.width,
            height: child.height,
          ),
        );
        final tile = region;
        return InteractiveViewer(
          transformationController: transform,
          minScale: 1,
          maxScale: zoomSteps.last,
          boundaryMargin: EdgeInsets.zero,
          onInteractionStart: (_) => onStart(),
          onInteractionEnd: (_) => onEnd(),
          child: SizedBox.fromSize(
            size: viewport,
            child: Center(
              child: SizedBox.fromSize(
                size: child,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Image.memory(
                        image.png,
                        fit: BoxFit.fill,
                        gaplessPlayback: true,
                        semanticLabel: l10n.sourceImageLabel(pageName),
                      ),
                    ),
                    if (tile != null)
                      Positioned(
                        left: tile.left * child.width,
                        top: tile.top * child.height,
                        width: tile.width * child.width,
                        height: tile.height * child.height,
                        child: _DetailTile(
                          page: page,
                          region: tile,
                          // The tile fills the viewport once zoomed.
                          widthPx: _px(
                            tile.width *
                                child.width *
                                transform.value.getMaxScaleOnAxis(),
                            dpr,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }(),
      AsyncError() => Center(child: Text(l10n.sourceImageFailed)),
      _ => LoadingState(label: l10n.sourceRendering),
    };
  }
}

/// The visible part of the page, rendered at screen resolution. While it loads, or if it
/// fails, the base image underneath stays visible.
class _DetailTile extends ConsumerWidget {
  const _DetailTile({
    required this.page,
    required this.region,
    required this.widthPx,
  });

  final SourcePage page;
  final Rect region;
  final int widthPx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = pdfPageOf(page, widthPx, region: region);
    if (request == null) return const SizedBox.shrink();
    return switch (ref.watch(renderedPdfPageProvider(request))) {
      AsyncData(:final value) => ExcludeSemantics(
        child: Image.memory(
          value.png,
          key: const ValueKey('pdf-detail-tile'),
          fit: BoxFit.fill,
          gaplessPlayback: true,
        ),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
