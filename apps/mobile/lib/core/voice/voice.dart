import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Voice for the AI Teacher (F-03): the phone's own speech recogniser and text-to-speech.
/// No separately billed speech API. Recognition asks for on-device processing first; the
/// platform's online recogniser (Google on Android, Apple on iOS) is used only after the
/// learner allows it, because audio then leaves the phone. Text-to-speech uses the voices
/// installed on the phone.
abstract class VoiceEngine {
  /// Locale ids the recogniser offers (e.g. "bn_BD", "en_US"); empty when unavailable.
  Future<List<String>> recognitionLocales();
  Future<void> listen({
    required String localeId,
    required bool onDevice,
    required void Function(String words, bool done) onWords,
    required void Function(String code) onError,
  });
  Future<void> stopListening();
  Future<void> cancelListening();
  Future<bool> canSpeak(String language);
  Future<void> speak(
    String text, {
    required String language,
    required double rate,
  });
  Future<void> stopSpeaking();
  void onSpeakingDone(VoidCallback done);
}

class PlatformVoiceEngine implements VoiceEngine {
  // Created on first use only: nothing touches the microphone or speech engine until the
  // learner opens dictation or presses "Read aloud".
  SpeechToText? _speechEngine;
  FlutterTts? _ttsEngine;
  VoidCallback? _done;
  SpeechToText get _speech => _speechEngine ??= SpeechToText();
  FlutterTts get _tts => _ttsEngine ??= (FlutterTts()
    ..setCompletionHandler(() => _done?.call())
    ..setCancelHandler(() => _done?.call()));
  void Function(String code)? _error;
  bool? _ready;

  Future<bool> _init() async => _ready ??= await _speech.initialize(
    onError: (SpeechRecognitionError e) => _error?.call(e.errorMsg),
  );

  @override
  Future<List<String>> recognitionLocales() async {
    if (!await _init()) return const [];
    return [for (final l in await _speech.locales()) l.localeId];
  }

  @override
  Future<void> listen({
    required String localeId,
    required bool onDevice,
    required void Function(String words, bool done) onWords,
    required void Function(String code) onError,
  }) async {
    if (!await _init()) return onError('unavailable');
    _error = onError;
    await _speech.listen(
      onResult: (r) => onWords(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        onDevice: onDevice,
        listenMode: ListenMode.dictation,
        partialResults: true,
        cancelOnError: true,
        pauseFor: const Duration(seconds: 3),
        listenFor: const Duration(seconds: 45),
      ),
    );
  }

  @override
  Future<void> stopListening() async => _speechEngine?.stop();

  @override
  Future<void> cancelListening() async => _speechEngine?.cancel();

  @override
  Future<bool> canSpeak(String language) async =>
      (await _tts.isLanguageAvailable(language)) == true;

  @override
  Future<void> speak(
    String text, {
    required String language,
    required double rate,
  }) async {
    await _tts.setLanguage(language);
    await _tts.setSpeechRate(rate);
    await _tts.speak(text);
  }

  @override
  Future<void> stopSpeaking() async => _ttsEngine?.stop();

  @override
  void onSpeakingDone(VoidCallback done) => _done = done;
}

final voiceEngineProvider = Provider<VoiceEngine>(
  (ref) => PlatformVoiceEngine(),
);

enum ListenPhase {
  idle,
  listening,
  done,
  unavailable,
  needsOnline,
  denied,
  failed,
}

@immutable
class VoiceState {
  const VoiceState({
    this.phase = ListenPhase.idle,
    this.words = '',
    this.language = 'bn',
    this.speaking = false,
    this.slow = false,
    this.allowOnline = false,
  });

  final ListenPhase phase;

  /// The transcription so far; the learner edits it before anything is sent.
  final String words;
  final String language;
  final bool speaking;
  final bool slow;

  /// The learner allowed the platform's online recogniser (audio leaves the phone).
  final bool allowOnline;

  VoiceState copyWith({
    ListenPhase? phase,
    String? words,
    String? language,
    bool? speaking,
    bool? slow,
    bool? allowOnline,
  }) => VoiceState(
    phase: phase ?? this.phase,
    words: words ?? this.words,
    language: language ?? this.language,
    speaking: speaking ?? this.speaking,
    slow: slow ?? this.slow,
    allowOnline: allowOnline ?? this.allowOnline,
  );
}

const _onlineKey = 'voice.allow_online_recognition';

/// Recording, cancellation, retry and playback; stops everything when the app leaves the
/// foreground, so the microphone and speech never continue in the background.
class VoiceController extends Notifier<VoiceState> with WidgetsBindingObserver {
  late final VoiceEngine _engine;

  @override
  VoiceState build() {
    _engine = ref.watch(voiceEngineProvider);
    _engine.onSpeakingDone(() {
      if (ref.mounted) state = state.copyWith(speaking: false);
    });
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _engine.cancelListening();
      _engine.stopSpeaking();
    });
    SharedPreferences.getInstance().then((prefs) {
      if (ref.mounted) {
        state = state.copyWith(allowOnline: prefs.getBool(_onlineKey) ?? false);
      }
    });
    return const VoiceState();
  }

  @override
  // ignore: avoid_renaming_method_parameters (`state` is this notifier's state)
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle != AppLifecycleState.resumed) {
      if (state.phase == ListenPhase.listening) cancel();
      if (state.speaking) stopSpeaking();
    }
  }

  void setLanguage(String language) =>
      state = state.copyWith(language: language);

  /// Picks the phone's recogniser locale for Bangla (Bangladesh first) or English.
  static String? localeFor(String language, List<String> available) {
    final norm = [for (final l in available) l.replaceAll('-', '_')];
    final wanted = language == 'bn'
        ? const ['bn_BD', 'bn_IN', 'bn']
        : const ['en_GB', 'en_US', 'en_IN', 'en'];
    for (final w in wanted) {
      final i = norm.indexWhere((l) => l == w || l.startsWith('${w}_'));
      if (i >= 0) return available[i];
    }
    return null;
  }

  Future<void> start() async {
    await stopSpeaking();
    state = state.copyWith(phase: ListenPhase.listening, words: '');
    final locale = localeFor(
      state.language,
      await _engine.recognitionLocales(),
    );
    if (locale == null) {
      state = state.copyWith(phase: ListenPhase.unavailable);
      return;
    }
    await _engine.listen(
      localeId: locale,
      onDevice: !state.allowOnline,
      onWords: (words, done) {
        if (!ref.mounted || state.phase != ListenPhase.listening) return;
        state = state.copyWith(
          words: words,
          phase: done ? ListenPhase.done : ListenPhase.listening,
        );
      },
      onError: (code) {
        if (!ref.mounted) return;
        state = state.copyWith(
          phase: code.contains('permission')
              ? ListenPhase.denied
              : code.contains('language') ||
                    code.contains('network') ||
                    code.contains('server')
              // Offline recognition of this language is not on the phone.
              ? (state.allowOnline
                    ? ListenPhase.failed
                    : ListenPhase.needsOnline)
              : code == 'unavailable'
              ? ListenPhase.unavailable
              : ListenPhase.failed,
        );
      },
    );
  }

  Future<void> finish() async {
    await _engine.stopListening();
    if (state.phase == ListenPhase.listening) {
      state = state.copyWith(phase: ListenPhase.done);
    }
  }

  Future<void> cancel() async {
    state = state.copyWith(phase: ListenPhase.idle, words: '');
    await _engine.cancelListening();
  }

  void edit(String words) => state = state.copyWith(words: words);

  Future<void> setAllowOnline(bool enabled) async {
    (await SharedPreferences.getInstance()).setBool(_onlineKey, enabled);
    if (ref.mounted) state = state.copyWith(allowOnline: enabled);
  }

  Future<void> allowOnline() async {
    await setAllowOnline(true);
    await start();
  }

  void reset() => state = state.copyWith(phase: ListenPhase.idle, words: '');

  /// Reads [text] aloud in [language] ("bn" or "en"); false if no voice is installed.
  Future<bool> speak(String text, String language) async {
    await _engine.stopSpeaking();
    final tag = language == 'bn' ? 'bn-BD' : 'en-GB';
    final fallback = language == 'bn' ? 'bn-IN' : 'en-US';
    final voice = await _engine.canSpeak(tag)
        ? tag
        : await _engine.canSpeak(fallback)
        ? fallback
        : null;
    if (voice == null) return false;
    state = state.copyWith(speaking: true);
    await _engine.speak(text, language: voice, rate: state.slow ? 0.35 : 0.5);
    return true;
  }

  Future<void> stopSpeaking() async {
    await _engine.stopSpeaking();
    if (ref.mounted) state = state.copyWith(speaking: false);
  }

  void toggleSlow() => state = state.copyWith(slow: !state.slow);
}

final voiceProvider = NotifierProvider<VoiceController, VoiceState>(
  VoiceController.new,
);
