import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/theme.dart';
import '../../../core/content/official_books.dart';
import '../../../core/navigation/routes.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/states.dart';
import 'personal_pdf.dart';

/// The official NCTB textbooks for the learner's class, each with what can be done now:
/// open it in Adhyay, add it to the library (downloaded from NCTB on this device), or open it
/// on nctb.gov.bd. The server decides; nothing is shown as working when it is not.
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
          const SizedBox(height: Space.sm),
          const Align(alignment: Alignment.centerLeft, child: ImportPdfButton()),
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
                    children: [for (final b in books) _BookTile(book: b)],
                  ),
          ),
        ],
      ),
    );
  }
}

class _BookTile extends ConsumerStatefulWidget {
  const _BookTile({required this.book});

  final OfficialBook book;

  @override
  ConsumerState<_BookTile> createState() => _BookTileState();
}

class _BookTileState extends ConsumerState<_BookTile> {
  bool _adding = false;

  Future<void> _add() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _adding = true);
    try {
      await ref.read(addToLibraryProvider)(widget.book);
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(l10n.officialAddFailed)));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final b = widget.book;
    final (status, action) = switch (b.availability) {
      BookAvailability.available => (
        l10n.officialInTeacher,
        TextButton(
          onPressed: () => context.go(Routes.choose),
          child: Text(l10n.officialOpenInApp),
        ),
      ),
      BookAvailability.addToLibrary => (
        l10n.officialReady,
        _adding
            ? const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : FilledButton.tonal(onPressed: _add, child: Text(l10n.officialAdd)),
      ),
      BookAvailability.officialLink => (
        l10n.officialLinkOnly,
        IconButton(
          tooltip: l10n.officialOpen,
          icon: const Icon(Icons.open_in_new),
          onPressed: () =>
              launchUrl(b.page, mode: LaunchMode.externalApplication),
        ),
      ),
    };
    return Card(
      child: ListTile(
        title: Text(b.title),
        subtitle: Text(status),
        trailing: action,
      ),
    );
  }
}
