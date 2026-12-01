import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/logging/app_log.dart';
import '../domain/playback_state.dart';
import 'chat_service.dart';
import 'music_service.dart';
import 'outbox.dart';

/// Who is here and who is listening, from presence (logic 9).
class PresenceSnapshot {
  const PresenceSnapshot({
    required this.onlineUsers,
    required this.listeningUsers,
  });

  /// Unique user ids, so one person on two devices counts once.
  final Set<String> onlineUsers;
  final Set<String> listeningUsers;
}

/// One realtime channel per open room: messages, playback, queue, and presence.
/// Realtime is a speed-up only; catch-up and the playback row are the source of truth.
class RoomChannel {
  RoomChannel({
    required this.roomId,
    required this.client,
    required this.chat,
    required this.outbox,
    required this.onSubscribed,
  });

  static const _tag = 'room_channel';

  final String roomId;
  final SupabaseClient client;
  final ChatService chat;
  final Outbox outbox;
  final Future<void> Function(RoomChannel) onSubscribed;

  final StreamController<PlaybackState> _playback =
      StreamController.broadcast();
  final StreamController<void> _queue = StreamController.broadcast();
  final StreamController<PresenceSnapshot> _presence =
      StreamController.broadcast();
  final StreamController<Set<String>> _typing = StreamController.broadcast();
  final StreamController<Map<String, dynamic>> _room =
      StreamController.broadcast();

  Stream<PlaybackState> get playback => _playback.stream;
  Stream<void> get queueChanged => _queue.stream;
  Stream<PresenceSnapshot> get presence => _presence.stream;

  /// User ids that are typing right now (may include this user's other devices; the controller filters).
  Stream<Set<String>> get typing => _typing.stream;

  /// The room row changed (wallpaper, pinned message, keep chat, timer).
  Stream<Map<String, dynamic>> get roomChanged => _room.stream;

  /// A typing flag expires on its own if the sender's "stopped" event never arrives.
  static const typingTtl = Duration(seconds: 4);
  static const _typingEvent = 'typing';

  final Map<String, Timer> _typingTimers = {};

  RealtimeChannel? _channel;
  Map<String, dynamic>? _myPresence;

  PostgresChangeFilter get _roomFilter => PostgresChangeFilter(
    type: PostgresChangeFilterType.eq,
    column: 'room_id',
    value: roomId,
  );

  Future<void> open() async {
    final channel = client.channel('room:$roomId');
    channel
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        filter: _roomFilter,
        callback: (payload) => _onMessage(payload.newRecord),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'messages',
        filter: _roomFilter,
        callback: (payload) => _onMessage(payload.newRecord),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'message_reactions',
        filter: _roomFilter,
        callback: (payload) => _onReaction(payload.newRecord),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'message_reactions',
        filter: _roomFilter,
        callback: (payload) => _onReaction(payload.newRecord),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'message_events',
        filter: _roomFilter,
        callback: (payload) => _onEvent(payload.newRecord),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'rooms',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'id',
          value: roomId,
        ),
        callback: (payload) {
          if (payload.newRecord.isNotEmpty && !_room.isClosed) {
            _room.add(Map<String, dynamic>.from(payload.newRecord));
          }
        },
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'room_playback',
        filter: _roomFilter,
        callback: (payload) {
          if (payload.newRecord.isNotEmpty) {
            _playback.add(
              PlaybackState.fromRow(
                Map<String, dynamic>.from(payload.newRecord),
              ),
            );
          }
        },
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'room_queue',
        filter: _roomFilter,
        callback: (_) => _queue.add(null),
      )
      ..onBroadcast(event: _typingEvent, callback: _onTypingEvent)
      ..onPresenceSync((_) => _emitPresence());

    channel.subscribe((status, error) {
      if (error != null) {
        AppLog.warn(_tag, 'subscribe error', error: error);
      }
      if (status == RealtimeSubscribeStatus.subscribed) {
        _onSubscribed();
      }
    });
    _channel = channel;
  }

  Future<void> _onSubscribed() async {
    if (_myPresence != null) await _channel?.track(_myPresence!);
    // Realtime does not replay: catch up after every (re)subscribe (logic 5.7).
    await onSubscribed(this);
  }

  void _onMessage(Map<String, dynamic> row) {
    if (row.isEmpty) return;
    // A sent message means that person has stopped typing.
    final sender = row['user_id'] as String?;
    final timer = sender == null ? null : _typingTimers.remove(sender);
    if (timer != null) {
      timer.cancel();
      _emitTyping();
    }
    chat.applyRemote(Map<String, dynamic>.from(row)).then((_) => outbox.kick());
  }

  void _onEvent(Map<String, dynamic> row) {
    if (row.isEmpty) return;
    chat.applyEvent(Map<String, dynamic>.from(row)).catchError((Object e) {
      AppLog.warn(_tag, 'event apply failed', error: e);
    });
  }

  void _onReaction(Map<String, dynamic> row) {
    if (row.isEmpty) return;
    chat.applyReaction(Map<String, dynamic>.from(row)).catchError((Object e) {
      AppLog.warn(_tag, 'reaction apply failed', error: e);
    });
  }

  /// Ephemeral typing signal (Realtime broadcast): nothing is stored in the database.
  Future<void> sendTyping({
    required String userId,
    required bool typing,
  }) async {
    final channel = _channel;
    if (channel == null) return;
    try {
      await channel.sendBroadcastMessage(
        event: _typingEvent,
        payload: {'user_id': userId, 'typing': typing},
      );
    } catch (error) {
      AppLog.warn(_tag, 'typing send failed', error: error);
    }
  }

  void _onTypingEvent(Map<String, dynamic> payload) {
    final userId = payload['user_id'] as String?;
    if (userId == null || userId.isEmpty) return;
    _typingTimers.remove(userId)?.cancel();
    if (payload['typing'] == true) {
      _typingTimers[userId] = Timer(typingTtl, () {
        _typingTimers.remove(userId);
        _emitTyping();
      });
    }
    _emitTyping();
  }

  void _emitTyping() {
    if (!_typing.isClosed) _typing.add(Set.of(_typingTimers.keys));
  }

  /// Presence for this device. Call again when listening state changes.
  Future<void> track({
    required String userId,
    required String deviceId,
    required bool listening,
  }) async {
    _myPresence = {
      'user_id': userId,
      'device_id': deviceId,
      'listening': listening,
    };
    await _channel?.track(_myPresence!);
  }

  Future<void> untrack() async {
    _myPresence = null;
    await _channel?.untrack();
  }

  void _emitPresence() {
    final channel = _channel;
    if (channel == null) return;
    final online = <String>{};
    final listening = <String>{};
    for (final state in channel.presenceState()) {
      for (final presence in state.presences) {
        final data = presence.payload;
        final userId = data['user_id'] as String?;
        if (userId == null) continue;
        online.add(userId);
        if (data['listening'] == true) listening.add(userId);
      }
    }
    _presence.add(
      PresenceSnapshot(onlineUsers: online, listeningUsers: listening),
    );
  }

  Future<void> close() async {
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      await client.removeChannel(channel);
    }
    for (final timer in _typingTimers.values) {
      timer.cancel();
    }
    _typingTimers.clear();
    await _playback.close();
    await _queue.close();
    await _presence.close();
    await _typing.close();
    await _room.close();
  }
}

/// App-scoped registry of open room channels, with reference counting and the presence heartbeat.
class RoomSessions {
  RoomSessions({
    required this.client,
    required this.chat,
    required this.outbox,
    required this.music,
    required this.userId,
    required this.deviceId,
  });

  /// Shorter than the server's 40 s freshness window, so one missed ping never opens a gap.
  static const presencePingInterval = Duration(seconds: 20);

  final SupabaseClient client;
  final ChatService chat;
  final Outbox outbox;
  final MusicService music;
  final String userId;
  final String deviceId;

  final Map<String, RoomChannel> _channels = {};
  final Map<String, int> _refs = {};
  final Set<String> _listeningRooms = {};
  Timer? _heartbeat;
  bool _foreground = true;

  Future<RoomChannel> acquire(String roomId) async {
    _refs[roomId] = (_refs[roomId] ?? 0) + 1;
    final existing = _channels[roomId];
    if (existing != null) return existing;

    final channel = RoomChannel(
      roomId: roomId,
      client: client,
      chat: chat,
      outbox: outbox,
      onSubscribed: (c) async {
        await chat.catchUp(c.roomId);
        await chat.flushReads(c.roomId);
        await chat.catchUpReactions(c.roomId);
        await chat.catchUpEvents(c.roomId);
      },
    );
    _channels[roomId] = channel;
    await channel.open();
    _heartbeat ??= Timer.periodic(presencePingInterval, (_) => _pingAll());
    _pingAll();
    return channel;
  }

  Future<void> release(String roomId) async {
    final left = (_refs[roomId] ?? 1) - 1;
    if (left > 0) {
      _refs[roomId] = left;
      return;
    }
    _refs.remove(roomId);
    // No room screen is open any more: pushes must flow again right away, not after the window.
    if (_refs.isEmpty) _markAway();
    if (_listeningRooms.contains(roomId)) {
      return; // keep listening channels alive
    }
    await _close(roomId);
  }

  /// Marks a room as listened to so its channel stays open (logic 9).
  void setListeningRoom(String roomId, bool listening) {
    if (listening) {
      _listeningRooms.add(roomId);
    } else {
      _listeningRooms.remove(roomId);
    }
  }

  Future<void> _close(String roomId) async {
    final channel = _channels.remove(roomId);
    await channel?.close();
    if (_channels.isEmpty) {
      _heartbeat?.cancel();
      _heartbeat = null;
    }
  }

  void setForeground(bool foreground) {
    _foreground = foreground;
    if (foreground) {
      _pingAll();
    } else {
      // The app went to the background: the next message must reach this phone as a push.
      _markAway();
    }
  }

  void _markAway() {
    music.markAway().catchError((Object e) {
      AppLog.warn(_tag, 'mark_away failed', error: e);
    });
  }

  /// `mark_present` every 20 seconds for rooms whose screen is open, in the foreground only.
  /// Listening from another screen does not count as looking at the room (logic 9).
  void _pingAll() {
    if (!_foreground) return;
    for (final roomId in _refs.keys) {
      music.markPresent(roomId).catchError((Object e) {
        AppLog.warn(_tag, 'mark_present failed', error: e);
      });
    }
  }

  RoomChannel? channelFor(String roomId) => _channels[roomId];

  static const _tag = 'room_sessions';

  Future<void> dispose() async {
    _heartbeat?.cancel();
    for (final id in _channels.keys.toList()) {
      await _close(id);
    }
  }
}
