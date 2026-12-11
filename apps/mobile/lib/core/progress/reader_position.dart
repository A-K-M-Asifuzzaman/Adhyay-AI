import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth.dart';
import '../../../core/settings/settings.dart';

/// Where the learner stopped reading: the section and its scroll offset.
@immutable
class ReaderPosition {
  const ReaderPosition({
    required this.chapterId,
    required this.sectionId,
    this.offset = 0,
  });

  final String chapterId;
  final String sectionId;
  final double offset;

  String get location => '/learn/chapter/$chapterId/section/$sectionId';
}

/// Saved per learner under `private.<owner>.`, which sign-out deletes; rebuilt when the
/// learner changes so one account never resumes another's place.
class ReaderPositionController extends Notifier<ReaderPosition?> {
  String? get _key {
    final owner = ref.read(sessionOwnerProvider);
    return owner == null ? null : 'private.$owner.reader';
  }

  @override
  ReaderPosition? build() {
    ref.watch(sessionOwnerProvider);
    final key = _key;
    final raw = key == null
        ? null
        : ref.read(sharedPreferencesProvider).getString(key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      return ReaderPosition(
        chapterId: json['chapter']! as String,
        sectionId: json['section']! as String,
        offset: (json['offset'] as num?)?.toDouble() ?? 0,
      );
    } on Object {
      return null; // A corrupt record only loses the bookmark, never the app.
    }
  }

  void save(ReaderPosition position) {
    state = position;
    final key = _key;
    if (key == null) return;
    ref
        .read(sharedPreferencesProvider)
        .setString(
          key,
          jsonEncode({
            'chapter': position.chapterId,
            'section': position.sectionId,
            'offset': position.offset,
          }),
        );
  }
}

final readerPositionProvider =
    NotifierProvider<ReaderPositionController, ReaderPosition?>(
      ReaderPositionController.new,
    );
