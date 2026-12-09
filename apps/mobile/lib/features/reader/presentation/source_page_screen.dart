import 'package:flutter/material.dart';

import '../../../core/api/idempotency.dart';
import '../../../core/study/learning_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/cited_sources.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/source_credit.dart';
import '../../../core/content/text_spans.dart';
import '../../../core/progress/practice_repository.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/source_credit.dart';
import '../../../shared/widgets/states.dart';
import 'pdf_page_image.dart';
import 'pdf_zoom_viewer.dart';

/// What the current answer showed for a citation, and the book it was asked about.
CitedSource? _citedInAnswer(Ref ref, String id) =>
    ref.read(citedSourcesProvider)[id];

bool _holds(Book? book, SourcePage page) =>
    book != null &&
    book.id == page.bookId &&
    book.revisionId == page.revisionId;

typedef _Source = ({
  SourcePage page,
  Citation? cited,
  Citation? canonical,
  Book? book,
});

/// Resolves what to show for (page id, citation id); exactly one of the two is set.
///
/// A citation is resolved from its own immutable identity: the revision the answer's copy
/// names (or, for a deep link with no answer, none, which the contract resolves only when
/// a single approved revision exists). It never waits for, or is reinterpreted through,
/// whichever class or book is selected now. Its canonical record is fetched from the
/// authenticated catalogue for comparison. The book is shown only when it is the book the
/// answer was about (or the active one) and matches the page exactly.
final _sourceProvider = FutureProvider.autoDispose
    .family<_Source, (String?, String?, bool, String?)>((ref, key) async {
      final (pageId, citationId, practice, attemptId) = key;
      final repository = ref.watch(contentRepositoryProvider);
      // Fetched from the catalogue on every open and refresh: never a cached page.
      ref.watch(catalogueEpochProvider);
      if (citationId == null) {
        // An original page opened from the reader, which only shows the active book.
        final active = await ref.watch(activeBookProvider.future);
        final page = await repository.page(pageId!, active.revisionId);
        if (!_holds(active, page)) {
          throw const ApiException(ApiErrorCode.versionMismatch);
        }
        return (page: page, cited: null, canonical: null, book: active);
      }
      final answered = practice ? null : _citedInAnswer(ref, citationId);
      Citation? practiceCitation;
      if (attemptId != null) {
        final result = await ref.watch(
          practiceResultProvider(attemptId).future,
        );
        practiceCitation = result.items
            .expand((item) => item.citations)
            .where((citation) => citation.id == citationId)
            .firstOrNull;
        if (practiceCitation == null ||
            creditFor(
                  sourceKind: practiceCitation.sourceKind,
                  attribution: practiceCitation.attribution,
                ) ==
                Credit.unavailable) {
          throw const ApiException(ApiErrorCode.notFound);
        }
      }
      final cited = practiceCitation ?? answered?.cited;
      final canonical = await repository.citation(
        citationId,
        cited?.revisionId,
      );
      final page = await repository.page(
        (cited ?? canonical).sourcePageId,
        (cited ?? canonical).revisionId,
      );
      if (practiceCitation != null &&
          (canonical.id != practiceCitation.id ||
              canonical.revisionId != practiceCitation.revisionId ||
              page.id != practiceCitation.sourcePageId ||
              page.bookId != practiceCitation.bookId ||
              page.revisionId != practiceCitation.revisionId ||
              page.sourceSha256 != practiceCitation.sourceSha256)) {
        throw const ApiException(ApiErrorCode.versionMismatch);
      }
      // Only current data: in error, `.value` would still hold the previous class's book.
      final active = switch (ref.read(activeBookProvider).withoutRetainedData) {
        AsyncData(:final value) => value,
        _ => null,
      };
      return (
        page: page,
        cited: cited ?? canonical,
        canonical: canonical,
        book: _holds(answered?.book, page)
            ? answered!.book
            : (_holds(active, page) ? active : null),
      );
    });

/// The original page: the rendered PDF page beside its text, with the cited span
/// highlighted only when the quote really is that span of this page.
class SourcePageScreen extends ConsumerWidget {
  const SourcePageScreen.page(String this.pageId, {super.key})
    : citationId = null,
      practice = false,
      practiceAttemptId = null;
  const SourcePageScreen.citation(
    String this.citationId, {
    super.key,
    this.practice = false,
    this.practiceAttemptId,
  }) : pageId = null;

  final String? pageId;
  final String? citationId;
  final bool practice;
  final String? practiceAttemptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final key = (pageId, citationId, practice, practiceAttemptId);
    final loaded = ref.watch(_sourceProvider(key)).asData?.value.page;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.sourceTitle),
        actions: [
          if (loaded != null &&
              loaded.revisionId != null &&
              ref.watch(learningRepositoryProvider) != null)
            IconButton(
              tooltip: l10n.notesSaveFromPage,
              icon: const Icon(Icons.bookmark_add_outlined),
              onPressed: () => savePageNote(context, ref, loaded),
            ),
        ],
      ),
      body: switch (ref.watch(_sourceProvider(key)).withoutRetainedData) {
        AsyncData(:final value) => _SourceLayout(
          source: value,
          onZoom: () {
            final initial = value.page;
            Navigator.of(context, rootNavigator: true).push(
              PageRouteBuilder<void>(
                fullscreenDialog: true,
                transitionDuration: Duration.zero,
                reverseTransitionDuration: Duration.zero,
                pageBuilder: (_, _, _) => Consumer(
                  builder: (context, ref, _) {
                    final current = ref
                        .watch(_sourceProvider(key))
                        .withoutRetainedData;
                    final source = current.asData?.value;
                    final page = source?.page;
                    if (page != null &&
                        source != null &&
                        _samePage(initial, page) &&
                        pdfPermitted(page) &&
                        _sourceCredit(source) != Credit.unavailable) {
                      return PdfZoomViewer(
                        page: page,
                        pageName: _pageName(context, page),
                        showDemo: _sourceCredit(source) == Credit.demonstration,
                        attribution: _sourceCredit(source) == Credit.credited
                            ? page.attribution
                            : null,
                      );
                    }
                    return Scaffold(
                      appBar: AppBar(title: Text(l10n.sourceTitle)),
                      body: current.isLoading
                          ? LoadingState(label: l10n.sourceRendering)
                          : const SingleChildScrollView(
                              padding: EdgeInsets.all(Space.gutter),
                              child: SourceUnavailable(),
                            ),
                    );
                  },
                ),
              ),
            );
          },
        ),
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

bool _samePage(SourcePage before, SourcePage now) =>
    before.id == now.id &&
    before.bookId == now.bookId &&
    before.editionId == now.editionId &&
    before.revisionId == now.revisionId &&
    before.sourceSha256 == now.sourceSha256 &&
    before.pdfPageIndex == now.pdfPageIndex;

String _pageName(BuildContext context, SourcePage page) => localDigits(
  context,
  page.printedPageLabel ?? ((page.pdfPageIndex ?? 0) + 1),
);

Credit _sourceCredit(_Source source) => creditFor(
  sourceKind: source.page.sourceKind,
  attribution: source.page.attribution,
  demonstrationBook:
      (source.book?.isDemonstration ?? false) ||
      source.page.provenanceStatus == 'mock',
);

class _SourceLayout extends StatelessWidget {
  const _SourceLayout({required this.source, required this.onZoom});

  final _Source source;
  final VoidCallback onZoom;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (:book, :page, cited: citation, :canonical) = source;
    // The credit is the page's own, read from the catalogue now, not the answer's copy.
    final credit = _sourceCredit(source);
    if (credit == Credit.unavailable) {
      return const SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: Space.gutter),
        child: SourceUnavailable(),
      );
    }
    final match = citation == null
        ? null
        : checkEvidence(citation, page, canonical: canonical!);
    final highlight = match == EvidenceMatch.matched
        ? utf16Range(page.originalText, citation!.spanStart, citation.spanEnd)
        : null;
    final pageName = _pageName(context, page);
    final details = <Widget>[
      AdhyayCard(
        emphasis: true,
        child: _SourceHeader(book: book, page: page),
      ),
      if (credit == Credit.credited) ...[
        const SizedBox(height: Space.md),
        SourceCredit(page.attribution!),
      ],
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
        : !pdfPermitted(page)
        ? Text(l10n.sourcePdfNotPermitted)
        : Column(
            children: [
              PdfPageImage(page: page, pageName: pageName),
              const SizedBox(height: Space.sm),
              OutlinedButton.icon(
                onPressed: onZoom,
                icon: const Icon(Icons.zoom_in),
                label: Text(l10n.zoomOpen),
              ),
            ],
          );
    final pageText = _PageText(page: page, highlight: highlight);

    return LayoutBuilder(
      builder: (context, box) {
        // Side by side when there is width to spare (tablets, landscape phones); each pane
        // scrolls on its own so neither can push the other off screen.
        final twoPane =
            box.maxWidth >= Breakpoints.wide ||
            (box.maxWidth >= 640 && box.maxWidth > box.maxHeight);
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

/// Save a note on this page, optionally with a passage copied from it. The server keeps a
/// passage only if it is the page's own words, within the book's excerpt allowance.
Future<void> savePageNote(
  BuildContext context,
  WidgetRef ref,
  SourcePage page,
) async {
  final l10n = AppLocalizations.of(context);
  final quote = TextEditingController(), body = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.notesSaveFromPage),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: quote,
            maxLines: 3,
            decoration: InputDecoration(labelText: l10n.notesPassage),
          ),
          TextField(
            controller: body,
            maxLines: 4,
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
  );
  final repo = ref.read(learningRepositoryProvider);
  if (ok != true ||
      repo == null ||
      (quote.text.trim().isEmpty && body.text.trim().isEmpty)) {
    return;
  }
  try {
    await repo.addNote(
      id: newIdempotencyKey('note'),
      revisionId: page.revisionId!,
      pageId: page.id,
      quote: quote.text.trim().isEmpty ? null : quote.text.trim(),
      body: body.text.trim(),
    );
    ref.invalidate(notesProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.notesSaved)));
    }
  } on ApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(l10n, e))));
    }
  }
}
