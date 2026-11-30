import 'models.dart';

/// How a piece of source text may be shown, from what the server sent with it.
///
/// The server decides who may see what; this only refuses to show text from an external
/// rights holder when the credit that must go with it did not arrive intact.
enum Credit {
  /// Self-authored demonstration content, labelled as such.
  demonstration,

  /// From an external rights holder, shown with their attribution.
  credited,

  /// External text without a valid attribution: nothing of it is shown.
  unavailable,
}

const _maxAttribution = 500;

/// Bidirectional embedding, override and isolate controls reorder how text is drawn.
bool _bidiControl(int c) =>
    (c >= 0x202A && c <= 0x202E) || (c >= 0x2066 && c <= 0x2069);

/// Characters that draw nothing; the same set as the server's `INVISIBLE`. Directional
/// marks and joiners (ZWJ, ZWNJ: Bangla conjuncts) are allowed inside wording, but wording
/// made only of these would show an empty credit.
bool _invisible(int c) =>
    c == 0x00AD ||
    c == 0x061C ||
    c == 0x180E ||
    (c >= 0x200B && c <= 0x200F) ||
    (c >= 0x2060 && c <= 0x2064) ||
    (c >= 0x2066 && c <= 0x206F) ||
    c == 0xFEFF;

bool validAttribution(String? text) =>
    text != null &&
    text.length <= _maxAttribution &&
    !text.runes.any(
      (c) => c < 32 || (c >= 127 && c < 160) || _bidiControl(c),
    ) &&
    text.runes.any(
      (c) => !_invisible(c) && String.fromCharCode(c).trim().isNotEmpty,
    );

/// [sourceKind] is the record's own `source_kind`. Older records without one count as
/// demonstration only when they belong to a book already known to be demonstration
/// content; anything else must carry a valid attribution.
Credit creditFor({
  required String? sourceKind,
  required String? attribution,
  bool demonstrationBook = false,
}) {
  if (sourceKind == 'synthetic_fixture') return Credit.demonstration;
  if (sourceKind == null && demonstrationBook) return Credit.demonstration;
  return validAttribution(attribution) ? Credit.credited : Credit.unavailable;
}

/// The server links an external book's PDF only when its permission includes the PDF; with
/// no link there is no page image. Demonstration pages may have no link and still render.
bool pdfPermitted(SourcePage page) =>
    page.sourceKind != 'official_pdf' || page.pdfAssetPath != null;
