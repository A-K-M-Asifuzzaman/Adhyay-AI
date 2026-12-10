import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/official_books.dart';
import '../../../core/content/pdf_page_renderer.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';

/// What importing a PDF did.
enum ImportOutcome { matchedOfficialBook, keptOnDevice, cancelled }

/// Optional override for the root personal-PDF storage directory (used in tests).
final personalPdfStorageProvider = Provider<Directory?>((ref) => null);

String _ownerBucket(String? owner) {
  if (owner == null || owner.isEmpty) return 'local';
  return crypto.sha256.convert(owner.codeUnits).toString().substring(0, 16);
}

Future<Directory> _personalPdfDirectory(Ref ref) async {
  String? owner;
  try {
    owner = ref.read(sessionOwnerProvider);
  } on Object {
    owner = null;
  }
  final override = ref.read(personalPdfStorageProvider);
  final base = override ?? await getApplicationDocumentsDirectory();
  return Directory('${base.path}/personal-pdfs/${_ownerBucket(owner)}');
}

/// Lists the signed-in learner's private on-device PDFs only. Never exposes another
/// learner's documents.
final personalPdfsProvider = FutureProvider.autoDispose<List<File>>((
  ref,
) async {
  try {
    ref.watch(sessionOwnerProvider);
  } on Object {
    return const [];
  }
  final dir = await _personalPdfDirectory(ref);
  if (!dir.existsSync()) return const [];
  final files = <File>[
    for (final entity in dir.listSync())
      if (entity is File && entity.path.toLowerCase().endsWith('.pdf')) entity,
  ];
  files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
  return files;
});

/// Imports a PDF the learner already has. It is hashed on this device and only the SHA-256 is
/// sent: if it is an official NCTB book Adhyay has processed, that book joins the learner's
/// library with search and the AI Teacher. Any other PDF stays on this device, private to
/// this learner, to read here; it is never uploaded.
final importPdfProvider =
    Provider<Future<(ImportOutcome, File?)> Function(Uint8List?)>((ref) {
      return (picked) async {
        final bytes = picked ?? await _pick();
        if (bytes == null) return (ImportOutcome.cancelled, null);
        final sha = crypto.sha256.convert(bytes).toString();
        try {
          await ref.read(apiClientProvider).post('/v1/library', {
            'source_sha256': sha,
          }, (d) => d);
          ref.invalidate(officialBooksProvider);
          ref.invalidate(editionsProvider);
          return (ImportOutcome.matchedOfficialBook, null);
        } on ApiException catch (e) {
          if (e.code != ApiErrorCode.notFound) rethrow;
        }
        final dir = await _personalPdfDirectory(ref);
        await dir.create(recursive: true);
        final file = File('${dir.path}/$sha.pdf');
        if (!file.existsSync()) await file.writeAsBytes(bytes, flush: true);
        ref.invalidate(personalPdfsProvider);
        return (ImportOutcome.keptOnDevice, file);
      };
    });

Future<Uint8List?> _pick() async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['pdf'],
  );
  if (files.isEmpty) return null;
  return files.first.readAsBytes();
}

/// Opens the guided Aurora 3.0 Personal PDF Import sheet.
Future<void> showPersonalPdfImportSheet(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  final bn = Localizations.localeOf(context).languageCode == 'bn';
  return showAuroraV3BottomSheet<void>(
    context,
    title: l10n.importPdf,
    subtitle: bn
        ? 'ডিভাইসে SHA-256 যাচাই • কোনো ব্যক্তিগত ফাইল আপলোড হয় না'
        : 'Verified on device by SHA-256 • Personal PDFs are never uploaded',
    builder: (_) => const PersonalPdfImportSheet(showHeader: false),
  );
}

/// Guided Aurora 3.0 Personal PDF import flow: explains on-device SHA-256 verification,
/// distinguishes official AI-enabled matches from private local PDFs, shows truthful
/// progress/error states, and lets the learner open local documents immediately.
class PersonalPdfImportSheet extends ConsumerStatefulWidget {
  const PersonalPdfImportSheet({super.key, this.showHeader = true});

  final bool showHeader;

  @override
  ConsumerState<PersonalPdfImportSheet> createState() =>
      _PersonalPdfImportSheetState();
}

class _PersonalPdfImportSheetState
    extends ConsumerState<PersonalPdfImportSheet> {
  bool _busy = false;
  ImportOutcome? _outcome;
  File? _savedFile;
  bool _failed = false;

  Future<void> _runImport() async {
    setState(() {
      _busy = true;
      _failed = false;
      _outcome = null;
      _savedFile = null;
    });
    try {
      final (outcome, file) = await ref.read(importPdfProvider)(null);
      if (!mounted) return;
      if (outcome == ImportOutcome.matchedOfficialBook ||
          outcome == ImportOutcome.keptOnDevice) {
        AuroraHaptics.trigger(AuroraHapticKind.success);
      }
      setState(() {
        _outcome = outcome;
        _savedFile = file;
      });
    } on Exception {
      if (mounted) {
        AuroraHaptics.trigger(AuroraHapticKind.light);
        setState(() => _failed = true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AuroraSpace.md,
        AuroraSpace.xs,
        AuroraSpace.md,
        AuroraSpace.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHeader) ...[
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: v3.learningProgress.surface,
                    borderRadius: BorderRadius.circular(AuroraRadius.md),
                    border: Border.all(color: v3.learningProgress.border),
                  ),
                  child: Icon(
                    Icons.picture_as_pdf_outlined,
                    color: v3.learningProgress.foreground,
                  ),
                ),
                const SizedBox(width: AuroraSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.importPdf,
                          style: v3.typography.headline.copyWith(
                            color: v3.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        bn
                            ? 'ডিভাইসে SHA-256 যাচাই • কোনো ব্যক্তিগত ফাইল আপলোড হয় না'
                            : 'Verified on device by SHA-256 • Personal PDFs are never uploaded',
                        style: v3.typography.caption.copyWith(
                          color: v3.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AuroraSpace.md),
          ],
          AuroraLearningCard(
            variant: AuroraCardVariant.tinted,
            tone: v3.verifiedEvidence,
            padding: const EdgeInsets.all(AuroraSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AuroraSpace.xs,
                  runSpacing: AuroraSpace.xxs,
                  children: [
                    AuroraAvailabilityPill(
                      status: AuroraBookAccessStatus.aiEnabled,
                      label: bn
                          ? 'অফিশিয়াল বই → এআই শিক্ষক'
                          : 'Official match → AI Teacher',
                    ),
                    AuroraAvailabilityPill(
                      status: AuroraBookAccessStatus.localOnly,
                      label: l10n.importDeviceOnly,
                    ),
                  ],
                ),
                const SizedBox(height: AuroraSpace.xs),
                Text(
                  bn
                      ? 'যদি ফাইলটি প্রক্রিয়াজাত অফিশিয়াল এনসিটিবি বইয়ের সাথে মিলে যায়, তা আপনার লাইব্রেরিতে যুক্ত হবে। অন্য যেকোনো পিডিএফ শুধু আপনার ডিভাইসেই ব্যক্তিগতভাবে পড়ার জন্য সংরক্ষিত থাকবে।'
                      : 'If the file matches a processed official NCTB textbook, it joins your library with search and AI Teacher. Any other PDF stays private on this device for local reading only.',
                  style: v3.typography.body.copyWith(color: v3.textPrimary),
                ),
              ],
            ),
          ),
          const SizedBox(height: AuroraSpace.md),
          if (_busy)
            AuroraLearningCard(
              variant: AuroraCardVariant.elevated,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      value: auroraLoadingValue(context),
                    ),
                  ),
                  const SizedBox(width: AuroraSpace.sm),
                  Expanded(
                    child: Text(
                      bn
                          ? 'পিডিএফ ফাইল শনাক্ত ও যাচাই করা হচ্ছে…'
                          : 'Identifying and verifying PDF on this device…',
                      style: v3.typography.body.copyWith(color: v3.textPrimary),
                    ),
                  ),
                ],
              ),
            )
          else if (_failed)
            AuroraLearningCard(
              variant: AuroraCardVariant.tinted,
              tone: v3.mistake,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, color: v3.mistake.foreground),
                  const SizedBox(width: AuroraSpace.sm),
                  Expanded(
                    child: Text(
                      l10n.importFailed,
                      style: v3.typography.body.copyWith(
                        color: v3.mistake.foreground,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (_outcome == ImportOutcome.matchedOfficialBook)
            AuroraLearningCard(
              variant: AuroraCardVariant.tinted,
              tone: v3.verifiedEvidence,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: v3.verifiedEvidence.foreground,
                  ),
                  const SizedBox(width: AuroraSpace.sm),
                  Expanded(
                    child: Text(
                      l10n.importMatched,
                      style: v3.typography.body.copyWith(
                        color: v3.verifiedEvidence.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (_outcome == ImportOutcome.keptOnDevice && _savedFile != null)
            AuroraLearningCard(
              variant: AuroraCardVariant.elevated,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AuroraAvailabilityPill(
                    status: AuroraBookAccessStatus.localOnly,
                    label: l10n.importDeviceOnly,
                  ),
                  const SizedBox(height: AuroraSpace.xs),
                  Text(
                    bn
                        ? 'ফাইলটি আপনার ডিভাইসে নিরাপদে সংরক্ষিত হয়েছে। অফিশিয়াল বই না হওয়ায় এটি শুধু স্থানীয়ভাবে পড়া যাবে।'
                        : 'Saved privately on this device. Because it is not a processed official textbook, it opens in the private local reader without AI Teacher.',
                    style: v3.typography.body.copyWith(color: v3.textPrimary),
                  ),
                  const SizedBox(height: AuroraSpace.sm),
                  FilledButton.icon(
                    onPressed: () {
                      final file = _savedFile!;
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LocalPdfReader(file: file),
                        ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AuroraRadius.pill),
                      ),
                    ),
                    icon: const Icon(Icons.menu_book_outlined),
                    label: Text(bn ? 'পিডিএফ খুলুন' : 'Open imported PDF'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AuroraSpace.md),
          FilledButton.icon(
            onPressed: _busy ? null : _runImport,
            style: FilledButton.styleFrom(
              minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AuroraRadius.pill),
              ),
            ),
            icon: const Icon(Icons.upload_file_rounded),
            label: Text(
              _failed
                  ? l10n.retry
                  : (_outcome != null
                        ? (bn
                              ? 'আরেকটি পিডিএফ বাছাই করুন'
                              : 'Choose another PDF')
                        : l10n.importPdf),
            ),
          ),
        ],
      ),
    );
  }
}

/// The "Import a PDF" action for the official books and library screens.
class ImportPdfButton extends ConsumerWidget {
  const ImportPdfButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    return OutlinedButton.icon(
      onPressed: () => showPersonalPdfImportSheet(context),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
        foregroundColor: v3.actionText,
        side: BorderSide(color: v3.borderStrong),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AuroraRadius.pill),
        ),
      ),
      icon: const Icon(Icons.upload_file_rounded, size: 18),
      label: Text(l10n.importPdf),
    );
  }
}

/// Reads a PDF kept only on this device, one page at a time, with authentic page
/// rendering, pinch-to-zoom, jump-to-page, and distraction-free focus mode.
class LocalPdfReader extends ConsumerStatefulWidget {
  const LocalPdfReader({super.key, required this.file, this.title});

  final File file;
  final String? title;

  @override
  ConsumerState<LocalPdfReader> createState() => _LocalPdfReaderState();
}

class _LocalPdfReaderState extends ConsumerState<LocalPdfReader> {
  int _page = 0;
  int? _count;
  bool _focusMode = false;

  Future<void> _jumpToPage() async {
    final total = _count;
    if (total == null || total <= 1) return;
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    final controller = TextEditingController(text: '${_page + 1}');
    final chosen = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(bn ? 'পৃষ্ঠায় যান' : 'Jump to page'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(hintText: '1 – $total'),
          onSubmitted: (value) {
            final parsed = int.tryParse(value.trim());
            if (parsed != null && parsed >= 1 && parsed <= total) {
              Navigator.of(dialogContext).pop(parsed - 1);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              if (parsed != null && parsed >= 1 && parsed <= total) {
                Navigator.of(dialogContext).pop(parsed - 1);
              }
            },
            child: Text(bn ? 'যান' : 'Go'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (chosen != null && mounted) {
      setState(() => _page = chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    final sha = widget.file.uri.pathSegments.last.replaceAll('.pdf', '');
    final width =
        (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round();

    return Scaffold(
      backgroundColor: v3.canvas,
      appBar: _focusMode
          ? null
          : AppBar(
              title: Text(
                widget.title ??
                    (_count == null
                        ? l10n.importDeviceOnly
                        : '${localDigits(context, _page + 1)} / ${localDigits(context, _count!)}'),
              ),
              actions: [
                if (_count != null && _count! > 1)
                  IconButton(
                    tooltip: bn ? 'পৃষ্ঠায় যান' : 'Jump to page',
                    onPressed: _jumpToPage,
                    icon: const Icon(Icons.find_in_page_outlined),
                  ),
                IconButton(
                  tooltip: bn ? 'মনোযোগ মোড' : 'Focus mode',
                  onPressed: () => setState(() => _focusMode = true),
                  icon: const Icon(Icons.fullscreen_rounded),
                ),
              ],
            ),
      body: Stack(
        children: [
          GestureDetector(
            onTap: _focusMode ? () => setState(() => _focusMode = false) : null,
            child: FutureBuilder<RenderedPdfPage>(
              key: ValueKey(_page),
              future: ref
                  .read(pdfPageRendererProvider)
                  .render(
                    sha256: sha,
                    bytes: widget.file.readAsBytes,
                    pageIndex: _page,
                    widthPx: width,
                  ),
              builder: (context, snap) {
                final page = snap.data;
                if (page == null) {
                  return snap.hasError
                      ? Center(child: Text(l10n.importFailed))
                      : Center(
                          child: CircularProgressIndicator(
                            value: auroraLoadingValue(context),
                          ),
                        );
                }
                if (_count != page.pageCount) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _count = page.pageCount);
                  });
                }
                // Authentic PDF rendering: never tint or invert textbook page graphics.
                return InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AuroraSpace.sm),
                      child: Image.memory(page.png),
                    ),
                  ),
                );
              },
            ),
          ),
          if (_focusMode)
            Positioned(
              top: MediaQuery.paddingOf(context).top + AuroraSpace.xs,
              right: AuroraSpace.sm,
              child: FilledButton.tonalIcon(
                onPressed: () => setState(() => _focusMode = false),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AuroraRadius.pill),
                  ),
                ),
                icon: const Icon(Icons.fullscreen_exit_rounded, size: 18),
                label: Text(bn ? 'বাহির' : 'Exit focus'),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _focusMode
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: v3.surfaceElevated,
                border: Border(top: BorderSide(color: v3.borderSubtle)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AuroraSpace.md,
                    vertical: AuroraSpace.xs,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: l10n.importPrevious,
                        style: IconButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _page > 0
                            ? () => setState(() => _page--)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AuroraAvailabilityPill(
                              status: AuroraBookAccessStatus.localOnly,
                              label: l10n.importDeviceOnly,
                            ),
                            if (_count != null && _count! > 1) ...[
                              const SizedBox(height: 4),
                              AuroraReadingProgressBar(
                                progress: (_page + 1) / _count!,
                                height: 4,
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.importNext,
                        style: IconButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _count != null && _page + 1 < _count!
                            ? () => setState(() => _page++)
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
