import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/models.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/pdf_page_renderer.dart';
import '../../../core/content/source_credit.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/states.dart';

/// One rendered page of the original PDF, rasterised at the width it is shown. The PDF is
/// the one the source page itself names, checked against its published SHA-256.
class PdfPageImage extends ConsumerWidget {
  const PdfPageImage({
    super.key,
    required this.page,
    required this.pageName,
    this.maxWidth = double.infinity,
  });

  final SourcePage page;

  /// Localised page name for the image description ("page 2").
  final String pageName;
  final double maxWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (!pdfPermitted(page)) {
      return Row(
        children: [
          Icon(Icons.image_not_supported_outlined, color: p.textSecondary),
          const SizedBox(width: Space.md),
          Expanded(child: Text(l10n.sourcePdfNotPermitted)),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth, maxWidth);
        // Round to 100px buckets so small layout changes reuse the same render.
        final widthPx = ((width * dpr / 100).ceil() * 100).clamp(100, 2400);
        final request = pdfPageOf(page, widthPx);
        final rendered = request == null
            ? AsyncValue<RenderedPdfPage>.error(
                const ApiException(ApiErrorCode.integrity),
                StackTrace.empty,
              )
            : ref.watch(renderedPdfPageProvider(request));
        final frame = BoxDecoration(
          color: Colors.white,
          border: Border.all(color: p.border),
          borderRadius: BorderRadius.circular(Radii.control),
          boxShadow: [
            BoxShadow(
              color: p.textPrimary.withValues(alpha: 0.10),
              offset: const Offset(0, 6),
              blurRadius: 18,
            ),
          ],
        );
        return SizedBox(
          width: width,
          child: switch (rendered.withoutRetainedData) {
            AsyncData(:final value) => Container(
              decoration: frame,
              clipBehavior: Clip.antiAlias,
              child: AspectRatio(
                aspectRatio: value.width / value.height,
                child: Image.memory(
                  value.png,
                  fit: BoxFit.contain,
                  semanticLabel: l10n.sourceImageLabel(pageName),
                ),
              ),
            ),
            AsyncError() => Container(
              padding: const EdgeInsets.all(Space.lg),
              decoration: frame.copyWith(color: p.surfaceMuted),
              child: Row(
                children: [
                  Icon(Icons.broken_image_outlined, color: p.textSecondary),
                  const SizedBox(width: Space.md),
                  Expanded(child: Text(l10n.sourceImageFailed)),
                ],
              ),
            ),
            _ => Container(
              decoration: frame.copyWith(color: p.surfaceMuted),
              child: AspectRatio(
                aspectRatio: 148 / 210,
                child: Center(
                  child: LoadingState(
                    label: l10n.sourceRendering,
                    compact: true,
                  ),
                ),
              ),
            ),
          },
        );
      },
    );
  }
}
