import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/errors/app_failure.dart';
import '../services/supabase/failure_mapper.dart';

/// Outbox retry delays (logic.md 1 and 5.5): 2, 4, 8, 16, 32, 60 s, with about 20% jitter.
const List<int> backoffStepsSeconds = [2, 4, 8, 16, 32, 60];

Duration backoffFor(int attempt, Random random) {
  final index = attempt < 0
      ? 0
      : (attempt >= backoffStepsSeconds.length
            ? backoffStepsSeconds.length - 1
            : attempt);
  final base = backoffStepsSeconds[index] * 1000;
  final factor = 0.8 + random.nextDouble() * 0.4;
  return Duration(milliseconds: (base * factor).round());
}

/// How a failed send is handled (logic.md 5.4).
enum SendErrorClass { retryable, reauth, permanent }

class SendFailure {
  const SendFailure(this.errorClass, this.reason);

  final SendErrorClass errorClass;
  final String reason;
}

/// Maps a send error to retry behavior and a user-facing reason.
SendFailure classifySendError(Object error) {
  if (error is StorageException) {
    final status = error.statusCode ?? '';
    final text = error.message.toLowerCase();
    if (status == '413' ||
        text.contains('too large') ||
        text.contains('exceeded the maximum')) {
      return const SendFailure(
        SendErrorClass.permanent,
        'That file is too large. The limit is 5 MB.',
      );
    }
    if (status == '415' || text.contains('mime')) {
      return const SendFailure(
        SendErrorClass.permanent,
        "This type of file can't be sent.",
      );
    }
    if (status == '403' || status == '401') {
      return const SendFailure(SendErrorClass.reauth, 'Please sign in again');
    }
    return const SendFailure(SendErrorClass.retryable, 'Retrying');
  }
  if (error is PostgrestException) {
    if (error.message.contains('media_cap')) {
      return const SendFailure(
        SendErrorClass.permanent,
        "You've reached today's limit for photos, files, and voice notes.",
      );
    }
    switch (error.code) {
      case 'PT429':
        return const SendFailure(
          SendErrorClass.retryable,
          'Too many messages. Retrying.',
        );
      case '42501':
        return const SendFailure(
          SendErrorClass.permanent,
          'You are no longer in this room',
        );
      case '23503':
        return const SendFailure(
          SendErrorClass.permanent,
          'This room no longer exists',
        );
      case '23514':
      case '22023':
        return const SendFailure(
          SendErrorClass.permanent,
          'Message could not be sent',
        );
      case 'PGRST301':
      case 'PGRST302':
        return const SendFailure(SendErrorClass.reauth, 'Please sign in again');
    }
    return const SendFailure(SendErrorClass.retryable, 'Retrying');
  }
  if (error is AuthException) {
    return const SendFailure(SendErrorClass.reauth, 'Please sign in again');
  }
  final failure = mapToFailure(error);
  switch (failure.kind) {
    case FailureKind.network:
    case FailureKind.server:
      return const SendFailure(SendErrorClass.retryable, 'Retrying');
    case FailureKind.auth:
      return const SendFailure(SendErrorClass.reauth, 'Please sign in again');
    default:
      return const SendFailure(
        SendErrorClass.permanent,
        'Message could not be sent',
      );
  }
}
