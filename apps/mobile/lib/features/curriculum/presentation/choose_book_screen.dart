import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/content/offline_library.dart';
import '../../../core/content/official_books.dart';
import '../../../core/navigation/routes.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/states.dart';
import 'personal_pdf.dart';

/// The NCTB 2026 listing for any class and version. Unlike `officialBooksProvider` it does
/// not follow the saved selection, so the chooser can browse Classes 6–10 in both versions.
final officialBooksForProvider = FutureProvider.autoDispose
    .family<List<OfficialBook>, ({int grade, String medium})>((ref, key) async {
      if (!ref.watch(usesApiProvider)) return const [];
      final api = ref.watch(apiClientProvider);
      return (await api.get(
        '/v1/nctb/official-books?grade=${key.grade}&medium=${key.medium}',
        (d) => [
          for (final b in asJson(d)['items']! as List)
            OfficialBook.fromJson(asJson(b)),
        ],
      )).data;
    });

/// The learner's held revision of a book in a class and version, in whichever edition it
/// is (the server lists only books the learner may read).
final findHeldBookProvider =
    Provider<
      Future<({Book book, String edition})?> Function(
        String bookId,
        int grade,
        String medium,
      )
    >((ref) {
      return (bookId, grade, medium) async {
        final repo = ref.read(contentRepositoryProvider);
        if (repo is! ApiContentRepository) return null;
        for (final e in await repo.editions()) {
          for (final b in await repo.booksFor(grade, medium, e.id)) {
            if (b.id == bookId) return (book: b, edition: e.id);
          }
        }
        return null;
      };
    });

/// The catalogue files the combined Class 9–10 books under Class 9.
// ponytail: client-side alias; drop it once the catalogue lists those books for Class 10 too.
int shelfGrade(int grade) => grade == 10 ? 9 : grade;

/// My Library & Bookshelf: select a learner-visible textbook by class, language, academic
/// year, and subject, browse as list or cover grid, inspect offline copies, and open
/// private on-device personal PDFs. Any class and version can be browsed, whatever the
/// learner's own class, and NCTB books not yet held can be added from here.
class ChooseBookScreen extends ConsumerStatefulWidget {
  const ChooseBookScreen({super.key});

  @override
  ConsumerState<ChooseBookScreen> createState() => _ChooseBookScreenState();
}

class _ChooseBookScreenState extends ConsumerState<ChooseBookScreen> {
  int? _grade;
  String? _medium;
  String? _edition;
  String? _subject;
  String _query = '';
  bool _gridView = false;
  String? _adding;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final current = ref.read(catalogueSelectionProvider);
    _grade = current?.grade;
    _medium = current?.medium;
    _edition = current?.editionId;
    _subject = current?.subjectId;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _choose(Book book, ({int grade, String medium, String edition}) filter) {
    final current = ref
        .read(catalogueBooksProvider(filter))
        .withoutRetainedData
        .asData
        ?.value;
    if (current == null || !current.contains(book) || book.subjectId == null) {
      return;
    }
    AuroraHaptics.trigger(AuroraHapticKind.selection);
    ref
        .read(catalogueSelectionProvider.notifier)
        .choose(
          CatalogueSelection(
            grade: filter.grade,
            medium: filter.medium,
            subjectId: book.subjectId,
            editionId: filter.edition,
            bookId: book.id,
            revisionId: book.revisionId,
          ),
        );
    context.canPop() ? context.pop() : context.go(Routes.learn);
  }

  /// Adds [book] (the device downloads NCTB's PDF and checks its hash) and makes it the
  /// learner's current book.
  Future<void> _add(OfficialBook book, int grade, String medium) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _adding = book.bookId);
    try {
      await ref.read(addToLibraryProvider)(book);
      ref
        ..invalidate(catalogueBooksProvider)
        ..invalidate(officialBooksForProvider);
      final held = await ref.read(findHeldBookProvider)(
        book.bookId,
        shelfGrade(grade),
        medium,
      );
      if (!mounted) return;
      AuroraHaptics.trigger(AuroraHapticKind.success);
      if (held == null || held.book.subjectId == null) return;
      ref
          .read(catalogueSelectionProvider.notifier)
          .choose(
            CatalogueSelection(
              grade: shelfGrade(grade),
              medium: medium,
              subjectId: held.book.subjectId,
              editionId: held.edition,
              bookId: held.book.id,
              revisionId: held.book.revisionId,
            ),
          );
      context.canPop() ? context.pop() : context.go(Routes.learn);
    } on Exception {
      AuroraHaptics.trigger(AuroraHapticKind.light);
      messenger.showSnackBar(SnackBar(content: Text(l10n.officialAddFailed)));
    } finally {
      if (mounted) setState(() => _adding = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    ref.listen(sessionOwnerProvider, (_, _) {
      final selection = ref.read(catalogueSelectionProvider);
      setState(() {
        _grade = selection?.grade;
        _medium = selection?.medium;
        _edition = selection?.editionId;
        _subject = selection?.subjectId;
        _query = '';
        _searchController.clear();
      });
    });

    final grade = _grade;
    final medium = _medium;
    final grades = ref.watch(gradesProvider).withoutRetainedData;
    final editions = ref.watch(editionsProvider).withoutRetainedData;
    final editionItems =
        editions.asData?.value ?? const <({String id, int year})>[];
    final preferredEdition = _edition ?? ref.watch(catalogueEditionProvider);
    final edition = editionItems.any((e) => e.id == preferredEdition)
        ? preferredEdition
        : editionItems.firstOrNull?.id;
    final filter = grade == null || medium == null || edition == null
        ? null
        : (grade: shelfGrade(grade), medium: medium, edition: edition);
    final usesApi = ref.watch(usesApiProvider);

    final offlineEntries =
        ref.watch(offlineEntriesProvider).asData?.value ??
        const <OfflineEntry>[];
    final downloadedRevisions = {
      for (final e in offlineEntries)
        if (e.offline != null) e.revisionId,
    };
    final personalPdfs =
        ref.watch(personalPdfsProvider).asData?.value ?? const <File>[];
    final side = math.max(
      AuroraSpace.md,
      (MediaQuery.sizeOf(context).width - 820) / 2,
    );

    return Scaffold(
      backgroundColor: v3.canvas,
      appBar: AppBar(
        title: Text(l10n.chooseTitle),
        actions: [
          IconButton(
            tooltip: _gridView
                ? (bn ? 'তালিকা দৃশ্য' : 'List view')
                : (bn ? 'গ্রিড দৃশ্য' : 'Grid view'),
            onPressed: () {
              AuroraHaptics.trigger(AuroraHapticKind.selection);
              setState(() => _gridView = !_gridView);
            },
            icon: Icon(
              _gridView ? Icons.view_list_rounded : Icons.grid_view_rounded,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          side,
          AuroraSpace.md,
          side,
          AuroraSpace.xxxl + 64,
        ),
        children: [
          AuroraLearningCard(
            variant: AuroraCardVariant.elevated,
            padding: const EdgeInsets.all(AuroraSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(l10n.chooseClass),
                const SizedBox(height: AuroraSpace.xs),
                AsyncValueView(
                  value: grades,
                  onRetry: () => ref.invalidate(gradesProvider),
                  data: (grades) => grades.isEmpty
                      ? EmptyState(
                          icon: Icons.auto_stories_outlined,
                          title: l10n.libraryNoClasses,
                          body: l10n.chooseBody,
                        )
                      : Wrap(
                          spacing: AuroraSpace.xs,
                          runSpacing: AuroraSpace.xs,
                          children: [
                            for (final g in grades)
                              ChoiceChip(
                                label: Text(
                                  l10n.chooseClassValue(
                                    localDigits(context, g),
                                  ),
                                ),
                                labelStyle: chipLabel(context, g == grade),
                                selected: g == grade,
                                onSelected: (_) {
                                  AuroraHaptics.trigger(
                                    AuroraHapticKind.selection,
                                  );
                                  setState(() {
                                    _grade = g;
                                    _subject = null;
                                  });
                                },
                              ),
                          ],
                        ),
                ),
                if (grades.asData?.value.isNotEmpty ?? false) ...[
                  const SizedBox(height: AuroraSpace.md),
                  SectionHeader(l10n.chooseMedium),
                  const SizedBox(height: AuroraSpace.xs),
                  Wrap(
                    spacing: AuroraSpace.xs,
                    runSpacing: AuroraSpace.xs,
                    children: [
                      for (final (value, label) in [
                        ('bangla', l10n.mediumBangla),
                        ('english', l10n.mediumEnglish),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          labelStyle: chipLabel(context, value == medium),
                          selected: value == medium,
                          onSelected: (_) {
                            AuroraHaptics.trigger(AuroraHapticKind.selection);
                            setState(() {
                              _medium = value;
                              _subject = null;
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: AuroraSpace.md),
                  SectionHeader(l10n.libraryAcademicYear),
                  const SizedBox(height: AuroraSpace.xs),
                  AsyncValueView(
                    value: editions,
                    onRetry: () => ref.invalidate(editionsProvider),
                    data: (items) => items.isEmpty
                        ? Text(l10n.chooseNoSubjects)
                        : Wrap(
                            spacing: AuroraSpace.xs,
                            runSpacing: AuroraSpace.xs,
                            children: [
                              for (final item in items)
                                ChoiceChip(
                                  label: Text(
                                    items
                                                .where(
                                                  (e) => e.year == item.year,
                                                )
                                                .length ==
                                            1
                                        ? localDigits(context, item.year)
                                        : '${localDigits(context, item.year)} · ${item.id}',
                                  ),
                                  labelStyle: chipLabel(
                                    context,
                                    item.id == edition,
                                  ),
                                  selected: item.id == edition,
                                  onSelected: (_) {
                                    AuroraHaptics.trigger(
                                      AuroraHapticKind.selection,
                                    );
                                    setState(() {
                                      _edition = item.id;
                                      _subject = null;
                                    });
                                  },
                                ),
                            ],
                          ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AuroraSpace.md),
          Wrap(
            spacing: AuroraSpace.xs,
            runSpacing: AuroraSpace.xs,
            children: [
              OutlinedButton.icon(
                onPressed: () => context.push(Routes.official),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AuroraRadius.pill),
                  ),
                ),
                icon: const Icon(Icons.menu_book_outlined, size: 18),
                label: Text(l10n.officialLink),
              ),
              const ImportPdfButton(),
            ],
          ),
          if (filter != null) ...[
            const SizedBox(height: AuroraSpace.md),
            AsyncValueView(
              value: ref
                  .watch(catalogueBooksProvider(filter))
                  .withoutRetainedData,
              onRetry: () => ref.invalidate(catalogueBooksProvider(filter)),
              data: (books) =>
                  _availableBooks(context, books, filter, downloadedRevisions),
            ),
          ],
          if (usesApi && grade != null && medium != null) ...[
            const SizedBox(height: AuroraSpace.lg),
            _officialShelf(context, grade, medium),
          ],
          if (personalPdfs.isNotEmpty) ...[
            const SizedBox(height: AuroraSpace.lg),
            _PersonalPdfShelf(files: personalPdfs),
          ],
        ],
      ),
    );
  }

  Widget _availableBooks(
    BuildContext context,
    List<Book> books,
    ({int grade, String medium, String edition}) filter,
    Set<String> downloadedRevisions,
  ) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    final subjects = {
      for (final book in books)
        if (book.subjectId != null) book.subjectId!,
    };
    final selected = subjects.contains(_subject) ? _subject : null;
    final current = ref.watch(catalogueSelectionProvider);
    final normalizedQuery = _query.trim().toLowerCase();
    final visibleBooks = [
      for (final book in books)
        if ((selected == null || book.subjectId == selected) &&
            (normalizedQuery.isEmpty ||
                book.title.toLowerCase().contains(normalizedQuery)))
          book,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (subjects.length > 1) ...[
          SectionHeader(l10n.chooseSubject),
          const SizedBox(height: AuroraSpace.xs),
          AsyncValueView(
            value: ref
                .watch(editionSubjectsProvider(filter))
                .withoutRetainedData,
            onRetry: () => ref.invalidate(editionSubjectsProvider(filter)),
            data: (rows) => Wrap(
              spacing: AuroraSpace.xs,
              runSpacing: AuroraSpace.xs,
              children: [
                ChoiceChip(
                  label: Text(l10n.libraryAllSubjects),
                  labelStyle: chipLabel(context, selected == null),
                  selected: selected == null,
                  onSelected: (_) => setState(() => _subject = null),
                ),
                for (final row in rows)
                  ChoiceChip(
                    label: Text(row.title),
                    labelStyle: chipLabel(context, selected == row.id),
                    selected: selected == row.id,
                    onSelected: (_) => setState(() => _subject = row.id),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AuroraSpace.md),
        ],
        if (books.length > 1) ...[
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: bn ? 'আপনার বই খুঁজুন…' : 'Search books in library…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).deleteButtonTooltip,
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: AuroraSpace.md),
        ],
        Row(
          children: [
            Expanded(child: SectionHeader(l10n.libraryBooks)),
            if (visibleBooks.isNotEmpty)
              AuroraBadge(
                label: localDigits(context, visibleBooks.length),
                tone: v3.learningProgress,
              ),
          ],
        ),
        const SizedBox(height: AuroraSpace.xs),
        if (books.isEmpty)
          AuroraLearningCard(
            variant: AuroraCardVariant.elevated,
            padding: const EdgeInsets.all(AuroraSpace.md),
            child: Text(
              l10n.chooseNoSubjects,
              style: v3.typography.body.copyWith(color: v3.textSecondary),
            ),
          )
        else if (visibleBooks.isEmpty)
          EmptyState(
            icon: Icons.search_off_rounded,
            title: bn ? 'কোনো বই পাওয়া যায়নি' : 'No matching books',
            body: bn
                ? 'অন্য নাম লিখে চেষ্টা করুন বা অনুসন্ধান মুছুন।'
                : 'Try another title or clear your search query.',
          )
        else if (_gridView)
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 600 ? 3 : 2;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: visibleBooks.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: AuroraSpace.sm,
                  mainAxisSpacing: AuroraSpace.sm,
                  childAspectRatio: 0.78,
                ),
                itemBuilder: (context, index) {
                  final book = visibleBooks[index];
                  final isCurrent = book.revisionId == current?.revisionId;
                  final isDownloaded =
                      book.revisionId != null &&
                      downloadedRevisions.contains(book.revisionId);
                  return AuroraInteractiveCard(
                    onTap: () => _choose(book, filter),
                    selected: isCurrent,
                    child: AuroraLearningCard(
                      variant: isCurrent
                          ? AuroraCardVariant.tinted
                          : AuroraCardVariant.elevated,
                      tone: isCurrent ? v3.learningProgress : null,
                      padding: const EdgeInsets.all(AuroraSpace.sm),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AuroraBookJacket(
                            subjectKey: book.subjectId ?? book.id,
                            height: 86,
                          ),
                          const SizedBox(height: AuroraSpace.xs),
                          Expanded(
                            child: Text(
                              book.title,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: v3.typography.title.copyWith(
                                color: v3.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: AuroraSpace.xxs),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              if (isCurrent)
                                AuroraBadge(
                                  label: bn ? 'চালু' : 'Active',
                                  tone: v3.learningProgress,
                                ),
                              if (isDownloaded)
                                AuroraBadge(
                                  label: bn ? 'অফলাইন' : 'Offline',
                                  tone: v3.verifiedEvidence,
                                  icon: Icons.offline_pin_outlined,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          )
        else
          for (final book in visibleBooks)
            Padding(
              padding: const EdgeInsets.only(bottom: AuroraSpace.xs),
              child: AuroraLearningCard(
                variant: book.revisionId == current?.revisionId
                    ? AuroraCardVariant.tinted
                    : AuroraCardVariant.elevated,
                tone: book.revisionId == current?.revisionId
                    ? v3.learningProgress
                    : null,
                padding: EdgeInsets.zero,
                child: Material(
                  type: MaterialType.transparency,
                  borderRadius: BorderRadius.circular(AuroraRadius.lg),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    minTileHeight: 68,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AuroraSpace.sm,
                      vertical: AuroraSpace.xxs,
                    ),
                    selected: book.revisionId == current?.revisionId,
                    leading: AuroraBookJacket(
                      subjectKey: book.subjectId ?? book.id,
                      compact: true,
                      height: 54,
                      width: 42,
                    ),
                    title: Text(
                      book.title,
                      style: v3.typography.title.copyWith(
                        color: v3.textPrimary,
                      ),
                    ),
                    subtitle: _bookSubtitle(
                      context,
                      book,
                      books,
                      downloadedRevisions,
                    ),
                    trailing: Icon(
                      book.revisionId == current?.revisionId
                          ? Icons.check_circle_rounded
                          : Icons.chevron_right_rounded,
                      color: book.revisionId == current?.revisionId
                          ? v3.learningProgress.foreground
                          : v3.textTertiary,
                    ),
                    onTap: () => _choose(book, filter),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  /// NCTB books of this class and version the learner does not hold yet.
  Widget _officialShelf(BuildContext context, int grade, String medium) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final key = (grade: grade, medium: medium);
    return AsyncValueView(
      value: ref.watch(officialBooksForProvider(key)).withoutRetainedData,
      onRetry: () => ref.invalidate(officialBooksForProvider(key)),
      data: (all) {
        final rows = [
          for (final b in all)
            if (b.availability != BookAvailability.available) b,
        ];
        if (rows.isEmpty) return const SizedBox.shrink();
        return Column(
          key: const ValueKey('choose-official-shelf'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(l10n.chooseAddFromNctb),
            if (grade >= 9)
              Padding(
                padding: const EdgeInsets.only(top: AuroraSpace.xxs),
                child: Text(
                  l10n.chooseCombinedClasses,
                  style: v3.typography.caption.copyWith(
                    color: v3.textSecondary,
                  ),
                ),
              ),
            const SizedBox(height: AuroraSpace.xs),
            for (final b in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: AuroraSpace.xs),
                child: AuroraLearningCard(
                  variant: AuroraCardVariant.elevated,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AuroraSpace.sm,
                    vertical: AuroraSpace.xs,
                  ),
                  child: Row(
                    children: [
                      AuroraBookJacket(
                        subjectKey: b.subjectFamily ?? b.title,
                        compact: true,
                        height: 54,
                        width: 42,
                      ),
                      const SizedBox(width: AuroraSpace.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b.title,
                              style: v3.typography.title.copyWith(
                                color: v3.textPrimary,
                              ),
                            ),
                            const SizedBox(height: AuroraSpace.xxs),
                            if (_adding == b.bookId)
                              Text(
                                l10n.chooseAdding,
                                style: v3.typography.caption.copyWith(
                                  color: v3.textSecondary,
                                ),
                              )
                            else
                              AuroraAvailabilityPill(
                                status:
                                    b.availability ==
                                        BookAvailability.addToLibrary
                                    ? AuroraBookAccessStatus.readyToAdd
                                    : AuroraBookAccessStatus.officialExternal,
                                label:
                                    b.availability ==
                                        BookAvailability.addToLibrary
                                    ? l10n.officialReady
                                    : l10n.officialLinkOnly,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AuroraSpace.xs),
                      if (b.availability == BookAvailability.officialLink)
                        IconButton(
                          tooltip: l10n.officialOpen,
                          style: IconButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          icon: const Icon(Icons.open_in_new_rounded),
                          onPressed: () => launchUrl(
                            b.page,
                            mode: LaunchMode.externalApplication,
                          ),
                        )
                      else if (_adding == b.bookId)
                        SizedBox.square(
                          dimension: 48,
                          child: Center(
                            child: SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                value: auroraLoadingValue(context),
                              ),
                            ),
                          ),
                        )
                      else
                        FilledButton.tonal(
                          key: ValueKey('choose-add-${b.bookId}'),
                          // One download at a time.
                          onPressed: _adding == null
                              ? () => _add(b, grade, medium)
                              : null,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(
                              AuroraV3Theme.minTouchTarget,
                              48,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AuroraRadius.pill,
                              ),
                            ),
                          ),
                          child: Text(l10n.officialAdd),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget? _bookSubtitle(
    BuildContext context,
    Book book,
    List<Book> allBooks,
    Set<String> downloadedRevisions,
  ) {
    final v3 = AuroraV3Theme.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    final duplicateTitle =
        allBooks.where((b) => b.title == book.title).length > 1;
    final isDownloaded =
        book.revisionId != null &&
        downloadedRevisions.contains(book.revisionId);
    if (!duplicateTitle && !isDownloaded) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: AuroraSpace.xs,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (duplicateTitle && book.revisionId != null)
            Text(
              book.revisionId!,
              style: v3.typography.caption.copyWith(color: v3.textSecondary),
            ),
          if (isDownloaded)
            AuroraBadge(
              label: bn ? 'অফলাইনে সংরক্ষিত' : 'Available offline',
              tone: v3.verifiedEvidence,
              icon: Icons.offline_pin_outlined,
            ),
        ],
      ),
    );
  }
}

class _PersonalPdfShelf extends StatelessWidget {
  const _PersonalPdfShelf({required this.files});

  final List<File> files;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SectionHeader(
                bn ? 'ব্যক্তিগত পিডিএফ সংগ্রহ' : 'Personal PDF collection',
              ),
            ),
            AuroraAvailabilityPill(
              status: AuroraBookAccessStatus.localOnly,
              label: l10n.importDeviceOnly,
            ),
          ],
        ),
        const SizedBox(height: AuroraSpace.xs),
        for (final file in files)
          Padding(
            padding: const EdgeInsets.only(bottom: AuroraSpace.xs),
            child: AuroraLearningCard(
              variant: AuroraCardVariant.elevated,
              padding: EdgeInsets.zero,
              child: Material(
                type: MaterialType.transparency,
                borderRadius: BorderRadius.circular(AuroraRadius.lg),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  minTileHeight: 60,
                  leading: Container(
                    width: 40,
                    height: 48,
                    decoration: BoxDecoration(
                      color: v3.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AuroraRadius.sm),
                      border: Border.all(color: v3.borderSubtle),
                    ),
                    child: Icon(
                      Icons.picture_as_pdf_outlined,
                      color: v3.actionText,
                    ),
                  ),
                  title: Text(
                    _friendlyName(file, bn),
                    style: v3.typography.title.copyWith(color: v3.textPrimary),
                  ),
                  subtitle: Text(
                    l10n.importDeviceOnly,
                    style: v3.typography.caption.copyWith(
                      color: v3.textSecondary,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LocalPdfReader(
                        file: file,
                        title: _friendlyName(file, bn),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  static String _friendlyName(File file, bool bn) {
    final raw = file.uri.pathSegments.last.replaceAll('.pdf', '');
    final short = raw.length > 10 ? raw.substring(0, 10) : raw;
    return bn ? 'ব্যক্তিগত পিডিএফ · $short' : 'Personal PDF · $short';
  }
}
