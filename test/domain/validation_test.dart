import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/domain/validation.dart';

void main() {
  group('validateDisplayName', () {
    test('accepts 2 to 24 characters after trimming', () {
      expect(validateDisplayName('Al'), isNull);
      expect(validateDisplayName('  Ana  '), isNull);
      expect(validateDisplayName('a' * 24), isNull);
    });

    test('rejects too short names, including whitespace-only', () {
      expect(validateDisplayName(''), isNotNull);
      expect(validateDisplayName('A'), isNotNull);
      expect(validateDisplayName('   '), isNotNull);
    });

    test('rejects names longer than 24 characters', () {
      expect(validateDisplayName('a' * 25), isNotNull);
    });

    test('normalizeDisplayName trims spaces', () {
      expect(normalizeDisplayName('  Ana  '), 'Ana');
    });
  });

  group('validateRoomCode', () {
    test('accepts six digits, with or without a space', () {
      expect(validateRoomCode('048213'), isNull);
      expect(validateRoomCode('048 213'), isNull);
    });

    test('rejects other lengths and letters', () {
      expect(validateRoomCode('12345'), isNotNull);
      expect(validateRoomCode('1234567'), isNotNull);
      expect(validateRoomCode('12A456'), isNotNull);
      expect(validateRoomCode(''), isNotNull);
    });

    test('normalizeRoomCode removes spaces', () {
      expect(normalizeRoomCode('048 213'), '048213');
    });
  });

  group('usernames', () {
    test('normalizeUsername lowercases and drops a leading @', () {
      expect(normalizeUsername('  @Ana_99 '), 'ana_99');
    });

    test('accepts 3 to 20 letters, digits and underscores', () {
      expect(validateUsername('ana'), isNull);
      expect(validateUsername('@Ana_99'), isNull);
      expect(validateUsername('a' * 20), isNull);
    });

    test('rejects short, long, and symbol usernames', () {
      expect(validateUsername('ab'), isNotNull);
      expect(validateUsername('a' * 21), isNotNull);
      expect(validateUsername('ana smith'), isNotNull);
      expect(validateUsername('ana!'), isNotNull);
      expect(validateUsername('ana.s'), isNotNull);
    });

    test('suggestUsername turns a name into a valid username or nothing', () {
      expect(suggestUsername('Ana Smith'), 'ana_smith');
      expect(suggestUsername('  Ana  '), 'ana');
      expect(suggestUsername('A'), '');
      expect(validateUsername(suggestUsername('Mary-Jane O\'Neil')), isNull);
    });
  });

  group('email and password', () {
    test('validateEmail', () {
      expect(validateEmail('ana@example.com'), isNull);
      expect(validateEmail(' ana@example.com '), isNull);
      expect(validateEmail('ana@example'), isNotNull);
      expect(validateEmail('ana example.com'), isNotNull);
      expect(validateEmail(''), isNotNull);
    });

    test('validatePassword needs 8 characters', () {
      expect(validatePassword('1234567'), isNotNull);
      expect(validatePassword('12345678'), isNull);
    });
  });
}
