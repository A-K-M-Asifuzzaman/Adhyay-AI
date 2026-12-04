import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/models.dart';
import '../../../core/navigation/routes.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/states.dart';

class BookSearchButton extends StatelessWidget {
  const BookSearchButton({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TextButton.icon(
      icon: const Icon(Icons.search),
      label: Text(l10n.librarySearch),
      onPressed: () async {
        final hit = await showDialog<PageSearchHit>(
          context: context,
          builder: (_) => _BookSearch(book: book),
        );
        if (!context.mounted || hit == null) return;
        context.go(Routes.section(hit.chapter, hit.section));
      },
    );
  }
}

class _BookSearch extends ConsumerStatefulWidget {
  const _BookSearch({required this.book});
  final Book book;

  @override
  ConsumerState<_BookSearch> createState() => _BookSearchState();
}

class _BookSearchState extends ConsumerState<_BookSearch> {
  String _text = '';
  String? _query;
  final _cursors = <String?>[null];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final query = _query;
    final key = query == null
        ? null
        : (book: widget.book, query: query, cursor: _cursors.last);
    return AlertDialog(
      title: Text(l10n.librarySearch),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              maxLength: 120,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(labelText: l10n.librarySearchWords),
              onChanged: (text) => setState(() {
                _text = text.trim();
                _query = null;
                _cursors.removeRange(1, _cursors.length);
              }),
              onSubmitted: (_) => _search(),
            ),
            FilledButton(
              onPressed: _text.runes.length < 2 ? null : _search,
              child: Text(l10n.librarySearch),
            ),
            if (key != null) ...[
              const SizedBox(height: Space.md),
              AsyncValueView(
                value: ref.watch(pageSearchProvider(key)).withoutRetainedData,
                onRetry: () => ref.invalidate(pageSearchProvider(key)),
                data: (result) => result.items.isEmpty && _cursors.length == 1
                    ? Text(l10n.libraryNoSearchResults)
                    : Column(
                        children: [
                          for (final hit in result.items)
                            ListTile(
                              title: Text(
                                l10n.readerOriginalPage(
                                  localDigits(context, hit.pageLabel),
                                ),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).pop(hit),
                            ),
                          Wrap(
                            children: [
                              if (_cursors.length > 1)
                                TextButton(
                                  onPressed: () =>
                                      setState(_cursors.removeLast),
                                  child: Text(l10n.libraryPreviousMatches),
                                ),
                              if (result.next case final next?)
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _cursors.add(next)),
                                  child: Text(l10n.libraryMoreMatches),
                                ),
                            ],
                          ),
                        ],
                      ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }

  void _search() {
    if (_text.runes.length >= 2) setState(() => _query = _text);
  }
}
