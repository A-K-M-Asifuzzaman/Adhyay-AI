import 'package:flutter/foundation.dart';

import '../api/api_client.dart';

/// Contract wire models (contracts/openapi.yaml `1.0.0-draft.1`). Fields marked *proposed*
/// come from the Phase 0C contract draft (revision-scoped sections with ordered blocks) and
/// are optional so that current server responses still parse.

T _req<T>(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is T) return value;
  throw const ApiException(ApiErrorCode.badResponse);
}

Map<String, Object?> asJson(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) return value.cast<String, Object?>();
  throw const ApiException(ApiErrorCode.badResponse);
}

List<T> _list<T>(Object? value, T Function(Map<String, Object?>) parse) =>
    value is List ? [for (final item in value) parse(asJson(item))] : <T>[];

@immutable
class Book {
  const Book({
    required this.id,
    required this.title,
    required this.editionId,
    required this.editionYear,
    required this.grades,
    required this.provenanceStatus,
    required this.rightsStatus,
    this.sourceSha256,
    this.revisionId,
  });

  factory Book.fromJson(Map<String, Object?> json) => Book(
    id: _req(json, 'id'),
    title: _req(json, 'title'),
    editionId: _req(json, 'edition_id'),
    editionYear: _req(json, 'edition_year'),
    grades: [for (final g in _req<List>(json, 'grades')) g as int],
    provenanceStatus: _req(json, 'provenance_status'),
    rightsStatus: _req(json, 'rights_status'),
    sourceSha256: json['source_sha256'] as String?,
    revisionId: json['revision_id'] as String?,
  );

  final String id;
  final String title;
  final String editionId;
  final int editionYear;
  final List<int> grades;
  final String provenanceStatus;
  final String rightsStatus;
  final String? sourceSha256;

  /// *Proposed.* Content revision the citations and PDF belong to.
  final String? revisionId;

  /// Anything not verified as an official source is presented as demonstration content.
  bool get isDemonstration =>
      provenanceStatus != 'verified' || rightsStatus == 'synthetic';
}

@immutable
class Chapter {
  const Chapter({
    required this.id,
    required this.bookId,
    required this.title,
    required this.order,
  });

  factory Chapter.fromJson(Map<String, Object?> json) => Chapter(
    id: _req(json, 'id'),
    bookId: _req(json, 'book_id'),
    title: _req(json, 'title'),
    order: _req(json, 'order'),
  );

  final String id;
  final String bookId;
  final String title;
  final int order;
}

/// *Proposed* structured block. Kinds the client does not know render as an
/// original-page fallback rather than being dropped.
@immutable
class ContentBlock {
  const ContentBlock({
    required this.id,
    required this.kind,
    required this.text,
    required this.sourcePageId,
    required this.citationId,
  });

  factory ContentBlock.fromJson(Map<String, Object?> json) => ContentBlock(
    id: _req(json, 'id'),
    kind: _req(json, 'kind'),
    text: _req(json, 'text'),
    sourcePageId: _req(json, 'source_page_id'),
    citationId: json['citation_id'] as String?,
  );

  static const heading = 'heading';
  static const paragraph = 'paragraph';

  final String id;
  final String kind;
  final String text;
  final String sourcePageId;
  final String? citationId;
}

@immutable
class Section {
  const Section({
    required this.id,
    required this.chapterId,
    required this.title,
    required this.sourcePageIds,
    this.blocks,
  });

  factory Section.fromJson(Map<String, Object?> json) => Section(
    id: _req(json, 'id'),
    chapterId: _req(json, 'chapter_id'),
    title: _req(json, 'title'),
    sourcePageIds: [
      for (final id in _req<List>(json, 'source_page_ids')) id as String,
    ],
    blocks: json['blocks'] == null
        ? null
        : [for (final b in _list(json['blocks'], ContentBlock.fromJson)) b],
  );

  final String id;
  final String chapterId;
  final String title;
  final List<String> sourcePageIds;

  /// Null when the server only offers the original pages for this section.
  final List<ContentBlock>? blocks;
}

@immutable
class SourcePage {
  const SourcePage({
    required this.id,
    required this.bookId,
    required this.editionId,
    required this.originalText,
    required this.provenanceStatus,
    this.pdfPageIndex,
    this.printedPageLabel,
  });

  factory SourcePage.fromJson(Map<String, Object?> json) => SourcePage(
    id: _req(json, 'id'),
    bookId: _req(json, 'book_id'),
    editionId: _req(json, 'edition_id'),
    originalText: _req(json, 'original_text'),
    provenanceStatus: _req(json, 'provenance_status'),
    pdfPageIndex: json['pdf_page_index'] as int?,
    printedPageLabel: json['printed_page_label'] as String?,
  );

  final String id;
  final String bookId;
  final String editionId;
  final String originalText;
  final String provenanceStatus;

  /// Zero-based physical page in the PDF; distinct from the printed label.
  final int? pdfPageIndex;
  final String? printedPageLabel;
}

@immutable
class Citation {
  const Citation({
    required this.id,
    required this.sourcePageId,
    required this.bookId,
    required this.editionId,
    required this.spanStart,
    required this.spanEnd,
    required this.quote,
    required this.verificationStatus,
    this.pdfPageIndex,
    this.printedPageLabel,
  });

  factory Citation.fromJson(Map<String, Object?> json) => Citation(
    id: _req(json, 'id'),
    sourcePageId: _req(json, 'source_page_id'),
    bookId: _req(json, 'book_id'),
    editionId: _req(json, 'edition_id'),
    spanStart: _req(json, 'span_start'),
    spanEnd: _req(json, 'span_end'),
    quote: _req(json, 'quote'),
    verificationStatus: _req(json, 'verification_status'),
    pdfPageIndex: json['pdf_page_index'] as int?,
    printedPageLabel: json['printed_page_label'] as String?,
  );

  static const verifiedExcerpt = 'verified_excerpt';
  static const unverified = 'unverified';

  final String id;
  final String sourcePageId;
  final String bookId;
  final String editionId;

  /// Unicode code-point offsets into the source page's `original_text`.
  final int spanStart;
  final int spanEnd;
  final String quote;

  /// `mock`, `verified_excerpt` or `unverified`. Only `verified_excerpt` is shown as matched.
  final String verificationStatus;
  final int? pdfPageIndex;
  final String? printedPageLabel;

  bool get isVerifiedExcerpt => verificationStatus == verifiedExcerpt;

  Citation withStatus(String status) => Citation(
    id: id,
    sourcePageId: sourcePageId,
    bookId: bookId,
    editionId: editionId,
    spanStart: spanStart,
    spanEnd: spanEnd,
    quote: quote,
    verificationStatus: status,
    pdfPageIndex: pdfPageIndex,
    printedPageLabel: printedPageLabel,
  );
}

@immutable
class Claim {
  const Claim({required this.text, required this.citationIds});

  factory Claim.fromJson(Map<String, Object?> json) => Claim(
    text: _req(json, 'text'),
    citationIds: [
      for (final id in _req<List>(json, 'citation_ids')) id as String,
    ],
  );

  final String text;
  final List<String> citationIds;
}

/// Contract `Answer`: the terminal payload of a tutor turn.
@immutable
class TutorAnswer {
  const TutorAnswer({
    required this.status,
    required this.text,
    required this.claims,
    required this.citations,
    required this.limitations,
  });

  factory TutorAnswer.fromJson(Map<String, Object?> json) => TutorAnswer(
    status: _req(json, 'answer_status'),
    text: _req(json, 'text'),
    claims: _list(json['claims'], Claim.fromJson),
    citations: _list(json['citations'], Citation.fromJson),
    limitations: [
      for (final l in (json['limitations'] as List? ?? [])) l as String,
    ],
  );

  final String status;
  final String text;
  final List<Claim> claims;
  final List<Citation> citations;
  final List<String> limitations;

  /// Grounded or partial answers carry claims; anything else is an abstention.
  bool get hasClaims =>
      (status == 'grounded' || status == 'partial') && claims.isNotEmpty;

  TutorAnswer withCitations(List<Citation> next) => TutorAnswer(
    status: status,
    text: text,
    claims: claims,
    citations: next,
    limitations: limitations,
  );
}

@immutable
class GlossaryEntry {
  const GlossaryEntry(this.term, this.definition);

  final String term;
  final String definition;
}
