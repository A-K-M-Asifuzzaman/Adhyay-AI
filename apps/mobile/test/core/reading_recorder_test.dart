// Reading events are queued on the device and delivered in order when the server can
// be reached (offline reading still counts for progress).
import 'dart:convert';

import 'package:adhyay/core/api/api_client.dart';
import 'package:adhyay/core/progress/reading_recorder.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client_test.dart' show FakeAdapter;
import 'backend_contract_test.dart' show book, json;

class EventServer {
  final received = <Map<String, Object?>>[];
  bool offline = false;
  int rejectNext = 0;

  Future<ResponseBody> handle(RequestOptions o) async {
    if (offline) {
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      );
    }
    if (rejectNext-- > 0) {
      return json({
        'status': 'mock',
        'request_id': 'r',
        'error': {'code': 'not_found', 'retryable': false},
      }, 404);
    }
    received.add((o.data as Map).cast());
    return json({'status': 'mock', 'request_id': 'r', 'data': o.data}, 201);
  }
}

Future<(ReadingRecorder, EventServer, SharedPreferences, List<int>)> make({
  String owner = 'uid-a',
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final server = EventServer();
  final synced = <int>[];
  final recorder = ReadingRecorder(
    api: ApiClient(
      Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000'))
        ..httpClientAdapter = FakeAdapter(server.handle),
    ),
    prefs: prefs,
    owner: owner,
    onSynced: () => synced.add(1),
  );
  return (recorder, server, prefs, synced);
}

void main() {
  test('online: each chapter opening is sent once per session', () async {
    final (recorder, server, _, synced) = await make();
    recorder
      ..opened(book, 'c1')
      ..opened(book, 'c1');
    await recorder.flush();
    await Future<void>.delayed(Duration.zero);
    await recorder.flush();
    expect([for (final e in server.received) e['kind']], ['chapter_opened']);
    expect(server.received.single['revision_id'], book.revisionId);
    expect(recorder.queued, isEmpty);
    expect(synced, isNotEmpty);
  });

  test('offline: events wait on the device, then go in order', () async {
    final (recorder, server, prefs, _) = await make();
    server.offline = true;
    recorder.opened(book, 'c1');
    expect(await recorder.completed(book, 'c1'), isFalse, reason: 'queued');
    expect(server.received, isEmpty);
    expect(recorder.queued, hasLength(2));
    expect(prefs.getKeys(), contains('private.uid-a.events'));

    server.offline = false;
    await recorder.flush();
    expect(
      [for (final e in server.received) e['kind']],
      ['chapter_opened', 'chapter_completed'],
    );
    expect(recorder.queued, isEmpty);
  });

  test('a retried event keeps its id, so the server stores it once', () async {
    final (recorder, server, prefs, _) = await make();
    server.offline = true;
    await recorder.completed(book, 'c1');
    final id = recorder.queued.single['id'];
    server.offline = false;
    await recorder.flush();
    expect(server.received.single['id'], id);
    expect(prefs.getString('private.uid-a.events'), '[]');
  });

  test('an event the server rejects is dropped, the rest still go', () async {
    final (recorder, server, _, _) = await make();
    server.offline = true;
    recorder.opened(book, 'gone');
    await recorder.completed(book, 'c2');
    server
      ..offline = false
      ..rejectNext = 1;
    await recorder.flush();
    expect([for (final e in server.received) e['chapter_id']], ['c2']);
    expect(recorder.queued, isEmpty);
  });

  test('the queue is bounded and keeps the newest', () async {
    final (recorder, server, prefs, _) = await make();
    server.offline = true;
    await prefs.setString(
      'private.uid-a.events',
      jsonEncode([
        for (var i = 0; i < ReadingRecorder.maxQueued; i++)
          {'id': 'event-old-$i', 'kind': 'chapter_opened'},
      ]),
    );
    await recorder.completed(book, 'newest');
    final queued = recorder.queued;
    expect(queued, hasLength(ReadingRecorder.maxQueued));
    expect(queued.first['id'], 'event-old-1');
    expect(queued.last['chapter_id'], 'newest');
  });

  test('each learner has their own queue', () async {
    final (a, server, prefs, _) = await make();
    server.offline = true;
    await a.completed(book, 'c1');
    final b = ReadingRecorder(api: a.api, prefs: prefs, owner: 'uid-b');
    expect(b.queued, isEmpty);
    expect(prefs.getKeys(), {'private.uid-a.events'});
  });

  test('without the backend nothing is queued', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final recorder = ReadingRecorder(api: null, prefs: prefs, owner: 'demo');
    recorder.opened(book, 'c1');
    expect(await recorder.completed(book, 'c1'), isTrue);
    expect(prefs.getKeys(), isEmpty);
  });
}
