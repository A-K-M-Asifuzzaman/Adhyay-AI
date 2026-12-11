import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../core/navigation/routes.dart';
import '../../l10n/generated/app_localizations.dart';
import 'states.dart';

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
