import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/text_spans.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/states.dart';
import '../../tutor/application/teacher_controller.dart';
import 'pdf_page_image.dart';

/// What the answer showed for a citation, when it is the current answer.
Citation? _citedInAnswer(Ref ref, String id) {
  if (ref.read(teacherProvider).turn case TurnAnswered(:final answer)) {
    for (final c in answer.citations) {
      if (c.id == id) return c;
    }
  }
  return null;
}

typedef _Source = ({
  SourcePage page,
  Citation? cited,
  Citation? canonical,
  Book? book,
});

/// Resolves what to show for (page id, citation id); exactly one of the two is set. A
/// citation is resolved by its own book revision, never by whichever book is active, and
/// its canonical record is fetched from the authenticated catalogue for comparison.
final _sourceProvider = FutureProvider.autoDispose
    .family<_Source, (String?, String?)>((ref, key) async {
      final (pageId, citationId) = key;
      final repository = ref.watch(contentRepositoryProvider);
      final active = await ref.watch(activeBookProvider.future);
      if (citationId == null) {
        final page = await ref.watch(
          sourcePageProvider((id: pageId!, revision: active.revisionId)).future,
        );
        return (page: page, cited: null, canonical: null, book: active);
      }
      final cited = _citedInAnswer(ref, citationId);
      final revision = cited?.revisionId ?? active.revisionId;
      final canonical = await repository.citation(citationId, revision);
      final page = await repository.page(
        (cited ?? canonical).sourcePageId,
        revision,
      );
      final sameBook =
          active.id == page.bookId && active.revisionId == page.revisionId;
      return (
        page: page,
        cited: cited ?? canonical,
        canonical: canonical,
        book: sameBook ? active : null,
      );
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
    final key = (pageId, citationId);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sourceTitle)),
      body: switch (ref.watch(_sourceProvider(key))) {
        AsyncData(:final value) => _SourceLayout(source: value),
        AsyncError(:final error) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child:
              error is ApiException &&
                  citationId != null &&
                  {
                    ApiErrorCode.notFound,
                    ApiErrorCode.versionMismatch,
                  }.contains(error.code)
              // Removed or from another revision: say so, never show it as evidence.
              ? EmptyState(
                  icon: Icons.link_off,
                  title: l10n.sourceGoneTitle,
                  body: l10n.sourceGoneBody,
                )
              : ErrorState(
                  message: describeError(l10n, error),
                  onRetry: () {
                    retryCatalogue(ref);
                    ref.invalidate(_sourceProvider(key));
                  },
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
    final (:book, :page, cited: citation, :canonical) = source;
    final match = citation == null
        ? null
        : checkEvidence(citation, page, canonical: canonical!);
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
        : PdfPageImage(page: page, pageName: pageName);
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

  /// Null when the page belongs to a book or revision other than the active one: then only
  /// its identifiers are shown, never the active book's title.
  final Book? book;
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
            Text(book?.title ?? page.bookId, style: text.titleMedium),
            if (book?.isDemonstration ?? page.provenanceStatus != 'verified')
              const DemoBadge(),
          ],
        ),
        if (book != null)
          Text(
            l10n.bookMeta(
              localDigits(context, book!.grades.join(', ')),
              localDigits(context, book!.editionYear),
            ),
            style: text.bodyMedium,
          ),
        if (page.revisionId case final revision?)
          Text(
            l10n.readerRevision(page.editionId, revision),
            style: text.bodySmall,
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
