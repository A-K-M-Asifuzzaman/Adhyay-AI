import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'content_repository.dart';
import 'models.dart';

/// A row of the public NCTB 2026 catalogue: its title and official page. Adhyay keeps no
/// part of the book; the learner opens it on nctb.gov.bd.
@immutable
class OfficialBook {
  const OfficialBook(this.title, this.grade, this.subjectFamily, this.page);

  factory OfficialBook.fromJson(Map<String, Object?> j) => OfficialBook(
    j['title']! as String,
    j['grade']! as String,
    j['subject_family'] as String?,
    Uri.parse(j['official_page']! as String),
  );

  final String title, grade;
  final String? subjectFamily;
  final Uri page;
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
