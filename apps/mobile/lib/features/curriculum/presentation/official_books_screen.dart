import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/theme.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/official_books.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/network_status.dart';
import '../../../core/network/offline_banner.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/states.dart';
import 'personal_pdf.dart';

enum _AvailabilityFilter { all, library, addable, external }

/// Official NCTB 2026 textbook discovery catalogue (Classes 6–10).
/// Every entry reflects its real server-determined availability: open in Adhyay,
/// download & add to library from NCTB with SHA-256 check, or open on nctb.gov.bd.
class OfficialBooksScreen extends ConsumerStatefulWidget {
  const OfficialBooksScreen({super.key});

  @override
  ConsumerState<OfficialBooksScreen> createState() =>
      _OfficialBooksScreenState();
}

class _OfficialBooksScreenState extends ConsumerState<OfficialBooksScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  _AvailabilityFilter _availability = _AvailabilityFilter.all;
  String? _subject;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    CatalogueSelection? selection;
    try {
      selection = ref.watch(catalogueSelectionProvider);
    } on Object {
      selection = null;
    }
    final online = ref.watch(networkStatusProvider);
    final side = math.max(
      AuroraSpace.md,
      (MediaQuery.sizeOf(context).width - 820) / 2,
    );

    return Scaffold(
      backgroundColor: v3.canvas,
      appBar: AppBar(title: Text(l10n.officialTitle)),
      body: AsyncValueView(
        value: ref.watch(officialBooksProvider),
        onRetry: () => ref.invalidate(officialBooksProvider),
        data: (books) {
          final savedAt = books is SavedOfficialBooks ? books.savedAt : null;
          // Adding downloads from NCTB and asks the server: never from a saved listing.
          final canAdd = online && savedAt == null;
          final subjects = <String>{
            for (final b in books)
              if (b.subjectFamily != null && b.subjectFamily!.isNotEmpty)
                b.subjectFamily!,
          }.toList()..sort();
          final activeSubject = subjects.contains(_subject) ? _subject : null;
          final normalizedQuery = _query.trim().toLowerCase();

          final filtered = [
            for (final b in books)
              if ((normalizedQuery.isEmpty ||
                      b.title.toLowerCase().contains(normalizedQuery) ||
                      (b.subjectFamily?.toLowerCase().contains(
                            normalizedQuery,
                          ) ??
                          false)) &&
                  (activeSubject == null || b.subjectFamily == activeSubject) &&
                  switch (_availability) {
                    _AvailabilityFilter.all => true,
                    _AvailabilityFilter.library =>
                      b.availability == BookAvailability.available,
                    _AvailabilityFilter.addable =>
                      b.availability == BookAvailability.addToLibrary,
                    _AvailabilityFilter.external =>
                      b.availability == BookAvailability.officialLink,
                  })
                b,
          ];

          final countInLibrary = books
              .where((b) => b.availability == BookAvailability.available)
              .length;
          final countAddable = books
              .where((b) => b.availability == BookAvailability.addToLibrary)
              .length;

          return ListView(
            padding: EdgeInsets.fromLTRB(
              side,
              AuroraSpace.md,
              side,
              AuroraSpace.xxxl + 64,
            ),
            children: [
              const OfflineBanner(),
              AuroraLearningCard(
                variant: AuroraCardVariant.elevated,
                padding: EdgeInsets.zero,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: v3.verifiedEvidence.accent.withValues(
                          alpha: 0.75,
                        ),
                        width: 3,
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.all(AuroraSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AuroraSpace.xs,
                        runSpacing: AuroraSpace.xxs,
                        children: [
                          if (selection != null)
                            AuroraBadge(
                              label: l10n.chooseClassValue(
                                localDigits(context, selection.grade),
                              ),
                              tone: v3.learningProgress,
                              icon: Icons.school_outlined,
                            ),
                          if (selection != null)
                            AuroraBadge(
                              label: selection.medium == 'bangla'
                                  ? l10n.mediumBangla
                                  : l10n.mediumEnglish,
                              tone: v3.simulation,
                            ),
                          AuroraBadge(
                            label: localDigits(context, 2026),
                            tone: v3.verifiedEvidence,
                          ),
                          if (countInLibrary > 0)
                            AuroraBadge(
                              label: bn
                                  ? '${localDigits(context, countInLibrary)}টি যুক্ত'
                                  : '$countInLibrary added',
                              tone: v3.verifiedEvidence,
                            ),
                          if (countAddable > 0)
                            AuroraBadge(
                              label: bn
                                  ? '${localDigits(context, countAddable)}টি প্রস্তুত'
                                  : '$countAddable ready',
                              tone: v3.aiContent,
                            ),
                        ],
                      ),
                      if (savedAt != null) ...[
                        const SizedBox(height: AuroraSpace.sm),
                        AuroraBadge(
                          label: l10n.officialSavedList(
                            _when(context, savedAt),
                          ),
                          icon: Icons.history_rounded,
                          tone: v3.warning,
                        ),
                      ],
                      const SizedBox(height: AuroraSpace.sm),
                      Text(
                        l10n.officialBasis,
                        style: v3.typography.body.copyWith(
                          color: v3.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AuroraSpace.sm),
                      const ImportPdfButton(),
                    ],
                  ),
                ),
              ),
              if (books.length > 3) ...[
                const SizedBox(height: AuroraSpace.md),
                TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: bn
                        ? 'বই বা বিষয় খুঁজুন…'
                        : 'Search textbooks or subjects…',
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
                const SizedBox(height: AuroraSpace.sm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (value, label) in [
                        (
                          _AvailabilityFilter.all,
                          bn
                              ? 'সব (${localDigits(context, books.length)})'
                              : 'All (${books.length})',
                        ),
                        (
                          _AvailabilityFilter.library,
                          bn ? 'লাইব্রেরিতে' : 'Library',
                        ),
                        (
                          _AvailabilityFilter.addable,
                          bn ? 'যোগযোগ্য' : 'Addable',
                        ),
                        (
                          _AvailabilityFilter.external,
                          bn ? 'এনসিটিবি লিংক' : 'NCTB link',
                        ),
                      ]) ...[
                        Padding(
                          padding: const EdgeInsets.only(right: AuroraSpace.xs),
                          child: ChoiceChip(
                            label: Text(label),
                            labelStyle: chipLabel(
                              context,
                              _availability == value,
                            ),
                            selected: _availability == value,
                            onSelected: (_) {
                              AuroraHaptics.trigger(AuroraHapticKind.selection);
                              setState(() => _availability = value);
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (subjects.length > 1) ...[
                  const SizedBox(height: AuroraSpace.xs),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: AuroraSpace.xs),
                          child: FilterChip(
                            label: Text(l10n.libraryAllSubjects),
                            labelStyle: chipLabel(
                              context,
                              activeSubject == null,
                            ),
                            selected: activeSubject == null,
                            onSelected: (_) => setState(() => _subject = null),
                          ),
                        ),
                        for (final family in subjects)
                          Padding(
                            padding: const EdgeInsets.only(
                              right: AuroraSpace.xs,
                            ),
                            child: FilterChip(
                              label: Text(_formatSubject(family)),
                              labelStyle: chipLabel(
                                context,
                                activeSubject == family,
                              ),
                              selected: activeSubject == family,
                              onSelected: (_) => setState(
                                () => _subject = activeSubject == family
                                    ? null
                                    : family,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
              const SizedBox(height: AuroraSpace.md),
              if (books.isEmpty)
                EmptyState(
                  icon: Icons.menu_book_outlined,
                  title: l10n.officialEmptyTitle,
                  body: l10n.officialEmptyBody,
                )
              else if (filtered.isEmpty)
                EmptyState(
                  icon: Icons.search_off_rounded,
                  title: bn ? 'কোনো বই পাওয়া যায়নি' : 'No matching textbooks',
                  body: bn
                      ? 'অনুসন্ধান বা ফিল্টার পরিবর্তন করে আবার চেষ্টা করুন।'
                      : 'Try clearing your search or switching availability filters.',
                  action: OutlinedButton(
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _query = '';
                        _availability = _AvailabilityFilter.all;
                        _subject = null;
                      });
                    },
                    child: Text(bn ? 'ফিল্টার মুছুন' : 'Reset filters'),
                  ),
                )
              else
                for (final b in filtered)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AuroraSpace.sm),
                    child: _BookCard(book: b, canAdd: canAdd),
                  ),
            ],
          );
        },
      ),
    );
  }

  static String _when(BuildContext context, DateTime at) {
    final m = MaterialLocalizations.of(context);
    final local = at.toLocal();
    return '${m.formatMediumDate(local)} '
        '${m.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  static String _formatSubject(String raw) {
    final cleaned = raw.replaceAll('_', ' ').replaceAll('-', ' ').trim();
    if (cleaned.isEmpty) return raw;
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }
}

class _BookCard extends ConsumerStatefulWidget {
  const _BookCard({required this.book, required this.canAdd});

  final OfficialBook book;

  /// False offline or on a saved listing.
  final bool canAdd;

  @override
  ConsumerState<_BookCard> createState() => _BookCardState();
}

class _BookCardState extends ConsumerState<_BookCard> {
  bool _adding = false;

  Future<void> _add() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _adding = true);
    try {
      await ref.read(addToLibraryProvider)(widget.book);
      AuroraHaptics.trigger(AuroraHapticKind.success);
    } on Exception {
      AuroraHaptics.trigger(AuroraHapticKind.light);
      messenger.showSnackBar(SnackBar(content: Text(l10n.officialAddFailed)));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final b = widget.book;
    final (accessStatus, statusLabel, action) = switch (b.availability) {
      BookAvailability.available => (
        AuroraBookAccessStatus.aiEnabled,
        l10n.officialInTeacher,
        OutlinedButton(
          onPressed: () => context.go(Routes.choose),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AuroraRadius.pill),
            ),
          ),
          child: Text(l10n.officialOpenInApp),
        ),
      ),
      BookAvailability.addToLibrary => (
        AuroraBookAccessStatus.readyToAdd,
        l10n.officialReady,
        _adding
            ? SizedBox(
                width: 48,
                height: 48,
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
            : FilledButton.tonal(
                onPressed: widget.canAdd ? _add : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AuroraRadius.pill),
                  ),
                ),
                child: Text(l10n.officialAdd),
              ),
      ),
      BookAvailability.officialLink => (
        AuroraBookAccessStatus.officialExternal,
        l10n.officialLinkOnly,
        IconButton(
          tooltip: l10n.officialOpen,
          style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
          icon: const Icon(Icons.open_in_new_rounded),
          onPressed: () =>
              launchUrl(b.page, mode: LaunchMode.externalApplication),
        ),
      ),
    };

    return AuroraLearningCard(
      variant: AuroraCardVariant.elevated,
      padding: const EdgeInsets.all(AuroraSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AuroraBookJacket(
            subjectKey: b.subjectFamily ?? b.title,
            compact: true,
          ),
          const SizedBox(width: AuroraSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.title,
                  style: v3.typography.title.copyWith(color: v3.textPrimary),
                ),
                const SizedBox(height: AuroraSpace.xxs),
                Wrap(
                  spacing: AuroraSpace.xs,
                  runSpacing: AuroraSpace.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AuroraAvailabilityPill(
                      status: accessStatus,
                      label: statusLabel,
                    ),
                    Text(
                      l10n.chooseClassValue(localDigits(context, b.grade)),
                      style: v3.typography.caption.copyWith(
                        color: v3.textSecondary,
                      ),
                    ),
                  ],
                ),
                if (!widget.canAdd &&
                    b.availability == BookAvailability.addToLibrary) ...[
                  const SizedBox(height: AuroraSpace.xxs),
                  Text(
                    l10n.officialAddOffline,
                    style: v3.typography.caption.copyWith(
                      color: v3.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AuroraSpace.xs),
          action,
        ],
      ),
    );
  }
}
