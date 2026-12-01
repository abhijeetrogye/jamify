// Emoji text helpers (ux.md 10.1 and 10.2).
//
// Plain text-default emoji like U+2764 (❤) render as monochrome symbols unless
// followed by variation selector U+FE0F. We add U+FE0F on send and receive
// without stripping invisible joiners (U+200D) or existing selectors.

const _variationSelectorEmoji = 0xFE0F;
const _variationSelectorText = 0xFE0E;

/// Common text-default symbols that users expect to render as colored emoji.
const _textDefaultEmoji = <int>{
  0x2764, // ❤ red heart
  0x263A, // ☺ smiling face
  0x2639, // ☹ frowning face
  0x270C, // ✌ victory hand
  0x2600, // ☀ sun
  0x2601, // ☁ cloud
  0x2744, // ❄ snowflake
  0x2708, // ✈ airplane
  0x2709, // ✉ envelope
  0x270F, // ✏ pencil
  0x2714, // ✔ check mark
  0x2716, // ✖ multiplication
  0x2665, // ♥ heart suit
  0x2660, // ♠ spade suit
  0x2663, // ♣ club suit
  0x2666, // ♦ diamond suit
  0x26A0, // ⚠ warning
  0x26A1, // ⚡ high voltage
  0x2728, // ✨ sparkles
  0x2B50, // ⭐ star
  0x2763, // ❣ heart exclamation
  0x261D, // ☝ index pointing up
  0x270B, // ✋ raised hand
};

/// Appends U+FE0F after text-default emoji so hearts never turn monochrome white
/// in dark bubbles (ux.md 10.1). Preserves U+200D joiners and skin-tone modifiers.
String normalizeEmoji(String text) {
  if (text.isEmpty) return text;
  final runes = text.runes.toList();
  final out = StringBuffer();
  for (var i = 0; i < runes.length; i++) {
    final r = runes[i];
    out.writeCharCode(r);
    if (_textDefaultEmoji.contains(r)) {
      final next = i + 1 < runes.length ? runes[i + 1] : null;
      if (next != _variationSelectorEmoji && next != _variationSelectorText) {
        out.writeCharCode(_variationSelectorEmoji);
      }
    }
  }
  return out.toString();
}

/// True when [text] contains only 1 to 3 emoji (and optional spaces) with no
/// regular letters, digits, or punctuation (ux.md 10.2).
bool isJumboEmoji(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return false;
  var count = 0;
  var inZwj = false;
  for (final r in trimmed.runes) {
    if (r == 0x20 || r == 0x0A || r == 0x09) continue;
    if (r == 0xFE0F || r == 0xFE0E) continue;
    if (r == 0x200D) {
      inZwj = true;
      continue;
    }
    if (r >= 0x1F3FB && r <= 0x1F3FF) continue; // skin-tone modifier
    if (_isEmojiCodePoint(r)) {
      if (!inZwj) count++;
      inZwj = false;
      if (count > 3) return false;
    } else {
      return false;
    }
  }
  return count >= 1 && count <= 3;
}

bool _isEmojiCodePoint(int r) {
  return _textDefaultEmoji.contains(r) ||
      (r >= 0x1F300 && r <= 0x1FAFF) ||
      (r >= 0x2600 && r <= 0x27BF) ||
      (r >= 0x1F1E6 && r <= 0x1F1FF); // regional indicator flags
}
