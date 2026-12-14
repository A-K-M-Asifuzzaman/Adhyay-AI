import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth.dart';
import '../settings/settings.dart';
import 'access_policy.dart';
import 'models.dart';
import 'official_books.dart';
import 'offline_library.dart';
import 'pdf_page_renderer.dart';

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

/// Default for existing saved choices that predate edition discovery.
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
    this.editionId,
    this.bookId,
    this.revisionId,
  });

  final int grade;

  /// `bangla` or `english`.
  final String medium;
  final String? subjectId;
  final String? editionId;
  final String? bookId;
  final String? revisionId;

  Map<String, Object?> toJson() => {
    'grade': grade,
    'medium': medium,
    'subject': subjectId,
    'edition': ?editionId,
    'book': ?bookId,
    'revision': ?revisionId,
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
      editionId: json['edition'] as String?,
      bookId: json['book'] as String?,
      revisionId: json['revision'] as String?,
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

/// The catalogue files NCTB's combined Class 9–10 books under Class 9: a Class 10 learner
/// keeps Class 10 as their class and reads those books.
// ponytail: client-side alias; drop it once the catalogue lists those books for Class 10 too.
int catalogueGrade(int grade) => grade == 10 ? 9 : grade;

/// The backend catalogue (Phase 0E contract): grade, medium and edition select the books;
/// the chosen subject picks one of them; every later request pins its revision.
class ApiContentRepository implements ContentRepository {
  ApiContentRepository(
    this._api, {
    required this.selection,
    this.editionId = catalogueEditionId,
    this.library,
    this.onRefused,
    PdfCache? pdfCache,
  }) : _pdfCache = library?.render ?? pdfCache ?? PdfCache.shared;

  final ApiClient _api;
  final CatalogueSelection? selection;
  final String editionId;

  /// Where pages viewed online keep their PDF while it is being rendered.
  final PdfCache _pdfCache;

  /// The learner's downloads, cached PDFs and rights record, which own every withdrawal
  /// (none in a build without storage: then the index below lasts for the session only).
  final OfflineLibrary? library;

  /// Told when the server refuses a revision: whatever depends on it must be cleared.
  final void Function(String revisionId)? onRefused;

  /// revision -> (book, PDF), as read in this session.
  final _pdfOf = <String, (String, String)>{};

  void _remember(String? bookId, String? revisionId, String? sha256) {
    if (bookId == null || revisionId == null || sha256 == null) return;
    _pdfOf[revisionId] = (bookId, sha256);
    library?.ledger.recordPdf(sha256, bookId, revisionId);
  }

  /// When the server refuses a revision (its permission was revoked, ended or narrowed),
  /// every local copy of it is withdrawn and the refusal is reported. Serving it again for
  /// display lifts nothing: a downloaded copy comes back only through a new download that
  /// the server authorizes for offline use.
  Future<T> _checked<T>(String? revisionId, Future<T> Function() read) async {
    try {
      // Bounded end to end: a hanging request never keeps content on screen past it.
      return await withinAccessDeadline(read());
    } on ApiException catch (e) {
      if (revisionId != null &&
          (e.code == ApiErrorCode.notFound ||
              e.code == ApiErrorCode.forbidden)) {
        await refuse(revisionId);
      }
      rethrow;
    }
  }

  /// [revisionId] may no longer be read: the offline library withdraws it (downloads,
  /// their PDFs and PDFs kept for rendering, found on disk), then the refusal is reported.
  Future<void> refuse(String revisionId) async {
    final known = _pdfOf[revisionId];
    if (library case final library?) {
      await library.withdraw(
        revisionId,
        bookId: known?.$1,
        pdfSha256: known?.$2,
      );
    } else if (known != null) {
      await _pdfCache.evict(known.$2);
    }
    onRefused?.call(revisionId);
  }

  /// Whether [revisionId] is still available to this learner, and may be kept offline.
  Future<({bool available, bool offlineCopy})> availability(
    String revisionId,
  ) async {
    final data = (await _api.get(
      '/v1/catalog/revisions/${Uri.encodeComponent(revisionId)}/availability',
      (data) => asJson(data),
    )).data;
    if (data['revision_id'] != revisionId) {
      throw const ApiException(ApiErrorCode.badResponse);
    }
    return (
      available: data['available'] == true,
      offlineCopy: data['offline_copy'] == true,
    );
  }

  /// Deletes the copy of a PDF kept for rendering (a withdrawn download's book).
  Future<bool> evictPdf(String? sha256) => _pdfCache.evict(sha256);

  /// A page or citation of an external book that no longer links its PDF: the PDF is not
  /// part of its permission now, so no copy is kept.
  Future<void> _settle(
    String? bookId,
    String? revisionId,
    String? sha,
    String? kind,
    String? asset,
  ) async {
    if (kind == 'official_pdf' && asset == null) {
      if (await _pdfCache.evict(sha) && sha != null) {
        library?.ledger.forgetPdf(sha);
      }
      return;
    }
    _remember(bookId, revisionId, sha);
  }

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

  Future<List<({String id, int year})>> editions() => _all(
    '/v1/catalog/editions',
    const {},
    (json) => (id: json['id']! as String, year: json['year']! as int),
  );

  Future<List<Book>> booksFor(int grade, String medium, String edition) async {
    final shelf = catalogueGrade(grade);
    final books = await _all('/v1/catalog/books', {
      'grade': shelf,
      'medium': medium,
      'edition_id': edition,
    }, Book.fromJson);
    return [
      for (final b in books)
        if (b.editionId == edition &&
            b.medium == medium &&
            b.grades.contains(shelf) &&
            b.revisionId != null)
          b,
    ];
  }

  Future<PageSearchResults> searchPages(
    Book book,
    String query,
    String? cursor,
  ) => _checked(book.revisionId, () async {
    if (book.revisionId == null) {
      throw const ApiException(ApiErrorCode.badResponse);
    }
    final response = await _api.get(
      _q('/v1/catalog/books/${Uri.encodeComponent(book.id)}/page-search', {
        'revision_id': book.revisionId,
        'q': query,
        'cursor': ?cursor,
      }),
      asJson,
    );
    return (
      items: [
        for (final row in (response.data['items']! as List).map(asJson))
          (
            chapter: row['chapter_id']! as String,
            section: row['section_id']! as String,
            pageLabel: row['printed_page_label']! as String,
          ),
      ],
      next: response.data['next_cursor'] as String?,
    );
  });

  /// Subjects for a grade and medium in this build's edition.
  Future<List<({String id, String title})>> subjects(
    int grade,
    String medium,
    String edition,
  ) => _all(
    '/v1/catalog/subjects',
    {'grade': catalogueGrade(grade), 'medium': medium, 'edition_id': edition},
    (json) => (id: json['id']! as String, title: json['title']! as String),
  );

  @override
  Future<Book> activeBook() => withinAccessDeadline(_activeBook());

  Future<Book> _activeBook() async {
    final choice = selection;
    if (editionId.isEmpty) {
      throw const ApiException(ApiErrorCode.notConfigured);
    }
    if (choice == null || choice.subjectId == null) {
      throw const ApiException(ApiErrorCode.noSelection);
    }
    final books = await booksFor(choice.grade, choice.medium, editionId);
    for (final b in books) {
      _remember(b.id, b.revisionId, b.sourceSha256);
    }
    // The server already filters; re-check so a different edition is never shown in its place.
    for (final b in books) {
      if (b.subjectId == choice.subjectId &&
          (choice.bookId == null || b.id == choice.bookId) &&
          (choice.revisionId == null || b.revisionId == choice.revisionId)) {
        return b;
      }
    }
    throw const ApiException(ApiErrorCode.notFound);
  }

  @override
  Future<List<Chapter>> chapters(String bookId, String? revisionId) => _checked(
    revisionId,
    () async => (await _all(
      '/v1/catalog/books/${Uri.encodeComponent(bookId)}/chapters',
      {'revision_id': revisionId},
      Chapter.fromJson,
    ))..sort((a, z) => a.order.compareTo(z.order)),
  );

  @override
  Future<List<Section>> sections(String chapterId, String? revisionId) =>
      _checked(
        revisionId,
        () => _all(
          '/v1/catalog/chapters/${Uri.encodeComponent(chapterId)}/sections',
          {'revision_id': revisionId},
          Section.fromJson,
        ),
      );

  @override
  Future<SourcePage> page(String pageId, String? revisionId) =>
      _checked(revisionId, () async {
        final page = (await _api.get(
          _q('/v1/catalog/pages/${Uri.encodeComponent(pageId)}', {
            'revision_id': revisionId,
          }),
          (data) => SourcePage.fromJson(asJson(data)),
        )).data;
        await _settle(
          page.bookId,
          page.revisionId,
          page.sourceSha256,
          page.sourceKind,
          page.pdfAssetPath,
        );
        return page;
      });

  @override
  Future<Citation> citation(String citationId, String? revisionId) =>
      _checked(revisionId, () async {
        final cited = (await _api.get(
          _q('/v1/catalog/citations/${Uri.encodeComponent(citationId)}', {
            'revision_id': revisionId,
          }),
          (data) => Citation.fromJson(asJson(data)),
        )).data;
        await _settle(
          cited.bookId,
          cited.revisionId,
          cited.sourceSha256,
          cited.sourceKind,
          cited.pdfAssetPath,
        );
        return cited;
      });

  @override
  Future<Uint8List> sourcePdf(String assetPath) {
    // An official book is read from NCTB's own download (the cache checks its hash).
    if (isOfficialPdf(assetPath)) return fetchOfficialPdf(assetPath);
    // Otherwise server-supplied, so only a path on this API's own catalogue is followed.
    if (!assetPath.startsWith('/v1/catalog/books/')) {
      throw const ApiException(ApiErrorCode.badResponse);
    }
    return _api.getBytes(assetPath);
  }

  @override
  Future<List<GlossaryEntry>> glossary() async => const [];

  /// Every catalogue record needed to read [book]'s exact revision without a connection,
  /// as the server sent it, in one request (`getOfflinePack`). The caller verifies it.
  Future<Map<String, Object?>> offlineRecords(
    Book book, {
    void Function(int done, int total)? progress,
  }) async {
    final revision = book.revisionId;
    if (revision == null) throw const ApiException(ApiErrorCode.noSelection);
    progress?.call(0, 1);
    final pack = (await _api.get(
      _q('/v1/catalog/books/${Uri.encodeComponent(book.id)}/offline', {
        'revision_id': revision,
      }),
      asJson,
    )).data;
    progress?.call(1, 1);
    return pack;
  }
}

/// Bumped whenever access must be checked again: the app resumed, the freshness interval
/// passed, or the server refused a revision. Every catalogue provider watches it, so the
/// whole chain (book, chapters, sections, pages) is fetched again together.
class CatalogueEpoch extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final catalogueEpochProvider = NotifierProvider<CatalogueEpoch, int>(
  CatalogueEpoch.new,
);

/// Revisions the server refused in this session. Answers and citations from them are taken
/// off the screen. Emptied with the learner.
class RefusedRevisions extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    ref.watch(sessionOwnerProvider);
    return const {};
  }

  /// True when [revisionId] was not already refused.
  bool add(String revisionId) {
    if (state.contains(revisionId)) return false;
    state = {...state, revisionId};
    return true;
  }
}

final refusedRevisionsProvider =
    NotifierProvider<RefusedRevisions, Set<String>>(RefusedRevisions.new);

/// Rebuilt when the learner or their class choice changes, which drops every cached
/// catalogue response with it.
final contentRepositoryProvider = Provider<ContentRepository>((ref) {
  ref.watch(sessionOwnerProvider);
  if (ref.watch(usesApiProvider)) {
    final library = ref.watch(offlineLibraryProvider);
    void refused(String revisionId) => Future.microtask(() {
      // Only a newly refused revision refreshes the catalogue, so a refusal that repeats
      // on the refetch cannot loop.
      if (ref.read(refusedRevisionsProvider.notifier).add(revisionId)) {
        ref.read(catalogueEpochProvider.notifier).bump();
      }
    });
    final choice = ref.watch(catalogueSelectionProvider);
    final api = ApiContentRepository(
      ref.watch(apiClientProvider),
      selection: choice,
      editionId: choice?.editionId ?? ref.watch(catalogueEditionProvider),
      library: library,
      onRefused: refused,
    );
    if (library == null) return api;
    // Watching the future (not its value) rebuilds only when a download or removal
    // invalidates the entries, never merely because the read finished.
    return OfflineAwareRepository(
      api,
      library,
      ref.watch(offlineEntriesProvider.future),
      // A copy deleted because its permission ended disappears from the library too.
      onWithdrawn: () => ref.invalidate(offlineEntriesProvider),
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

typedef PageSearchHit = ({String chapter, String section, String pageLabel});

typedef PageSearchResults = ({List<PageSearchHit> items, String? next});

final editionsProvider =
    FutureProvider.autoDispose<List<({String id, int year})>>((ref) async {
      ref.watch(catalogueEpochProvider);
      return await _apiRepository(ref)?.editions() ?? const [];
    });

final catalogueBooksProvider = FutureProvider.autoDispose
    .family<List<Book>, ({int grade, String medium, String edition})>((
      ref,
      filter,
    ) async {
      ref.watch(catalogueEpochProvider);
      return await _apiRepository(
            ref,
          )?.booksFor(filter.grade, filter.medium, filter.edition) ??
          const [];
    });

final editionSubjectsProvider = FutureProvider.autoDispose
    .family<
      List<({String id, String title})>,
      ({int grade, String medium, String edition})
    >((ref, filter) async {
      ref.watch(catalogueEpochProvider);
      return await _apiRepository(
            ref,
          )?.subjects(filter.grade, filter.medium, filter.edition) ??
          const [];
    });

final pageSearchProvider = FutureProvider.autoDispose
    .family<PageSearchResults, ({Book book, String query, String? cursor})>((
      ref,
      key,
    ) async {
      ref.watch(catalogueEpochProvider);
      final api = _apiRepository(ref);
      if (api == null) throw const ApiException(ApiErrorCode.notConfigured);
      return api.searchPages(key.book, key.query, key.cursor);
    });

final gradesProvider = FutureProvider<List<int>>((ref) async {
  ref.watch(catalogueEpochProvider);
  return await _apiRepository(ref)?.grades() ?? const [];
});

final activeBookProvider = FutureProvider<Book>((ref) {
  ref.watch(catalogueEpochProvider);
  return ref.watch(contentRepositoryProvider).activeBook();
});

/// A record id pinned to the revision it was read from.
typedef Pinned = ({String id, String? revision});

final chaptersProvider = FutureProvider.family<List<Chapter>, Pinned>((
  ref,
  key,
) {
  ref.watch(catalogueEpochProvider);
  return ref.watch(contentRepositoryProvider).chapters(key.id, key.revision);
});

final sectionsProvider = FutureProvider.family<List<Section>, Pinned>((
  ref,
  key,
) {
  ref.watch(catalogueEpochProvider);
  return ref.watch(contentRepositoryProvider).sections(key.id, key.revision);
});

/// A page, fetched again whenever it is opened anew (nothing listens once it is closed).
final sourcePageProvider = FutureProvider.autoDispose
    .family<SourcePage, Pinned>((ref, key) {
      ref.watch(catalogueEpochProvider);
      return ref.watch(contentRepositoryProvider).page(key.id, key.revision);
    });

/// The section the reader shows, fetched from the catalogue each time the reader opens it
/// (and again on every refresh), so cached text is never revealed without the server
/// confirming access. The book outline is used only to navigate.
final freshSectionProvider = FutureProvider.autoDispose
    .family<Section, ({String chapter, String section, String? revision})>((
      ref,
      key,
    ) async {
      ref.watch(catalogueEpochProvider);
      final sections = await ref
          .watch(contentRepositoryProvider)
          .sections(key.chapter, key.revision);
      for (final s in sections) {
        if (s.id == key.section) return s;
      }
      throw const ApiException(ApiErrorCode.notFound);
    });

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

/// Riverpod can retain data inside a loading state during an explicit refresh.
extension CurrentAuthorization<T> on AsyncValue<T> {
  AsyncValue<T> get withoutRetainedData =>
      isLoading ? const AsyncLoading() : this;
}

/// Presentation join only. The existing repository remains the authorization authority.
final currentOutlineProvider = Provider<AsyncValue<BookOutline>>((ref) {
  final owner = ref.watch(sessionOwnerProvider);
  final gateway = ref.watch(usesApiProvider)
      ? ref.watch(authGatewayProvider)
      : null;
  final active = ref.watch(activeBookProvider).withoutRetainedData;
  final outline = ref.watch(bookOutlineProvider).withoutRetainedData;
  if (owner == null || (gateway != null && gateway.currentUid != owner)) {
    return const AsyncLoading();
  }
  if (active case AsyncError(:final error, :final stackTrace)) {
    return AsyncError(error, stackTrace);
  }
  if (active.isLoading) return const AsyncLoading();
  if (outline.isLoading || outline.hasError) return outline;
  final book = active.asData?.value;
  final match = outline.asData?.value.book;
  if (book == null ||
      match == null ||
      book.id != match.id ||
      book.revisionId != match.revisionId ||
      book.offlineSince != match.offlineSince) {
    return const AsyncLoading();
  }
  return outline;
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
