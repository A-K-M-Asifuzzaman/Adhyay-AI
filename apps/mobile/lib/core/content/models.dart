import 'package:flutter/foundation.dart';

import '../api/api_client.dart';

/// Contract wire models (`1.0.0-draft.1`, as bound by the Phase 0E integration contract).
/// Source-locator fields parse as optional so older fixtures still decode, but evidence is
/// only ever treated as matched when every one of them is present and agrees.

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
    this.subjectId,
    this.medium,
    this.track,
    this.sourceSha256,
    this.revisionId,
    this.offlineSince,
  });

  factory Book.fromJson(Map<String, Object?> json) => Book(
    id: _req(json, 'id'),
    title: _req(json, 'title'),
    editionId: _req(json, 'edition_id'),
    editionYear: _req(json, 'edition_year'),
    grades: [for (final g in _req<List>(json, 'grades')) g as int],
    provenanceStatus: _req(json, 'provenance_status'),
    rightsStatus: _req(json, 'rights_status'),
    subjectId: json['subject_id'] as String?,
    medium: json['medium'] as String?,
    track: json['track'] as String?,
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
  final String? subjectId;

  /// `bangla` or `english`: the language the book is written in.
  final String? medium;
  final String? track;
  final String? sourceSha256;

  /// Immutable content revision; pinned on every later catalogue request.
  final String? revisionId;

  /// Set when this is a downloaded copy shown because the catalogue could not be reached:
  /// when it was downloaded.
  final DateTime? offlineSince;

  Book asOfflineCopy(DateTime downloadedAt) => Book(
    id: id,
    title: title,
    editionId: editionId,
    editionYear: editionYear,
    grades: grades,
    provenanceStatus: provenanceStatus,
    rightsStatus: rightsStatus,
    subjectId: subjectId,
    medium: medium,
    track: track,
    sourceSha256: sourceSha256,
    revisionId: revisionId,
    offlineSince: downloadedAt,
  );

  /// An official source can have unverified OCR without being a demonstration book.
  bool get isDemonstration =>
      provenanceStatus == 'mock' || rightsStatus == 'synthetic';
}

@immutable
class Chapter {
  const Chapter({
    required this.id,
    required this.bookId,
    required this.title,
    required this.order,
    this.revisionId,
    this.hasPracticeQuestions,
  });

  factory Chapter.fromJson(Map<String, Object?> json) => Chapter(
    id: _req(json, 'id'),
    bookId: _req(json, 'book_id'),
    title: _req(json, 'title'),
    order: _req(json, 'order'),
    revisionId: json['revision_id'] as String?,
    hasPracticeQuestions: json['has_practice_questions'] as bool?,
  );

  final String id;
  final String bookId;
  final String title;
  final int order;
  final String? revisionId;
  final bool? hasPracticeQuestions;
}

/// Structured block. The contract defines `heading`, `paragraph` and `pdf_fallback`; any
/// other kind renders as its original page rather than being dropped.
@immutable
class ContentBlock {
  const ContentBlock({
    required this.id,
    required this.kind,
    required this.text,
    required this.sourcePageId,
    required this.citationId,
    this.order = 0,
  });

  factory ContentBlock.fromJson(Map<String, Object?> json) => ContentBlock(
    id: _req(json, 'id'),
    kind: _req(json, 'kind'),
    text: _req(json, 'text'),
    sourcePageId: _req(json, 'source_page_id'),
    citationId: json['citation_id'] as String?,
    order: json['order'] as int? ?? 0,
  );

  static const heading = 'heading';
  static const paragraph = 'paragraph';

  /// Server reading order.
  final int order;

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
    this.revisionId,
    this.attribution,
    this.sourceKind,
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
        : (_list(json['blocks'], ContentBlock.fromJson)
            ..sort((a, b) => a.order.compareTo(b.order))),
    revisionId: json['revision_id'] as String?,
    attribution: json['attribution'] as String?,
    sourceKind: json['source_kind'] as String?,
  );

  final String id;
  final String chapterId;
  final String title;
  final List<String> sourcePageIds;
  final String? revisionId;

  /// Credit the rights holder requires beside this text, exactly as the server sent it.
  final String? attribution;

  /// `synthetic_fixture` (self-authored demonstration) or `official_pdf`.
  final String? sourceKind;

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
    this.revisionId,
    this.textSha256,
    this.sourceSha256,
    this.pdfAssetPath,
    this.attribution,
    this.sourceKind,
  });

  factory SourcePage.fromJson(Map<String, Object?> json) => SourcePage(
    id: _req(json, 'id'),
    bookId: _req(json, 'book_id'),
    editionId: _req(json, 'edition_id'),
    originalText: _req(json, 'original_text'),
    provenanceStatus: _req(json, 'provenance_status'),
    pdfPageIndex: json['pdf_page_index'] as int?,
    printedPageLabel: json['printed_page_label'] as String?,
    revisionId: json['revision_id'] as String?,
    textSha256: json['text_sha256'] as String?,
    sourceSha256: json['source_sha256'] as String?,
    pdfAssetPath: json['pdf_asset_path'] as String?,
    attribution: json['attribution'] as String?,
    sourceKind: json['source_kind'] as String?,
  );

  final String id;
  final String bookId;
  final String editionId;
  final String originalText;
  final String? attribution;
  final String? sourceKind;
  final String provenanceStatus;

  /// Zero-based physical page in the PDF; distinct from the printed label.
  final int? pdfPageIndex;
  final String? printedPageLabel;
  final String? revisionId;

  /// SHA-256 of [originalText] as UTF-8.
  final String? textSha256;

  /// SHA-256 of the whole original PDF this page belongs to.
  final String? sourceSha256;

  /// Server path of that PDF (`/v1/catalog/books/{id}/source.pdf?revision_id=…`). The
  /// server leaves it out when the book's permission does not include the PDF.
  final String? pdfAssetPath;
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
    this.sourceChunkId,
    this.revisionId,
    this.sourceSha256,
    this.pageTextSha256,
    this.pdfAssetPath,
    this.attribution,
    this.sourceKind,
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
    sourceChunkId: json['source_chunk_id'] as String?,
    revisionId: json['revision_id'] as String?,
    sourceSha256: json['source_sha256'] as String?,
    pageTextSha256: json['page_text_sha256'] as String?,
    pdfAssetPath: json['pdf_asset_path'] as String?,
    attribution: json['attribution'] as String?,
    sourceKind: json['source_kind'] as String?,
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
  final String? sourceChunkId;
  final String? revisionId;
  final String? sourceSha256;
  final String? pageTextSha256;
  final String? pdfAssetPath;
  final String? attribution;
  final String? sourceKind;

  bool get isVerifiedExcerpt => verificationStatus == verifiedExcerpt;

  /// Every field that identifies where the evidence is, for exact comparison.
  List<Object?> get locator => [
    id,
    sourceChunkId,
    sourcePageId,
    bookId,
    editionId,
    revisionId,
    sourceSha256,
    pageTextSha256,
    pdfPageIndex,
    printedPageLabel,
    spanStart,
    spanEnd,
    quote,
    verificationStatus,
  ];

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
    sourceChunkId: sourceChunkId,
    revisionId: revisionId,
    sourceSha256: sourceSha256,
    pageTextSha256: pageTextSha256,
    pdfAssetPath: pdfAssetPath,
    attribution: attribution,
    sourceKind: sourceKind,
  );
}

@immutable
class Claim {
  const Claim({
    required this.text,
    required this.citationIds,
    this.supportStatus = 'excerpt_only',
  });

  factory Claim.fromJson(Map<String, Object?> json) => Claim(
    text: _req(json, 'text'),
    citationIds: [
      for (final id in _req<List>(json, 'citation_ids')) id as String,
    ],
    supportStatus: json['support_status'] as String? ?? 'excerpt_only',
  );

  final String text;
  final List<String> citationIds;

  /// `model_cited`: AI wording that passed the server's checks against its cited excerpts.
  /// Anything else is the book's own text (or a prepared sample).
  final String supportStatus;
}

/// What kind of answer the learner is looking at (Phase E-02). Labels never promise more
/// than the server checked.
enum AnswerKind {
  /// A: an AI explanation whose sentences passed the checks against the cited pages.
  checkedExplanation,

  /// B: the textbook's own words.
  textbookExcerpt,

  /// C: the selected chapters do not answer the question.
  insufficientEvidence,

  /// D: an AI explanation could not be produced right now; textbook mode instead.
  explanationUnavailable,

  /// E: the learner's AI explanation limit is reached; textbook mode instead.
  usageLimitReached,

  /// F: the question assumes something the book contradicts; the book's words correct it.
  misconceptionCorrected,
}

/// Structured educational item returned inside `Answer.study.items` (R-02/R-03).
@immutable
class StudyItem {
  const StudyItem({
    required this.kind,
    required this.text,
    this.citationIds = const [],
    this.template,
  });

  factory StudyItem.fromJson(Map<String, Object?> json) => StudyItem(
    kind: _req(json, 'kind'),
    text: _req(json, 'text'),
    citationIds: [
      for (final id in (json['citation_ids'] as List? ?? const []))
        id as String,
    ],
    template: json['template'] as String?,
  );

  final String kind;
  final String text;
  final List<String> citationIds;
  final String? template;
}

/// Learning-mode study payload attached to a tutor answer (`Answer.study`).
@immutable
class TutorStudy {
  const TutorStudy({
    required this.mode,
    required this.reveal,
    required this.items,
    this.problem,
  });

  factory TutorStudy.fromJson(Map<String, Object?> json) => TutorStudy(
    mode: _req(json, 'mode'),
    reveal: json['reveal'] as String? ?? 'immediate',
    items: _list(json['items'], StudyItem.fromJson),
    problem: json['problem'] as String?,
  );

  final String mode;

  /// `immediate`, `on_request` (Guide Me), or `after_attempt` (Test Me).
  final String reveal;
  final List<StudyItem> items;
  final String? problem;

  /// Anything but `immediate` withholds, including a value this app does not know.
  bool get isWithheld => reveal != 'immediate';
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
    this.notice,
    this.study,
    this.usageProvider,
    this.extras = const {},
  });

  factory TutorAnswer.fromJson(Map<String, Object?> json) => TutorAnswer(
    status: _req(json, 'answer_status'),
    text: _req(json, 'text'),
    claims: _list(json['claims'], Claim.fromJson),
    citations: _list(json['citations'], Citation.fromJson),
    limitations: [
      for (final l in (json['limitations'] as List? ?? [])) l as String,
    ],
    notice: json['notice'] as String?,
    study: json['study'] is Map
        ? TutorStudy.fromJson(asJson(json['study']))
        : null,
    usageProvider: json['usage'] is Map
        ? asJson(json['usage'])['provider'] as String?
        : null,
    extras: {
      for (final key in extraKeys)
        if (json[key] is Map) key: asJson(json[key]),
    },
  );

  /// Contract 4.2 additions, kept raw; `features/tutor/data/answer_extras.dart` reads them.
  static const extraKeys = [
    'verification',
    'reference',
    'math',
    'visualization',
    'transcription',
    'action',
    'explanation',
  ];
  final Map<String, Map<String, Object?>> extras;

  final String status;
  final String text;
  final List<Claim> claims;
  final List<Citation> citations;
  final List<String> limitations;

  /// `ai_unavailable` or `usage_limit` when the server showed the textbook instead of an AI
  /// explanation, `misconception` when the book's words correct the question's premise;
  /// null otherwise.
  final String? notice;

  /// Optional R-02/R-03 learning-mode study block.
  final TutorStudy? study;

  /// Contract `Usage.provider`: `openai` or `local` for a live model, `deterministic_demo` otherwise.
  final String? usageProvider;

  /// No live model produced it (a stored answer's equivalent of a `mock` stream status).
  bool get notLive => usageProvider != 'openai' && usageProvider != 'local';

  /// Grounded or partial answers carry claims; anything else is an abstention.
  bool get hasClaims =>
      (status == 'grounded' || status == 'partial') && claims.isNotEmpty;

  /// True when the answer carries structured study items (e.g. maths steps or learning
  /// modes) or grounded textbook claims.
  bool get hasDisplayContent =>
      hasClaims || (study != null && study!.items.isNotEmpty);

  /// True when Guide Me (`on_request`) or Test Me (`after_attempt`) must withhold the
  /// underlying textbook excerpts and citations until the learner asks or replies.
  bool get hidesAnswer => study?.isWithheld ?? false;

  AnswerKind get kind => switch (notice) {
    'usage_limit' => AnswerKind.usageLimitReached,
    'misconception' => AnswerKind.misconceptionCorrected,
    'ai_unavailable' => AnswerKind.explanationUnavailable,
    _ when !hasClaims => AnswerKind.insufficientEvidence,
    _ when claims.any((c) => c.supportStatus == 'model_cited') =>
      AnswerKind.checkedExplanation,
    _ => AnswerKind.textbookExcerpt,
  };

  TutorAnswer withCitations(List<Citation> next) => TutorAnswer(
    status: status,
    text: text,
    claims: claims,
    citations: next,
    limitations: limitations,
    notice: notice,
    study: study,
    usageProvider: usageProvider,
    extras: extras,
  );
}

@immutable
class GlossaryEntry {
  const GlossaryEntry(this.term, this.definition);

  final String term;
  final String definition;
}
