import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/logging/app_log.dart';
import 'avatar_directory.dart';

/// One row of the friends list: a friend, an incoming request, or a request you sent.
class FriendEntry {
  const FriendEntry({
    required this.userId,
    required this.name,
    required this.avatarPath,
    required this.bio,
    required this.username,
    required this.accepted,
    required this.incoming,
  });

  factory FriendEntry.fromRow(Map<String, dynamic> row) => FriendEntry(
    userId: row['user_id'] as String,
    name: (row['name'] as String?) ?? 'Member',
    avatarPath: row['avatar_path'] as String?,
    bio: row['bio'] as String?,
    username: row['username'] as String?,
    accepted: row['status'] == 'accepted',
    incoming: row['direction'] == 'incoming',
  );

  final String userId;
  final String name;
  final String? avatarPath;
  final String? bio;
  final String? username;
  final bool accepted;

  /// For requests: they asked you (true) or you asked them (false).
  final bool incoming;
}

/// A person found by username or friend code.
class UserHit {
  const UserHit({
    required this.userId,
    required this.name,
    required this.avatarPath,
    required this.username,
    required this.relation,
  });

  final String userId;
  final String name;
  final String? avatarPath;
  final String? username;

  /// friends | outgoing | incoming | none
  final String relation;
}

class FriendOverview {
  const FriendOverview({
    this.friends = const [],
    this.incoming = const [],
    this.outgoing = const [],
  });

  final List<FriendEntry> friends;
  final List<FriendEntry> incoming;
  final List<FriendEntry> outgoing;
}

/// Public profile as seen by another person.
class ProfileCard {
  const ProfileCard({
    required this.userId,
    required this.name,
    required this.avatarPath,
    required this.bio,
    required this.username,
    required this.createdAt,
    required this.relation,
    required this.sharedRooms,
  });

  factory ProfileCard.fromRow(Map<String, dynamic> row) => ProfileCard(
    userId: row['user_id'] as String,
    name: (row['name'] as String?) ?? 'Member',
    avatarPath: row['avatar_path'] as String?,
    bio: row['bio'] as String?,
    username: row['username'] as String?,
    createdAt: DateTime.tryParse((row['created_at'] as String?) ?? ''),
    relation: (row['relation'] as String?) ?? 'none',
    sharedRooms: (row['shared_rooms'] as num?)?.toInt() ?? 0,
  );

  final String userId;
  final String name;
  final String? avatarPath;
  final String? bio;
  final String? username;
  final DateTime? createdAt;

  /// self | friends | outgoing | incoming | none
  final String relation;
  final int sharedRooms;
}

class RoomInviteEntry {
  const RoomInviteEntry({
    required this.id,
    required this.roomId,
    required this.code,
    required this.inviterId,
    required this.inviterName,
  });

  factory RoomInviteEntry.fromRow(Map<String, dynamic> row) => RoomInviteEntry(
    id: row['id'] as String,
    roomId: row['room_id'] as String,
    code: row['code'].toString(),
    inviterId: row['inviter_id'] as String,
    inviterName: (row['inviter_name'] as String?) ?? 'A friend',
  );

  final String id;
  final String roomId;
  final String code;
  final String inviterId;
  final String inviterName;

  String get displayCode =>
      code.length == 6 ? '${code.substring(0, 3)} ${code.substring(3)}' : code;
}

/// Profiles, friends, and room invites (all rules live in the database functions).
class SocialService {
  SocialService(this.client);

  static const _tag = 'social';

  final SupabaseClient client;

  String? get myId => client.auth.currentUser?.id;

  Future<ProfileCard?> profileCard(String userId) async {
    final rows =
        await client.rpc('profile_card', params: {'p_user': userId}) as List;
    if (rows.isEmpty) return null;
    final card = ProfileCard.fromRow(
      Map<String, dynamic>.from(rows.first as Map),
    );
    AvatarDirectory.instance.put(card.userId, card.avatarPath);
    return card;
  }

  Future<String> myFriendCode() async =>
      (await client.rpc('my_friend_code')) as String;

  /// Looks a person up by their friend code. Null when no one has it.
  Future<UserHit?> findByCode(String code) async {
    final rows = await client.rpc(
      'find_user_by_code',
      params: {'p_code': code.trim().toUpperCase()},
    ) as List;
    if (rows.isEmpty) return null;
    final row = Map<String, dynamic>.from(rows.first as Map);
    AvatarDirectory.instance.put(
      row['user_id'] as String,
      row['avatar_path'] as String?,
    );
    return UserHit(
      userId: row['user_id'] as String,
      name: (row['name'] as String?) ?? 'Member',
      avatarPath: row['avatar_path'] as String?,
      username: row['username'] as String?,
      relation: 'none',
    );
  }

  /// People whose username starts with [query] (at least 2 characters), best match first.
  Future<List<UserHit>> searchUsers(String query) async {
    final rows =
        await client.rpc('search_users', params: {'p_query': query}) as List;
    final hits = <UserHit>[];
    for (final row in rows) {
      final map = Map<String, dynamic>.from(row as Map);
      final hit = UserHit(
        userId: map['user_id'] as String,
        name: (map['name'] as String?) ?? 'Member',
        avatarPath: map['avatar_path'] as String?,
        username: map['username'] as String?,
        relation: (map['relation'] as String?) ?? 'none',
      );
      AvatarDirectory.instance.put(hit.userId, hit.avatarPath);
      hits.add(hit);
    }
    return hits;
  }

  Future<FriendOverview> overview() async {
    final rows = await client.rpc('friend_overview') as List;
    final friends = <FriendEntry>[];
    final incoming = <FriendEntry>[];
    final outgoing = <FriendEntry>[];
    for (final row in rows) {
      final entry = FriendEntry.fromRow(Map<String, dynamic>.from(row as Map));
      AvatarDirectory.instance.put(entry.userId, entry.avatarPath);
      if (entry.accepted) {
        friends.add(entry);
      } else if (entry.incoming) {
        incoming.add(entry);
      } else {
        outgoing.add(entry);
      }
    }
    friends.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return FriendOverview(
      friends: friends,
      incoming: incoming,
      outgoing: outgoing,
    );
  }

  /// 'sent' | 'accepted' | 'already_requested' | 'already_friends' | 'not_found'
  Future<String> sendRequest(String userId) async =>
      (await client.rpc('send_friend_request', params: {'p_user': userId}))
          as String;

  /// 'accepted' | 'declined' | 'gone'
  Future<String> respond(String userId, {required bool accept}) async =>
      (await client.rpc(
        'respond_friend_request',
        params: {'p_user': userId, 'p_accept': accept},
      )) as String;

  /// Removes a friend, cancels a request you sent, or ends a request.
  Future<void> remove(String userId) =>
      client.rpc('remove_friendship', params: {'p_user': userId});

  /// 'invited' | 'already_member' | 'already_invited' | 'not_friends' | 'room_full'
  Future<String> inviteToRoom(String roomId, String userId) async =>
      (await client.rpc(
        'invite_to_room',
        params: {'p_room': roomId, 'p_user': userId},
      )) as String;

  Future<List<RoomInviteEntry>> myRoomInvites() async {
    final rows = await client.rpc('my_room_invites') as List;
    return [
      for (final row in rows)
        RoomInviteEntry.fromRow(Map<String, dynamic>.from(row as Map)),
    ];
  }

  /// Returns (status, roomId): joined | already_member | room_full | declined | gone.
  Future<({String status, String? roomId})> respondToInvite(
    String inviteId, {
    required bool accept,
  }) async {
    final rows = await client.rpc(
      'respond_room_invite',
      params: {'p_invite': inviteId, 'p_accept': accept},
    ) as List;
    if (rows.isEmpty) return (status: 'gone', roomId: null);
    final row = Map<String, dynamic>.from(rows.first as Map);
    return (
      status: row['out_status'] as String,
      roomId: row['out_room_id'] as String?,
    );
  }

  // ---------------------------------------------------------------------------
  // My profile
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>?> myProfile() async {
    final id = myId;
    if (id == null) return null;
    final row = await client
        .from('profiles')
        .select('id, name, avatar_path, bio, username')
        .eq('id', id)
        .maybeSingle();
    if (row != null) {
      AvatarDirectory.instance.put(id, row['avatar_path'] as String?);
    }
    return row;
  }

  Future<void> updateProfile({String? name, String? bio}) async {
    final id = myId;
    if (id == null) return;
    await client
        .from('profiles')
        .update({'name': ?name, 'bio': ?bio})
        .eq('id', id);
  }

  /// Uploads a new picture (already compressed) and points the profile at it.
  Future<void> setAvatar(File file) async {
    final id = myId;
    if (id == null) throw StateError('not_signed_in');
    final path = '$id/${DateTime.now().millisecondsSinceEpoch}.jpg';
    await client.storage
        .from(AvatarDirectory.bucket)
        .upload(
          path,
          file,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );
    final previous = AvatarDirectory.instance.pathOf(id);
    await client.from('profiles').update({'avatar_path': path}).eq('id', id);
    // Always notify so the circle repaints even if put() would short-circuit.
    AvatarDirectory.instance.put(id, path);
    if (previous != null && previous != path) {
      try {
        await client.storage.from(AvatarDirectory.bucket).remove([previous]);
      } catch (error) {
        AppLog.warn(_tag, 'old avatar not removed', error: error);
      }
    }
  }

  Future<void> removeAvatar() async {
    final id = myId;
    if (id == null) return;
    final previous = AvatarDirectory.instance.pathOf(id);
    await client.from('profiles').update({'avatar_path': null}).eq('id', id);
    AvatarDirectory.instance.put(id, null);
    if (previous != null) {
      try {
        await client.storage.from(AvatarDirectory.bucket).remove([previous]);
      } catch (error) {
        AppLog.warn(_tag, 'avatar not removed', error: error);
      }
    }
  }
}
