import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../api/idempotency.dart';
import '../auth/auth.dart';
import '../content/content_repository.dart';
import '../content/models.dart';
import '../settings/settings.dart';

/// `chapter_opened` / `chapter_completed`, as the contract names them.
abstract final class ReadingEventKind {
  static const opened = 'chapter_opened';
  static const completed = 'chapter_completed';
}

/// Records reading for progress: a chapter's opening once per session, and completion
/// when the learner marks it. Events are queued on the device (per learner, deleted at
/// sign-out) and sent in order whenever the server can be reached, so reading offline
/// still counts. Each event keeps the id it was created with; the server stores an id
/// once, so sending it again after a lost response is harmless.
class ReadingRecorder {
  ReadingRecorder({
    required this.api,
    required this.prefs,
    required String? owner,
    this.onSynced,
  }) : _key = owner == null ? null : 'private.$owner.events';

  static const maxQueued = 200;

  final ApiClient? api;
  final SharedPreferences prefs;
  final String? _key;

  /// Called after events reach the server.
  final void Function()? onSynced;
  final _opened = <String>{};
  Future<void>? _flushing;

  List<Map<String, Object?>> get queued {
    final raw = _key == null ? null : prefs.getString(_key);
    if (raw == null) return [];
    try {
      return [for (final e in jsonDecode(raw) as List) asJson(e)];
    } on Object {
      return []; // unreadable queue: start again rather than fail reading
    }
  }

  Future<void> _save(List<Map<String, Object?>> events) async {
    if (_key case final key?) await prefs.setString(key, jsonEncode(events));
  }

  Future<void> _enqueue(String kind, Book book, String chapterId) async {
    final revision = book.revisionId;
    if (api == null || _key == null || revision == null) return;
    final events = queued
      ..add({
        'id': newIdempotencyKey('event'),
        'kind': kind,
        'book_id': book.id,
        'revision_id': revision,
        'chapter_id': chapterId,
      });
    // ponytail: bounded queue drops the oldest; a learner offline for 200 chapter
    // openings loses the earliest, not the app.
    await _save(
      events.length > maxQueued
          ? events.sublist(events.length - maxQueued)
          : events,
    );
  }

  void opened(Book book, String chapterId) {
    if (!_opened.add('${book.revisionId}/$chapterId')) return;
    unawaited(
      _enqueue(ReadingEventKind.opened, book, chapterId).then((_) => flush()),
    );
  }

  /// Queues the completion and tries to send it. True when it reached the server; false
  /// when it is saved on the device and will be sent later.
  Future<bool> completed(Book book, String chapterId) async {
    await _enqueue(ReadingEventKind.completed, book, chapterId);
    await flush();
    return queued.isEmpty;
  }

  /// Sends queued events in order. Stops at the first unreachable-server error and keeps
  /// the rest; an event the server rejects (e.g. its chapter no longer exists) is dropped.
  Future<void> flush() => _flushing ??= _flush().whenComplete(() {
    _flushing = null;
  });

  Future<void> _flush() async {
    final api = this.api;
    if (api == null) return;
    var sent = false;
    while (true) {
      final events = queued;
      if (events.isEmpty) break;
      try {
        await api.post('/v1/learning/events', events.first, (d) => d);
        sent = true;
      } on ApiException catch (e) {
        if (e.retryable ||
            e.code == ApiErrorCode.network ||
            e.code == ApiErrorCode.timeout ||
            e.code == ApiErrorCode.unauthenticated ||
            e.code == ApiErrorCode.cancelled) {
          break; // try again later
        }
      }
      final rest = queued;
      if (rest.isNotEmpty && rest.first['id'] == events.first['id']) {
        await _save(rest.sublist(1));
      }
    }
    if (sent) onSynced?.call();
  }
}

/// Counts deliveries of reading events, so screens showing progress can refresh.
class ReadingSync extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final readingSyncProvider = NotifierProvider<ReadingSync, int>(ReadingSync.new);

final readingRecorderProvider = Provider<ReadingRecorder>((ref) {
  final owner = ref.watch(sessionOwnerProvider);
  final recorder = ReadingRecorder(
    api: ref.watch(usesApiProvider) ? ref.watch(apiClientProvider) : null,
    prefs: ref.read(sharedPreferencesProvider),
    owner: owner,
    onSynced: () => ref.read(readingSyncProvider.notifier).bump(),
  );
  // Anything left from an earlier session goes out as soon as the learner is back.
  unawaited(recorder.flush());
  return recorder;
});
