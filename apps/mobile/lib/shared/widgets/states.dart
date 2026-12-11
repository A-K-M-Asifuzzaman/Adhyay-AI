import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/palette.dart';
import '../../app/theme/theme.dart';
import '../../core/api/api_client.dart';
import '../../design/aurora/aurora_motion.dart';
import '../../l10n/generated/app_localizations.dart';
import 'adhyay_button.dart';

/// Localized copy for an error. Server message text is never shown to learners.
String describeError(AppLocalizations l10n, Object error) {
  if (error is! ApiException) return l10n.errorGeneric;
  return switch (error.code) {
    ApiErrorCode.network => l10n.errorNetwork,
    ApiErrorCode.timeout => l10n.errorTimeout,
    ApiErrorCode.unauthenticated => l10n.errorSignIn,
    ApiErrorCode.forbidden => l10n.errorForbidden,
    ApiErrorCode.integrity => l10n.errorIntegrity,
    ApiErrorCode.notConfigured => l10n.errorNotConfigured,
    ApiErrorCode.noSpace => l10n.errorNoSpace,
    ApiErrorCode.rightsRestricted => l10n.offlineRightsRestricted,
    ApiErrorCode.dependencyUnavailable ||
    ApiErrorCode.capabilityDisabled ||
    ApiErrorCode.quotaExceeded => l10n.errorUnavailable,
    _ => l10n.errorGeneric,
  };
}

class _StateIcon extends StatelessWidget {
  const _StateIcon(this.icon, {this.color, this.background});

  final IconData icon;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: background ?? p.hero,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.border),
          boxShadow: surfaceShadow(context),
        ),
        child: Icon(icon, size: 30, color: color ?? p.accent),
      ),
    );
  }
}

/// Explains why a space is empty and what fills it. Never filled with sample content.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StateIcon(icon),
          const SizedBox(height: Space.lg),
          Semantics(header: true, child: Text(title, style: text.titleLarge)),
          const SizedBox(height: Space.sm),
          Text(
            body,
            style: text.bodyLarge!.copyWith(
              color: context.palette.textSecondary,
            ),
          ),
          if (action != null) ...[const SizedBox(height: Space.xl), action!],
        ],
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.message,
    this.onRetry,
    this.compact = false,
  });

  final String message;
  final VoidCallback? onRetry;

  /// Inline variant for rows inside cards.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final retry = onRetry == null
        ? null
        : AdhyayButton(
            label: l10n.retry,
            onPressed: onRetry,
            icon: Icons.refresh,
            variant: compact
                ? AdhyayButtonVariant.quiet
                : AdhyayButtonVariant.secondary,
          );
    if (compact) {
      return Semantics(
        liveRegion: true,
        child: Row(
          children: [
            Icon(Icons.error_outline, color: p.danger, size: 20),
            const SizedBox(width: Space.sm),
            Expanded(child: Text(message, style: text.bodyMedium)),
            ?retry,
          ],
        ),
      );
    }
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StateIcon(
              Icons.cloud_off_outlined,
              color: p.danger,
              background: p.surfaceMuted,
            ),
            const SizedBox(height: Space.lg),
            Semantics(
              header: true,
              child: Text(l10n.errorTitle, style: text.titleLarge),
            ),
            const SizedBox(height: Space.sm),
            Text(
              message,
              style: text.bodyLarge!.copyWith(color: p.textSecondary),
            ),
            if (retry != null) ...[const SizedBox(height: Space.xl), retry],
          ],
        ),
      ),
    );
  }
}

class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.label, this.compact = false});

  final String? label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = label ?? AppLocalizations.of(context).loading;
    final spinner = SizedBox.square(
      dimension: compact ? 18 : 28,
      child: ExcludeSemantics(
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          value: auroraLoadingValue(context),
        ),
      ),
    );
    return Semantics(
      label: text,
      liveRegion: true,
      child: compact
          ? Row(
              children: [
                spinner,
                const SizedBox(width: Space.md),
                Expanded(child: ExcludeSemantics(child: Text(text))),
              ],
            )
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.xxl),
              child: Center(child: spinner),
            ),
    );
  }
}

/// Renders a Riverpod [AsyncValue] with consistent loading and error states.
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({
    super.key,
    required this.value,
    required this.data,
    this.onRetry,
    this.compact = false,
    this.loadingLabel,
    this.error,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;
  final bool compact;
  final String? loadingLabel;

  /// A specific view for some errors; returning null keeps the generic error and retry.
  final Widget? Function(BuildContext context, Object error)? error;

  @override
  Widget build(BuildContext context) {
    return switch (value) {
      AsyncData(:final value) => data(value),
      AsyncError(error: final e) =>
        error?.call(context, e) ??
            ErrorState(
              message: describeError(AppLocalizations.of(context), e),
              onRetry: onRetry,
              compact: compact,
            ),
      _ => LoadingState(label: loadingLabel, compact: compact),
    };
  }
}
