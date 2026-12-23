import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/domain/emoji_text.dart';

void main() {
  group('normalizeEmoji', () {
    test('appends U+FE0F to plain heart so it stays red', () {
      expect(normalizeEmoji('\u2764'), '\u2764\uFE0F');
      expect(normalizeEmoji('hi \u2764!'), 'hi \u2764\uFE0F!');
    });

    test('does not double-append U+FE0F when already present', () {
      expect(normalizeEmoji('\u2764\uFE0F'), '\u2764\uFE0F');
    });

    test('preserves ZWJ sequences and skin-tone modifiers', () {
      const family = '👨‍👩‍👧';
      const flag = '🏳️‍🌈';
      expect(normalizeEmoji(family), family);
      expect(normalizeEmoji(flag), flag);
    });
  });

  group('isJumboEmoji', () {
    test('is true for 1 to 3 emoji only', () {
      expect(isJumboEmoji('❤️'), isTrue);
      expect(isJumboEmoji('❤️ 👍'), isTrue);
      expect(isJumboEmoji('😀 😂 🔥'), isTrue);
      expect(isJumboEmoji('👨‍👩‍👧'), isTrue);
    });

    test('is false for 4+ emoji, mixed text, or empty strings', () {
      expect(isJumboEmoji('😀😂🔥👍'), isFalse);
      expect(isJumboEmoji('hi ❤️'), isFalse);
      expect(isJumboEmoji('hello'), isFalse);
      expect(isJumboEmoji('   '), isFalse);
    });
  });
}
