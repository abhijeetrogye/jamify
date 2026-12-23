import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/playback_state.dart';

/// A song from search or a pasted link (search Edge Function result).
class Song {
  const Song({
    required this.videoId,
    required this.title,
    required this.channel,
    required this.thumbnail,
    required this.durationMs,
  });

  factory Song.fromJson(Map<String, dynamic> json) => Song(
    videoId: json['video_id'] as String,
    title: (json['title'] as String?) ?? '',
    channel: (json['channel'] as String?) ?? '',
    thumbnail: json['thumbnail'] as String?,
    durationMs: (json['duration_ms'] as num?)?.toInt() ?? 0,
  );

  final String videoId;
  final String title;
  final String channel;
  final String? thumbnail;
  final int durationMs;
}

/// One row of `room_queue`.
class QueueItem {
  const QueueItem({
    required this.id,
    required this.roomId,
    required this.videoId,
    required this.title,
    required this.thumbnail,
    required this.position,
  });

  factory QueueItem.fromRow(Map<String, dynamic> row) => QueueItem(
    id: row['id'] as String,
    roomId: row['room_id'] as String,
    videoId: row['video_id'] as String,
    title: (row['title'] as String?) ?? '',
    thumbnail: row['thumbnail'] as String?,
    position: (row['position'] as num).toInt(),
  );

  final String id;
  final String roomId;
  final String videoId;
  final String title;
  final String? thumbnail;
  final int position;
}

/// Search outcome. [error] is a code the UI turns into a friendly message.
class SearchOutcome {
  const SearchOutcome({this.songs = const [], this.error});

  final List<Song> songs;
  final String? error;
}

/// Remote calls for playback, queue, listening, search, and room settings.
class MusicService {
  MusicService(this._client);

  final SupabaseClient _client;

  Future<PlaybackState?> fetchPlayback(String roomId) async {
    final row = await _client
        .from('room_playback')
        .select()
        .eq('room_id', roomId)
        .maybeSingle();
    return row == null ? null : PlaybackState.fromRow(row);
  }

  Future<List<QueueItem>> fetchQueue(String roomId) async {
    final rows = await _client
        .from('room_queue')
        .select()
        .eq('room_id', roomId)
        .order('position', ascending: true);
    return rows.map(QueueItem.fromRow).toList();
  }

  /// Compare-and-set write (MUS-3). The result is our state if the write won, else the current state.
  Future<PlaybackState> setPlayback({
    required String roomId,
    required String? videoId,
    required bool isPlaying,
    required int positionMs,
    required int expectedVersion,
    int? durationMs,
    String? queueItemId,
  }) async {
    final row = await _client.rpc(
      'set_playback',
      params: {
        'p_room': roomId,
        'p_video': videoId,
        'p_is_playing': isPlaying,
        'p_position_ms': positionMs,
        'p_expected_version': expectedVersion,
        'p_duration_ms': durationMs,
        'p_queue_item_id': queueItemId,
      },
    );
    return PlaybackState.fromRow(Map<String, dynamic>.from(row as Map));
  }

  Future<PlaybackState> advanceQueue(
    String roomId,
    String? expectedQueueId,
  ) async {
    final row = await _client.rpc(
      'advance_queue',
      params: {'p_room': roomId, 'p_expected_queue_id': expectedQueueId},
    );
    return PlaybackState.fromRow(Map<String, dynamic>.from(row as Map));
  }

  Future<void> enqueue(String roomId, Song song) async {
    await _client.rpc(
      'enqueue_song',
      params: {
        'p_room': roomId,
        'p_video': song.videoId,
        'p_title': song.title,
        'p_thumb': song.thumbnail,
      },
    );
  }

  Future<void> removeQueueItem(String itemId) async {
    await _client.rpc('remove_queue_item', params: {'p_item': itemId});
  }

  /// Stops the room's song for everyone; [clearQueue] also empties Up next.
  Future<PlaybackState> clearMusic(
    String roomId, {
    bool clearQueue = false,
  }) async {
    final row = await _client.rpc(
      'clear_music',
      params: {'p_room': roomId, 'p_clear_queue': clearQueue},
    );
    return PlaybackState.fromRow(Map<String, dynamic>.from(row as Map));
  }

  Future<void> setListening(String roomId, String deviceId) async {
    await _client.rpc(
      'set_listening',
      params: {'p_room': roomId, 'p_device': deviceId},
    );
  }

  Future<void> stopListening(String deviceId) async {
    await _client.rpc('stop_listening', params: {'p_device': deviceId});
  }

  Future<void> markPresent(String roomId) async {
    await _client.rpc('mark_present', params: {'p_room': roomId});
  }

  /// Says "I am not looking at any room" so pushes are not held back.
  Future<void> markAway() async {
    await _client.rpc('mark_away');
  }

  Future<void> setRoomTtl(String roomId, Duration? ttl) async {
    await _client.rpc(
      'set_room_ttl',
      params: {
        'p_room': roomId,
        'p_ttl': ttl == null ? null : '${ttl.inSeconds} seconds',
      },
    );
  }

  /// Search (cache, daily cap, quota; see the search Edge Function).
  Future<SearchOutcome> search(String query) async {
    return _invokeSearch({'query': query});
  }

  /// Pasted link: one lookup, never capped by the daily search cap.
  Future<SearchOutcome> lookupVideo(String videoId) async {
    return _invokeSearch({'videoId': videoId});
  }

  Future<SearchOutcome> _invokeSearch(Map<String, dynamic> body) async {
    try {
      final res = await _client.functions.invoke('search', body: body);
      final data = res.data as Map<String, dynamic>;
      final songs = (data['results'] as List? ?? [])
          .map((e) => Song.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      return SearchOutcome(songs: songs);
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['error'] as String? : null;
      return SearchOutcome(error: code ?? 'search_failed');
    }
  }
}
