import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/services.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../data/avatar_directory.dart';
import '../../data/providers.dart';
import '../../domain/room.dart';

/// What the home screen shows beyond the room row: the room's song and who is in it.
class RoomExtras {
  const RoomExtras({
    this.videoId,
    this.isPlaying = false,
    this.members = const [],
  });

  final String? videoId;
  final bool isPlaying;

  /// (user id, display name), in join order.
  final List<(String, String)> members;

  bool get hasSong => videoId != null;
}

/// Song and members for every room in the list (members can read both under RLS).
/// Empty on failure: the list still works without the extras.
final roomExtrasProvider = FutureProvider.autoDispose<Map<String, RoomExtras>>((
  ref,
) async {
  final rooms = await ref.watch(roomsListProvider.future);
  final ids = switch (rooms) {
    Ok<List<Room>>(:final value) => value.map((r) => r.id).toList(),
    Err<List<Room>>() => const <String>[],
  };
  if (ids.isEmpty) return const {};
  try {
    final client = ref.read(supabaseClientProvider);
    final results = await Future.wait([
      client
          .from('room_playback')
          .select('room_id, video_id, is_playing')
          .inFilter('room_id', ids),
      client
          .from('room_members')
          .select('room_id, user_id, joined_at')
          .inFilter('room_id', ids)
          .order('joined_at'),
    ]);
    final playback = {
      for (final row in results[0]) row['room_id'] as String: row,
    };
    final memberRows = results[1];
    final userIds = {for (final row in memberRows) row['user_id'] as String}
        .toList();
    final profiles = userIds.isEmpty
        ? const <Map<String, dynamic>>[]
        : await client
              .from('profiles')
              .select('id, name, avatar_path')
              .inFilter('id', userIds);
    AvatarDirectory.instance.putRows(profiles);
    final names = {
      for (final p in profiles)
        p['id'] as String: (p['name'] as String?) ?? 'Member',
    };

    final members = <String, List<(String, String)>>{};
    for (final row in memberRows) {
      final userId = row['user_id'] as String;
      (members[row['room_id'] as String] ??= []).add((
        userId,
        names[userId] ?? 'Member',
      ));
    }
    return {
      for (final id in ids)
        id: RoomExtras(
          videoId: playback[id]?['video_id'] as String?,
          isPlaying: playback[id]?['is_playing'] == true,
          members: members[id] ?? const [],
        ),
    };
  } catch (error) {
    AppLog.warn('rooms_home', 'extras failed', error: error);
    return const {};
  }
});
