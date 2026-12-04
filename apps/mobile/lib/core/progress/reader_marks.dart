import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth.dart';
import '../settings/settings.dart';

typedef StoredHighlight = ({int start, int end});

/// Device-local anchors. No textbook text is persisted, and sign-out purges the
/// same private namespace as reading position and catalogue selection.
class ReaderMarks extends Notifier<Map<String, Object?>> {
  String? get _key {
    final owner = ref.read(sessionOwnerProvider);
    return owner == null ? null : 'private.$owner.reader-marks';
  }

  @override
  Map<String, Object?> build() {
    ref.watch(sessionOwnerProvider);
    final key = _key;
    if (key == null) return const {};
    final raw = ref.read(sharedPreferencesProvider).getString(key);
    if (raw == null) return const {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, Object?> ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }

  void toggleBookmark(String revision, String section) {
    final id = bookmarkKey(revision, section);
    _save(id, state.containsKey(id) ? null : true);
  }

  void setHighlight(String revision, String block, StoredHighlight? range) {
    _save(
      highlightKey(revision, block),
      range == null ? null : [range.start, range.end],
    );
  }

  void _save(String id, Object? value) {
    final key = _key;
    if (key == null ||
        (!state.containsKey(id) && value != null && state.length >= 2000)) {
      return;
    }
    final next = {...state};
    if (value == null) {
      next.remove(id);
    } else {
      next[id] = value;
    }
    state = next;
    ref.read(sharedPreferencesProvider).setString(key, jsonEncode(next));
  }
}

String bookmarkKey(String revision, String section) =>
    'bookmark/$revision/$section';
String highlightKey(String revision, String block) =>
    'highlight/$revision/$block';

final readerMarksProvider = NotifierProvider<ReaderMarks, Map<String, Object?>>(
  ReaderMarks.new,
);
