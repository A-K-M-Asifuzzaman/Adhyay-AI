import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/theme.dart';
import '../../../core/content/official_books.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/states.dart';

/// The official NCTB textbooks for the learner's class, opened on nctb.gov.bd. Each says
/// whether the AI Teacher can use it here; a book without a documented permission is a link
/// only, and is never presented as working.
class OfficialBooksScreen extends ConsumerWidget {
  const OfficialBooksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.officialTitle)),
      body: ListView(
        padding: const EdgeInsets.all(Space.gutter),
        children: [
          Text(l10n.officialBasis, style: text.bodyMedium),
          const SizedBox(height: Space.md),
          AsyncValueView(
            value: ref.watch(officialBooksProvider),
            onRetry: () => ref.invalidate(officialBooksProvider),
            data: (books) => books.isEmpty
                ? EmptyState(
                    icon: Icons.menu_book_outlined,
                    title: l10n.officialEmptyTitle,
                    body: l10n.officialEmptyBody,
                  )
                : Column(
                    children: [
                      for (final b in books)
                        Card(
                          child: ListTile(
                            title: Text(b.title),
                            subtitle: Text(
                              '${b.inAiTeacher ? l10n.officialInTeacher : l10n.officialLinkOnly}'
                              ' · ${l10n.officialOpen}',
                            ),
                            trailing: const Icon(Icons.open_in_new),
                            onTap: () => launchUrl(
                              b.page,
                              mode: LaunchMode.externalApplication,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
