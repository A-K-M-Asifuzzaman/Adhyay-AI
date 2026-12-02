// Opt-in, like live_isolation_test.dart: --dart-define=ADHYAY_LIVE=true against a local
// API, the Firebase Auth Emulator and a disposable database (ADHYAY_LIVE_DB). The grant is
// revoked in that database, so the refusal the app handles is the backend's own answer,
// not a scripted 404. Self-authored demonstration book; the grant is restored afterwards.
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/features/tutor/application/teacher_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/backend_contract_test.dart' show scope;
import '../features/backend_mode_test.dart' show question;
import '../features/offline_reading_test.dart' show choice;
import 'live_isolation_test.dart'
    show
        EmulatorGateway,
        RealHttp,
        database,
        live,
        requireDisposableDatabase,
        signUp;

Future<void> sql(String statement) async {
  final r = await Process.run('psql', ['-d', database, '-qtAc', statement]);
  if (r.exitCode != 0) throw StateError('${r.stderr}');
}

const revoke =
    "UPDATE source_grants SET revoked_at = now(), revoked_by = 'live test', "
    "revocation_reason = 'S5: backend refusal reaches the app' "
    "WHERE book_id = 'demo-water' AND use = 'student_display' AND revoked_at IS NULL";

const regrant =
    'INSERT INTO source_grants (book_id, source_sha256, use, rights_holder, '
    'evidence_reference, effective_from, audience, full_page_display, pdf_download, '
    "offline_packs, recorded_by) SELECT book_id, source_sha256, 'student_display', "
    "'Adhyay project team (self-authored content)', 'live test: restored after S5', "
    "now(), 'all_learners', true, false, false, 'live test' FROM source_revisions "
    "WHERE id = 'demo-water-r1' AND NOT EXISTS (SELECT 1 FROM source_grants "
    "WHERE book_id = 'demo-water' AND use = 'student_display' AND revoked_at IS NULL)";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (live) setUpAll(requireDisposableDatabase);

  test(
    'S5 live: a grant revoked on the server is refused by the app, everywhere',
    () => HttpOverrides.runWithHttpOverrides(() async {
      SharedPreferences.setMockInitialValues({});
      final gateway = EmulatorGateway()..use(await signUp());
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          usesApiProvider.overrideWithValue(true),
          authGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(() => sql(regrant));
      container.listen(teacherProvider, (_, _) {});
      await container.read(authUserProvider.future);

      final api = ApiContentRepository(
        container.read(apiClientProvider),
        selection: choice,
        editionId: scope.book.editionId,
      );
      final book = await api.activeBook();
      final chapter = (await api.chapters(book.id, book.revisionId)).first;
      expect(await api.sections(chapter.id, book.revisionId), isNotEmpty);
      expect((await api.availability(book.revisionId!)).available, isTrue);

      // A grounded answer from the real server, on screen.
      final teacher = container.read(teacherProvider.notifier)
        ..setDraft(question)
        ..send(scope);
      for (var i = 0; i < 200; i++) {
        if (container.read(teacherProvider).turn is TurnAnswered) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(container.read(teacherProvider).turn, isA<TurnAnswered>());

      // While permitted, the server's replay keeps the answer (the success path).
      await teacher.reverify();
      expect(container.read(teacherProvider).turn, isA<TurnAnswered>());

      // The rights holder's permission ends, recorded on the server.
      await sql(revoke);

      Matcher refusedByServer = throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', ApiErrorCode.notFound)
            .having((e) => e.statusCode, 'status', 404)
            .having((e) => e.serverUnreachable, 'unreachable', isFalse),
      );
      await expectLater(
        api.sections(chapter.id, book.revisionId),
        refusedByServer,
      );
      await expectLater(api.activeBook(), throwsA(isA<ApiException>()));
      final availability = await api.availability(book.revisionId!);
      expect(
        (availability.available, availability.offlineCopy),
        (false, false),
      );
      // The answer is replayed by the server under today's terms: refused, taken down.
      await teacher.reverify();
      expect(container.read(teacherProvider).turn, isA<TurnIdle>());
    }, RealHttp()),
    skip: !live,
  );
}
