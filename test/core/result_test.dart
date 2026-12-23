import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/core/errors/app_failure.dart';
import 'package:jamify/core/result/result.dart';

void main() {
  group('Result', () {
    test('Ok exposes its value and reports isOk', () {
      const Result<int> result = Ok(42);

      expect(result.isOk, isTrue);
      expect(result.valueOrNull, 42);
    });

    test('Err exposes no value and reports not ok', () {
      const Result<int> result = Err(
        AppFailure(FailureKind.network, 'offline'),
      );

      expect(result.isOk, isFalse);
      expect(result.valueOrNull, isNull);
    });

    test('when routes to the matching branch', () {
      String describe(Result<int> r) =>
          r.when(ok: (v) => 'ok:$v', err: (f) => 'err:${f.kind.name}');

      expect(describe(const Ok(7)), 'ok:7');
      expect(
        describe(const Err(AppFailure(FailureKind.server, 'boom'))),
        'err:server',
      );
    });
  });

  group('AppFailure', () {
    test('network and server failures are retryable', () {
      expect(const AppFailure(FailureKind.network, 'x').isRetryable, isTrue);
      expect(const AppFailure(FailureKind.server, 'x').isRetryable, isTrue);
    });

    test('permission, auth, and not-found failures are not retryable', () {
      for (final kind in [
        FailureKind.permission,
        FailureKind.auth,
        FailureKind.notFound,
        FailureKind.config,
        FailureKind.unknown,
      ]) {
        expect(AppFailure(kind, 'x').isRetryable, isFalse, reason: kind.name);
      }
    });
  });
}
