import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show listEquals;

import 'models.dart';

/// Converts a Unicode code-point range (the contract's offset unit) into UTF-16 indices of
/// [text], which is what Dart strings and Flutter text spans use. Returns null for any range
/// that is empty, reversed or outside the text, so callers never slice blindly.
(int, int)? utf16Range(String text, int start, int end) {
  if (start < 0 || end <= start) return null;
  var codePoint = 0;
  var unit = 0;
  int? from;
  for (final rune in text.runes) {
    if (codePoint == start) from = unit;
    if (codePoint == end) return (from!, unit);
    unit += rune > 0xFFFF ? 2 : 1;
    codePoint++;
  }
  if (codePoint == end && from != null) return (from, unit);
  return null;
}

/// Outcome of checking a citation against the page text it points to.
enum EvidenceMatch {
  /// The server says `verified_excerpt`, the answer's citation is identical to the
  /// authenticated canonical record, and the quote is exactly that span of this page.
  matched,

  /// The server claims a match, but some locator, hash or the span disagrees: never highlight.
  mismatched,

  /// Not claimed as verified (`mock`, `unverified` or unknown status).
  unverified,
}

/// SHA-256 of [text] as UTF-8, lower-case hex.
String textSha256(String text) => sha256.convert(utf8.encode(text)).toString();

/// The server is the authority on evidence; this is a defensive consistency check that can
/// only refuse a claimed match, never upgrade one. [cited] is the copy the answer carried,
/// [canonical] the record fetched from the catalogue, [page] the cited source page.
EvidenceMatch checkEvidence(
  Citation cited,
  SourcePage page, {
  required Citation canonical,
}) {
  if (!cited.isVerifiedExcerpt) return EvidenceMatch.unverified;
  final pageAgrees =
      listEquals(
        [
          page.id,
          page.bookId,
          page.editionId,
          page.revisionId,
          page.sourceSha256,
          page.textSha256,
          page.pdfPageIndex,
          page.printedPageLabel,
        ],
        [
          cited.sourcePageId,
          cited.bookId,
          cited.editionId,
          cited.revisionId,
          cited.sourceSha256,
          cited.pageTextSha256,
          cited.pdfPageIndex,
          cited.printedPageLabel,
        ],
      ) &&
      page.textSha256 == textSha256(page.originalText);
  if (!pageAgrees ||
      !listEquals(cited.locator, canonical.locator) ||
      cited.locator.contains(null)) {
    return EvidenceMatch.mismatched;
  }
  final range = utf16Range(page.originalText, cited.spanStart, cited.spanEnd);
  if (range == null) return EvidenceMatch.mismatched;
  return page.originalText.substring(range.$1, range.$2) == cited.quote
      ? EvidenceMatch.matched
      : EvidenceMatch.mismatched;
}

/// Non-overlapping occurrences of glossary terms in [text], in reading order. Works for any
/// paragraph: no terms, repeated terms and overlapping terms are all handled.
List<(int, int, GlossaryEntry)> glossaryRanges(
  String text,
  List<GlossaryEntry> glossary,
) {
  final hits = <(int, int, GlossaryEntry)>[];
  for (final entry in glossary) {
    if (entry.term.isEmpty) continue;
    for (
      var at = text.indexOf(entry.term);
      at >= 0;
      at = text.indexOf(entry.term, at + entry.term.length)
    ) {
      hits.add((at, at + entry.term.length, entry));
    }
  }
  hits.sort(
    (a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : b.$2.compareTo(a.$2),
  );
  final kept = <(int, int, GlossaryEntry)>[];
  for (final hit in hits) {
    if (kept.isEmpty || hit.$1 >= kept.last.$2) kept.add(hit);
  }
  return kept;
}
