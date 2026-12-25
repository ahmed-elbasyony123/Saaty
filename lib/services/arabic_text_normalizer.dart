/// Folds Arabic text into the form the quick-add parser matches against, and
/// keeps the map back to the characters the user actually typed.
///
/// Pure Dart on purpose: no Flutter, no plugins. The parser is a function of
/// (text, now) and nothing else, so every rule is a unit test.
library;

/// The text as the rules read it, plus where each character came from.
///
/// A match found on [text] is turned back into a span of the original string
/// with [originalStart] and [originalEnd], which is what lets the parser cut a
/// phrase out of the user's own words without rewriting them.
class NormalizedArabicText {
  NormalizedArabicText._(this.text, this._sourceIndex);

  /// The folded text: ASCII digits, no tatweel, no diacritics, normalised
  /// letters.
  final String text;

  final List<int> _sourceIndex;

  bool get isEmpty => text.isEmpty;

  /// Index in the original string of normalized character [i].
  int originalIndex(int i) => _sourceIndex[i];

  /// Start in the original string of a normalized `[start, end)` match.
  int originalStart(int start) => _sourceIndex[start];

  /// End (exclusive) in the original string of that match.
  int originalEnd(int end) => _sourceIndex[end - 1] + 1;
}

/// Normalizes [source] for matching.
///
/// The steps, in the order the ticket asks for them:
/// 1. Arabic-Indic (U+0660–0669) and Persian (U+06F0–06F9) digits become ASCII.
/// 2. Tatweel and the harakat/Quranic marks are dropped.
/// 3. Letters are folded for keyword matching only: أ إ آ ٱ → ا, ى → ي,
///    ة → ه, ؤ → و, ئ → ي, Persian ي → ي.
///
/// The fold is never applied to what the user sees: the title and the chips
/// carry the original characters.
NormalizedArabicText normalizeArabic(String source) {
  final out = StringBuffer();
  final index = <int>[];
  for (var i = 0; i < source.length; i++) {
    final unit = source.codeUnitAt(i);
    if (_isDropped(unit)) continue;
    out.writeCharCode(_fold(unit));
    index.add(i);
  }
  return NormalizedArabicText._(out.toString(), index);
}

/// True for a character the normalizer drops: tatweel, a haraka, a Quranic
/// mark. The parser needs the same test to widen a match back over the marks
/// that sat inside the phrase the user typed («غَداً» keeps its tanween in the
/// title otherwise).
bool isDroppedArabicMark(int unit) => _isDropped(unit);

bool _isDropped(int unit) {
  if (unit == 0x0640) return true; // tatweel
  if (unit >= 0x064B && unit <= 0x065F) return true; // harakat
  if (unit == 0x0670) return true; // superscript alef
  if (unit >= 0x06D6 && unit <= 0x06ED) return true; // Quranic marks
  return false;
}

int _fold(int unit) {
  // Arabic-Indic digits.
  if (unit >= 0x0660 && unit <= 0x0669) return 0x30 + (unit - 0x0660);
  // Persian / Urdu digits.
  if (unit >= 0x06F0 && unit <= 0x06F9) return 0x30 + (unit - 0x06F0);
  switch (unit) {
    case 0x0623: // أ
    case 0x0625: // إ
    case 0x0622: // آ
    case 0x0671: // ٱ
      return 0x0627; // ا
    case 0x0649: // ى
    case 0x06CC: // Persian yeh
      return 0x064A; // ي
    case 0x0629: // ة
      return 0x0647; // ه
    case 0x0624: // ؤ
      return 0x0648; // و
    case 0x0626: // ئ
      return 0x064A; // ي
    case 0x06A9: // Persian kaf
      return 0x0643; // ك
  }
  return unit;
}
