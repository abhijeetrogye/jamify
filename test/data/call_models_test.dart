import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/data/call_service.dart';

void main() {
  test('LiveCall.fromRow maps a my_live_calls row', () {
    final call = LiveCall.fromRow({
      'call_id': 'c1',
      'room_id': 'r1',
      'kind': 'video',
      'status': 'ringing',
      'started_by': 'u1',
      'caller_name': 'Ana',
      'room_code': '048213',
      'my_state': 'invited',
      'my_uid': 42,
      'mic_on': true,
      'camera_on': false,
      'answered_at': null,
      'created_at': '2026-12-03T06:00:00.000Z',
    });
    expect(call.id, 'c1');
    expect(call.isVideo, isTrue);
    expect(call.callerName, 'Ana');
    expect(call.myUid, 42);
    expect(call.answeredAt, isNull);
  });
}
