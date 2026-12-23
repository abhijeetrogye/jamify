import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/logging/app_log.dart';

/// Starts the music on this phone as soon as someone in one of your rooms presses play,
/// so nobody has to tap "join" to find out whether music is playing.
///
/// It never takes over while you already listen in another room, and it respects a room you
/// left on purpose until that room's music has paused once.
class AutoJoin {
  AutoJoin({
    required this.client,
    required this.userId,
    required this.enabled,
    required this.isListening,
    required this.join,
  });

  static const _tag = 'auto_join';

  final SupabaseClient client;
  final String userId;

  /// Settings switch.
  final bool Function() enabled;

  /// True while this phone already listens to some room.
  final bool Function() isListening;

  /// Starts listening in the room (the music is already playing there).
  final Future<void> Function(String roomId) join;

  final Set<String> _declined = {};
  RealtimeChannel? _channel;
  bool _foreground = true;
  bool _joining = false;

  void start() {
    if (_channel != null || userId.isEmpty) return;
    final channel = client.channel('autoplay');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'room_playback',
      callback: (payload) => _onRow(payload.newRecord),
    );
    channel.subscribe((status, error) {
      if (error != null) AppLog.warn(_tag, 'subscribe error', error: error);
    });
    _channel = channel;
  }

  void setForeground(bool foreground) => _foreground = foreground;

  /// The user stopped the music in this room on purpose: do not pull them back in.
  void decline(String roomId) => _declined.add(roomId);

  /// The user joined this room themselves.
  void accept(String roomId) => _declined.remove(roomId);

  /// After join / reopen: if a room is already playing, sync without waiting for a new event.
  /// Pass [roomId] to clear a prior decline for that room (leave → rejoin while music still plays).
  Future<void> catchUp({String? roomId}) async {
    if (roomId != null) _declined.remove(roomId);
    if (!enabled() ||
        !_foreground ||
        isListening() ||
        _joining ||
        userId.isEmpty) {
      return;
    }
    try {
      List<dynamic> rows;
      if (roomId != null) {
        final row = await client
            .from('room_playback')
            .select('room_id, video_id, is_playing, updated_by')
            .eq('room_id', roomId)
            .maybeSingle();
        rows = row == null ? const [] : [row];
      } else {
        final memberRooms = await client
            .from('room_members')
            .select('room_id')
            .eq('user_id', userId);
        final ids = [for (final r in memberRooms) r['room_id'] as String];
        if (ids.isEmpty) return;
        rows = await client
            .from('room_playback')
            .select('room_id, video_id, is_playing, updated_by')
            .inFilter('room_id', ids)
            .eq('is_playing', true);
      }
      for (final raw in rows) {
        final row = Map<String, dynamic>.from(raw as Map);
        if (row['is_playing'] != true || row['video_id'] == null) continue;
        await _tryJoin(row);
        if (isListening()) return;
      }
    } catch (error) {
      AppLog.warn(_tag, 'catch-up failed', error: error);
    }
  }

  Future<void> _onRow(Map<String, dynamic> row) async {
    if (row.isEmpty) return;
    final roomId = row['room_id'] as String?;
    if (roomId == null) return;

    final playing = row['is_playing'] == true && row['video_id'] != null;
    if (!playing) {
      // Paused or cleared: the next play in this room may pull the user in again.
      _declined.remove(roomId);
      return;
    }
    await _tryJoin(row);
  }

  Future<void> _tryJoin(Map<String, dynamic> row) async {
    final roomId = row['room_id'] as String?;
    if (roomId == null) return;
    if (row['updated_by'] == userId) return; // our own action
    if (!enabled() || !_foreground || isListening() || _joining) return;
    if (_declined.contains(roomId)) return;

    _joining = true;
    try {
      await join(roomId);
    } catch (error) {
      AppLog.warn(_tag, 'auto join failed', error: error);
    } finally {
      _joining = false;
    }
  }

  Future<void> dispose() async {
    final channel = _channel;
    _channel = null;
    if (channel != null) await client.removeChannel(channel);
  }
}
