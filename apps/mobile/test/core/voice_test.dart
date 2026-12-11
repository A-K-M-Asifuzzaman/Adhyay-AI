// F-03 voice: recording state, cancellation, retry, privacy choice and read-aloud, with a
// fake engine (the phone's recogniser and voices are exercised on devices, not here).
import 'package:adhyay/core/voice/voice.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeEngine implements VoiceEngine {
  List<String> locales = ['en_US', 'bn_BD'];
  final listens = <({String locale, bool onDevice})>[];
  void Function(String, bool)? words;
  void Function(String)? error;
  bool cancelled = false;
  Set<String> voices = {'bn-BD', 'en-US'};
  final spoken = <(String, String, double)>[];
  VoidCallback? done;

  @override
  Future<List<String>> recognitionLocales() async => locales;
  @override
  Future<void> listen({
    required String localeId,
    required bool onDevice,
    required void Function(String words, bool done) onWords,
    required void Function(String code) onError,
  }) async {
    listens.add((locale: localeId, onDevice: onDevice));
    words = onWords;
    error = onError;
  }

  @override
  Future<void> stopListening() async {}
  @override
  Future<void> cancelListening() async => cancelled = true;
  @override
  Future<bool> canSpeak(String language) async => voices.contains(language);
  @override
  Future<void> speak(
    String text, {
    required String language,
    required double rate,
  }) async => spoken.add((text, language, rate));
  @override
  Future<void> stopSpeaking() async {}
  @override
  void onSpeakingDone(VoidCallback done) => this.done = done;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeEngine engine;
  late ProviderContainer c;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    engine = FakeEngine();
    c = ProviderContainer(
      overrides: [voiceEngineProvider.overrideWithValue(engine)],
    );
  });
  tearDown(() => c.dispose());

  test(
    'picks the Bangla recogniser, on the device first, and keeps the words editable',
    () async {
      final voice = c.read(voiceProvider.notifier);
      voice.setLanguage('bn');
      await voice.start();
      expect(engine.listens.single, (locale: 'bn_BD', onDevice: true));
      expect(c.read(voiceProvider).phase, ListenPhase.listening);
      engine.words!('পানিচক্র কী', false);
      expect(c.read(voiceProvider).words, 'পানিচক্র কী');
      engine.words!('পানিচক্র কী?', true);
      expect(c.read(voiceProvider).phase, ListenPhase.done);
      voice.edit('পানিচক্র কাকে বলে?');
      expect(c.read(voiceProvider).words, 'পানিচক্র কাকে বলে?');
    },
  );

  test(
    'offline recognition missing: asks before using the online service, then retries',
    () async {
      final voice = c.read(voiceProvider.notifier);
      await voice.start();
      engine.error!('error_language_unavailable');
      expect(c.read(voiceProvider).phase, ListenPhase.needsOnline);
      await voice.allowOnline();
      expect(engine.listens.last.onDevice, isFalse);
      expect(
        (await SharedPreferences.getInstance()).getBool(
          'voice.allow_online_recognition',
        ),
        isTrue,
      );
    },
  );

  test(
    'a language the phone cannot recognise is reported, not guessed',
    () async {
      engine.locales = ['en_US'];
      final voice = c.read(voiceProvider.notifier);
      voice.setLanguage('bn');
      await voice.start();
      expect(c.read(voiceProvider).phase, ListenPhase.unavailable);
      expect(engine.listens, isEmpty);
    },
  );

  test('cancel, permission and leaving the app stop the microphone', () async {
    final voice = c.read(voiceProvider.notifier);
    await voice.start();
    voice.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(engine.cancelled, isTrue);
    expect(c.read(voiceProvider).phase, ListenPhase.idle);
    await voice.start();
    engine.error!('error_permission');
    expect(c.read(voiceProvider).phase, ListenPhase.denied);
  });

  test(
    'reads aloud with the installed voice, slower on request, and says when none exists',
    () async {
      final voice = c.read(voiceProvider.notifier);
      expect(await voice.speak('সালোকসংশ্লেষণ', 'bn'), isTrue);
      expect(engine.spoken.last.$2, 'bn-BD');
      voice.toggleSlow();
      await voice.speak('Photosynthesis', 'en');
      expect(engine.spoken.last.$2, 'en-US'); // en-GB missing: falls back
      expect(engine.spoken.last.$3, lessThan(0.5));
      engine.voices = {};
      expect(await voice.speak('x', 'bn'), isFalse);
      engine.done!();
      expect(c.read(voiceProvider).speaking, isFalse);
    },
  );

  test('locale choice prefers Bangladesh, then India', () {
    expect(VoiceController.localeFor('bn', ['bn-IN', 'en-US']), 'bn-IN');
    expect(VoiceController.localeFor('bn', ['bn_BD', 'bn_IN']), 'bn_BD');
    expect(VoiceController.localeFor('en', ['fr_FR']), isNull);
  });
}
