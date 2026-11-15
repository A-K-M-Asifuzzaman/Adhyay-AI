import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth.dart';
import 'models.dart';

/// A citation exactly as the AI Teacher's current answer showed it, with the book that
/// answer was about.
typedef CitedSource = ({Citation cited, Book? book});

/// The citations of the teacher's current answer, published by the tutor so the source
/// page can compare each copy with its canonical record without depending on the tutor.
/// Replaced with every answer, emptied while a new question runs, and discarded when the
/// learner changes.
class CitedSources extends Notifier<Map<String, CitedSource>> {
  @override
  Map<String, CitedSource> build() {
    ref.watch(sessionOwnerProvider);
    return const {};
  }

  void show(TutorAnswer? answer, Book? book) => state = {
    for (final c in answer?.citations ?? const <Citation>[])
      c.id: (cited: c, book: book),
  };
}

final citedSourcesProvider =
    NotifierProvider<CitedSources, Map<String, CitedSource>>(CitedSources.new);
