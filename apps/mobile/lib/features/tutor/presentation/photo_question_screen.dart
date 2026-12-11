import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/auth/auth.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/photo/photo_questions.dart';
import '../../../core/study/study_tools.dart';
import '../../../design/aurora/aurora_backdrop.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/adhyay_text_field.dart';
import '../../../shared/widgets/states.dart';
import '../application/teacher_controller.dart';

/// Photograph a question (e.g. a textbook exercise) and keep it on the device. Only if the
/// learner presses "Read the question" is the photo sent once to the Adhyay server for
/// Bangla+English OCR (not stored there); the text comes back editable, to solve as maths
/// or to ask the AI Teacher. Saved photos stay on the device.
class PhotoQuestionScreen extends ConsumerWidget {
  const PhotoQuestionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(sessionOwnerProvider);
    return owner == null
        ? const SizedBox.shrink()
        : _PhotoWorkspace(key: ValueKey(owner));
  }
}

class _PhotoWorkspace extends ConsumerStatefulWidget {
  const _PhotoWorkspace({super.key});

  @override
  ConsumerState<_PhotoWorkspace> createState() => _PhotoQuestionScreenState();
}

class _PhotoQuestionScreenState extends ConsumerState<_PhotoWorkspace> {
  final _note = TextEditingController();
  final _read = TextEditingController();
  bool _reading = false, _readFailed = false, _hasRead = false;

  /// The image from the picker, in its temporary location, until saved or discarded.
  File? _picked;
  PhotoProblem? _problem;
  bool _busy = false, _saved = false;

  @override
  void initState() {
    super.initState();
    // Android may end the app while its camera is open; the photo is handed back here.
    ref.read(photoSourceProvider).recover().then((file) {
      if (file != null && mounted && _picked == null) {
        setState(() => _picked = file);
      } else {
        _discard(file);
      }
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _note.dispose();
    _read.dispose();
    _discard(_picked); // leaving without saving: the temporary copy goes too
    super.dispose();
  }

  static void _discard(File? file) {
    file?.delete().then((_) {}, onError: (Object _) {});
  }

  Future<void> _take({required bool camera}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
      _saved = false;
    });
    try {
      final file = await ref.read(photoSourceProvider).take(camera: camera);
      if (!mounted) return _discard(file);
      if (file != null) {
        _discard(_picked); // retake replaces the previous one
        setState(() => _picked = file);
      }
    } on PhotoException catch (e) {
      if (mounted) setState(() => _problem = e.problem);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _readText() async {
    final tools = ref.read(studyToolsProvider);
    final picked = _picked;
    if (tools == null || picked == null || _reading) return;
    setState(() {
      _reading = true;
      _readFailed = false;
    });
    try {
      final bytes = await picked.readAsBytes();
      final png = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final result = await tools.readPhoto(bytes, png: png);
      if (!mounted) return;
      setState(() {
        _read.text = result.text.trim();
        _hasRead = true;
      });
    } catch (_) {
      if (mounted) setState(() => _readFailed = true);
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _askTeacher() {
    final question = _read.text.trim();
    if (question.isEmpty) return;
    ref.read(teacherProvider.notifier).setDraft(question);
    context.go(Routes.teacher);
  }

  void _remove() {
    _discard(_picked);
    setState(() {
      _picked = null;
      _problem = null;
    });
  }

  Future<void> _save() async {
    final store = ref.read(photoStoreProvider);
    final picked = _picked;
    if (store == null || picked == null || _busy) return;
    setState(() => _busy = true);
    try {
      await store.save(picked, _note.text.trim());
      _discard(picked);
      if (!mounted) return;
      ref.invalidate(photoQuestionsProvider);
      setState(() {
        _picked = null;
        _saved = true;
        _note.clear();
      });
    } on PhotoException catch (e) {
      if (mounted) setState(() => _problem = e.problem);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _message(AppLocalizations l10n, PhotoProblem problem) =>
      switch (problem) {
        PhotoProblem.denied => l10n.photoDenied,
        PhotoProblem.unavailable => l10n.photoUnavailable,
        PhotoProblem.tooLarge => l10n.photoTooLarge,
        PhotoProblem.failed => l10n.photoFailed,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final side = math.max(
      Space.gutter,
      (MediaQuery.sizeOf(context).width - Space.maxContentWidth) / 2,
    );
    final picked = _picked;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.photoTitle)),
      body: AuroraBackdrop(
        child: ListView(
          padding: EdgeInsets.fromLTRB(side, Space.lg, side, Space.xxl),
          children: [
            AdhyayCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.phonelink_lock_outlined, color: p.actionInk),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.photoLocalOnly,
                            style: text.titleMedium,
                          ),
                        ),
                        const SizedBox(height: Space.xs),
                        Text(l10n.photoNotice, style: text.bodyMedium),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.lg),
            if (_problem case final problem?) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  _message(l10n, problem),
                  style: text.bodyMedium!.copyWith(color: p.danger),
                ),
              ),
              const SizedBox(height: Space.md),
            ],
            if (_saved) ...[
              Semantics(
                liveRegion: true,
                child: Text(l10n.photoSaved, style: text.bodyMedium),
              ),
              const SizedBox(height: Space.md),
            ],
            if (picked == null) ...[
              FilledButton.icon(
                onPressed: _busy ? null : () => _take(camera: true),
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(l10n.photoTake),
              ),
              const SizedBox(height: Space.sm),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _take(camera: false),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(l10n.photoChoose),
              ),
            ] else ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.card),
                  child: Image.file(
                    picked,
                    fit: BoxFit.contain,
                    // Decoded at screen size, not the camera's full resolution.
                    cacheWidth: 1080,
                    semanticLabel: l10n.photoPreview,
                    errorBuilder: (_, _, _) =>
                        Text(l10n.photoFailed, style: text.bodyMedium),
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _take(camera: true),
                    icon: const Icon(Icons.replay),
                    label: Text(l10n.photoRetake),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _remove,
                    icon: const Icon(Icons.delete_outline),
                    label: Text(l10n.photoRemove),
                  ),
                ],
              ),
              if (ref.watch(studyToolsProvider) != null) ...[
                const SizedBox(height: Space.md),
                OutlinedButton.icon(
                  onPressed: _busy || _reading ? null : _readText,
                  icon: _reading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.document_scanner_outlined),
                  label: Text(l10n.photoRead),
                ),
                const SizedBox(height: Space.xs),
                Text(l10n.photoReadNotice, style: text.bodySmall),
                if (_readFailed)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      l10n.photoReadFailed,
                      style: text.bodyMedium!.copyWith(color: p.danger),
                    ),
                  ),
                if (_hasRead) ...[
                  const SizedBox(height: Space.sm),
                  AdhyayTextField(
                    label: l10n.photoReadLabel,
                    helper: l10n.photoReadHelper,
                    controller: _read,
                    maxLines: 4,
                  ),
                  const SizedBox(height: Space.sm),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      FilledButton.icon(
                        onPressed: () =>
                            context.push(Routes.math, extra: _read.text.trim()),
                        icon: const Icon(Icons.calculate_outlined),
                        label: Text(l10n.mathSolve),
                      ),
                      OutlinedButton.icon(
                        onPressed: _askTeacher,
                        icon: const Icon(Icons.forum_outlined),
                        label: Text(l10n.photoAskTeacher),
                      ),
                    ],
                  ),
                ],
              ],
              const SizedBox(height: Space.md),
              AdhyayTextField(
                label: l10n.photoNote,
                controller: _note,
                enabled: !_busy,
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: Space.md),
              FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(l10n.photoSave),
              ),
            ],
            const SizedBox(height: Space.xl),
            Semantics(
              header: true,
              child: Text(l10n.photoSavedTitle, style: text.titleLarge),
            ),
            const SizedBox(height: Space.sm),
            AsyncValueView(
              value: ref.watch(photoQuestionsProvider),
              compact: true,
              onRetry: () => ref.invalidate(photoQuestionsProvider),
              data: (photos) => photos.isEmpty
                  ? Text(l10n.photoNoneSaved, style: text.bodyMedium)
                  : Column(
                      children: [
                        for (final photo in photos) _SavedPhoto(photo: photo),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedPhoto extends ConsumerWidget {
  const _SavedPhoto({required this.photo});

  final PhotoQuestion photo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final date = MaterialLocalizations.of(
      context,
    ).formatMediumDate(photo.savedAt.toLocal());
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.control),
        child: Image.file(
          photo.image,
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          cacheWidth: 168,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
        ),
      ),
      title: Text(photo.note.isEmpty ? l10n.photoNoNote : photo.note),
      subtitle: Text('${l10n.photoAwaiting} · $date'),
      trailing: IconButton(
        tooltip: l10n.photoDelete,
        icon: const Icon(Icons.delete_outline),
        onPressed: () async {
          await ref.read(photoStoreProvider)?.remove(photo.id);
          ref.invalidate(photoQuestionsProvider);
        },
      ),
    );
  }
}
