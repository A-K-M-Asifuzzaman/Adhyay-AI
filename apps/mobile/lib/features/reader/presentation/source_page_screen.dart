import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/text_spans.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/states.dart';
import '../../tutor/application/teacher_controller.dart';
import 'pdf_page_image.dart';

/// The citation as the teacher showed it; falls back to the catalogue for deep links.
final citationProvider = FutureProvider.autoDispose.family<Citation, String>((
  ref,
  id,
) {
  if (ref.read(teacherProvider).turn case TurnAnswered(:final answer)) {
    for (final c in answer.citations) {
      if (c.id == id) return c;
    }
  }
  return ref.watch(contentRepositoryProvider).citation(id);
});

typedef _Source = ({Book book, SourcePage page, Citation? citation});

/// Resolves what to show for (page id, citation id); exactly one of the two is set.
final _sourceProvider = FutureProvider.autoDispose
    .family<_Source, (String?, String?)>((ref, key) async {
      final (pageId, citationId) = key;
      final citation = citationId == null
          ? null
          : await ref.watch(citationProvider(citationId).future);
      final page = await ref.watch(
        sourcePageProvider(citation?.sourcePageId ?? pageId!).future,
      );
      final book = await ref.watch(activeBookProvider.future);
      return (book: book, page: page, citation: citation);
    });

/// The original page: the rendered PDF page beside its text, with the cited span
/// highlighted only when the quote really is that span of this page.
class SourcePageScreen extends ConsumerWidget {
  const SourcePageScreen.page(String this.pageId, {super.key})
    : citationId = null;
  const SourcePageScreen.citation(String this.citationId, {super.key})
    : pageId = null;

  final String? pageId;
  final String? citationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sourceTitle)),
      body: switch (ref.watch(_sourceProvider((pageId, citationId)))) {
        AsyncData(:final value) => _SourceLayout(source: value),
        AsyncError(:final error) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: ErrorState(
            message: describeError(l10n, error),
            onRetry: () =>
                ref.invalidate(_sourceProvider((pageId, citationId))),
          ),
        ),
        _ => LoadingState(label: l10n.sourceRendering),
      },
    );
  }
}

class _SourceLayout extends StatelessWidget {
  const _SourceLayout({required this.source});

  final _Source source;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (:book, :page, :citation) = source;
    final match = citation == null ? null : checkEvidence(citation, page);
    final highlight = match == EvidenceMatch.matched
        ? utf16Range(page.originalText, citation!.spanStart, citation.spanEnd)
        : null;
    final printed = page.printedPageLabel;
    final pageName = localDigits(
      context,
      printed ?? ((page.pdfPageIndex ?? 0) + 1),
    );
    final details = <Widget>[
      _SourceHeader(book: book, page: page),
      if (match != null) ...[
        const SizedBox(height: Space.md),
        _MatchBanner(match),
      ],
      if (citation != null) ...[
        const SizedBox(height: Space.lg),
        _QuoteCard(citation: citation, matched: match == EvidenceMatch.matched),
      ],
    ];
    final image = page.pdfPageIndex == null
        ? Text(l10n.sourceNoPdfPage)
        : PdfPageImage(
            book: book,
            pageIndex: page.pdfPageIndex!,
            pageName: pageName,
          );
    final pageText = _PageText(page: page, highlight: highlight);

    return LayoutBuilder(
      builder: (context, box) {
        // Side by side when there is width to spare (tablets, landscape phones); each pane
        // scrolls on its own so neither can push the other off screen.
        final twoPane = box.maxWidth >= 640 && box.maxWidth > box.maxHeight;
        if (twoPane) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Align(alignment: Alignment.topCenter, child: image),
                ),
              ),
              Expanded(
                flex: 4,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    0,
                    Space.lg,
                    Space.gutter,
                    Space.xxl,
                  ),
                  children: [
                    ...details,
                    const SizedBox(height: Space.lg),
                    pageText,
                  ],
                ),
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(
            Space.gutter,
            Space.md,
            Space.gutter,
            Space.xxl,
          ),
          children: [
            ...details,
            const SizedBox(height: Space.lg),
            Center(child: image),
            const SizedBox(height: Space.lg),
            pageText,
          ],
        );
      },
    );
  }
}

class _SourceHeader extends StatelessWidget {
  const _SourceHeader({required this.book, required this.page});

  final Book book;
  final SourcePage page;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final index = page.pdfPageIndex;
    final labels = [
      if (page.printedPageLabel case final printed?)
        l10n.pageLabel(localDigits(context, printed)),
      if (index != null) l10n.pdfPageLabel(localDigits(context, index + 1)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(book.title, style: text.titleMedium),
            if (book.isDemonstration) const DemoBadge(),
          ],
        ),
        Text(
          l10n.bookMeta(
            localDigits(context, book.grades.join(', ')),
            localDigits(context, book.editionYear),
          ),
          style: text.bodyMedium,
        ),
        const SizedBox(height: Space.sm),
        Semantics(
          header: true,
          child: Text(
            labels.join(', '),
            style: text.headlineSmall,
            textScaler: headingScaler(context),
          ),
        ),
      ],
    );
  }
}

class _MatchBanner extends StatelessWidget {
  const _MatchBanner(this.match);

  final EvidenceMatch match;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final (icon, color, title, note) = switch (match) {
      EvidenceMatch.matched => (
        Icons.verified_outlined,
        p.success,
        l10n.sourceMatched,
        l10n.sourceMatchedNote,
      ),
      EvidenceMatch.mismatched => (
        Icons.error_outline,
        p.danger,
        l10n.sourceMismatch,
        null,
      ),
      EvidenceMatch.unverified => (
        Icons.help_outline,
        p.textSecondary,
        l10n.sourceUnverified,
        null,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(Radii.control),
          border: Border.all(color: color),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleSmall!.copyWith(color: color)),
                  if (note != null) Text(note, style: text.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuoteCard extends StatelessWidget {
  const _QuoteCard({required this.citation, required this.matched});

  final Citation citation;
  final bool matched;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.sourceQuoteTitle, style: text.titleMedium),
        ),
        const SizedBox(height: Space.xs),
        Text.rich(
          TextSpan(
            text: citation.quote,
            style: readingStyle(
              p,
            ).copyWith(backgroundColor: matched ? p.highlight : null),
          ),
        ),
        const SizedBox(height: Space.xs),
        Text(l10n.teacherEvidenceId(citation.id), style: text.bodySmall),
      ],
    );
  }
}

/// The page's own text. The cited span is highlighted only after [checkEvidence] matched.
class _PageText extends StatelessWidget {
  const _PageText({required this.page, required this.highlight});

  final SourcePage page;
  final (int, int)? highlight;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final body = page.originalText;
    final range = highlight;
    final style = readingStyle(p).copyWith(fontSize: 17);
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(l10n.sourcePageTextTitle, style: text.titleMedium),
          ),
          const SizedBox(height: Space.sm),
          Text.rich(
            TextSpan(
              style: style,
              children: range == null
                  ? [TextSpan(text: body)]
                  : [
                      TextSpan(text: body.substring(0, range.$1)),
                      TextSpan(
                        text: body.substring(range.$1, range.$2),
                        style: TextStyle(
                          backgroundColor: p.highlight,
                          decoration: TextDecoration.underline,
                          decorationColor: p.signal,
                          decorationThickness: 2,
                        ),
                      ),
                      TextSpan(text: body.substring(range.$2)),
                    ],
            ),
          ),
        ],
      ),
    );
  }
}
