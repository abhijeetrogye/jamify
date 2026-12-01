import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/logging/app_log.dart';
import '../domain/chat_rules.dart';
import 'chat_service.dart';
import 'local/app_database.dart';

enum _Outcome { sent, failed, retry }

/// Private storage bucket for photos, files, and voice notes (migration phase9_media).
const mediaBucket = 'chat-media';

/// Sends pending messages (logic 5.3 to 5.5). One worker; triggers call [kick].
/// Within a room, the oldest pending message blocks later ones (head-of-line order).
class Outbox {
  Outbox({
    required this.db,
    required this.client,
    required this.chat,
    Random? random,
  }) : _random = random ?? Random();

  static const _tag = 'outbox';
  static const _refreshWithinSeconds = 60;

  final AppDatabase db;
  final SupabaseClient client;
  final ChatService chat;
  final Random _random;

  Timer? _timer;
  bool _running = false;
  bool _again = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;

  /// True after a network failure; the UI shows "messages are saved and will send".
  final ValueNotifier<bool> offline = ValueNotifier(false);

  void start() {
    _connectivity ??= Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((r) => r != ConnectivityResult.none)) kick();
    });
    kick();
  }

  void dispose() {
    _timer?.cancel();
    _connectivity?.cancel();
  }

  /// Runs the worker now. Calls during a run are queued as one more pass.
  Future<void> kick() async {
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      do {
        _again = false;
        await _drain();
      } while (_again);
    } catch (error) {
      AppLog.error(_tag, 'drain failed', error: error);
    } finally {
      _running = false;
    }
  }

  Future<void> _drain() async {
    while (true) {
      final pending =
          await (db.select(db.localMessages)
                ..where((m) => m.status.equals('pending'))
                ..orderBy([(m) => OrderingTerm.asc(m.createdLocalMs)]))
              .get();
      if (pending.isEmpty) return;

      final byRoom = <String, List<LocalMessage>>{};
      for (final m in pending) {
        byRoom.putIfAbsent(m.roomId, () => []).add(m);
      }

      var progressed = false;
      final now = DateTime.now().millisecondsSinceEpoch;
      int? nextDue;

      for (final list in byRoom.values) {
        for (final msg in list) {
          final due = msg.nextAttemptAtMs;
          if (due != null && due > now) {
            nextDue = nextDue == null ? due : min(nextDue, due);
            break; // head-of-line: later messages in this room wait
          }
          final outcome = await _send(msg);
          if (outcome == _Outcome.retry) {
            break;
          }
          progressed = true; // sent or permanently failed: move on
        }
      }

      _scheduleAt(nextDue);
      if (!progressed) return;
    }
  }

  void _scheduleAt(int? dueMs) {
    _timer?.cancel();
    if (dueMs == null) return;
    final wait = dueMs - DateTime.now().millisecondsSinceEpoch;
    _timer = Timer(Duration(milliseconds: wait < 0 ? 0 : wait), kick);
  }

  /// Uploads a media message's file. Same path every try, so a retry replaces, never duplicates.
  /// Returns false when the file is gone from this phone (the message is marked failed).
  Future<bool> _upload(LocalMessage msg) async {
    final path = msg.localPath;
    final file = path == null ? null : File(path);
    if (file == null || !await file.exists()) {
      await _markFailed(msg.id, 'The file is no longer on this phone.');
      return false;
    }
    await client.storage
        .from(mediaBucket)
        .upload(
          msg.mediaPath!,
          file,
          fileOptions: FileOptions(contentType: msg.mediaMime, upsert: true),
        );
    return true;
  }

  Future<_Outcome> _send(LocalMessage msg) async {
    try {
      await _refreshIfExpiringSoon();
      if (msg.type != 'text' && !await _upload(msg)) return _Outcome.failed;
      await client
          .from('messages')
          .upsert(
            {
              'id': msg.id,
              'room_id': msg.roomId,
              'user_id': msg.userId,
              'text': msg.body,
              'kind': 'user',
              if (msg.replyToId != null) 'reply_to_id': msg.replyToId,
              if (msg.viewOnce && msg.type == 'image') 'view_once': true,
              if (msg.type != 'text') ...{
                'type': msg.type,
                'media_path': msg.mediaPath,
                'media_name': msg.mediaName,
                'media_mime': msg.mediaMime,
                'media_size': msg.mediaSize,
                'media_width': msg.mediaWidth,
                'media_height': msg.mediaHeight,
                'media_duration_ms': msg.mediaDurationMs,
                'waveform': msg.waveform,
              },
            },
            onConflict: 'id',
            ignoreDuplicates: true, // a retry after an unknown outcome never duplicates (logic 5.3 rule 5)
          );
      final row = await client
          .from('messages')
          .select()
          .eq('id', msg.id)
          .single();
      await chat.applyRemote(Map<String, dynamic>.from(row));
      offline.value = false;
      return _Outcome.sent;
    } catch (error) {
      final failure = classifySendError(error);
      switch (failure.errorClass) {
        case SendErrorClass.permanent:
          await _markFailed(msg.id, failure.reason);
          return _Outcome.failed;
        case SendErrorClass.reauth:
          try {
            await client.auth.refreshSession();
          } catch (_) {}
          await _markRetry(msg, failure.reason);
          return _Outcome.retry;
        case SendErrorClass.retryable:
          await _markRetry(msg, failure.reason);
          if (error is! PostgrestException) offline.value = true;
          return _Outcome.retry;
      }
    }
  }

  Future<void> _markRetry(LocalMessage msg, String reason) async {
    final attempts = msg.attempts + 1;
    final delay = backoffFor(attempts - 1, _random);
    await (db.update(
      db.localMessages,
    )..where((m) => m.id.equals(msg.id))).write(
      LocalMessagesCompanion(
        attempts: Value(attempts),
        nextAttemptAtMs: Value(
          DateTime.now().add(delay).millisecondsSinceEpoch,
        ),
        failureReason: Value(reason),
      ),
    );
  }

  Future<void> _markFailed(String id, String reason) async {
    await (db.update(db.localMessages)..where((m) => m.id.equals(id))).write(
      LocalMessagesCompanion(
        status: const Value('failed'),
        failureReason: Value(reason),
      ),
    );
  }

  /// Re-queues a failed message (user tapped retry).
  Future<void> retry(String id) async {
    await (db.update(db.localMessages)..where((m) => m.id.equals(id))).write(
      const LocalMessagesCompanion(
        status: Value('pending'),
        attempts: Value(0),
        nextAttemptAtMs: Value(null),
        failureReason: Value(null),
      ),
    );
    kick();
  }

  /// Refreshes the session before a send if it is about to expire (logic 5.4, 401 row).
  Future<void> _refreshIfExpiringSoon() async {
    final session = client.auth.currentSession;
    if (session == null) return;
    final expiresAt = session.expiresAt;
    if (expiresAt == null) return;
    final remaining = expiresAt - DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (remaining < _refreshWithinSeconds) {
      await client.auth.refreshSession();
    }
  }
}
