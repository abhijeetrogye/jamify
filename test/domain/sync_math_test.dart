import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/domain/sync_math.dart';

void main() {
  group('targetPositionMs', () {
    test('advances while playing and clamps to duration', () {
      expect(
        targetPositionMs(
          positionMs: 10000,
          isPlaying: true,
          updatedAtMs: 1000,
          serverNowMs: 6000,
          durationMs: 60000,
        ),
        15000,
      );
      expect(
        targetPositionMs(
          positionMs: 58000,
          isPlaying: true,
          updatedAtMs: 1000,
          serverNowMs: 9000,
          durationMs: 60000,
        ),
        60000,
      );
    });

    test('stays fixed while paused', () {
      expect(
        targetPositionMs(
          positionMs: 12345,
          isPlaying: false,
          updatedAtMs: 1000,
          serverNowMs: 99999,
          durationMs: 60000,
        ),
        12345,
      );
    });
  });

  group('needsSeek', () {
    test('uses 1500ms threshold while playing and 1000ms while paused', () {
      expect(
        needsSeek(playerMs: 10000, targetMs: 11200, isPlaying: true),
        isFalse,
      );
      expect(
        needsSeek(playerMs: 10000, targetMs: 11600, isPlaying: true),
        isTrue,
      );
      expect(
        needsSeek(playerMs: 10000, targetMs: 10900, isPlaying: false),
        isFalse,
      );
      expect(
        needsSeek(playerMs: 10000, targetMs: 11100, isPlaying: false),
        isTrue,
      );
    });
  });

  group('clock offset sampling', () {
    test('rejects samples with RTT above 1000ms', () {
      expect(clockSampleFrom(t0: 1000, t1: 2500, serverMs: 1800), isNull);
    });

    test('computes offset from midpoint and picks best recent sample', () {
      final s1 = clockSampleFrom(
        t0: 1000,
        t1: 1200,
        serverMs: 1600,
      )!; // mid 1100 -> +500
      final s2 = clockSampleFrom(
        t0: 2000,
        t1: 2040,
        serverMs: 2540,
      )!; // mid 2020 -> +520 (lower RTT)
      expect(s1.offsetMs, 500);
      expect(bestOffsetMs([s1, s2], 2100), 520);
    });
  });
}
