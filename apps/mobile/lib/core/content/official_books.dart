import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'content_repository.dart';
import 'models.dart';

/// A row of the public NCTB 2026 catalogue: its title, official page, and whether the AI
/// Teacher may use the book here ([inAiTeacher], decided by the server from current grants).
/// Otherwise Adhyay keeps no part of the book; the learner opens it on nctb.gov.bd.
@immutable
class OfficialBook {
  const OfficialBook(
    this.title,
    this.grade,
    this.subjectFamily,
    this.page, {
    this.inAiTeacher = false,
  });

  factory OfficialBook.fromJson(Map<String, Object?> j) => OfficialBook(
    j['title']! as String,
    j['grade']! as String,
    j['subject_family'] as String?,
    Uri.parse(j['official_page']! as String),
    inAiTeacher: j['availability'] == 'ai_teacher',
  );

  final String title, grade;
  final String? subjectFamily;
  final Uri page;
  final bool inAiTeacher;
}

final officialBooksProvider = FutureProvider.autoDispose<List<OfficialBook>>((
  ref,
) async {
  final selection = ref.watch(catalogueSelectionProvider);
  if (!ref.watch(usesApiProvider) || selection == null) return const [];
  final api = ref.watch(apiClientProvider);
  return (await api.get(
    '/v1/nctb/official-books?grade=${selection.grade}&medium=${selection.medium}',
    (d) => [
      for (final b in asJson(d)['items']! as List)
        OfficialBook.fromJson(asJson(b)),
    ],
  )).data;
});
