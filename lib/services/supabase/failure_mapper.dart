import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/app_failure.dart';

/// Converts any backend or transport error into an [AppFailure].
///
/// Postgres codes follow https://www.postgresql.org/docs/current/errcodes-appendix.html
/// PostgREST codes follow https://postgrest.org/en/stable/errors.html
AppFailure mapToFailure(Object error) {
  if (error is AppFailure) return error;

  if (error is PostgrestException) {
    return _fromPostgrest(error);
  }

  if (error is AuthException) {
    return AppFailure(
      FailureKind.auth,
      'Your session has expired. Please sign in again.',
      cause: error,
    );
  }

  if (error is SocketException ||
      error is TimeoutException ||
      error is http.ClientException) {
    return AppFailure(
      FailureKind.network,
      "Can't reach the server. Check your connection and try again.",
      cause: error,
    );
  }

  return AppFailure(
    FailureKind.unknown,
    'Something went wrong. Please try again.',
    cause: error,
  );
}

AppFailure _fromPostgrest(PostgrestException error) {
  final code = error.code ?? '';

  // PGRST301: JWT expired or invalid. Other PGRST codes are configuration errors.
  if (code == 'PGRST301' || code == 'PGRST302') {
    return AppFailure(
      FailureKind.auth,
      'Your session has expired. Please sign in again.',
      cause: error,
    );
  }

  // 42501: insufficient_privilege (RLS or grants). Not retryable.
  if (code == '42501') {
    return AppFailure(
      FailureKind.permission,
      "You don't have access to do that.",
      cause: error,
    );
  }

  // PGRST116: no rows for a single-row request.
  if (code == 'PGRST116' || code == '404') {
    return AppFailure(
      FailureKind.notFound,
      'That no longer exists.',
      cause: error,
    );
  }

  // Constraint violations are permanent: retrying the same data will fail again.
  if (code == '23505' || code == '23503' || code == '23514') {
    return AppFailure(
      FailureKind.unknown,
      'That could not be saved.',
      cause: error,
    );
  }

  // Anything else from PostgREST or Postgres is treated as a server error.
  return AppFailure(
    FailureKind.server,
    'The server had a problem. Please try again.',
    cause: error,
  );
}
