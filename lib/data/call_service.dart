import 'package:supabase_flutter/supabase_flutter.dart';

import 'avatar_directory.dart';

/// One live call the signed-in user is in or being asked to join.
class LiveCall {
  const LiveCall({
    required this.id,
    required this.roomId,
    required this.kind,
    required this.status,
    required this.startedBy,
    required this.callerName,
    required this.roomCode,
    required this.myState,
    required this.myUid,
    required this.micOn,
    required this.cameraOn,
    required this.answeredAt,
    required this.createdAt,
  });

  final String id;
  final String roomId;

  /// `voice` or `video`.
  final String kind;

  /// `ringing` or `active`.
  final String status;
  final String startedBy;
  final String callerName;
  final String roomCode;

  /// `invited` or `joined`.
  final String myState;
  final int myUid;
  final bool micOn;
  final bool cameraOn;
  final DateTime? answeredAt;
  final DateTime createdAt;

  bool get isVideo => kind == 'video';

  factory LiveCall.fromRow(Map<String, dynamic> row) {
    return LiveCall(
      id: row['call_id'] as String,
      roomId: row['room_id'] as String,
      kind: row['kind'] as String,
      status: row['status'] as String,
      startedBy: row['started_by'] as String,
      callerName: (row['caller_name'] as String?) ?? 'Someone',
      roomCode: row['room_code'] as String,
      myState: row['my_state'] as String,
      myUid: (row['my_uid'] as num).toInt(),
      micOn: row['mic_on'] == true,
      cameraOn: row['camera_on'] == true,
      answeredAt: _time(row['answered_at']),
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }
}

class CallRosterEntry {
  const CallRosterEntry({
    required this.userId,
    required this.name,
    required this.avatarPath,
    required this.state,
    required this.uid,
    required this.micOn,
    required this.cameraOn,
  });

  final String userId;
  final String name;
  final String? avatarPath;
  final String state;
  final int uid;
  final bool micOn;
  final bool cameraOn;

  bool get inCall => state == 'joined';
  bool get ringing => state == 'invited';

  factory CallRosterEntry.fromRow(Map<String, dynamic> row) {
    return CallRosterEntry(
      userId: row['user_id'] as String,
      name: (row['name'] as String?) ?? 'Member',
      avatarPath: row['avatar_path'] as String?,
      state: row['state'] as String,
      uid: (row['agora_uid'] as num).toInt(),
      micOn: row['mic_on'] == true,
      cameraOn: row['camera_on'] == true,
    );
  }
}

class CallStart {
  const CallStart({
    required this.status,
    this.callId,
    this.uid,
    this.kind,
    this.callStatus,
  });

  /// started | joined_existing | incoming | busy | alone | not_member | no_answer
  final String status;
  final String? callId;
  final int? uid;
  final String? kind;
  final String? callStatus;
}

DateTime? _time(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.parse(value);
}

List<Map<String, dynamic>> _maps(dynamic data) {
  if (data is List) {
    return [
      for (final row in data)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }
  if (data is Map) return [Map<String, dynamic>.from(data)];
  return const [];
}

/// RPCs for call signaling. Media tokens come from the `agora-token` function.
class CallService {
  CallService(this.client);

  final SupabaseClient client;

  Future<CallStart> start({required String roomId, required bool video}) async {
    final data = await client.rpc(
      'start_call',
      params: {'p_room': roomId, 'p_kind': video ? 'video' : 'voice'},
    );
    final row = _maps(data).firstOrNull ?? const {};
    return CallStart(
      status: (row['out_status'] as String?) ?? 'no_answer',
      callId: row['out_call_id'] as String?,
      uid: (row['out_uid'] as num?)?.toInt(),
      kind: row['out_kind'] as String?,
      callStatus: row['out_call_status'] as String?,
    );
  }

  Future<LiveCall?> mine() async {
    final rows = _maps(await client.rpc('my_live_calls'));
    if (rows.isEmpty) return null;
    rows.sort((a, b) {
      final aj = a['my_state'] == 'joined' ? 0 : 1;
      final bj = b['my_state'] == 'joined' ? 0 : 1;
      return aj.compareTo(bj);
    });
    return LiveCall.fromRow(rows.first);
  }

  Future<List<CallRosterEntry>> roster(String callId) async {
    final rows = _maps(
      await client.rpc('call_roster', params: {'p_call': callId}),
    );
    final entries = rows.map(CallRosterEntry.fromRow).toList();
    AvatarDirectory.instance.putRows([
      for (final entry in entries)
        {'id': entry.userId, 'avatar_path': entry.avatarPath},
    ]);
    return entries;
  }

  Future<void> respond({
    required String callId,
    required bool accept,
    required bool video,
  }) async {
    await client.rpc(
      'respond_call',
      params: {'p_call': callId, 'p_accept': accept, 'p_video': video},
    );
  }

  Future<void> setMedia({
    required String callId,
    required bool mic,
    required bool video,
  }) async {
    await client.rpc(
      'set_call_media',
      params: {'p_call': callId, 'p_mic': mic, 'p_video': video},
    );
  }

  Future<String> invite({
    required String callId,
    required String userId,
  }) async {
    final data = await client.rpc(
      'invite_to_call',
      params: {'p_call': callId, 'p_user': userId},
    );
    if (data is String) return data;
    return 'ended';
  }

  Future<void> leave(String callId) async {
    await client.rpc('leave_call', params: {'p_call': callId});
  }

  Future<void> expire(String callId) async {
    await client.rpc('expire_call', params: {'p_call': callId});
  }

  /// Room members who are not already ringing or in [callId]'s roster.
  Future<List<CallRosterEntry>> candidates({
    required String roomId,
    required Set<String> already,
  }) async {
    final members = await client
        .from('room_members')
        .select('user_id')
        .eq('room_id', roomId);
    final ids = [
      for (final row in members)
        if (row['user_id'] is String) row['user_id'] as String,
    ];
    if (ids.isEmpty) return const [];
    final profiles = await client
        .from('profiles')
        .select('id, name, avatar_path')
        .inFilter('id', ids);
    AvatarDirectory.instance.putRows(profiles);
    return [
      for (final row in profiles)
        if (row['id'] is String && !already.contains(row['id']))
          CallRosterEntry(
            userId: row['id'] as String,
            name: (row['name'] as String?) ?? 'Member',
            avatarPath: row['avatar_path'] as String?,
            state: 'left',
            uid: 0,
            micOn: true,
            cameraOn: false,
          ),
    ];
  }
}
