import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/states.dart';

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
    final grade = _grade;
    final medium = _medium;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.chooseTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.gutter,
          Space.md,
          Space.gutter,
          Space.xxl,
        ),
        children: [
          Text(l10n.chooseBody, style: text.bodyLarge),
          SectionHeader(l10n.chooseClass),
          AsyncValueView(
            value: ref.watch(gradesProvider),
            onRetry: () => ref.invalidate(gradesProvider),
            data: (grades) => Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                for (final g in grades)
                  ChoiceChip(
                    label: Text(l10n.chooseClassValue(localDigits(context, g))),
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
                  selected: value == medium,
                  onSelected: (_) => setState(() => _medium = value),
                ),
            ],
          ),
          if (grade != null && medium != null) ...[
            SectionHeader(l10n.chooseSubject),
            AsyncValueView(
              value: ref.watch(
                subjectsProvider((grade: grade, medium: medium)),
              ),
              onRetry: () => ref.invalidate(subjectsProvider),
              data: (subjects) => subjects.isEmpty
                  ? Text(l10n.chooseNoSubjects, style: text.bodyMedium)
                  : Column(
                      children: [
                        for (final s in subjects)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.auto_stories_outlined),
                            title: Text(s.title),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _choose(s.id),
                          ),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The catalogue's own empty states: nothing chosen yet, or no book for the choice. Null
/// for any other error, which keeps the generic message and retry.
Widget? catalogueProblem(BuildContext context, Object error) {
  if (error is! ApiException) return null;
  final l10n = AppLocalizations.of(context);
  final (title, body, action) = switch (error.code) {
    ApiErrorCode.noSelection => (
      l10n.choosePromptTitle,
      l10n.choosePromptBody,
      l10n.chooseAction,
    ),
    ApiErrorCode.notFound => (
      l10n.bookUnavailableTitle,
      l10n.bookUnavailableBody,
      l10n.chooseChange,
    ),
    _ => (null, null, null),
  };
  if (title == null) return null;
  return EmptyState(
    icon: Icons.travel_explore,
    title: title,
    body: body!,
    action: FilledButton(
      onPressed: () => context.push(Routes.choose),
      child: Text(action!),
    ),
  );
}
