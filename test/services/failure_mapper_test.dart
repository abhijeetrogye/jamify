import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:jamify/core/errors/app_failure.dart';
import 'package:jamify/services/supabase/failure_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('mapToFailure', () {
    test('network-level errors map to network (retryable)', () {
      for (final error in [
        const SocketException('no route'),
        TimeoutException('slow'),
        http.ClientException('failed host lookup'),
      ]) {
        final failure = mapToFailure(error);
        expect(failure.kind, FailureKind.network, reason: '$error');
        expect(failure.isRetryable, isTrue);
      }
    });

    test('expired JWT maps to auth', () {
      final failure = mapToFailure(
        PostgrestException(message: 'JWT expired', code: 'PGRST301'),
      );
      expect(failure.kind, FailureKind.auth);
    });

    test(
      'insufficient_privilege (42501) maps to permission, not retryable',
      () {
        final failure = mapToFailure(
          PostgrestException(message: 'permission denied', code: '42501'),
        );
        expect(failure.kind, FailureKind.permission);
        expect(failure.isRetryable, isFalse);
      },
    );

    test('constraint violations are permanent (not retryable)', () {
      for (final code in ['23505', '23503', '23514']) {
        final failure = mapToFailure(
          PostgrestException(message: 'violation', code: code),
        );
        expect(failure.isRetryable, isFalse, reason: code);
      }
    });

    test('unknown PostgREST error maps to server (retryable)', () {
      final failure = mapToFailure(
        PostgrestException(message: 'something', code: 'XX000'),
      );
      expect(failure.kind, FailureKind.server);
      expect(failure.isRetryable, isTrue);
    });

    test('AppFailure passes through unchanged', () {
      const original = AppFailure(FailureKind.config, 'missing');
      expect(identical(mapToFailure(original), original), isTrue);
    });

    test('anything else maps to unknown with a user-safe message', () {
      final failure = mapToFailure(StateError('secret internals'));
      expect(failure.kind, FailureKind.unknown);
      expect(failure.message, isNot(contains('secret')));
    });
  });
}
