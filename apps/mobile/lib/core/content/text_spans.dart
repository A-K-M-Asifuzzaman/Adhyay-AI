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
  /// Server says `verified_excerpt` and the quote is exactly the cited span of this page.
  matched,

  /// Server says `verified_excerpt`, but this page's text disagrees: never highlight.
  mismatched,

  /// Not claimed as verified (`mock`, `unverified` or unknown status).
  unverified,
}

/// The client never upgrades a citation; it can only refuse a claimed match it cannot confirm.
EvidenceMatch checkEvidence(Citation citation, SourcePage page) {
  if (!citation.isVerifiedExcerpt) return EvidenceMatch.unverified;
  if (citation.sourcePageId != page.id) return EvidenceMatch.mismatched;
  final range = utf16Range(
    page.originalText,
    citation.spanStart,
    citation.spanEnd,
  );
  if (range == null) return EvidenceMatch.mismatched;
  return page.originalText.substring(range.$1, range.$2) == citation.quote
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
