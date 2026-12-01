/// Room model and RPC outcome types (logic.md sections 4.1 to 4.3).
library;

/// Member cap for a room (ROOM-6). Must match `join_room` in the database.
const int roomMemberCap = 8;

class Room {
  const Room({
    required this.id,
    required this.code,
    required this.lastActivityAt,
  });

  final String id;

  /// Six digits, for example `048213`. Stored as text to keep leading zeros.
  final String code;
  final DateTime lastActivityAt;

  factory Room.fromRow(Map<String, dynamic> row) {
    return Room(
      id: row['id'] as String,
      code: row['code'] as String,
      lastActivityAt: DateTime.parse(row['last_activity_at'] as String)
          .toLocal(),
    );
  }

  /// Human-friendly code, for example `048 213`.
  String get displayCode => formatRoomCode(code);
}

enum JoinOutcome {
  joined,
  alreadyMember,
  invalidCode,
  roomFull,
  tooManyAttempts,
}

class JoinResult {
  const JoinResult(this.outcome, {this.roomId, this.code});

  final JoinOutcome outcome;
  final String? roomId;
  final String? code;

  bool get isInRoom =>
      outcome == JoinOutcome.joined || outcome == JoinOutcome.alreadyMember;
}

enum LeaveOutcome { left, roomDeleted, notMember }

/// Maps the `out_status` text returned by `join_room`. Unknown values throw so
/// the caller reports an error instead of guessing.
JoinOutcome parseJoinOutcome(String status) => switch (status) {
  'joined' => JoinOutcome.joined,
  'already_member' => JoinOutcome.alreadyMember,
  'invalid_code' => JoinOutcome.invalidCode,
  'room_full' => JoinOutcome.roomFull,
  'too_many_attempts' => JoinOutcome.tooManyAttempts,
  _ => throw FormatException('Unknown join status: $status'),
};

/// Maps the `out_status` text returned by `leave_room`.
LeaveOutcome parseLeaveOutcome(String status) => switch (status) {
  'left' => LeaveOutcome.left,
  'room_deleted' => LeaveOutcome.roomDeleted,
  'not_member' => LeaveOutcome.notMember,
  _ => throw FormatException('Unknown leave status: $status'),
};

/// `048213` becomes `048 213`.
String formatRoomCode(String code) {
  if (code.length != 6) return code;
  return '${code.substring(0, 3)} ${code.substring(3)}';
}

/// Short relative time for lists, such as "5 min ago".
String formatLastActive(DateTime time, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.inMinutes < 1) return 'Active just now';
  if (diff.inMinutes < 60) return 'Active ${diff.inMinutes} min ago';
  if (diff.inHours < 24) return 'Active ${diff.inHours} h ago';
  return 'Active ${diff.inDays} d ago';
}
