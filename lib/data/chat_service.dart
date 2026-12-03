import 'dart:io';

import 'package:drift/drift.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/logging/app_log.dart';
import '../domain/emoji_text.dart';
import 'clock_service.dart';
import 'local/app_database.dart';

/// Summary shown on each row of the rooms list (F-103).
class RoomPreview {
  const RoomPreview({this.lastMessage, this.unreadCount = 0});

  final String? lastMessage;
  final int unreadCount;
}

/// Local-first chat (architecture 9, logic 5). The UI reads only the local database.
class ChatService {
  ChatService({required this.db, required this.client, required this.clock});

  static const _tag = 'chat';
  static const _uuid = Uuid();
  static const _messageMaxChars = 1000; // MESSAGE_MAX_CHARS
  static const _catchUpPage = 200; // CATCHUP_PAGE

  final AppDatabase db;
  final SupabaseClient client;
  final ClockService clock;

  String? get myId => client.auth.currentUser?.id;

  /// Rows for a room, as the UI shows them (logic 5.6 and 5.8).
  static List<LocalMessage> orderForDisplay(
    List<LocalMessage> rows,
    int serverNowMs,
  ) {
    final visible = rows
        .where((m) => m.expiresMs == null || m.expiresMs! > serverNowMs)
        .toList();
    final sent = visible.where((m) => m.status == 'sent').toList()
      ..sort((a, b) {
        final byTime = (a.serverCreatedMs ?? 0).compareTo(
          b.serverCreatedMs ?? 0,
        );
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
    final unsent = visible.where((m) => m.status != 'sent').toList()
      ..sort((a, b) => a.createdLocalMs.compareTo(b.createdLocalMs));
    return [...sent, ...unsent];
  }

  /// One line for lists and notifications-like surfaces.
  static String previewText(LocalMessage m) {
    if (m.deletedMs != null) return 'This message was deleted';
    if (m.viewOnce) return 'Photo (view once)';
    return m.body;
  }

  Stream<List<LocalMessage>> watchRoom(String roomId) {
    return (db.select(
      db.localMessages,
    )..where((m) => m.roomId.equals(roomId))).watch();
  }

  /// Watches per-room last message preview and unread count from the local DB (F-103).
  Stream<Map<String, RoomPreview>> watchRoomPreviews() {
    return db.select(db.localMessages).watch().map((rows) {
      final now = clock.serverNowMs;
      final byRoom = <String, List<LocalMessage>>{};
      for (final m in rows) {
        if (m.expiresMs != null && m.expiresMs! <= now) continue;
        byRoom.putIfAbsent(m.roomId, () => []).add(m);
      }
      final result = <String, RoomPreview>{};
      for (final entry in byRoom.entries) {
        final ordered = orderForDisplay(entry.value, now);
        final unread = entry.value.where((m) => m.readPending).length;
        result[entry.key] = RoomPreview(
          lastMessage: ordered.isEmpty ? null : previewText(ordered.last),
          unreadCount: unread,
        );
      }
      return result;
    });
  }

  /// Validates, stores as pending, and returns the id. The outbox sends it.
  Future<String> queueMessage(
    String roomId,
    String raw, {
    String? replyToId,
  }) async {
    final text = normalizeEmoji(raw.replaceAll('\r\n', '\n').trim());
    if (text.isEmpty) throw ArgumentError('empty');
    if (text.length > _messageMaxChars) throw ArgumentError('too_long');
    final id = _uuid.v4();
    await db
        .into(db.localMessages)
        .insert(
          LocalMessagesCompanion.insert(
            id: id,
            roomId: roomId,
            userId: myId ?? '',
            body: text,
            createdLocalMs: DateTime.now().millisecondsSinceEpoch,
            status: const Value('pending'),
            replyToId: Value(replyToId),
          ),
        );
    return id;
  }

  /// A file name that is safe inside a storage path (letters, digits, dot, dash, underscore).
  static String safeFileName(String name) {
    final base = name.split(RegExp(r'[\\/]')).last.trim();
    var cleaned = base.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
    cleaned = cleaned.replaceAll(RegExp(r'^[._]+'), '');
    if (cleaned.isEmpty) cleaned = 'file';
    if (cleaned.length > 80) {
      final dot = cleaned.lastIndexOf('.');
      final ext = dot > 0 && cleaned.length - dot <= 8
          ? cleaned.substring(dot)
          : '';
      cleaned = cleaned.substring(0, 80 - ext.length) + ext;
    }
    return cleaned;
  }

  /// Stores a photo, file, or voice note as pending. The outbox uploads the file first, then
  /// sends the message (features.md 6.1). [localPath] stays as this phone's copy.
  Future<String> queueMedia({
    required String roomId,
    required String type, // image | file | voice
    required String localPath,
    required String fileName,
    required String mime,
    required int size,
    String? caption,
    int? width,
    int? height,
    int? durationMs,
    List<int>? waveform,
    String? replyToId,
    bool viewOnce = false,
  }) async {
    final id = _uuid.v4();
    final name = safeFileName(fileName);
    final label = switch (type) {
      'image' => 'Photo',
      'voice' => 'Voice note',
      _ => name,
    };
    final text = normalizeEmoji((caption ?? '').trim());
    await db
        .into(db.localMessages)
        .insert(
          LocalMessagesCompanion.insert(
            id: id,
            roomId: roomId,
            userId: myId ?? '',
            body: text.isEmpty ? label : text,
            createdLocalMs: DateTime.now().millisecondsSinceEpoch,
            status: const Value('pending'),
            type: Value(type),
            mediaPath: Value('rooms/$roomId/$id/$name'),
            mediaName: Value(name),
            mediaMime: Value(mime),
            mediaSize: Value(size),
            mediaWidth: Value(width),
            mediaHeight: Value(height),
            mediaDurationMs: Value(durationMs),
            waveform: Value(waveform?.join(',')),
            localPath: Value(localPath),
            played: const Value(true), // your own voice note counts as played
            replyToId: Value(replyToId),
            viewOnce: Value(viewOnce && type == 'image'),
          ),
        );
    return id;
  }

  Future<void> setLocalPath(String id, String? path) async {
    await (db.update(db.localMessages)..where((m) => m.id.equals(id))).write(
      LocalMessagesCompanion(localPath: Value(path)),
    );
  }

  Future<void> markPlayed(String id) async {
    await (db.update(db.localMessages)..where((m) => m.id.equals(id))).write(
      const LocalMessagesCompanion(played: Value(true)),
    );
  }

  /// Upserts a server row (from Realtime, catch-up, or a send response).
  Future<void> applyRemote(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    final existing = await (db.select(
      db.localMessages,
    )..where((m) => m.id.equals(id))).getSingleOrNull();
    final mine = row['user_id'] == myId;
    final createdMs = DateTime.parse(row['created_at'] as String)
        .millisecondsSinceEpoch;
    final expiresRaw = row['expires_at'] as String?;
    // Deleted for everyone on this phone already: a late copy must not bring it back.
    if (existing?.deletedMs != null) return;
    final viewOnce = row['view_once'] == true;
    final editedRaw = row['edited_at'] as String?;
    final editedMs = editedRaw == null
        ? existing?.editedMs
        : DateTime.parse(editedRaw).millisecondsSinceEpoch;

    await db
        .into(db.localMessages)
        .insertOnConflictUpdate(
          LocalMessagesCompanion(
            id: Value(id),
            roomId: Value(row['room_id'] as String),
            userId: Value(row['user_id'] as String),
            body: Value(normalizeEmoji(row['text'] as String)),
            kind: Value((row['kind'] as String?) ?? 'user'),
            type: Value((row['type'] as String?) ?? 'text'),
            mediaPath: Value(row['media_path'] as String?),
            mediaName: Value(row['media_name'] as String?),
            mediaMime: Value(row['media_mime'] as String?),
            mediaSize: Value((row['media_size'] as num?)?.toInt()),
            mediaWidth: Value((row['media_width'] as num?)?.toInt()),
            mediaHeight: Value((row['media_height'] as num?)?.toInt()),
            mediaDurationMs: Value((row['media_duration_ms'] as num?)?.toInt()),
            waveform: Value(row['waveform'] as String?),
            replyToId: Value(row['reply_to_id'] as String?),
            viewOnce: Value(viewOnce),
            // Our own view-once photo is not kept on this phone once it is sent.
            localPath: viewOnce && mine
                ? const Value(null)
                : const Value.absent(),
            status: const Value('sent'),
            failureReason: const Value(null),
            createdLocalMs: Value(existing?.createdLocalMs ?? createdMs),
            serverCreatedMs: Value(createdMs),
            expiresMs: Value(
              expiresRaw == null
                  ? null
                  : DateTime.parse(expiresRaw).millisecondsSinceEpoch,
            ),
            // First copy of someone else's message still needs a delivery and read mark.
            // Later updates (edits, expiry) must not mark it unread again.
            ackPending: Value(existing?.ackPending ?? !mine),
            readPending: Value(existing?.readPending ?? !mine),
            editedMs: Value(editedMs),
          ),
        );
    if (viewOnce && mine) await _deleteFile(existing?.localPath);
  }

  Future<void> _deleteFile(String? path) async {
    if (path == null) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (error) {
      AppLog.warn(_tag, 'could not delete file', error: error);
    }
  }

  // ---------------------------------------------------------------------------
  // Delete for everyone, view once, clear chat
  // ---------------------------------------------------------------------------

  /// Turns a message into a "deleted" tombstone on this phone and removes its file.
  Future<void> _tombstone(LocalMessage message, int atMs) async {
    await (db.update(
      db.localMessages,
    )..where((m) => m.id.equals(message.id))).write(
      LocalMessagesCompanion(
        body: const Value(''),
        type: const Value('text'),
        mediaPath: const Value(null),
        mediaName: const Value(null),
        mediaMime: const Value(null),
        mediaSize: const Value(null),
        mediaWidth: const Value(null),
        mediaHeight: const Value(null),
        mediaDurationMs: const Value(null),
        waveform: const Value(null),
        localPath: const Value(null),
        viewOnce: const Value(false),
        deletedMs: Value(atMs),
        readPending: const Value(false),
      ),
    );
    await (db.delete(
      db.localReactions,
    )..where((r) => r.messageId.equals(message.id))).go();
    await _deleteFile(message.localPath);
  }

  /// Everyone loses the message (F-303). Only the sender can do this; the server checks too.
  /// Returns false when it could not be sent (offline): nothing changes then.
  Future<bool> deleteForEveryone(LocalMessage message) async {
    final me = myId;
    if (me == null || message.userId != me) return false;
    if (message.status != 'sent') {
      // Never reached the server: dropping it from the queue is enough.
      await deleteLocalMessage(message.id);
      return true;
    }
    try {
      await client.rpc(
        'delete_message',
        params: {'p_room': message.roomId, 'p_message': message.id},
      );
      await _tombstone(message, clock.serverNowMs);
      return true;
    } catch (error) {
      AppLog.warn(_tag, 'delete for everyone failed', error: error);
      return false;
    }
  }

  /// Applies a `message_events` row (a delete or a view-once open) from Realtime or catch-up.
  Future<void> applyEvent(Map<String, dynamic> row) async {
    final messageId = row['message_id'] as String?;
    final kind = row['kind'] as String?;
    final actor = row['user_id'] as String?;
    if (messageId == null || kind == null || actor == null) return;
    final at = DateTime.parse(row['created_at'] as String)
        .millisecondsSinceEpoch;
    final message = await (db.select(
      db.localMessages,
    )..where((m) => m.id.equals(messageId))).getSingleOrNull();
    if (message == null) return;

    if (kind == 'delete') {
      // Only the sender may delete their own message.
      if (message.userId == actor && message.deletedMs == null) {
        await _tombstone(message, at);
      }
      return;
    }
    if (kind == 'open' && message.viewOnce && message.openedMs == null) {
      final mine = message.userId == myId;
      // The sender sees "Opened" once anyone opens it. Our other phone opening it wipes it here too.
      if (mine || actor == myId) {
        await (db.update(
          db.localMessages,
        )..where((m) => m.id.equals(messageId))).write(
          LocalMessagesCompanion(
            openedMs: Value(at),
            localPath: mine ? const Value.absent() : const Value(null),
          ),
        );
        if (!mine) await _deleteFile(message.localPath);
      }
    }
  }

  /// Delete and open events for a room that the server still holds.
  Future<void> catchUpEvents(String roomId) async {
    try {
      final rows = await client
          .from('message_events')
          .select()
          .eq('room_id', roomId)
          .order('id');
      for (final row in rows) {
        await applyEvent(Map<String, dynamic>.from(row));
      }
    } catch (error) {
      AppLog.warn(_tag, 'events catch-up failed', error: error);
    }
  }

  /// Claims the one and only view of a photo. True means this phone may show it now; the
  /// caller must delete the file afterwards. False means it was already opened.
  Future<bool> claimViewOnce(LocalMessage message) async {
    try {
      final ok = await client.rpc(
        'open_view_once',
        params: {'p_room': message.roomId, 'p_message': message.id},
      );
      final claimed = ok == true;
      await markViewOnceOpened(message, wipe: true);
      return claimed;
    } catch (error) {
      AppLog.warn(_tag, 'view once claim failed', error: error);
      return false;
    }
  }

  /// Marks a view-once photo as opened on this phone and removes any local copy.
  Future<void> markViewOnceOpened(
    LocalMessage message, {
    bool wipe = true,
  }) async {
    await (db.update(
      db.localMessages,
    )..where((m) => m.id.equals(message.id))).write(
      LocalMessagesCompanion(
        openedMs: Value(clock.serverNowMs),
        localPath: wipe ? const Value(null) : const Value.absent(),
      ),
    );
    if (wipe) await _deleteFile(message.localPath);
  }

  /// "Clear chat": removes every message of this room from this phone only (ux.md 4.5).
  Future<void> clearChat(String roomId) async {
    final rows = await (db.select(
      db.localMessages,
    )..where((m) => m.roomId.equals(roomId))).get();
    // Messages that are still waiting to be sent stay in the queue.
    final removable = rows.where((m) => m.status == 'sent').toList();
    await (db.delete(
      db.localMessages,
    )..where((m) => m.roomId.equals(roomId) & m.status.equals('sent'))).go();
    await (db.delete(
      db.localReactions,
    )..where((r) => r.roomId.equals(roomId))).go();
    for (final m in removable) {
      await _deleteFile(m.localPath);
    }
  }

  /// Local search over this phone's copy of the chat (F-405). Newest first.
  Future<List<LocalMessage>> search(String roomId, String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final like =
        '%${q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    return (db.select(db.localMessages)
          ..where(
            (m) =>
                m.roomId.equals(roomId) &
                m.kind.equals('user') &
                m.deletedMs.isNull() &
                m.viewOnce.equals(false) &
                (m.body.like(like, escapeChar: r'\') |
                    m.mediaName.like(like, escapeChar: r'\')),
          )
          ..orderBy([
            (m) => OrderingTerm.desc(m.serverCreatedMs),
            (m) => OrderingTerm.desc(m.createdLocalMs),
          ])
          ..limit(100))
        .get();
  }

  /// Every room this account belongs to. Used when a push wakes the phone, so the
  /// chat is already stored before the room screen opens.
  Future<void> catchUpMine() async {
    final me = myId;
    if (me == null) return;
    final rows = await client
        .from('room_members')
        .select('room_id')
        .eq('user_id', me);
    for (final row in rows) {
      final roomId = row['room_id'] as String?;
      if (roomId != null && roomId.isNotEmpty) await catchUp(roomId);
    }
  }

  /// Catch-up (logic 5.7): fetch undelivered, store, acknowledge, repeat until empty.
  Future<int> catchUp(String roomId) async {
    var total = 0;
    for (var round = 0; round < 20; round++) {
      final rows = await client.rpc(
        'undelivered_messages',
        params: {'p_room': roomId},
      ) as List;
      if (rows.isEmpty) break;
      for (final row in rows) {
        await applyRemote(Map<String, dynamic>.from(row as Map));
      }
      total += rows.length;
      await flushAcks();
      if (rows.length < _catchUpPage) break;
    }
    return total;
  }

  /// Acknowledges received messages in batches (ack_messages).
  Future<void> flushAcks() async {
    final pending = await (db.select(
      db.localMessages,
    )..where((m) => m.ackPending.equals(true))).get();
    for (var i = 0; i < pending.length; i += 200) {
      final batch = pending.skip(i).take(200).toList();
      try {
        await client.rpc(
          'ack_messages',
          params: {'p_ids': batch.map((m) => m.id).toList()},
        );
        await (db.update(db.localMessages)
              ..where((m) => m.id.isIn(batch.map((b) => b.id))))
            .write(const LocalMessagesCompanion(ackPending: Value(false)));
      } catch (error) {
        // Stays pending; the next trigger retries.
        AppLog.warn(_tag, 'ack failed', error: error);
        return;
      }
    }
  }

  /// Read marks (logic 5.7): batched, starts disappearing timers on the server.
  Future<void> flushReads(String roomId) async {
    final unread =
        await (db.select(db.localMessages)..where(
              (m) => m.roomId.equals(roomId) & m.readPending.equals(true),
            ))
            .get();
    for (var i = 0; i < unread.length; i += 200) {
      final batch = unread.skip(i).take(200).toList();
      try {
        await client.rpc(
          'mark_read',
          params: {'p_ids': batch.map((m) => m.id).toList()},
        );
        await (db.update(db.localMessages)
              ..where((m) => m.id.isIn(batch.map((b) => b.id))))
            .write(const LocalMessagesCompanion(readPending: Value(false)));
      } catch (error) {
        AppLog.warn(_tag, 'read mark failed', error: error);
        return;
      }
    }
  }

  /// Local expiry purge (logic 5.8, Phase 7): on room open and app start.
  Future<void> purgeExpired() async {
    final now = clock.serverNowMs;
    await (db.delete(db.localMessages)..where(
          (m) =>
              m.expiresMs.isNotNull() & m.expiresMs.isSmallerOrEqualValue(now),
        ))
        .go();
  }

  /// Removes a single message from this device only ("Delete for me", ux.md 4.3).
  Future<void> deleteLocalMessage(String id) async {
    await (db.delete(db.localMessages)..where((m) => m.id.equals(id))).go();
    await (db.delete(
      db.localReactions,
    )..where((r) => r.messageId.equals(id))).go();
  }

  /// Removes a room's local data (room deleted or left).
  Future<void> forgetRoom(String roomId) async {
    await (db.delete(
      db.localMessages,
    )..where((m) => m.roomId.equals(roomId))).go();
    await (db.delete(
      db.localReactions,
    )..where((r) => r.roomId.equals(roomId))).go();
  }

  // ---------------------------------------------------------------------------
  // Reactions (F-202): one per person per message, stored on the phone like messages.
  // ---------------------------------------------------------------------------

  /// message id -> (user id -> emoji), removed reactions left out.
  Stream<Map<String, Map<String, String>>> watchReactions(String roomId) {
    return (db.select(
      db.localReactions,
    )..where((r) => r.roomId.equals(roomId))).watch().map((rows) {
      final out = <String, Map<String, String>>{};
      for (final r in rows) {
        if (r.emoji.isEmpty) continue;
        out.putIfAbsent(r.messageId, () => {})[r.userId] = r.emoji;
      }
      return out;
    });
  }

  /// Upserts a server reaction row. Older updates never overwrite newer ones.
  Future<void> applyReaction(Map<String, dynamic> row) async {
    final updated = DateTime.parse(row['updated_at'] as String)
        .millisecondsSinceEpoch;
    final messageId = row['message_id'] as String;
    final userId = row['user_id'] as String;
    final existing =
        await (db.select(db.localReactions)..where(
              (r) => r.messageId.equals(messageId) & r.userId.equals(userId),
            ))
            .getSingleOrNull();
    if (existing != null && existing.updatedMs > updated) return;
    await db
        .into(db.localReactions)
        .insertOnConflictUpdate(
          LocalReactionsCompanion.insert(
            messageId: messageId,
            userId: userId,
            roomId: row['room_id'] as String,
            emoji: (row['emoji'] as String?) ?? '',
            updatedMs: updated,
          ),
        );
  }

  /// Catch-up for reactions: everything the server still has for this room.
  Future<void> catchUpReactions(String roomId) async {
    try {
      final rows = await client
          .from('message_reactions')
          .select()
          .eq('room_id', roomId);
      for (final row in rows) {
        await applyReaction(Map<String, dynamic>.from(row));
      }
    } catch (error) {
      AppLog.warn(_tag, 'reactions catch-up failed', error: error);
    }
  }

  /// Sets ([emoji]) or removes (null) my reaction. Shown at once; reverted if the server refuses.
  Future<bool> react(String roomId, String messageId, String? emoji) async {
    final me = myId;
    if (me == null) return false;
    final previous =
        await (db.select(db.localReactions)..where(
              (r) => r.messageId.equals(messageId) & r.userId.equals(me),
            ))
            .getSingleOrNull();
    await db
        .into(db.localReactions)
        .insertOnConflictUpdate(
          LocalReactionsCompanion.insert(
            messageId: messageId,
            userId: me,
            roomId: roomId,
            emoji: emoji ?? '',
            updatedMs: clock.serverNowMs,
          ),
        );
    try {
      final row = await client.rpc(
        'react',
        params: {
          'p_room': roomId,
          'p_message': messageId,
          'p_emoji': emoji ?? '',
        },
      );
      if (row is Map && row['message_id'] != null) {
        await applyReaction(Map<String, dynamic>.from(row));
      }
      return true;
    } catch (error) {
      AppLog.warn(_tag, 'react failed', error: error);
      if (previous == null) {
        await (db.delete(db.localReactions)..where(
              (r) => r.messageId.equals(messageId) & r.userId.equals(me),
            ))
            .go();
      } else {
        await db.into(db.localReactions).insertOnConflictUpdate(previous);
      }
      return false;
    }
  }

  /// How long the sender can change a text message. Matches `edit_message`.
  static const editWindow = Duration(minutes: 15);

  /// Replaces the text of a message I sent. Returns false when the server refuses.
  Future<bool> editMessage(
    String roomId,
    LocalMessage message,
    String raw,
  ) async {
    final text = normalizeEmoji(raw.replaceAll('\r\n', '\n').trim());
    if (text.isEmpty || text.length > _messageMaxChars) return false;
    if (message.userId != myId || message.type != 'text') return false;
    if (message.deletedMs != null || message.status != 'sent') return false;
    final previousBody = message.body;
    final previousEdited = message.editedMs;
    final now = DateTime.now().millisecondsSinceEpoch;
    await (db.update(db.localMessages)..where((m) => m.id.equals(message.id)))
        .write(LocalMessagesCompanion(body: Value(text), editedMs: Value(now)));
    try {
      final row = await client.rpc(
        'edit_message',
        params: {'p_room': roomId, 'p_message': message.id, 'p_text': text},
      );
      if (row is Map) await applyRemote(Map<String, dynamic>.from(row));
      return true;
    } catch (error) {
      AppLog.warn(_tag, 'edit failed', error: error);
      await (db.update(
        db.localMessages,
      )..where((m) => m.id.equals(message.id))).write(
        LocalMessagesCompanion(
          body: Value(previousBody),
          editedMs: Value(previousEdited),
        ),
      );
      return false;
    }
  }

  /// Delivery/read for messages I sent.
  ///
  /// Only other people who are still in the room count. The sender's own receipt is
  /// always stamped, so counting it painted a blue double tick that fell back to a
  /// single tick once the other receipts loaded. Null means the request failed and
  /// the previous ticks should stay.
  Future<Map<String, ({bool delivered, bool read})>?> receiptStatusFor(
    List<String> messageIds, {
    required Set<String> otherMemberIds,
  }) async {
    if (messageIds.isEmpty) return const {};
    try {
      final rows = await client
          .from('message_receipts')
          .select('message_id, user_id, delivered_at, read_at')
          .inFilter('message_id', messageIds);
      final byMessage = <String, List<({bool delivered, bool read})>>{};
      for (final row in rows) {
        final userId = row['user_id'] as String?;
        if (userId == null || !otherMemberIds.contains(userId)) continue;
        final id = row['message_id'] as String;
        byMessage.putIfAbsent(id, () => []).add((
          delivered: row['delivered_at'] != null,
          read: row['read_at'] != null,
        ));
      }
      return {
        for (final id in messageIds)
          id: () {
            final list = byMessage[id];
            if (list == null || list.isEmpty) {
              return (delivered: false, read: false);
            }
            return (
              delivered: list.every((r) => r.delivered),
              read: list.every((r) => r.read),
            );
          }(),
      };
    } catch (error) {
      AppLog.warn(_tag, 'receipt status failed', error: error);
      return null;
    }
  }

  /// Earliest expiry among visible messages, for the next UI refresh.
  static int? nextExpiryMs(List<LocalMessage> rows, int serverNowMs) {
    int? next;
    for (final m in rows) {
      final e = m.expiresMs;
      if (e != null && e > serverNowMs && (next == null || e < next)) next = e;
    }
    return next;
  }
}
