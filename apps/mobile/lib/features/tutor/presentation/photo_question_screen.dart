import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme.dart';
import '../../../core/auth/auth.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/photo/photo_questions.dart';
import '../../../core/study/study_tools.dart';
import '../../../design/aurora/aurora_motion.dart';
import '../../../design/aurora/aurora_v3_components.dart';
import '../../../design/aurora/aurora_v3_motion.dart';
import '../../../design/aurora/aurora_v3_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/adhyay_text_field.dart';
import '../../../shared/widgets/states.dart';
import '../application/teacher_controller.dart';

/// Guided Aurora 3.0 Snap & Solve workspace: photograph a textbook exercise and keep it
/// on the device. Only if the learner explicitly presses "Read the question" is the photo
/// sent once to the Adhyay server for Bangla+English OCR (never stored there); the text
/// comes back editable to solve step-by-step or ask the AI Teacher.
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
  double? _confidence;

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
        setState(() {
          _picked = file;
          _hasRead = false;
          _readFailed = false;
          _confidence = null;
          _read.clear();
        });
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
    AuroraHaptics.trigger(AuroraHapticKind.light);
    setState(() {
      _reading = true;
      _readFailed = false;
    });
    try {
      final bytes = await picked.readAsBytes();
      final png = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final result = await tools.readPhoto(bytes, png: png);
      if (!mounted) return;
      AuroraHaptics.trigger(AuroraHapticKind.success);
      setState(() {
        _read.text = result.text.trim();
        _confidence = result.confidence;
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
    AuroraHaptics.trigger(AuroraHapticKind.light);
    ref.read(teacherProvider.notifier).setDraft(question);
    context.go(Routes.teacher);
  }

  void _remove() {
    _discard(_picked);
    setState(() {
      _picked = null;
      _problem = null;
      _hasRead = false;
      _readFailed = false;
      _confidence = null;
      _read.clear();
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
      AuroraHaptics.trigger(AuroraHapticKind.success);
      ref.invalidate(photoQuestionsProvider);
      setState(() {
        _picked = null;
        _saved = true;
        _hasRead = false;
        _readFailed = false;
        _confidence = null;
        _note.clear();
        _read.clear();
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
    final v3 = AuroraV3Theme.of(context);
    final side = math.max(
      Space.gutter,
      (MediaQuery.sizeOf(context).width - Space.maxContentWidth) / 2,
    );
    final picked = _picked;
    final hasTools = ref.watch(studyToolsProvider) != null;

    return Scaffold(
      backgroundColor: v3.canvas,
      appBar: AppBar(title: Text(l10n.photoTitle)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          side,
          AuroraSpace.md,
          side,
          AuroraSpace.xxxl + 64,
        ),
        children: [
          AuroraLearningCard(
            variant: AuroraCardVariant.tinted,
            tone: v3.verifiedEvidence,
            padding: const EdgeInsets.all(AuroraSpace.lg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: v3.surface,
                    borderRadius: BorderRadius.circular(AuroraRadius.sm),
                    border: Border.all(color: v3.verifiedEvidence.border),
                  ),
                  child: Icon(
                    Icons.phonelink_lock_outlined,
                    color: v3.verifiedEvidence.foreground,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AuroraSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.photoLocalOnly,
                          style: v3.typography.title.copyWith(
                            color: v3.verifiedEvidence.foreground,
                          ),
                        ),
                      ),
                      const SizedBox(height: AuroraSpace.xs),
                      Text(
                        l10n.photoNotice,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: v3.textPrimary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AuroraSpace.lg),
          if (_problem case final problem?) ...[
            AuroraLearningCard(
              variant: AuroraCardVariant.tinted,
              tone: v3.mistake,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline, color: v3.mistake.foreground),
                    const SizedBox(width: AuroraSpace.sm),
                    Expanded(
                      child: Text(
                        _message(l10n, problem),
                        style: v3.typography.body.copyWith(
                          color: v3.mistake.foreground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AuroraSpace.md),
          ],
          if (_saved) ...[
            AuroraLearningCard(
              variant: AuroraCardVariant.tinted,
              tone: v3.correct,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      color: v3.correct.foreground,
                    ),
                    const SizedBox(width: AuroraSpace.sm),
                    Expanded(
                      child: Text(
                        l10n.photoSaved,
                        style: v3.typography.body.copyWith(
                          color: v3.correct.foreground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AuroraSpace.md),
          ],
          if (picked == null)
            AuroraLearningCard(
              variant: AuroraCardVariant.elevated,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _take(camera: true),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AuroraRadius.pill),
                      ),
                    ),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(l10n.photoTake),
                  ),
                  const SizedBox(height: AuroraSpace.xs),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _take(camera: false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(AuroraV3Theme.minTouchTarget, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AuroraRadius.pill),
                      ),
                    ),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(l10n.photoChoose),
                  ),
                ],
              ),
            )
          else ...[
            AuroraLearningCard(
              variant: AuroraCardVariant.elevated,
              padding: const EdgeInsets.all(AuroraSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AuroraRadius.md),
                      child: Image.file(
                        picked,
                        fit: BoxFit.contain,
                        // Decoded at screen size, not the camera's full resolution.
                        cacheWidth: 1080,
                        semanticLabel: l10n.photoPreview,
                        errorBuilder: (_, _, _) =>
                            Text(l10n.photoFailed, style: v3.typography.body),
                      ),
                    ),
                  ),
                  const SizedBox(height: AuroraSpace.sm),
                  Wrap(
                    spacing: AuroraSpace.xs,
                    runSpacing: AuroraSpace.xs,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () => _take(camera: true),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(
                            AuroraV3Theme.minTouchTarget,
                            AuroraV3Theme.minTouchTarget,
                          ),
                        ),
                        icon: const Icon(Icons.replay_rounded, size: 18),
                        label: Text(l10n.photoRetake),
                      ),
                      TextButton.icon(
                        onPressed: _busy ? null : _remove,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(
                            AuroraV3Theme.minTouchTarget,
                            AuroraV3Theme.minTouchTarget,
                          ),
                          foregroundColor: v3.mistake.foreground,
                        ),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: Text(l10n.photoRemove),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (hasTools) ...[
              const SizedBox(height: AuroraSpace.md),
              AuroraLearningCard(
                variant: AuroraCardVariant.elevated,
                padding: const EdgeInsets.all(AuroraSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.document_scanner_outlined,
                          size: 20,
                          color: v3.aiContent.foreground,
                        ),
                        const SizedBox(width: AuroraSpace.xs),
                        Expanded(
                          child: Text(
                            l10n.photoRead,
                            style: v3.typography.titleSmall,
                          ),
                        ),
                        if (_confidence != null)
                          AuroraBadge(
                            label:
                                '${localDigits(context, _confidence!.round())}%',
                            tone: v3.verifiedEvidence,
                          ),
                      ],
                    ),
                    const SizedBox(height: AuroraSpace.xs),
                    Text(l10n.photoReadNotice, style: v3.typography.caption),
                    const SizedBox(height: AuroraSpace.md),
                    OutlinedButton.icon(
                      onPressed: _busy || _reading ? null : _readText,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(
                          AuroraV3Theme.minTouchTarget,
                          AuroraV3Theme.minTouchTarget,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AuroraRadius.pill,
                          ),
                        ),
                      ),
                      icon: _reading
                          ? SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                value: auroraLoadingValue(context),
                              ),
                            )
                          : const Icon(Icons.document_scanner_outlined),
                      label: Text(l10n.photoRead),
                    ),
                    if (_readFailed) ...[
                      const SizedBox(height: AuroraSpace.sm),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          l10n.photoReadFailed,
                          style: v3.typography.body.copyWith(
                            color: v3.mistake.foreground,
                          ),
                        ),
                      ),
                    ],
                    if (_hasRead) ...[
                      const SizedBox(height: AuroraSpace.md),
                      AdhyayTextField(
                        label: l10n.photoReadLabel,
                        helper: l10n.photoReadHelper,
                        controller: _read,
                        maxLines: 4,
                      ),
                      const SizedBox(height: AuroraSpace.md),
                      Wrap(
                        spacing: AuroraSpace.sm,
                        runSpacing: AuroraSpace.sm,
                        children: [
                          FilledButton.icon(
                            onPressed: () => context.push(
                              Routes.math,
                              extra: _read.text.trim(),
                            ),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(
                                AuroraV3Theme.minTouchTarget,
                                AuroraV3Theme.minTouchTarget,
                              ),
                            ),
                            icon: const Icon(Icons.calculate_outlined),
                            label: Text(l10n.mathSolve),
                          ),
                          OutlinedButton.icon(
                            onPressed: _askTeacher,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(
                                AuroraV3Theme.minTouchTarget,
                                AuroraV3Theme.minTouchTarget,
                              ),
                            ),
                            icon: const Icon(Icons.forum_outlined),
                            label: Text(l10n.photoAskTeacher),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: AuroraSpace.md),
            AuroraLearningCard(
              variant: AuroraCardVariant.elevated,
              padding: const EdgeInsets.all(AuroraSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AdhyayTextField(
                    label: l10n.photoNote,
                    controller: _note,
                    enabled: !_busy,
                    textInputAction: TextInputAction.done,
                  ),
                  const SizedBox(height: AuroraSpace.md),
                  FilledButton.icon(
                    onPressed: _busy ? null : _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(AuroraV3Theme.minTouchTarget, 50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AuroraRadius.pill),
                      ),
                    ),
                    icon: const Icon(Icons.save_outlined),
                    label: Text(l10n.photoSave),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AuroraSpace.xl),
          AuroraV3SectionHeader(title: l10n.photoSavedTitle),
          const SizedBox(height: AuroraSpace.sm),
          AsyncValueView(
            value: ref.watch(photoQuestionsProvider),
            compact: true,
            onRetry: () => ref.invalidate(photoQuestionsProvider),
            data: (photos) => photos.isEmpty
                ? AuroraLearningCard(
                    variant: AuroraCardVariant.outlined,
                    padding: const EdgeInsets.all(AuroraSpace.md),
                    child: Text(
                      l10n.photoNoneSaved,
                      style: v3.typography.body.copyWith(
                        color: v3.textSecondary,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final photo in photos)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: AuroraSpace.xs,
                          ),
                          child: AuroraLearningCard(
                            variant: AuroraCardVariant.elevated,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AuroraSpace.sm,
                              vertical: AuroraSpace.xxs,
                            ),
                            child: _SavedPhoto(photo: photo),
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

class _SavedPhoto extends ConsumerWidget {
  const _SavedPhoto({required this.photo});

  final PhotoQuestion photo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v3 = AuroraV3Theme.of(context);
    final date = MaterialLocalizations.of(
      context,
    ).formatMediumDate(photo.savedAt.toLocal());
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(AuroraRadius.sm),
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
      title: Text(
        photo.note.isEmpty ? l10n.photoNoNote : photo.note,
        style: v3.typography.titleSmall,
      ),
      subtitle: Text(
        '${l10n.photoAwaiting} · $date',
        style: v3.typography.caption,
      ),
      trailing: IconButton(
        tooltip: l10n.photoDelete,
        style: IconButton.styleFrom(
          minimumSize: const Size(
            AuroraV3Theme.minTouchTarget,
            AuroraV3Theme.minTouchTarget,
          ),
        ),
        icon: const Icon(Icons.delete_outline),
        onPressed: () async {
          await ref.read(photoStoreProvider)?.remove(photo.id);
          ref.invalidate(photoQuestionsProvider);
        },
      ),
    );
  }
}
