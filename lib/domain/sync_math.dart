/// Music sync rules (logic.md 6 and 7; constants in logic.md 1). Pure functions.
library;

const int driftSeekMs = 1500; // DRIFT_SEEK_MS
const int pausedToleranceMs = 1000; // PAUSED_TOLERANCE_MS
const int seekCooldownMs = 3000; // SEEK_COOLDOWN_MS
const int driftCheckIntervalS = 3; // DRIFT_CHECK_INTERVAL_S
const int endMarginMs = 500; // END_MARGIN_MS
const int rttMaxMs = 1000; // RTT_MAX_MS
const int offsetSamplesKept = 5; // OFFSET_SAMPLES_KEPT
const int offsetSampleMaxAgeMs = 10 * 60 * 1000; // OFFSET_SAMPLE_MAX_AGE_MIN

/// Where the room is now, in ms. Playing rooms advance with server time (logic 7.2).
int targetPositionMs({
  required int positionMs,
  required bool isPlaying,
  required int updatedAtMs,
  required int serverNowMs,
  int? durationMs,
}) {
  final elapsed = isPlaying ? serverNowMs - updatedAtMs : 0;
  final raw = positionMs + (elapsed < 0 ? 0 : elapsed);
  if (durationMs == null) return raw;
  return raw > durationMs ? durationMs : raw;
}

/// Song ended when the target is within END_MARGIN of the duration.
bool isSongEnded({required int targetMs, int? durationMs}) =>
    durationMs != null && targetMs >= durationMs - endMarginMs;

/// Seek rule: 1500 ms while playing, 1000 ms while paused.
bool needsSeek({
  required int playerMs,
  required int targetMs,
  required bool isPlaying,
}) {
  final diff = (playerMs - targetMs).abs();
  return isPlaying ? diff > driftSeekMs : diff > pausedToleranceMs;
}

/// One clock measurement (logic.md 6, steps 1 and 2).
class ClockSample {
  const ClockSample({
    required this.offsetMs,
    required this.rttMs,
    required this.takenAtMs,
  });

  final int offsetMs;
  final int rttMs;
  final int takenAtMs;
}

/// Midpoint offset from one round trip. Returns null when the round trip is too slow.
ClockSample? clockSampleFrom({
  required int t0,
  required int t1,
  required int serverMs,
}) {
  final rtt = t1 - t0;
  if (rtt < 0 || rtt > rttMaxMs) return null;
  final midpoint = t0 + rtt ~/ 2;
  return ClockSample(offsetMs: serverMs - midpoint, rttMs: rtt, takenAtMs: t1);
}

/// Best offset (logic.md 6, steps 3 to 4): recent samples only, lowest round trip wins.
int? bestOffsetMs(List<ClockSample> samples, int nowMs) {
  final fresh =
      samples.where((s) => nowMs - s.takenAtMs <= offsetSampleMaxAgeMs).toList()
        ..sort((a, b) => b.takenAtMs.compareTo(a.takenAtMs));
  final recent = fresh.take(offsetSamplesKept);
  if (recent.isEmpty) return null;
  return recent.reduce((best, s) => s.rttMs < best.rttMs ? s : best).offsetMs;
}
