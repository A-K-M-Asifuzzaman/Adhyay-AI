import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/scope.dart';
import '../../../core/content/source_credit.dart';
import '../../../core/content/text_spans.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/progress/reader_marks.dart';
import '../../../core/progress/reader_position.dart';
import '../../../core/progress/reading_recorder.dart';
import '../../../core/study/learning_repository.dart';
import '../../../design/aurora/aurora_tokens.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/catalogue_problem.dart';
import '../../../shared/widgets/notices.dart';
import '../../../shared/widgets/section_tile.dart';
import '../../../shared/widgets/source_credit.dart';
import '../../../shared/widgets/states.dart';
import 'pdf_page_image.dart';
import 'reader_appearance.dart';
import 'source_page_screen.dart' show savePageNote;

/// Immersive Aurora 3.0 textbook reader:
/// authentic TiroBangla prose and undistorted PDF pages, distraction-free focus mode,
/// live scroll-progress indicator, exact UTF-16 highlights, bookmarks, notes,
/// chapter-to-AI Teacher handoff, and responsive tablet split-pane reading.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    super.key,
    required this.chapterId,
    required this.sectionId,
  });

  final String chapterId;
  final String sectionId;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  late final ScrollController _scroll;
  late final String? _owner;
  final ValueNotifier<double> _scrollProgress = ValueNotifier<double>(0);
  bool _pinContents = false;
  bool _focusMode = false;

  @override
  void initState() {
    super.initState();
    _owner = ref.read(sessionOwnerProvider);
    final saved = ref.read(readerPositionProvider);
    _scroll = ScrollController(
      initialScrollOffset:
          saved?.sectionId == widget.sectionId &&
              saved?.chapterId == widget.chapterId
          ? saved!.offset
          : 0,
    )..addListener(_updateProgress);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _save();
      _updateProgress();
      if (mounted) _recordOpen(ref.read(currentOutlineProvider).asData?.value);
    });
  }

  void _updateProgress() {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    final ratio = max <= 0 ? 0.0 : (_scroll.offset / max).clamp(0.0, 1.0);
    if ((ratio - _scrollProgress.value).abs() > 0.01) {
      _scrollProgress.value = ratio;
    }
  }

  void _recordOpen(BookOutline? outline) {
    if (outline != null &&
        _locate(outline) != null &&
        _owner == ref.read(sessionOwnerProvider)) {
      ref.read(readingRecorderProvider).opened(outline.book, widget.chapterId);
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_updateProgress);
    _scroll.dispose();
    _scrollProgress.dispose();
    super.dispose();
  }

  void _save() {
    if (!mounted || _owner != ref.read(sessionOwnerProvider)) return;
    ref
        .read(readerPositionProvider.notifier)
        .save(
          ReaderPosition(
            chapterId: widget.chapterId,
            sectionId: widget.sectionId,
            offset: _scroll.hasClients ? _scroll.offset : 0,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    final outline = ref.watch(currentOutlineProvider);
    final preferences = ref.watch(readerAppearanceProvider);
    final outer = Theme.of(context);
    final light =
        preferences.paper == ReadingPaper.light ||
        preferences.paper == ReadingPaper.warm;
    final theme = preferences.paper == ReadingPaper.followApp
        ? outer
        : buildTheme(
            light ? Brightness.light : Brightness.dark,
            lightweight: outer.extension<AuroraTokens>()?.lightweight ?? false,
          );
    final paper = preferences.paper == ReadingPaper.warm
        ? const Color(0xFFF7EEDB)
        : theme.colorScheme.surface;
    // Opening a chapter is recorded on the server (once per session) for progress.
    ref.listen(
      currentOutlineProvider,
      (_, next) => _recordOpen(next.asData?.value),
    );
    final found = switch (outline) {
      AsyncData(:final value) => _locate(value),
      _ => null,
    };
    final confirmation = found == null ? null : _confirmation(ref, found);
    final fresh = confirmation?.asData?.value;
    final displayed = fresh == null || found == null
        ? null
        : found.withSection(fresh);
    final allowed =
        displayed != null &&
        creditFor(
              sourceKind: displayed.section.sourceKind,
              attribution: displayed.section.attribution,
              demonstrationBook: displayed.book.isDemonstration,
            ) !=
            Credit.unavailable;
    final contextChapter = allowed ? displayed.chapter : null;
    final v3 = theme.extension<AuroraV3Theme>() ?? AuroraV3Theme.of(context);

    void enterFocus() {
      AuroraHaptics.trigger(AuroraHapticKind.selection);
      setState(() => _focusMode = true);
    }

    void openOriginal() =>
        context.push(Routes.page(displayed!.section.sourcePageIds.first));
    final hasOriginal = allowed && displayed.section.sourcePageIds.isNotEmpty;
    final focusLabel = bn ? 'মনোযোগ মোড' : 'Focus mode';
    // Six buttons leave a phone's title only a few letters, so the ones that change how the
    // page is shown move into a menu there.
    final narrow = MediaQuery.sizeOf(context).width < Breakpoints.phone;

    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: paper,
        appBar: _focusMode
            ? null
            : AppBar(
                backgroundColor: paper,
                surfaceTintColor: Colors.transparent,
                title: Text(
                  contextChapter?.title ?? '',
                  maxLines: narrow ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: narrow ? v3.typography.titleSmall : null,
                ),
                bottom: allowed
                    ? PreferredSize(
                        preferredSize: const Size.fromHeight(3),
                        child: ValueListenableBuilder<double>(
                          valueListenable: _scrollProgress,
                          builder: (_, value, _) => SizedBox(
                            height: 3,
                            child: LinearProgressIndicator(
                              value: value,
                              backgroundColor: v3.borderSubtle.withValues(
                                alpha: 0.45,
                              ),
                              color: v3.learningProgress.accent,
                              minHeight: 3,
                            ),
                          ),
                        ),
                      )
                    : null,
                actions: [
                  if (!narrow)
                    IconButton(
                      tooltip: l10n.readerAppearance,
                      onPressed: () => showReadingAppearance(context),
                      icon: const Icon(Icons.text_fields_rounded),
                    ),
                  if (allowed) ...[
                    IconButton(
                      tooltip: l10n.readerContents,
                      onPressed: _openContents,
                      icon: const Icon(Icons.list_alt_outlined),
                    ),
                    IconButton(
                      tooltip: l10n.readerAsk,
                      onPressed: () => _ask(displayed),
                      icon: const Icon(Icons.forum_outlined),
                    ),
                    if (ref.watch(usesApiProvider) &&
                        displayed.book.revisionId != null)
                      _BookmarkButton(found: displayed),
                    if (!narrow) ...[
                      if (hasOriginal)
                        IconButton(
                          tooltip: l10n.readerOpenOriginal,
                          onPressed: openOriginal,
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                        ),
                      IconButton(
                        tooltip: focusLabel,
                        onPressed: enterFocus,
                        icon: const Icon(Icons.fullscreen_rounded),
                      ),
                    ],
                  ],
                  if (narrow)
                    PopupMenuButton<VoidCallback>(
                      icon: const Icon(Icons.more_vert_rounded),
                      onSelected: (action) => action(),
                      itemBuilder: (context) => [
                        _menuItem(
                          Icons.text_fields_rounded,
                          l10n.readerAppearance,
                          () => showReadingAppearance(this.context),
                        ),
                        if (hasOriginal)
                          _menuItem(
                            Icons.picture_as_pdf_outlined,
                            l10n.readerOpenOriginal,
                            openOriginal,
                          ),
                        if (allowed)
                          _menuItem(
                            Icons.fullscreen_rounded,
                            focusLabel,
                            enterFocus,
                          ),
                      ],
                    ),
                ],
              ),
        body: Stack(
          children: [
            switch (outline) {
              AsyncData() when found == null => _Padded(
                child: EmptyState(
                  icon: Icons.search_off,
                  title: l10n.readerMissingTitle,
                  body: l10n.readerMissingBody,
                  action: OutlinedButton(
                    onPressed: () => context.go(Routes.learn),
                    child: Text(l10n.readerBackToLibrary),
                  ),
                ),
              ),
              // The text shown is the section as the catalogue serves it now, never the cached
              // outline's copy: opening a section (and every refresh) asks the server again.
              AsyncData(:final value) => switch (confirmation) {
                AsyncData() => LayoutBuilder(
                  builder: (context, box) {
                    final reading = NotificationListener<ScrollEndNotification>(
                      onNotification: (_) {
                        _save();
                        return false;
                      },
                      child: _SectionBody(
                        found: displayed!,
                        controller: _scroll,
                        onAsk: () => _ask(displayed),
                        onAskPage: (page, question) =>
                            _ask(displayed, pageId: page, question: question),
                        onOpenContents: _openContents,
                      ),
                    );
                    if (!_pinContents || !allowed || box.maxWidth < 960) {
                      return reading;
                    }
                    return Row(
                      children: [
                        SizedBox(
                          width: 280,
                          child: Material(
                            color: v3.surfaceElevated,
                            child: _ReaderContents(
                              outline: value,
                              chapterId: widget.chapterId,
                              sectionId: widget.sectionId,
                              onSection: _openSection,
                            ),
                          ),
                        ),
                        VerticalDivider(width: 1, color: v3.borderSubtle),
                        Expanded(child: reading),
                      ],
                    );
                  },
                ),
                AsyncError(:final error) => _Padded(
                  child:
                      catalogueProblem(context, error) ??
                      ErrorState(
                        message: describeError(l10n, error),
                        onRetry: () => retryCatalogue(ref),
                      ),
                ),
                _ => LoadingState(label: l10n.readerOpening),
              },
              AsyncError(:final error) => _Padded(
                child:
                    catalogueProblem(context, error) ??
                    ErrorState(
                      message: describeError(l10n, error),
                      onRetry: () => retryCatalogue(ref),
                    ),
              ),
              _ => LoadingState(label: l10n.readerOpening),
            },
            if (_focusMode)
              Positioned(
                top: MediaQuery.paddingOf(context).top + AuroraSpace.xs,
                right: AuroraSpace.sm,
                child: FilledButton.tonalIcon(
                  onPressed: () {
                    AuroraHaptics.trigger(AuroraHapticKind.selection);
                    setState(() => _focusMode = false);
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AuroraRadius.pill),
                    ),
                  ),
                  icon: const Icon(Icons.fullscreen_exit_rounded, size: 18),
                  label: Text(bn ? 'বাহির' : 'Exit focus'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  AsyncValue<Section> _confirmation(WidgetRef ref, _Found found) => ref
      .watch(
        freshSectionProvider((
          chapter: widget.chapterId,
          section: widget.sectionId,
          revision: found.book.revisionId,
        )),
      )
      .withoutRetainedData;

  void _openSection(Section section) {
    if (section.chapterId == widget.chapterId &&
        section.id == widget.sectionId) {
      return;
    }
    context.go(Routes.section(section.chapterId, section.id));
  }

  void _openContents() {
    if (MediaQuery.sizeOf(context).width >= 960) {
      setState(() => _pinContents = !_pinContents);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      // Protected titles never remain in an outgoing animation.
      sheetAnimationStyle: AnimationStyle.noAnimation,
      builder: (sheetContext) => Consumer(
        builder: (context, ref, _) {
          final outline = ref.watch(currentOutlineProvider).asData?.value;
          final found = outline == null ? null : _locate(outline);
          final section = found == null
              ? null
              : _confirmation(ref, found).asData?.value;
          final verified =
              section != null &&
              outline != null &&
              creditFor(
                    sourceKind: section.sourceKind,
                    attribution: section.attribution,
                    demonstrationBook: outline.book.isDemonstration,
                  ) !=
                  Credit.unavailable;
          return SizedBox(
            height: MediaQuery.sizeOf(context).height * .68,
            child: verified
                ? _ReaderContents(
                    outline: outline,
                    chapterId: widget.chapterId,
                    sectionId: widget.sectionId,
                    onClose: () => Navigator.of(sheetContext).pop(),
                    onSection: (selection) {
                      Navigator.of(sheetContext).pop();
                      if (mounted) _openSection(selection);
                    },
                  )
                : const SourceUnavailable(),
          );
        },
      ),
    );
  }

  _Found? _locate(BookOutline outline) {
    for (final (chapter, sections) in outline.chapters) {
      if (chapter.id != widget.chapterId) continue;
      for (var i = 0; i < sections.length; i++) {
        if (sections[i].id == widget.sectionId) {
          return _Found(
            book: outline.book,
            chapter: chapter,
            section: sections[i],
            previous: i > 0 ? sections[i - 1] : null,
            next: i + 1 < sections.length ? sections[i + 1] : null,
            sectionIndex: i,
            sectionCount: sections.length,
          );
        }
      }
    }
    return null;
  }

  void _ask(_Found found, {String? pageId, String? question}) {
    _save();
    ref
        .read(askAboutProvider.notifier)
        .ask(
          scopeFor(ref, found.book, found.chapter, pageId: pageId),
          question: question,
        );
    context.go(Routes.teacher);
  }
}

class _ReaderContents extends StatelessWidget {
  const _ReaderContents({
    required this.outline,
    required this.chapterId,
    required this.sectionId,
    required this.onSection,
    this.onClose,
  });

  final BookOutline outline;
  final String chapterId, sectionId;
  final ValueChanged<Section> onSection;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AuroraSpace.md),
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  l10n.readerContents,
                  style: v3.typography.headline.copyWith(color: v3.textPrimary),
                ),
              ),
            ),
            if (onClose != null)
              IconButton(
                onPressed: onClose,
                tooltip: MaterialLocalizations.of(context).closeButtonLabel,
                icon: const Icon(Icons.close_rounded),
              ),
          ],
        ),
        for (final (chapter, sections) in outline.chapters) ...[
          const SizedBox(height: AuroraSpace.md),
          AuroraBadge(
            label: l10n.chapterLabel(localDigits(context, chapter.order + 1)),
            tone: chapter.id == chapterId
                ? v3.learningProgress
                : v3.verifiedEvidence,
          ),
          const SizedBox(height: AuroraSpace.xxs),
          Semantics(
            header: true,
            child: Text(
              chapter.title,
              style: v3.typography.title.copyWith(color: v3.textPrimary),
            ),
          ),
          const SizedBox(height: AuroraSpace.xxs),
          for (var i = 0; i < sections.length; i++)
            SectionTile(
              section: sections[i],
              current: chapter.id == chapterId && sections[i].id == sectionId,
              indexLabel: localDigits(context, i + 1),
              onPressed: () => onSection(sections[i]),
            ),
        ],
      ],
    );
  }
}

class _Found {
  _Found({
    required this.book,
    required this.chapter,
    required this.section,
    this.previous,
    this.next,
    this.sectionIndex = 0,
    this.sectionCount = 1,
  });
  final Book book;
  final Chapter chapter;
  final Section section;
  final Section? previous;
  final Section? next;
  final int sectionIndex;
  final int sectionCount;

  _Found withSection(Section fresh) => _Found(
    book: book,
    chapter: chapter,
    section: fresh,
    previous: previous,
    next: next,
    sectionIndex: sectionIndex,
    sectionCount: sectionCount,
  );
}

class _Padded extends StatelessWidget {
  const _Padded({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
    child: child,
  );
}

class _SectionBody extends ConsumerWidget {
  const _SectionBody({
    required this.found,
    required this.controller,
    required this.onAsk,
    required this.onAskPage,
    required this.onOpenContents,
  });

  final _Found found;
  final ScrollController controller;
  final VoidCallback onAsk;
  final void Function(String, String?) onAskPage;
  final VoidCallback onOpenContents;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, constraints) =>
        _layout(context, ref, constraints.maxWidth),
  );

  Widget _layout(BuildContext context, WidgetRef ref, double available) {
    final l10n = AppLocalizations.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final v3 = AuroraV3Theme.of(context);
    final preferences = ref.watch(readerAppearanceProvider);
    final prose = readingStyle(p).copyWith(
      fontSize: preferences.largerText ? 22 : 19,
      height: preferences.openSpacing ? 2.02 : 1.75,
    );
    final glossary = ref.watch(glossaryProvider).value ?? const [];
    final api = ref.watch(usesApiProvider);
    final hasLearning = ref.watch(learningRepositoryProvider) != null;
    final revision = found.book.revisionId;
    final section = found.section;
    final blocks = section.blocks;
    // Wide: the original pages move into a pinned panel beside the text.
    final wide = available >= Breakpoints.wide;
    final textWidth = wide ? available - _panelWidth : available;
    final side = math.max(Space.gutter, (textWidth - 680) / 2);
    final terms = <GlossaryEntry>{
      for (final b in blocks ?? const <ContentBlock>[])
        if (b.kind == ContentBlock.paragraph)
          for (final (_, _, entry) in glossaryRanges(b.text, glossary)) entry,
    };

    final credit = creditFor(
      sourceKind: section.sourceKind,
      attribution: section.attribution,
      demonstrationBook: found.book.isDemonstration,
    );
    if (credit == Credit.unavailable) {
      // External text that arrived without its required credit: none of it is shown.
      return ListView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(side, Space.md, side, Space.lg),
        children: const [SourceUnavailable()],
      );
    }

    final children = <Widget>[
      Wrap(
        spacing: AuroraSpace.xs,
        runSpacing: AuroraSpace.xxs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (found.book.isDemonstration) const DemoBadge(),
          AuroraBadge(
            label:
                '${found.book.title}, ${l10n.chapterLabel(localDigits(context, found.chapter.order + 1))}',
            tone: v3.verifiedEvidence,
          ),
          if (found.sectionCount > 1)
            AuroraBadge(
              label:
                  '${localDigits(context, found.sectionIndex + 1)} / ${localDigits(context, found.sectionCount)}',
              tone: v3.learningProgress,
            ),
          if (found.book.offlineSince != null)
            AuroraAvailabilityPill(
              status: AuroraBookAccessStatus.localOnly,
              label: l10n.offlineTitle,
            ),
          // Raw edition/revision IDs sit behind the notice's details for a demonstration
          // book, so they don't push the lesson below the first screen.
          if (!found.book.isDemonstration)
            if (found.book.revisionId case final revision?)
              Text(
                l10n.readerRevision(found.book.editionId, revision),
                style: text.bodySmall,
              ),
        ],
      ),
      if (found.book.isDemonstration) ...[
        const SizedBox(height: Space.md),
        DemoNotice(
          l10n.demoBookShort,
          details: demoBookDetails(l10n, found.book),
        ),
      ],
      const SizedBox(height: Space.lg),
      Semantics(
        header: true,
        child: Text(
          section.title,
          style: text.headlineMedium,
          textScaler: headingScaler(context),
        ),
      ),
      const SizedBox(height: Space.md),
      // The rights holder's credit sits with the text it covers, once per section.
      if (credit == Credit.credited) ...[
        SourceCredit(section.attribution!),
        const SizedBox(height: Space.lg),
      ],
    ];

    if (blocks == null) {
      children.addAll([
        AuroraLearningCard(
          variant: AuroraCardVariant.tinted,
          tone: v3.learningProgress,
          padding: const EdgeInsets.all(AuroraSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.readerPdfOnlyTitle,
                style: v3.typography.title.copyWith(color: v3.textPrimary),
              ),
              const SizedBox(height: AuroraSpace.xxs),
              Text(
                l10n.readerPdfOnlyBody,
                style: v3.typography.body.copyWith(color: v3.textSecondary),
              ),
            ],
          ),
        ),
        if (!wide)
          for (final pageId in section.sourcePageIds) ...[
            const SizedBox(height: Space.lg),
            _OriginalPageSlot(book: found.book, pageId: pageId, caption: null),
          ],
      ]);
    } else {
      String? lastPage;
      for (final block in blocks) {
        if (block.sourcePageId != lastPage) {
          lastPage = block.sourcePageId;
          children.add(
            _PageMarker(
              pageId: block.sourcePageId,
              book: found.book,
              ask: api && found.book.offlineSince == null
                  ? () => onAskPage(block.sourcePageId, null)
                  : null,
              allowNote: api && hasLearning && found.book.offlineSince == null,
            ),
          );
        }
        if (block.kind == ContentBlock.heading && block.text == section.title) {
          continue;
        }
        children.add(switch (block.kind) {
          ContentBlock.heading => Padding(
            padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm),
            child: Semantics(
              header: true,
              child: Text(
                block.text,
                style: text.headlineSmall,
                textScaler: headingScaler(context),
              ),
            ),
          ),
          ContentBlock.paragraph => Padding(
            padding: const EdgeInsets.only(bottom: Space.lg),
            child: api && revision != null
                ? _SelectableParagraph(
                    block: block,
                    revision: revision,
                    style: prose,
                    canCopy: credit == Credit.demonstration,
                    ask: found.book.offlineSince == null
                        ? (question) => onAskPage(block.sourcePageId, question)
                        : null,
                  )
                : GlossaryText(block.text, glossary: glossary, style: prose),
          ),
          // pdf_fallback and any kind this client does not know: show the original page
          // (wide: it is in the panel already, so only its text is repeated here).
          _ when wide => Padding(
            padding: const EdgeInsets.only(bottom: Space.lg),
            child: Text(block.text, style: prose),
          ),
          _ => Padding(
            padding: const EdgeInsets.only(bottom: Space.lg),
            child: _OriginalPageSlot(
              book: found.book,
              pageId: block.sourcePageId,
              caption: block.text,
            ),
          ),
        });
      }
    }

    if (terms.isNotEmpty) {
      children.addAll([
        const SizedBox(height: AuroraSpace.sm),
        AuroraLearningCard(
          variant: AuroraCardVariant.elevated,
          padding: const EdgeInsets.all(AuroraSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.translate_rounded,
                    size: 18,
                    color: v3.verifiedEvidence.foreground,
                  ),
                  const SizedBox(width: AuroraSpace.xs),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.readerGlossaryTitle,
                        style: v3.typography.title.copyWith(
                          color: v3.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AuroraSpace.xs),
              for (final t in terms)
                Padding(
                  padding: const EdgeInsets.only(top: AuroraSpace.sm),
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.term,
                          style: v3.typography.title.copyWith(
                            color: v3.actionText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          t.definition,
                          style: v3.typography.body.copyWith(
                            color: v3.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ]);
    }

    children.addAll([
      const SizedBox(height: AuroraSpace.xl),
      AuroraLearningCard(
        variant: AuroraCardVariant.elevated,
        padding: const EdgeInsets.all(AuroraSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              children: [
                FilledButton.icon(
                  onPressed: onAsk,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AuroraRadius.pill),
                    ),
                  ),
                  icon: const Icon(Icons.forum_outlined, size: 18),
                  label: Text(l10n.readerAsk),
                ),
                if (found.previous case final prev?)
                  OutlinedButton.icon(
                    onPressed: () =>
                        context.go(Routes.section(prev.chapterId, prev.id)),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AuroraRadius.pill),
                      ),
                    ),
                    icon: const Icon(Icons.chevron_left_rounded, size: 18),
                    label: Text(bn ? 'আগের অংশ' : 'Previous'),
                  ),
                if (found.next case final next?)
                  OutlinedButton.icon(
                    onPressed: () =>
                        context.go(Routes.section(next.chapterId, next.id)),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AuroraRadius.pill),
                      ),
                    ),
                    icon: const Icon(Icons.chevron_right_rounded, size: 18),
                    label: Text(l10n.readerNext),
                  )
                else if (ref.watch(usesApiProvider))
                  _MarkRead(found: found),
              ],
            ),
            if (api && hasLearning) ...[
              const SizedBox(height: AuroraSpace.sm),
              Divider(color: v3.borderSubtle, height: 1),
              const SizedBox(height: AuroraSpace.xs),
              Wrap(
                spacing: AuroraSpace.xs,
                runSpacing: AuroraSpace.xxs,
                children: [
                  TextButton.icon(
                    onPressed: () => context.go(Routes.practice),
                    icon: const Icon(Icons.quiz_outlined, size: 18),
                    label: Text(l10n.practiceWorkspace),
                  ),
                  TextButton.icon(
                    onPressed: () => context.push(Routes.notes),
                    icon: const Icon(Icons.sticky_note_2_outlined, size: 18),
                    label: Text(l10n.notesTitle),
                  ),
                  TextButton.icon(
                    onPressed: () => context.push(Routes.cards),
                    icon: const Icon(Icons.style_outlined, size: 18),
                    label: Text(l10n.cardsTitle),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: AuroraSpace.xxxl + 48),
    ]);

    final reading = ListView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(side, Space.md, side, Space.lg),
      children: children,
    );
    if (!wide || section.sourcePageIds.isEmpty) return reading;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: reading),
        Container(
          width: _panelWidth,
          decoration: BoxDecoration(
            color: v3.surfaceSubtle,
            border: Border(left: BorderSide(color: v3.borderSubtle)),
          ),
          child: ListView(
            padding: const EdgeInsets.all(AuroraSpace.md),
            children: [
              for (final pageId in section.sourcePageIds) ...[
                _OriginalPageSlot(
                  book: found.book,
                  pageId: pageId,
                  caption: null,
                ),
                const SizedBox(height: AuroraSpace.md),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The original pages beside the text in a wide layout.
const _panelWidth = 400.0;

/// At the end of a chapter's last section: records the chapter as read on the server.
class _MarkRead extends ConsumerStatefulWidget {
  const _MarkRead({required this.found});

  final _Found found;

  @override
  ConsumerState<_MarkRead> createState() => _MarkReadState();
}

class _MarkReadState extends ConsumerState<_MarkRead> {
  bool _busy = false;

  /// Null until marked; then whether it reached the server (false: queued on device).
  bool? _synced;
  Object? _error;

  Future<void> _mark() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final synced = await ref
          .read(readingRecorderProvider)
          .completed(widget.found.book, widget.found.chapter.id);
      AuroraHaptics.trigger(AuroraHapticKind.success);
      if (mounted) setState(() => _synced = synced);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    if (_synced case final synced?) {
      return Semantics(
        liveRegion: true,
        child: AuroraBadge(
          label: synced ? l10n.readerMarkedRead : l10n.readerMarkedReadQueued,
          tone: v3.verifiedEvidence,
          icon: Icons.task_alt_rounded,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: _busy ? null : _mark,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AuroraRadius.pill),
            ),
          ),
          icon: const Icon(Icons.task_alt),
          label: Text(l10n.readerMarkRead),
        ),
        if (_error case final error?)
          Text(
            describeError(l10n, error),
            style: Theme.of(
              context,
            ).textTheme.bodySmall!.copyWith(color: context.palette.danger),
          ),
      ],
    );
  }
}

/// Paragraph text with glossary terms marked. Any text is safe: no terms, repeated terms
/// and overlapping terms all render (definitions are listed after the section).
class GlossaryText extends StatelessWidget {
  const GlossaryText(
    this.text, {
    super.key,
    this.glossary = const [],
    this.style,
  });

  final String text;
  final List<GlossaryEntry> glossary;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ranges = glossaryRanges(text, glossary);
    var at = 0;
    final spans = <InlineSpan>[];
    for (final (start, end, _) in ranges) {
      if (start > at) spans.add(TextSpan(text: text.substring(at, start)));
      spans.add(
        TextSpan(
          text: text.substring(start, end),
          style: TextStyle(
            color: p.actionInk,
            decoration: TextDecoration.underline,
            decorationStyle: TextDecorationStyle.dotted,
            decorationColor: p.action,
          ),
        ),
      );
      at = end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    // Normal Unicode line breaking keeps the canonical text and glossary offsets intact.
    return Text.rich(
      TextSpan(children: spans, style: style ?? readingStyle(p)),
    );
  }
}

PopupMenuItem<VoidCallback> _menuItem(
  IconData icon,
  String label,
  VoidCallback action,
) => PopupMenuItem(
  value: action,
  child: Row(
    children: [
      Icon(icon),
      const SizedBox(width: AuroraSpace.sm),
      Expanded(child: Text(label)),
    ],
  ),
);

class _BookmarkButton extends ConsumerWidget {
  const _BookmarkButton({required this.found});

  final _Found found;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final revision = found.book.revisionId!;
    final section = found.section.id;
    final bookmarked = ref.watch(
      readerMarksProvider.select(
        (marks) => marks.containsKey(bookmarkKey(revision, section)),
      ),
    );
    return IconButton(
      tooltip: bookmarked ? l10n.readerRemoveBookmark : l10n.readerAddBookmark,
      onPressed: () {
        AuroraHaptics.trigger(AuroraHapticKind.selection);
        ref
            .read(readerMarksProvider.notifier)
            .toggleBookmark(revision, section);
      },
      icon: Icon(
        bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
        color: bookmarked ? v3.warning.foreground : null,
      ),
    );
  }
}

class _SelectableParagraph extends ConsumerWidget {
  const _SelectableParagraph({
    required this.block,
    required this.revision,
    required this.style,
    required this.canCopy,
    this.ask,
  });

  final ContentBlock block;
  final String revision;
  final TextStyle style;
  final bool canCopy;
  final ValueChanged<String>? ask;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = block.text;
    final mark = ref.watch(
      readerMarksProvider.select(
        (marks) => marks[highlightKey(revision, block.id)],
      ),
    );
    final range =
        mark is List && mark.length == 2 && mark[0] is int && mark[1] is int
        ? (start: mark[0] as int, end: mark[1] as int)
        : null;
    final valid =
        range != null &&
        range.start >= 0 &&
        range.end > range.start &&
        range.end <= text.length;
    final background = Theme.of(context).colorScheme.tertiaryContainer;
    final foreground = Theme.of(context).colorScheme.onTertiaryContainer;
    final owner = ref.watch(sessionOwnerProvider);
    final paragraph = SelectableText.rich(
      TextSpan(
        style: style,
        text: valid ? null : text,
        children: valid
            ? [
                TextSpan(text: text.substring(0, range.start)),
                TextSpan(
                  text: text.substring(range.start, range.end),
                  style: TextStyle(
                    backgroundColor: background,
                    color: foreground,
                  ),
                ),
                TextSpan(text: text.substring(range.end)),
              ]
            : null,
      ),
      contextMenuBuilder: (context, editable) {
        final selection = editable.textEditingValue.selection;
        final inside =
            selection.isValid &&
            !selection.isCollapsed &&
            selection.end <= text.length;
        final options = [
          for (final item in editable.contextMenuButtonItems)
            if (canCopy || item.type != ContextMenuButtonType.copy) item,
        ];
        if (inside) {
          options.add(
            ContextMenuButtonItem(
              label: l10n.readerHighlight,
              onPressed: () {
                editable.hideToolbar();
                if (!context.mounted ||
                    owner != ref.read(sessionOwnerProvider)) {
                  return;
                }
                AuroraHaptics.trigger(AuroraHapticKind.selection);
                ref.read(readerMarksProvider.notifier).setHighlight(
                  revision,
                  block.id,
                  (start: selection.start, end: selection.end),
                );
              },
            ),
          );
          if (ask != null) {
            options.add(
              ContextMenuButtonItem(
                label: l10n.readerAskSelection,
                onPressed: () {
                  editable.hideToolbar();
                  if (!context.mounted ||
                      owner != ref.read(sessionOwnerProvider)) {
                    return;
                  }
                  final selected = text
                      .substring(selection.start, selection.end)
                      .trim();
                  if (selected.isNotEmpty) {
                    final excerpt = String.fromCharCodes(
                      selected.runes.take(240),
                    );
                    ask!(l10n.readerExplainSelection(excerpt));
                  }
                },
              ),
            );
          }
        }
        if (valid) {
          options.add(
            ContextMenuButtonItem(
              label: l10n.readerRemoveHighlight,
              onPressed: () {
                editable.hideToolbar();
                if (!context.mounted ||
                    owner != ref.read(sessionOwnerProvider)) {
                  return;
                }
                ref
                    .read(readerMarksProvider.notifier)
                    .setHighlight(revision, block.id, null);
              },
            ),
          );
        }
        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: editable.contextMenuAnchors,
          buttonItems: options,
        );
      },
    );
    return canCopy
        ? paragraph
        : Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.keyC, control: true):
                  DoNothingAndStopPropagationIntent(),
              SingleActivator(LogicalKeyboardKey.keyC, meta: true):
                  DoNothingAndStopPropagationIntent(),
            },
            child: paragraph,
          );
  }
}

/// Marks where a new original page begins and opens exactly that page,
/// asks the AI Teacher about that page, or saves a page note when supported.
class _PageMarker extends ConsumerWidget {
  const _PageMarker({
    required this.pageId,
    required this.book,
    this.ask,
    this.allowNote = false,
  });

  final String pageId;
  final Book book;
  final VoidCallback? ask;
  final bool allowNote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final page = ref
        .watch(sourcePageProvider((id: pageId, revision: book.revisionId)))
        .withoutRetainedData
        .asData
        ?.value;
    final label = page?.printedPageLabel;
    return Padding(
      padding: const EdgeInsets.only(
        top: AuroraSpace.xs,
        bottom: AuroraSpace.xs,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: v3.surfaceSubtle.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(AuroraRadius.md),
          border: Border.all(color: v3.borderSubtle),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AuroraSpace.xs,
            vertical: 2,
          ),
          child: Wrap(
            spacing: AuroraSpace.xxs,
            runSpacing: 0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () => context.push(Routes.page(pageId)),
                style: TextButton.styleFrom(
                  minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                  foregroundColor: v3.actionText,
                ),
                icon: const Icon(Icons.description_outlined, size: 17),
                label: Text(
                  label == null
                      ? l10n.readerOpenOriginal
                      : l10n.readerOriginalPage(localDigits(context, label)),
                ),
              ),
              if (ask != null)
                TextButton.icon(
                  onPressed: ask,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                    foregroundColor: v3.aiContent.foreground,
                  ),
                  icon: const Icon(Icons.forum_outlined, size: 17),
                  label: Text(l10n.readerAskPage),
                ),
              if (allowNote && page != null && page.revisionId != null)
                IconButton(
                  tooltip: l10n.notesSaveFromPage,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: v3.warning.foreground,
                  ),
                  icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                  onPressed: () => savePageNote(context, ref, page),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A block the reader cannot render as text (a figure, a table, an unknown kind): the
/// original page itself, its text alternative, and a link to open it full size.
class _OriginalPageSlot extends ConsumerWidget {
  const _OriginalPageSlot({
    required this.book,
    required this.pageId,
    required this.caption,
  });

  final Book book;
  final String pageId;
  final String? caption;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final page = ref
        .watch(sourcePageProvider((id: pageId, revision: book.revisionId)))
        .withoutRetainedData
        .asData
        ?.value;
    final index = page?.pdfPageIndex;
    final name = localDigits(
      context,
      page?.printedPageLabel ?? ((index ?? 0) + 1),
    );
    return AuroraLearningCard(
      variant: AuroraCardVariant.elevated,
      padding: const EdgeInsets.all(AuroraSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuroraBadge(
            label: l10n.readerFallbackTitle,
            tone: v3.verifiedEvidence,
            icon: Icons.picture_as_pdf_outlined,
          ),
          const SizedBox(height: AuroraSpace.sm),
          if (page != null && index != null)
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AuroraRadius.sm),
                child: PdfPageImage(page: page, pageName: name, maxWidth: 340),
              ),
            ),
          if (caption != null) ...[
            const SizedBox(height: AuroraSpace.md),
            Text(
              l10n.readerFallbackText,
              style: v3.typography.label.copyWith(color: v3.textSecondary),
            ),
            const SizedBox(height: 2),
            Text(
              caption!,
              style: v3.typography.body.copyWith(color: v3.textPrimary),
            ),
          ],
          const SizedBox(height: AuroraSpace.sm),
          OutlinedButton.icon(
            onPressed: () => context.push(Routes.page(pageId)),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AuroraRadius.pill),
              ),
            ),
            icon: const Icon(Icons.open_in_full_rounded, size: 18),
            label: Text(l10n.readerOpenOriginal),
          ),
        ],
      ),
    );
  }
}
