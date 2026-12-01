import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/domain/room.dart';

void main() {
  group('Room.fromRow', () {
    test('reads id, code, and last activity (converted to local time)', () {
      final room = Room.fromRow({
        'id': 'r1',
        'code': '048213',
        'last_activity_at': '2026-11-28T10:00:00Z',
      });

      expect(room.id, 'r1');
      expect(room.code, '048213');
      expect(
        room.lastActivityAt.isAtSameMomentAs(DateTime.utc(2026, 11, 28, 10)),
        isTrue,
      );
      expect(room.displayCode, '048 213');
    });
  });

  group('status parsing', () {
    test('join statuses map to outcomes', () {
      expect(parseJoinOutcome('joined'), JoinOutcome.joined);
      expect(parseJoinOutcome('already_member'), JoinOutcome.alreadyMember);
      expect(parseJoinOutcome('invalid_code'), JoinOutcome.invalidCode);
      expect(parseJoinOutcome('room_full'), JoinOutcome.roomFull);
      expect(
        parseJoinOutcome('too_many_attempts'),
        JoinOutcome.tooManyAttempts,
      );
    });

    test('unknown join status throws instead of guessing', () {
      expect(() => parseJoinOutcome('weird'), throwsFormatException);
    });

    test('leave statuses map to outcomes', () {
      expect(parseLeaveOutcome('left'), LeaveOutcome.left);
      expect(parseLeaveOutcome('room_deleted'), LeaveOutcome.roomDeleted);
      expect(parseLeaveOutcome('not_member'), LeaveOutcome.notMember);
      expect(() => parseLeaveOutcome('weird'), throwsFormatException);
    });

    test('isInRoom is true only for joined and already_member', () {
      expect(const JoinResult(JoinOutcome.joined).isInRoom, isTrue);
      expect(const JoinResult(JoinOutcome.alreadyMember).isInRoom, isTrue);
      expect(const JoinResult(JoinOutcome.roomFull).isInRoom, isFalse);
      expect(const JoinResult(JoinOutcome.invalidCode).isInRoom, isFalse);
      expect(const JoinResult(JoinOutcome.tooManyAttempts).isInRoom, isFalse);
    });
  });

  group('formatting', () {
    test('formatRoomCode splits into two groups of three', () {
      expect(formatRoomCode('048213'), '048 213');
      expect(formatRoomCode('12'), '12');
    });

    test('formatLastActive picks the right unit', () {
      final now = DateTime(2026, 11, 28, 12);
      expect(
        formatLastActive(now.subtract(const Duration(seconds: 20)), now: now),
        'Active just now',
      );
      expect(
        formatLastActive(now.subtract(const Duration(minutes: 5)), now: now),
        'Active 5 min ago',
      );
      expect(
        formatLastActive(now.subtract(const Duration(hours: 3)), now: now),
        'Active 3 h ago',
      );
      expect(
        formatLastActive(now.subtract(const Duration(days: 2)), now: now),
        'Active 2 d ago',
      );
    });
  });
}
