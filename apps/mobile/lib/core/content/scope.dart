import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth.dart';
import 'content_repository.dart';
import 'models.dart';

/// A curriculum scope: what the teacher may search and what a practice set covers. Mirrors contract `Scope`: one exact book revision and the
/// chapters within it (the server requires at least one).
@immutable
class TutorScope {
  const TutorScope({
    required this.book,
    required this.chapter,
    required this.grade,
    this.pageId,
  });

  final Book book;
  final Chapter chapter;
  final int grade;
  final String? pageId;

  /// Answers are asked for in the book's own language, not the interface language.
  String get language => book.medium == 'english' ? 'en' : 'bn';

  Map<String, Object?> toJson() => {
    'grade': grade,
    'medium': book.medium ?? 'bangla',
    'track': book.track ?? 'general_secondary',
    'edition_id': book.editionId,
    'book_id': book.id,
    'revision_id': ?book.revisionId,
    'chapter_ids': [chapter.id],
    'page_id': ?pageId,
  };

  List<Object?> get _identity => [
    grade,
    book.medium,
    book.track,
    book.editionId,
    book.id,
    book.revisionId,
    chapter.id,
    pageId,
  ];

  @override
  bool operator ==(Object other) =>
      other is TutorScope && listEquals(other._identity, _identity);

  @override
  int get hashCode => Object.hashAll(_identity);
}

/// The scope for a chapter of the active book, in the learner's chosen class.
TutorScope scopeFor(
  WidgetRef ref,
  Book book,
  Chapter chapter, {
  String? pageId,
}) => TutorScope(
  pageId: pageId,
  book: book,
  chapter: chapter,
  grade: ref.read(catalogueSelectionProvider)?.grade ?? book.grades.first,
);

/// The chapter the learner last chose to ask about from outside the AI Teacher (Home,
/// the reader). The teacher starts from it and follows later changes.
typedef ReaderQuestion = ({TutorScope scope, String? draft});

class AskAbout extends Notifier<ReaderQuestion?> {
  @override
  ReaderQuestion? build() {
    ref.watch(sessionOwnerProvider);
    return null;
  }

  /// Held in memory only. A selected passage does not send a tutor turn.
  void ask(TutorScope scope, {String? question}) =>
      state = (scope: scope, draft: question);
}

final askAboutProvider = NotifierProvider<AskAbout, ReaderQuestion?>(
  AskAbout.new,
);
