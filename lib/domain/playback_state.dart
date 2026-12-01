import 'sync_math.dart';

/// One row of `room_playback` (logic.md 7.1). Times are epoch milliseconds.
class PlaybackState {
  const PlaybackState({
    required this.roomId,
    required this.videoId,
    required this.queueItemId,
    required this.durationMs,
    required this.isPlaying,
    required this.positionMs,
    required this.updatedAtMs,
    required this.updatedBy,
    required this.version,
  });

  factory PlaybackState.fromRow(Map<String, dynamic> row) {
    return PlaybackState(
      roomId: row['room_id'] as String,
      videoId: row['video_id'] as String?,
      queueItemId: row['queue_item_id'] as String?,
      durationMs: (row['duration_ms'] as num?)?.toInt(),
      isPlaying: row['is_playing'] as bool? ?? false,
      positionMs: (row['position_ms'] as num?)?.toInt() ?? 0,
      updatedAtMs: DateTime.parse(row['updated_at'] as String)
          .millisecondsSinceEpoch,
      updatedBy: row['updated_by'] as String?,
      version: (row['version'] as num?)?.toInt() ?? 0,
    );
  }

  final String roomId;
  final String? videoId;
  final String? queueItemId;
  final int? durationMs;
  final bool isPlaying;
  final int positionMs;
  final int updatedAtMs;
  final String? updatedBy;
  final int version;

  /// Target position at [serverNowMs] (logic.md 7.2).
  int targetMs(int serverNowMs) => targetPositionMs(
    positionMs: positionMs,
    isPlaying: isPlaying,
    updatedAtMs: updatedAtMs,
    serverNowMs: serverNowMs,
    durationMs: durationMs,
  );

  /// A local guess of the next state, shown before the server confirms it.
  PlaybackState copyWith({
    String? videoId,
    bool clearVideo = false,
    bool? isPlaying,
    int? positionMs,
    int? updatedAtMs,
    int? durationMs,
  }) {
    return PlaybackState(
      roomId: roomId,
      videoId: clearVideo ? null : (videoId ?? this.videoId),
      queueItemId: clearVideo ? null : queueItemId,
      durationMs: clearVideo ? null : (durationMs ?? this.durationMs),
      isPlaying: isPlaying ?? this.isPlaying,
      positionMs: positionMs ?? this.positionMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      updatedBy: updatedBy,
      version: version,
    );
  }

  bool endedAt(int serverNowMs) =>
      isSongEnded(targetMs: targetMs(serverNowMs), durationMs: durationMs);
}
