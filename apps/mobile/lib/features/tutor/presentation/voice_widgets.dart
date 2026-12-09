import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/voice/voice.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Opens the dictation sheet; returns the learner's edited transcription, or null.
Future<String?> showVoiceInput(BuildContext context, String language) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => VoiceInputSheet(language: language),
  );
}

class VoiceInputSheet extends ConsumerStatefulWidget {
  const VoiceInputSheet({super.key, required this.language});

  final String language;

  @override
  ConsumerState<VoiceInputSheet> createState() => _VoiceInputSheetState();
}

class _VoiceInputSheetState extends ConsumerState<VoiceInputSheet> {
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      final voice = ref.read(voiceProvider.notifier);
      voice.setLanguage(widget.language);
      voice.start();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final state = ref.watch(voiceProvider);
    final voice = ref.read(voiceProvider.notifier);
    if (state.phase != ListenPhase.done && _text.text != state.words) {
      _text.text = state.words;
    }
    final listening = state.phase == ListenPhase.listening;
    final message = switch (state.phase) {
      ListenPhase.unavailable => l10n.voiceUnavailable,
      ListenPhase.denied => l10n.voicePermissionDenied,
      ListenPhase.needsOnline => l10n.voiceNeedsOnline,
      ListenPhase.failed => l10n.voiceFailed,
      _ => null,
    };
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (listening) voice.cancel();
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          0,
          Space.lg,
          Space.lg + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.voiceTitle, style: text.titleLarge),
            const SizedBox(height: Space.sm),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'bn', label: Text(l10n.voiceBangla)),
                ButtonSegment(value: 'en', label: Text(l10n.voiceEnglish)),
              ],
              selected: {state.language},
              onSelectionChanged: listening
                  ? null
                  : (v) {
                      voice.setLanguage(v.first);
                      voice.start();
                    },
            ),
            const SizedBox(height: Space.md),
            Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  Icon(
                    listening ? Icons.mic : Icons.mic_none,
                    color: listening ? p.danger : p.textSecondary,
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(
                      listening ? l10n.voiceListening : l10n.voiceEditHint,
                      style: text.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
            TextField(
              key: const ValueKey('voice-transcript'),
              controller: _text,
              readOnly: listening,
              minLines: 2,
              maxLines: 5,
              onChanged: voice.edit,
              decoration: InputDecoration(labelText: l10n.voiceTranscript),
            ),
            if (message != null) ...[
              const SizedBox(height: Space.sm),
              Text(message, style: text.bodyMedium!.copyWith(color: p.danger)),
            ],
            if (state.phase == ListenPhase.needsOnline) ...[
              const SizedBox(height: Space.sm),
              OutlinedButton(
                onPressed: voice.allowOnline,
                child: Text(l10n.voiceAllowOnline),
              ),
            ],
            const SizedBox(height: Space.md),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: Space.sm,
              runSpacing: Space.xs,
              children: [
                TextButton(
                  onPressed: () {
                    voice.cancel();
                    Navigator.of(context).pop();
                  },
                  child: Text(l10n.voiceCancel),
                ),
                if (listening)
                  FilledButton.icon(
                    onPressed: voice.finish,
                    icon: const Icon(Icons.stop),
                    label: Text(l10n.voiceStop),
                  )
                else ...[
                  OutlinedButton.icon(
                    onPressed: voice.start,
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.voiceRetry),
                  ),
                  FilledButton(
                    onPressed: _text.text.trim().isEmpty
                        ? null
                        : () {
                            final words = _text.text.trim();
                            voice.reset();
                            Navigator.of(context).pop(words);
                          },
                    child: Text(l10n.voiceUse),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Read an answer aloud with the phone's voice: play/stop and a slower speed.
class ListenBar extends ConsumerWidget {
  const ListenBar({super.key, required this.text});

  final String text;

  static String languageOf(String text) =>
      RegExp(r'[ঀ-৿]').hasMatch(text) ? 'bn' : 'en';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(voiceProvider);
    final voice = ref.read(voiceProvider.notifier);
    return Wrap(
      spacing: Space.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton.icon(
          onPressed: () async {
            if (state.speaking) return voice.stopSpeaking();
            final ok = await voice.speak(text, languageOf(text));
            if (!ok && context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(l10n.voiceNoTtsVoice)));
            }
          },
          icon: Icon(
            state.speaking
                ? Icons.stop_circle_outlined
                : Icons.volume_up_outlined,
          ),
          label: Text(
            state.speaking ? l10n.voiceStopReading : l10n.voiceReadAloud,
          ),
        ),
        FilterChip(
          label: Text(l10n.voiceSlow),
          selected: state.slow,
          onSelected: (_) => voice.toggleSlow(),
        ),
      ],
    );
  }
}
