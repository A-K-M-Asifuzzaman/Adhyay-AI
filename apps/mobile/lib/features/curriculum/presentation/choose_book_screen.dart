import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../design/aurora/aurora_backdrop.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../core/navigation/routes.dart';

/// Select a specific available revision from the learner-visible catalogue.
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

  @override
  void initState() {
    super.initState();
    final current = ref.read(catalogueSelectionProvider);
    _grade = current?.grade;
    _medium = current?.medium;
    _edition = current?.editionId;
    _subject = current?.subjectId;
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    ref.listen(sessionOwnerProvider, (_, _) {
      final selection = ref.read(catalogueSelectionProvider);
      setState(() {
        _grade = selection?.grade;
        _medium = selection?.medium;
        _edition = selection?.editionId;
        _subject = selection?.subjectId;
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
        : (grade: grade, medium: medium, edition: edition);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.chooseTitle)),
      body: AuroraBackdrop(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Space.gutter,
                Space.md,
                Space.gutter,
                Space.xxl,
              ),
              children: [
                SectionHeader(l10n.chooseClass),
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
                          spacing: Space.sm,
                          runSpacing: Space.sm,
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
                                onSelected: (_) => setState(() {
                                  _grade = g;
                                  _subject = null;
                                }),
                              ),
                          ],
                        ),
                ),
                if (grades.asData?.value.isNotEmpty ?? false) ...[
                  SectionHeader(l10n.chooseMedium),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final (value, label) in [
                        ('bangla', l10n.mediumBangla),
                        ('english', l10n.mediumEnglish),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          labelStyle: chipLabel(context, value == medium),
                          selected: value == medium,
                          onSelected: (_) => setState(() {
                            _medium = value;
                            _subject = null;
                          }),
                        ),
                    ],
                  ),
                  SectionHeader(l10n.libraryAcademicYear),
                  AsyncValueView(
                    value: editions,
                    onRetry: () => ref.invalidate(editionsProvider),
                    data: (items) => items.isEmpty
                        ? Text(l10n.chooseNoSubjects)
                        : Wrap(
                            spacing: Space.sm,
                            runSpacing: Space.sm,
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
                                  onSelected: (_) => setState(() {
                                    _edition = item.id;
                                    _subject = null;
                                  }),
                                ),
                            ],
                          ),
                  ),
                  if (filter != null)
                    AsyncValueView(
                      value: ref
                          .watch(catalogueBooksProvider(filter))
                          .withoutRetainedData,
                      onRetry: () =>
                          ref.invalidate(catalogueBooksProvider(filter)),
                      data: (books) => _availableBooks(context, books, filter),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _availableBooks(
    BuildContext context,
    List<Book> books,
    ({int grade, String medium, String edition}) filter,
  ) {
    final l10n = AppLocalizations.of(context);
    final subjects = {
      for (final book in books)
        if (book.subjectId != null) book.subjectId!,
    };
    final selected = subjects.contains(_subject) ? _subject : null;
    final current = ref.watch(catalogueSelectionProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (subjects.length > 1) ...[
          SectionHeader(l10n.chooseSubject),
          AsyncValueView(
            value: ref
                .watch(editionSubjectsProvider(filter))
                .withoutRetainedData,
            onRetry: () => ref.invalidate(editionSubjectsProvider(filter)),
            data: (rows) => Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                ChoiceChip(
                  label: Text(l10n.libraryAllSubjects),
                  selected: selected == null,
                  onSelected: (_) => setState(() => _subject = null),
                ),
                for (final row in rows)
                  ChoiceChip(
                    label: Text(row.title),
                    selected: selected == row.id,
                    onSelected: (_) => setState(() => _subject = row.id),
                  ),
              ],
            ),
          ),
        ],
        SectionHeader(l10n.libraryBooks),
        if (books.isEmpty) Text(l10n.chooseNoSubjects),
        for (final book in books.where(
          (b) => selected == null || b.subjectId == selected,
        ))
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: AdhyayCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                minTileHeight: 56,
                selected: book.revisionId == current?.revisionId,
                leading: const Icon(Icons.auto_stories_outlined),
                title: Text(book.title),
                subtitle: books.where((b) => b.title == book.title).length > 1
                    ? Text(book.revisionId!)
                    : null,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _choose(book, filter),
              ),
            ),
          ),
      ],
    );
  }
}
