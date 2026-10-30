import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'models.dart';

/// Where book content comes from. The demo adapter reads the bundled, self-authored
/// demonstration textbook; the API adapter reads the same contract shapes over Dio.
abstract interface class ContentRepository {
  Future<Book> activeBook();
  Future<List<Chapter>> chapters(String bookId);
  Future<List<Section>> sections(String chapterId);
  Future<SourcePage> page(String pageId);
  Future<Citation> citation(String citationId);
  Future<Uint8List> sourcePdf(Book book);

  /// Client-side glossary (proposed; the contract has none yet). Empty when unavailable.
  Future<List<GlossaryEntry>> glossary();
}

/// `--dart-define=ADHYAY_DATA_SOURCE=api` switches to the backend; the default is the
/// bundled demonstration book, which is always labelled as such in the UI.
const dataSource = String.fromEnvironment(
  'ADHYAY_DATA_SOURCE',
  defaultValue: 'demo',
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

  @override
  Future<Book> activeBook() async => (await _bundle()).book;

  @override
  Future<List<Chapter>> chapters(String bookId) async {
    final b = await _bundle();
    return [
      for (final c in b.chapters)
        if (c.bookId == bookId) c,
    ]..sort((a, z) => a.order.compareTo(z.order));
  }

  @override
  Future<List<Section>> sections(String chapterId) async => [
    for (final s in (await _bundle()).sections)
      if (s.chapterId == chapterId) s,
  ];

  @override
  Future<SourcePage> page(String pageId) async =>
      (await _bundle()).pages[pageId] ?? _missing();

  @override
  Future<Citation> citation(String citationId) async =>
      (await _bundle()).citations[citationId] ?? _missing();

  @override
  Future<Uint8List> sourcePdf(Book book) async {
    final data = await rootBundle.load(DemoBundle.pdfAsset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  @override
  Future<List<GlossaryEntry>> glossary() async => (await _bundle()).glossary;
}

/// Catalogue routes from contract `1.0.0-draft.1`, plus the proposed source PDF route.
class ApiContentRepository implements ContentRepository {
  ApiContentRepository(this._api, {this.grade = 7, this.medium = 'bangla'});

  final ApiClient _api;

  /// Until class selection exists (sign-in slice), the active book is the first book for
  /// this grade and medium.
  final int grade;
  final String medium;

  List<T> _items<T>(Object? data, T Function(Map<String, Object?>) parse) => [
    for (final item in (asJson(data)['items'] as List? ?? const []))
      parse(asJson(item)),
  ];

  @override
  Future<Book> activeBook() async {
    final books = await _api.get(
      '/v1/catalog/books?grade=$grade&medium=$medium',
      (data) => _items(data, Book.fromJson),
    );
    if (books.data.isEmpty) throw const ApiException(ApiErrorCode.notFound);
    return books.data.first;
  }

  @override
  Future<List<Chapter>> chapters(String bookId) async => (await _api.get(
    '/v1/catalog/books/${Uri.encodeComponent(bookId)}/chapters',
    (data) => _items(data, Chapter.fromJson),
  )).data;

  @override
  Future<List<Section>> sections(String chapterId) async => (await _api.get(
    '/v1/catalog/chapters/${Uri.encodeComponent(chapterId)}/sections',
    (data) => _items(data, Section.fromJson),
  )).data;

  @override
  Future<SourcePage> page(String pageId) async => (await _api.get(
    '/v1/catalog/pages/${Uri.encodeComponent(pageId)}',
    (data) => SourcePage.fromJson(asJson(data)),
  )).data;

  @override
  Future<Citation> citation(String citationId) async => (await _api.get(
    '/v1/catalog/citations/${Uri.encodeComponent(citationId)}',
    (data) => Citation.fromJson(asJson(data)),
  )).data;

  @override
  Future<Uint8List> sourcePdf(Book book) => _api.getBytes(
    '/v1/catalog/books/${Uri.encodeComponent(book.id)}/source.pdf',
    query: {'revision_id': ?book.revisionId},
  );

  @override
  Future<List<GlossaryEntry>> glossary() async => const [];
}

final contentRepositoryProvider = Provider<ContentRepository>((ref) {
  if (dataSource == 'api') {
    return ApiContentRepository(ref.watch(apiClientProvider));
  }
  return DemoContentRepository(() => ref.read(demoBundleProvider.future));
});

final activeBookProvider = FutureProvider<Book>(
  (ref) => ref.watch(contentRepositoryProvider).activeBook(),
);

final chaptersProvider = FutureProvider.family<List<Chapter>, String>(
  (ref, bookId) => ref.watch(contentRepositoryProvider).chapters(bookId),
);

final sectionsProvider = FutureProvider.family<List<Section>, String>(
  (ref, chapterId) => ref.watch(contentRepositoryProvider).sections(chapterId),
);

final sourcePageProvider = FutureProvider.family<SourcePage, String>(
  (ref, pageId) => ref.watch(contentRepositoryProvider).page(pageId),
);

final glossaryProvider = FutureProvider<List<GlossaryEntry>>(
  (ref) => ref.watch(contentRepositoryProvider).glossary(),
);

/// The book outline the Home map, the library and "next section" all read.
typedef BookOutline = ({Book book, List<(Chapter, List<Section>)> chapters});

final bookOutlineProvider = FutureProvider<BookOutline>((ref) async {
  final book = await ref.watch(activeBookProvider.future);
  final chapters = await ref.watch(chaptersProvider(book.id).future);
  return (
    book: book,
    chapters: [
      for (final c in chapters)
        (c, await ref.watch(sectionsProvider(c.id).future)),
    ],
  );
});
