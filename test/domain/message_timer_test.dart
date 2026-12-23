import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/domain/message_timer.dart';

void main() {
  group('MessageTimer.fromInterval', () {
    test('parses Postgres interval strings', () {
      expect(MessageTimer.fromInterval(null), MessageTimer.off);
      expect(MessageTimer.fromInterval(''), MessageTimer.off);
      expect(MessageTimer.fromInterval('01:00:00'), MessageTimer.oneHour);
      expect(MessageTimer.fromInterval('24:00:00'), MessageTimer.oneDay);
      expect(MessageTimer.fromInterval('1 day'), MessageTimer.oneDay);
      expect(MessageTimer.fromInterval('7 days'), MessageTimer.sevenDays);
      expect(MessageTimer.fromInterval('3 days'), MessageTimer.off);
    });
  });
}
