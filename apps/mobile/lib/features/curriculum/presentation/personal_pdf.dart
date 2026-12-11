import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/content/content_repository.dart';
import '../../../core/content/official_books.dart';
import '../../../core/content/pdf_page_renderer.dart';
import '../../../l10n/generated/app_localizations.dart';

/// What importing a PDF did.
enum ImportOutcome { matchedOfficialBook, keptOnDevice, cancelled }

/// Imports a PDF the learner already has. It is hashed on this device and only the SHA-256 is
/// sent: if it is an official NCTB book Adhyay has processed, that book joins the learner's
/// library with search and the AI Teacher. Any other PDF stays on this device, private, to
/// read here; it is never uploaded.
final importPdfProvider =
    Provider<Future<(ImportOutcome, File?)> Function(Uint8List?)>((ref) {
      return (picked) async {
        final bytes = picked ?? await _pick();
        if (bytes == null) return (ImportOutcome.cancelled, null);
        final sha = crypto.sha256.convert(bytes).toString();
        try {
          await ref
              .read(apiClientProvider)
              .post('/v1/library', {'source_sha256': sha}, (d) => d);
          ref.invalidate(officialBooksProvider);
          ref.invalidate(editionsProvider);
          return (ImportOutcome.matchedOfficialBook, null);
        } on ApiException catch (e) {
          if (e.code != ApiErrorCode.notFound) rethrow;
        }
        final dir = Directory(
          '${(await getApplicationDocumentsDirectory()).path}/personal-pdfs',
        );
        await dir.create(recursive: true);
        final file = File('${dir.path}/$sha.pdf');
        if (!file.existsSync()) await file.writeAsBytes(bytes, flush: true);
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

/// The "Import a PDF" action for the official books screen.
class ImportPdfButton extends ConsumerStatefulWidget {
  const ImportPdfButton({super.key});

  @override
  ConsumerState<ImportPdfButton> createState() => _ImportPdfButtonState();
}

class _ImportPdfButtonState extends ConsumerState<ImportPdfButton> {
  bool _busy = false;

  Future<void> _import() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final (outcome, file) = await ref.read(importPdfProvider)(null);
      switch (outcome) {
        case ImportOutcome.matchedOfficialBook:
          messenger.showSnackBar(SnackBar(content: Text(l10n.importMatched)));
        case ImportOutcome.keptOnDevice:
          await navigator.push(
            MaterialPageRoute<void>(builder: (_) => LocalPdfReader(file: file!)),
          );
        case ImportOutcome.cancelled:
          break;
      }
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(l10n.importFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return OutlinedButton.icon(
      onPressed: _busy ? null : _import,
      icon: _busy
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.upload_file),
      label: Text(l10n.importPdf),
    );
  }
}

/// Reads a PDF kept only on this device, one page at a time, with the app's page renderer.
class LocalPdfReader extends ConsumerStatefulWidget {
  const LocalPdfReader({super.key, required this.file});

  final File file;

  @override
  ConsumerState<LocalPdfReader> createState() => _LocalPdfReaderState();
}

class _LocalPdfReaderState extends ConsumerState<LocalPdfReader> {
  int _page = 0;
  int? _count;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sha = widget.file.uri.pathSegments.last.replaceAll('.pdf', '');
    final width = (MediaQuery.sizeOf(context).width *
            MediaQuery.devicePixelRatioOf(context))
        .round();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _count == null ? l10n.importDeviceOnly : '${_page + 1} / $_count',
        ),
      ),
      body: FutureBuilder<RenderedPdfPage>(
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
                : const Center(child: CircularProgressIndicator());
          }
          if (_count != page.pageCount) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => setState(() => _count = page.pageCount),
            );
          }
          return InteractiveViewer(child: Center(child: Image.memory(page.png)));
        },
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: l10n.importPrevious,
              onPressed: _page > 0 ? () => setState(() => _page--) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Text(l10n.importDeviceOnly),
            IconButton(
              tooltip: l10n.importNext,
              onPressed: _count != null && _page + 1 < _count!
                  ? () => setState(() => _page++)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}
