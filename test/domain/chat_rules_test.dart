import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/domain/chat_rules.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('backoffFor', () {
    test('stays within +/-20% of schedule and caps at 60s', () {
      final rng = Random(42);
      final first = backoffFor(0, rng);
      expect(first.inMilliseconds, inInclusiveRange(1600, 2400));

      final capped = backoffFor(99, rng);
      expect(capped.inMilliseconds, inInclusiveRange(48000, 72000));
    });
  });

  group('classifySendError', () {
    test('maps Postgres codes to retryable, permanent, and reauth', () {
      expect(
        classifySendError(
          const PostgrestException(message: 'rate', code: 'PT429'),
        ).errorClass,
        SendErrorClass.retryable,
      );
      expect(
        classifySendError(
          const PostgrestException(message: 'rls', code: '42501'),
        ).errorClass,
        SendErrorClass.permanent,
      );
      expect(
        classifySendError(
          const PostgrestException(message: 'fk', code: '23503'),
        ).errorClass,
        SendErrorClass.permanent,
      );
      expect(
        classifySendError(
          const PostgrestException(message: 'jwt', code: 'PGRST301'),
        ).errorClass,
        SendErrorClass.reauth,
      );
      expect(
        classifySendError(const AuthException('expired')).errorClass,
        SendErrorClass.reauth,
      );
    });
  });
}
