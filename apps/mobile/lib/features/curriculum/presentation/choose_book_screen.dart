import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../design/aurora/aurora_backdrop.dart';
import '../../../design/aurora/aurora_glass.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../core/navigation/routes.dart';

/// Class, medium and subject, each offered only as the catalogue lists them.
class ChooseBookScreen extends ConsumerStatefulWidget {
  const ChooseBookScreen({super.key});

  @override
  ConsumerState<ChooseBookScreen> createState() => _ChooseBookScreenState();
}

class _ChooseBookScreenState extends ConsumerState<ChooseBookScreen> {
  int? _grade;
  String? _medium;

  @override
  void initState() {
    super.initState();
    final current = ref.read(catalogueSelectionProvider);
    _grade = current?.grade;
    _medium = current?.medium;
  }

  void _choose(String subjectId) {
    final current = ref
        .read(subjectsProvider((grade: _grade!, medium: _medium!)))
        .withoutRetainedData
        .asData
        ?.value;
    if (current == null || !current.any((subject) => subject.id == subjectId)) {
      return;
    }
    ref
        .read(catalogueSelectionProvider.notifier)
        .choose(
          CatalogueSelection(
            grade: _grade!,
            medium: _medium!,
            subjectId: subjectId,
          ),
        );
    context.canPop() ? context.pop() : context.go(Routes.learn);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    ref.listen(sessionOwnerProvider, (_, _) {
      final selection = ref.read(catalogueSelectionProvider);
      setState(() {
        _grade = selection?.grade;
        _medium = selection?.medium;
      });
    });
    final grade = _grade;
    final medium = _medium;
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
                AuroraGlassPanel(
                  frosted: false,
                  level: AuroraSurface.primary,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.libraryCollection, style: text.labelMedium),
                      const SizedBox(height: Space.sm),
                      Text(l10n.chooseBody, style: text.bodyLarge),
                    ],
                  ),
                ),
                SectionHeader(l10n.chooseClass),
                AsyncValueView(
                  value: ref.watch(gradesProvider).withoutRetainedData,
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
                                onSelected: (_) => setState(() => _grade = g),
                              ),
                          ],
                        ),
                ),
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
                        onSelected: (_) => setState(() => _medium = value),
                      ),
                  ],
                ),
                if (grade != null && medium != null) ...[
                  SectionHeader(l10n.chooseSubject),
                  AsyncValueView(
                    value: ref
                        .watch(subjectsProvider((grade: grade, medium: medium)))
                        .withoutRetainedData,
                    onRetry: () => ref.invalidate(subjectsProvider),
                    data: (subjects) => subjects.isEmpty
                        ? Text(l10n.chooseNoSubjects, style: text.bodyMedium)
                        : Column(
                            children: [
                              for (final s in subjects)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: Space.sm,
                                  ),
                                  child: AdhyayCard(
                                    padding: EdgeInsets.zero,
                                    child: ListTile(
                                      minTileHeight: 56,
                                      selected:
                                          ref
                                              .watch(catalogueSelectionProvider)
                                              ?.subjectId ==
                                          s.id,
                                      leading: const Icon(
                                        Icons.auto_stories_outlined,
                                      ),
                                      title: Text(s.title),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => _choose(s.id),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
