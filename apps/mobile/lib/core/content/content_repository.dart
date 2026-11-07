import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth.dart';
import '../settings/settings.dart';
import 'models.dart';
import 'offline_library.dart';

/// Where book content comes from. The demo adapter reads the bundled, self-authored
/// demonstration textbook; the API adapter reads the backend catalogue over Dio. Every
/// request after book discovery pins the book's revision.
abstract interface class ContentRepository {
  Future<Book> activeBook();
  Future<List<Chapter>> chapters(String bookId, String? revisionId);
  Future<List<Section>> sections(String chapterId, String? revisionId);
  Future<SourcePage> page(String pageId, String? revisionId);
  Future<Citation> citation(String citationId, String? revisionId);

  /// The original PDF at a page's or citation's `pdf_asset_path`.
  Future<Uint8List> sourcePdf(String assetPath);

  /// Client-side glossary (the contract has none). Empty when unavailable.
  Future<List<GlossaryEntry>> glossary();
}

/// `--dart-define=ADHYAY_DATA_SOURCE=api` switches to the backend; the default is the
/// bundled demonstration book, which is always labelled as such in the UI.
const dataSource = String.fromEnvironment(
  'ADHYAY_DATA_SOURCE',
  defaultValue: 'demo',
);

/// True when content and the teacher come from the backend (overridable in tests).
final usesApiProvider = Provider<bool>((ref) => dataSource == 'api');

/// The textbook edition this build serves. The contract has no edition discovery, so the
/// edition is deployment configuration (`--dart-define=ADHYAY_EDITION_ID=…`).
const catalogueEditionId = String.fromEnvironment('ADHYAY_EDITION_ID');

final catalogueEditionProvider = Provider<String>((ref) => catalogueEditionId);

/// The learner's class, medium and subject. Books are only ever looked up for exactly this
/// choice; nothing else is substituted when it has no book.
@immutable
class CatalogueSelection {
  const CatalogueSelection({
    required this.grade,
    required this.medium,
    this.subjectId,
  });

  final int grade;

  /// `bangla` or `english`.
  final String medium;
  final String? subjectId;

  Map<String, Object?> toJson() => {
    'grade': grade,
    'medium': medium,
    'subject': subjectId,
  };

  static CatalogueSelection? fromJson(Object? json) {
    if (json is! Map) return null;
    final grade = json['grade'];
    final medium = json['medium'];
    if (grade is! int || medium is! String) return null;
    return CatalogueSelection(
      grade: grade,
      medium: medium,
      subjectId: json['subject'] as String?,
    );
  }
}

/// Saved per learner under `private.<uid>.`, which sign-out deletes.
class CatalogueSelectionController extends Notifier<CatalogueSelection?> {
  String? get _key {
    final owner = ref.read(sessionOwnerProvider);
    return owner == null ? null : 'private.$owner.catalogue';
  }

  @override
  CatalogueSelection? build() {
    ref.watch(sessionOwnerProvider);
    final key = _key;
    final raw = key == null
        ? null
        : ref.read(sharedPreferencesProvider).getString(key);
    try {
      return raw == null ? null : CatalogueSelection.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  void choose(CatalogueSelection selection) {
    state = selection;
    if (_key case final key?) {
      ref
          .read(sharedPreferencesProvider)
          .setString(key, jsonEncode(selection.toJson()));
    }
  }
}

final catalogueSelectionProvider =
    NotifierProvider<CatalogueSelectionController, CatalogueSelection?>(
      CatalogueSelectionController.new,
    );

class DemoBundle {
  DemoBundle(Map<String, Object?> json)
    : book = Book.fromJson(asJson(json['book'])),
      chapters = [
        for (final c in json['chapters']! as List) Chapter.fromJson(asJson(c)),
      ],
      sections = [
        for (final s in json['sections']! as List) Section.fromJson(asJson(s)),
      ],
      pages = {
        for (final p in json['pages']! as List)
          (asJson(p)['id']! as String): SourcePage.fromJson(asJson(p)),
      },
      glossary = [
        for (final g in (json['glossary'] as List? ?? []))
          GlossaryEntry(
            asJson(g)['term']! as String,
            asJson(g)['definition']! as String,
          ),
      ],
      tutor = asJson(json['tutor']) {
    final all = [
      ...json['citations']! as List,
      for (final q in tutor['questions']! as List)
        ...(asJson(asJson(q)['answer'])['citations']! as List),
    ];
    for (final c in all) {
      final citation = Citation.fromJson(asJson(c));
      citations[citation.id] = citation;
    }
  }

  static const jsonAsset = 'assets/demo/demo_textbook.json';
  static const pdfAsset = 'assets/demo/demo_textbook.pdf';

  final Book book;
  final List<Chapter> chapters;
  final List<Section> sections;
  final Map<String, SourcePage> pages;
  final Map<String, Citation> citations = {};
  final List<GlossaryEntry> glossary;
  final Map<String, Object?> tutor;
}

final demoBundleProvider = FutureProvider<DemoBundle>((ref) async {
  final raw = await rootBundle.loadString(DemoBundle.jsonAsset);
  return DemoBundle(asJson(jsonDecode(raw)));
});

class DemoContentRepository implements ContentRepository {
  DemoContentRepository(this._bundle);

  final Future<DemoBundle> Function() _bundle;

  static Never _missing() => throw const ApiException(ApiErrorCode.notFound);

  /// The bundle holds exactly one revision; asking for any other one finds nothing.
  Future<DemoBundle> _at(String? revisionId) async {
    final b = await _bundle();
    if (revisionId != null && revisionId != b.book.revisionId) _missing();
    return b;
  }

  @override
  Future<Book> activeBook() async => (await _bundle()).book;

  @override
  Future<List<Chapter>> chapters(String bookId, String? revisionId) async {
    final b = await _at(revisionId);
    return [
      for (final c in b.chapters)
        if (c.bookId == bookId) c,
    ]..sort((a, z) => a.order.compareTo(z.order));
  }

  @override
  Future<List<Section>> sections(String chapterId, String? revisionId) async =>
      [
        for (final s in (await _at(revisionId)).sections)
          if (s.chapterId == chapterId) s,
      ];

  @override
  Future<SourcePage> page(String pageId, String? revisionId) async =>
      (await _at(revisionId)).pages[pageId] ?? _missing();

  @override
  Future<Citation> citation(String citationId, String? revisionId) async =>
      (await _at(revisionId)).citations[citationId] ?? _missing();

  @override
  Future<Uint8List> sourcePdf(String assetPath) async {
    final data = await rootBundle.load(DemoBundle.pdfAsset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  @override
  Future<List<GlossaryEntry>> glossary() async => (await _bundle()).glossary;
}

/// The backend catalogue (Phase 0E contract): grade, medium and edition select the books;
/// the chosen subject picks one of them; every later request pins its revision.
class ApiContentRepository implements ContentRepository {
  ApiContentRepository(
    this._api, {
    required this.selection,
    this.editionId = catalogueEditionId,
  });

  final ApiClient _api;
  final CatalogueSelection? selection;
  final String editionId;

  static String _q(String path, Map<String, Object?> query) {
    final params = {
      for (final MapEntry(:key, :value) in query.entries)
        if (value != null) key: '$value',
    };
    return params.isEmpty
        ? path
        : '$path?${Uri(queryParameters: params).query}';
  }

  /// Every page of a list endpoint (`cursor`/`next_cursor`).
  Future<List<T>> _all<T>(
    String path,
    Map<String, Object?> query,
    T Function(Map<String, Object?>) parse,
  ) async {
    final items = <T>[];
    String? cursor;
    do {
      final page = await _api.get(
        _q(path, {...query, 'cursor': ?cursor}),
        (data) => asJson(data),
      );
      items.addAll([
        for (final item in (page.data['items'] as List? ?? const []))
          parse(asJson(item)),
      ]);
      cursor = page.data['next_cursor']?.toString();
    } while (cursor != null);
    return items;
  }

  /// Grades the catalogue offers.
  Future<List<int>> grades() =>
      _all('/v1/catalog/grades', const {}, (json) => json['grade']! as int);

  /// Subjects for a grade and medium in this build's edition.
  Future<List<({String id, String title})>> subjects(
    int grade,
    String medium,
  ) => _all(
    '/v1/catalog/subjects',
    {'grade': grade, 'medium': medium, 'edition_id': editionId},
    (json) => (id: json['id']! as String, title: json['title']! as String),
  );

  @override
  Future<Book> activeBook() async {
    final choice = selection;
    if (editionId.isEmpty) {
      throw const ApiException(ApiErrorCode.notConfigured);
    }
    if (choice == null || choice.subjectId == null) {
      throw const ApiException(ApiErrorCode.noSelection);
    }
    final books = await _all('/v1/catalog/books', {
      'grade': choice.grade,
      'medium': choice.medium,
      'edition_id': editionId,
    }, Book.fromJson);
    // The server already filters; re-check so a different edition is never shown in its place.
    for (final b in books) {
      if (b.subjectId == choice.subjectId &&
          b.editionId == editionId &&
          b.medium == choice.medium &&
          b.grades.contains(choice.grade) &&
          b.revisionId != null) {
        return b;
      }
    }
    throw const ApiException(ApiErrorCode.notFound);
  }

  @override
  Future<List<Chapter>> chapters(String bookId, String? revisionId) async =>
      (await _all('/v1/catalog/books/${Uri.encodeComponent(bookId)}/chapters', {
        'revision_id': revisionId,
      }, Chapter.fromJson))..sort((a, z) => a.order.compareTo(z.order));

  @override
  Future<List<Section>> sections(String chapterId, String? revisionId) => _all(
    '/v1/catalog/chapters/${Uri.encodeComponent(chapterId)}/sections',
    {'revision_id': revisionId},
    Section.fromJson,
  );

  @override
  Future<SourcePage> page(String pageId, String? revisionId) async =>
      (await _api.get(
        _q('/v1/catalog/pages/${Uri.encodeComponent(pageId)}', {
          'revision_id': revisionId,
        }),
        (data) => SourcePage.fromJson(asJson(data)),
      )).data;

  @override
  Future<Citation> citation(String citationId, String? revisionId) async =>
      (await _api.get(
        _q('/v1/catalog/citations/${Uri.encodeComponent(citationId)}', {
          'revision_id': revisionId,
        }),
        (data) => Citation.fromJson(asJson(data)),
      )).data;

  @override
  Future<Uint8List> sourcePdf(String assetPath) {
    // Server-supplied, so only a path on this API's own catalogue is followed.
    if (!assetPath.startsWith('/v1/catalog/books/')) {
      throw const ApiException(ApiErrorCode.badResponse);
    }
    return _api.getBytes(assetPath);
  }

  @override
  Future<List<GlossaryEntry>> glossary() async => const [];

  /// Every catalogue record needed to read [book] without a connection, exactly as the
  /// server sent it: the book, its chapters, sections, pages and the citation behind every
  /// block. [progress] counts requests done of those known so far.
  // ponytail: one request per page and citation; a bulk export endpoint for full textbooks.
  Future<Map<String, Object?>> offlineRecords(
    Book book, {
    void Function(int done, int total)? progress,
  }) async {
    final choice = selection;
    final revision = book.revisionId;
    if (choice == null || revision == null) {
      throw const ApiException(ApiErrorCode.noSelection);
    }
    var done = 0, total = 2;
    void step() => progress?.call(++done, total);
    Map<String, Object?> same(Map<String, Object?> json) => json;
    final books = await _all('/v1/catalog/books', {
      'grade': choice.grade,
      'medium': choice.medium,
      'edition_id': editionId,
    }, same);
    final raw = books.where(
      (b) => b['id'] == book.id && b['revision_id'] == revision,
    );
    if (raw.isEmpty) throw const ApiException(ApiErrorCode.notFound);
    step();
    final chapters = await _all(
      '/v1/catalog/books/${Uri.encodeComponent(book.id)}/chapters',
      {'revision_id': revision},
      same,
    );
    step();
    total += chapters.length;
    final sections = <String, Object?>{};
    for (final c in chapters) {
      final id = c['id']! as String;
      sections[id] = await _all(
        '/v1/catalog/chapters/${Uri.encodeComponent(id)}/sections',
        {'revision_id': revision},
        same,
      );
      step();
    }
    final all = [for (final list in sections.values) ...list! as List];
    final pageIds = {
      for (final s in all)
        ...(asJson(s)['source_page_ids']! as List).cast<String>(),
    };
    final citationIds = {
      for (final s in all)
        for (final b in (asJson(s)['blocks'] as List? ?? const []))
          if (asJson(b)['citation_id'] case final String id) id,
    };
    total += pageIds.length + citationIds.length;
    Future<Map<String, Object?>> one(String path) async {
      final value = (await _api.get(
        _q(path, {'revision_id': revision}),
        asJson,
      )).data;
      step();
      return value;
    }

    return {
      'book': raw.first,
      'chapters': chapters,
      'sections': sections,
      'pages': {
        for (final id in pageIds)
          id: await one('/v1/catalog/pages/${Uri.encodeComponent(id)}'),
      },
      'citations': {
        for (final id in citationIds)
          id: await one('/v1/catalog/citations/${Uri.encodeComponent(id)}'),
      },
    };
  }
}

/// Rebuilt when the learner or their class choice changes, which drops every cached
/// catalogue response with it.
final contentRepositoryProvider = Provider<ContentRepository>((ref) {
  ref.watch(sessionOwnerProvider);
  if (ref.watch(usesApiProvider)) {
    final api = ApiContentRepository(
      ref.watch(apiClientProvider),
      selection: ref.watch(catalogueSelectionProvider),
      editionId: ref.watch(catalogueEditionProvider),
    );
    final library = ref.watch(offlineLibraryProvider);
    if (library == null) return api;
    // Watching the future (not its value) rebuilds only when a download or removal
    // invalidates the entries, never merely because the read finished.
    return OfflineAwareRepository(
      api,
      library,
      ref.watch(offlineEntriesProvider.future),
    );
  }
  return DemoContentRepository(() => ref.read(demoBundleProvider.future));
});

ApiContentRepository? _apiRepository(Ref ref) =>
    switch (ref.watch(contentRepositoryProvider)) {
      final ApiContentRepository api => api,
      final OfflineAwareRepository r => r.api,
      _ => null,
    };

final gradesProvider = FutureProvider<List<int>>(
  (ref) async => await _apiRepository(ref)?.grades() ?? const [],
);

final subjectsProvider =
    FutureProvider.family<
      List<({String id, String title})>,
      ({int grade, String medium})
    >(
      (ref, key) async =>
          await _apiRepository(ref)?.subjects(key.grade, key.medium) ??
          const [],
    );

final activeBookProvider = FutureProvider<Book>(
  (ref) => ref.watch(contentRepositoryProvider).activeBook(),
);

/// A record id pinned to the revision it was read from.
typedef Pinned = ({String id, String? revision});

final chaptersProvider = FutureProvider.family<List<Chapter>, Pinned>(
  (ref, key) =>
      ref.watch(contentRepositoryProvider).chapters(key.id, key.revision),
);

final sectionsProvider = FutureProvider.family<List<Section>, Pinned>(
  (ref, key) =>
      ref.watch(contentRepositoryProvider).sections(key.id, key.revision),
);

final sourcePageProvider = FutureProvider.family<SourcePage, Pinned>(
  (ref, key) => ref.watch(contentRepositoryProvider).page(key.id, key.revision),
);

final glossaryProvider = FutureProvider<List<GlossaryEntry>>(
  (ref) => ref.watch(contentRepositoryProvider).glossary(),
);

/// The book outline the Home map, the library and "next section" all read.
typedef BookOutline = ({Book book, List<(Chapter, List<Section>)> chapters});

final bookOutlineProvider = FutureProvider<BookOutline>((ref) async {
  final book = await ref.watch(activeBookProvider.future);
  final chapters = await ref.watch(
    chaptersProvider((id: book.id, revision: book.revisionId)).future,
  );
  return (
    book: book,
    chapters: [
      for (final c in chapters)
        (
          c,
          await ref.watch(
            sectionsProvider((id: c.id, revision: book.revisionId)).future,
          ),
        ),
    ],
  );
});

/// "Try again" for anything built on the catalogue: drops the whole chain, including the
/// failed upstream request, rather than only the provider that showed the error.
void retryCatalogue(WidgetRef ref) {
  ref
    ..invalidate(activeBookProvider)
    ..invalidate(chaptersProvider)
    ..invalidate(sectionsProvider)
    ..invalidate(sourcePageProvider)
    ..invalidate(bookOutlineProvider);
}
