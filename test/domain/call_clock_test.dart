import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/domain/call_clock.dart';

void main() {
  test('formatCallClock shows minutes and padded seconds', () {
    expect(formatCallClock(Duration.zero), '0:00');
    expect(formatCallClock(const Duration(seconds: 5)), '0:05');
    expect(formatCallClock(const Duration(minutes: 12, seconds: 3)), '12:03');
    expect(
      formatCallClock(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
    expect(formatCallClock(const Duration(seconds: -4)), '0:00');
  });
}
