// Opt-in: runs only with --dart-define=ADHYAY_LIVE=true against the local Phase 0E stack
// (FastAPI on 127.0.0.1:8000, Firebase Auth Emulator on 127.0.0.1:9099, database
// adhyay_phase0e_live). Real emulator tokens, a really disabled account, real HTTP; what
// the server persisted is read back from PostgreSQL (read-only `psql`).
import 'dart:async';
import 'dart:io';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/auth/auth.dart';
import 'package:adhyay/core/content/content_repository.dart';
import 'package:adhyay/core/content/pdf_page_renderer.dart';
import 'package:adhyay/core/settings/settings.dart';
import 'package:adhyay/features/tutor/application/teacher_controller.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/backend_contract_test.dart' show scope;

const live = bool.fromEnvironment('ADHYAY_LIVE');
const auth = 'http://127.0.0.1:9099';

/// The database the server under test uses; a disposable copy can be named instead.
const database = String.fromEnvironment(
  'ADHYAY_LIVE_DB',
  defaultValue: 'adhyay_phase0e_live',
);

class RealHttp extends HttpOverrides {}

final wire = Dio();

Future<Map<String, dynamic>>
signUp() async => (await wire.post<Map<String, dynamic>>(
  '$auth/identitytoolkit.googleapis.com/v1/accounts:signUp?key=emulator-only',
  data: {'returnSecureToken': true},
)).data!;

Future<void> disable(String uid) => wire.post<Object?>(
  '$auth/identitytoolkit.googleapis.com/v1/projects/demo-adhyay-local/accounts:update',
  data: {'localId': uid, 'disableUser': true},
  options: Options(headers: {'Authorization': 'Bearer owner'}),
);

/// QA-01 L03: these tests write to [database] with psql (grant revocation, row checks), so
/// it must be a disposable database: named `adhyay_*test*` or `adhyay_*_live`, not an
/// instructor, demo or development database, and marked with the disposable-test comment
/// (`python -m services.api.tests.db_safety mark --erase-everything-in <url>` or
/// `COMMENT ON DATABASE <db> IS 'adhyay-disposable-test-database'`).
Future<void> requireDisposableDatabase() async {
  final name = RegExp(r'^adhyay_[a-z0-9_]*(test|_live)[a-z0-9_]*$');
  final deny = RegExp(
    r'^adhyay_(instructor|demo|dev|prod|production|books)([_a-z0-9]*)?$',
  );
  if (!name.hasMatch(database) || deny.hasMatch(database)) {
    throw StateError(
      'ADHYAY_LIVE_DB=$database is not a disposable test database name',
    );
  }
  final r = await Process.run('psql', [
    '-d',
    database,
    '-tAc',
    "SELECT shobj_description(oid, 'pg_database') FROM pg_database "
        'WHERE datname = current_database()',
  ]);
  if (r.exitCode != 0 ||
      '${r.stdout}'.trim() != 'adhyay-disposable-test-database') {
    throw StateError(
      'ADHYAY_LIVE_DB=$database is not marked as a disposable test database; refusing',
    );
  }
}

/// Rows the server saved, read directly from PostgreSQL.
Future<int> rows(String sql) async {
  final r = await Process.run('psql', ['-d', database, '-tAc', sql]);
  if (r.exitCode != 0) throw StateError('${r.stderr}');
  return int.parse('${r.stdout}'.trim());
}

/// Emulator accounts as the app would see them. The first token of each account is
/// deliberately stale, so the first request gets a real 401 and a real refresh.
class EmulatorGateway implements AuthGateway {
  final _changes = StreamController<AuthUser?>.broadcast();
  final _tokens = <String, String>{};
  final _refreshed = <String>{};
  String? _current;
  Completer<void>? tokenGate;

  void use(Map<String, dynamic> account) {
    final uid = account['localId'] as String;
    _tokens[uid] = account['idToken'] as String;
    _current = uid;
    _changes.add(AuthUser(uid: uid));
  }

  @override
  String? get currentUid => _current;

  @override
  Stream<AuthUser?> userChanges() async* {
    yield _current == null ? null : AuthUser(uid: _current!);
    yield* _changes.stream;
  }

  @override
  Future<IdToken> idToken({bool forceRefresh = false}) async {
    final uid = _current;
    if (uid == null) throw const ApiException(ApiErrorCode.unauthenticated);
    if (forceRefresh) _refreshed.add(uid);
    await tokenGate?.future;
    return (
      uid: uid,
      token: _refreshed.contains(uid) ? _tokens[uid]! : 'stale-$uid',
    );
  }

  @override
  Future<void> signIn(String email, String password) async {}
  @override
  Future<void> createAccount(String email, String password) async {}
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Future<void> signOut() async {
    _current = null;
    _changes.add(null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (live) setUpAll(requireDisposableDatabase);
  late EmulatorGateway gateway;
  late ProviderContainer container;

  Future<void> start() async {
    SharedPreferences.setMockInitialValues({});
    gateway = EmulatorGateway()..use(await signUp());
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        usesApiProvider.overrideWithValue(true),
        authGatewayProvider.overrideWithValue(gateway),
      ],
    );
    container.listen(authUserProvider, (_, _) {});
    container.listen(teacherProvider, (_, _) {});
    await container.read(authUserProvider.future);
  }

  Future<void> settleUntil(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  test(
    'F01 live: after A refreshed, disabled B cannot write through A\'s token',
    () => HttpOverrides.runWithHttpOverrides(() async {
      await start();
      final clientA = container.read(apiClientProvider);
      await clientA.get(
        '/v1/catalog/grades',
        (x) => x,
      ); // Real 401 -> A's real token.

      final b = await signUp();
      await disable(b['localId'] as String);
      gateway.use(b);
      await pumpEventQueue();

      final key = 'phase0g-live-${DateTime.now().microsecondsSinceEpoch}';
      final body = {'scope': scope.toJson(), 'mode': 'explain'};
      Matcher refused = throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'unauthenticated'),
      );
      // The old client was closed when the account changed: it fails before sending.
      await expectLater(
        clientA.post(
          '/v1/tutor/sessions',
          body,
          (x) => x,
          headers: {'Idempotency-Key': '$key-old-client'},
        ),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        container
            .read(apiClientProvider)
            .post(
              '/v1/tutor/sessions',
              body,
              (x) => x,
              headers: {'Idempotency-Key': '$key-b'},
            ),
        refused,
      );
      expect(
        await rows(
          "select count(*) from tutor_sessions where idempotency_key like '$key%'",
        ),
        0,
        reason: 'nothing was saved under any identity',
      );
      container.dispose();
    }, RealHttp()),
    skip: !live,
  );

  test(
    'F04 live: Stop before dispatch saves nothing; Stop after acceptance saves once',
    () => HttpOverrides.runWithHttpOverrides(() async {
      await start();
      final teacher = container.read(teacherProvider.notifier);
      final uid = gateway.currentUid!;
      String turnKey() => switch (container.read(teacherProvider).turn) {
        TurnFailed(:final attempt) ||
        TurnSending(:final attempt) => attempt.turnKey,
        _ => '',
      };

      // While waiting for the auth token.
      gateway.tokenGate = Completer<void>();
      teacher
        ..setDraft('Describe the two changes of state.')
        ..send(scope);
      await pumpEventQueue();
      teacher.cancel();
      final stoppedEarly = turnKey();
      gateway.tokenGate!.complete();
      gateway.tokenGate = null;
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(
        await rows(
          "select count(*) from tutor_sessions where owner_uid = '$uid'",
        ),
        0,
      );
      expect(
        await rows(
          "select count(*) from tutor_turns where idempotency_key = '$stoppedEarly'",
        ),
        0,
      );

      // In the same moment as Send (the session already exists by then).
      teacher
        ..setDraft('What is condensation?')
        ..send(scope);
      await settleUntil(
        () => container.read(teacherProvider).turn is! TurnSending,
      );
      teacher
        ..setDraft('What does evaporation do?')
        ..send(scope);
      final sameMoment = turnKey();
      teacher.cancel();
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(
        await rows(
          "select count(*) from tutor_turns where idempotency_key = '$sameMoment'",
        ),
        0,
      );

      // After acceptance: Stop on the first streamed stage (the turn is saved by then),
      // from a listener, so the fast local server cannot finish first.
      var stopped = '';
      final sub = container.listen(teacherProvider, (_, next) {
        if (next.turn case TurnSending(
          :final attempt,
          :final stage?,
        ) when stopped.isEmpty) {
          stopped = attempt.turnKey;
          expect(stage, isNotEmpty);
          teacher.cancel();
        }
      });
      teacher
        ..setDraft('Describe the two changes of state.')
        ..send(scope);
      await settleUntil(
        () => container.read(teacherProvider).turn is TurnFailed,
      );
      sub.close();
      final state = container.read(teacherProvider).turn as TurnFailed;
      expect(state.attempt.turnKey, stopped);
      expect(
        state.attempt.eventsPath,
        isNotNull,
        reason: 'stopped after acceptance',
      );
      final accepted = stopped;
      teacher.retry();
      await settleUntil(
        () => container.read(teacherProvider).turn is TurnAnswered,
      );
      expect(container.read(teacherProvider).turn, isA<TurnAnswered>());
      expect(
        await rows(
          "select count(*) from tutor_turns where idempotency_key = '$accepted'",
        ),
        1,
      );
      container.dispose();
    }, RealHttp()),
    skip: !live,
  );

  test(
    'F03 live: concurrent cold renders download the real PDF into one verified file',
    () => HttpOverrides.runWithHttpOverrides(() async {
      await start();
      final client = container.read(apiClientProvider);
      final repo = container.read(contentRepositoryProvider);
      final page = await client.get(
        '/v1/catalog/pages/demo-r1-page-1?revision_id=demo-water-r1',
        (d) => d as Map,
      );
      final sha = page.data['source_sha256'] as String;
      final path = page.data['pdf_asset_path'] as String;
      final dir = Directory.systemTemp.createTempSync('adhyay-live-pdf');
      addTearDown(() => dir.deleteSync(recursive: true));
      final cache = PdfCache(dir);
      var downloads = 0;
      final files = await Future.wait([
        for (var i = 0; i < 4; i++)
          cache.file(sha, () {
            downloads++;
            return repo.sourcePdf(path);
          }),
      ]);
      expect(downloads, 1);
      expect(files.map((f) => f.path).toSet(), hasLength(1));
      expect(sha256.convert(files.first.readAsBytesSync()).toString(), sha);
      expect(dir.listSync(), hasLength(1), reason: 'no temporary files left');
      container.dispose();
    }, RealHttp()),
    skip: !live,
  );
}
